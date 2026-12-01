package main

import (
	"bytes"
	"context"
	"encoding/binary"
	"encoding/hex"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"runtime"
	"strings"
	"testing"
	"time"
)

// F25b (0016 (B4)): POST /v2/fetch, several mailboxes in one request, held
// until a packet comes.

type boxAsk struct {
	id    string // hex
	after uint64
}

func fetchBody(wait int, instance uint64, asks ...boxAsk) []byte {
	b := make([]byte, fetchHeaderLen, fetchHeaderLen+len(asks)*fetchItemLen)
	b[0] = fetchVersion
	b[1] = byte(wait)
	binary.BigEndian.PutUint16(b[2:], uint16(len(asks)))
	binary.BigEndian.PutUint64(b[4:], instance)
	for _, a := range asks {
		id, err := hex.DecodeString(a.id)
		if err != nil {
			panic(err)
		}
		b = append(b, id...)
		b = binary.BigEndian.AppendUint64(b, a.after)
	}
	return b
}

type boxAnswer struct {
	id      string
	cursor  uint64
	packets [][]byte
}

type fetchAnswer struct {
	instance uint64
	waited   byte
	boxes    []boxAnswer
}

func decodeFetch(t *testing.T, b []byte) fetchAnswer {
	t.Helper()
	if len(b) < fetchResponseHeaderLen {
		t.Fatalf("answer of %d bytes", len(b))
	}
	out := fetchAnswer{instance: binary.BigEndian.Uint64(b), waited: b[8]}
	b = b[fetchResponseHeaderLen:]
	for len(b) > 0 {
		if len(b) < fetchResultHeaderLen {
			t.Fatal("truncated mailbox header")
		}
		box := boxAnswer{
			id:     hex.EncodeToString(b[:mailboxIDLen]),
			cursor: binary.BigEndian.Uint64(b[mailboxIDLen:]),
		}
		count := int(binary.BigEndian.Uint16(b[mailboxIDLen+8:]))
		b = b[fetchResultHeaderLen:]
		if count == 0 {
			t.Fatal("a mailbox without packets in the answer")
		}
		for i := 0; i < count; i++ {
			if len(b) < 4 {
				t.Fatal("truncated length")
			}
			n := int(binary.BigEndian.Uint32(b))
			if len(b) < 4+n {
				t.Fatal("truncated packet")
			}
			box.packets = append(box.packets, b[4:4+n])
			b = b[4+n:]
		}
		out.boxes = append(out.boxes, box)
	}
	return out
}

func (tr *testRelay) instanceNumber() uint64 {
	return binary.BigEndian.Uint64(tr.instance[:])
}

// fetchMany asks without waiting, with this start's instance.
func (tr *testRelay) fetchMany(t *testing.T, asks ...boxAsk) fetchAnswer {
	t.Helper()
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, tr.instanceNumber(), asks...), "")
	if rec.Code != http.StatusOK {
		t.Fatalf("fetch: status %d", rec.Code)
	}
	return decodeFetch(t, rec.Body.Bytes())
}

// hold sends a request that may be held, and gives its answer when it
// comes. cancel is as when the app goes away.
func (tr *testRelay) hold(from string, body []byte) (answer <-chan *httptest.ResponseRecorder, cancel func()) {
	ctx, stop := context.WithCancel(context.Background())
	req := httptest.NewRequest(http.MethodPost, "/v2/fetch", bytes.NewReader(body)).WithContext(ctx)
	if from != "" {
		req.RemoteAddr = from
	}
	done := make(chan *httptest.ResponseRecorder, 1)
	go func() {
		rec := httptest.NewRecorder()
		tr.h.ServeHTTP(rec, req)
		done <- rec
	}()
	return done, stop
}

// waitFor polls until ok, for things that happen in another goroutine.
func waitFor(t *testing.T, what string, ok func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !ok() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(time.Millisecond)
	}
}

func (tr *testRelay) waitingNow() int {
	n, _ := tr.waiting.size()
	return n
}

func (tr *testRelay) registered() int {
	tr.store.mu.Lock()
	defer tr.store.mu.Unlock()
	return len(tr.store.waiters)
}

const idC = "0123456789abcdef0123456789abcdef"

func TestFetchManyGivesNewPacketsPerMailbox(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.post(idA, []byte("a1"))
	tr.clock.Advance(time.Second)
	tr.post(idB, []byte("b1"))
	tr.clock.Advance(time.Second)
	tr.post(idA, []byte("a2"))

	// In the order asked, and a mailbox with nothing is left out.
	got := tr.fetchMany(t, boxAsk{idB, 0}, boxAsk{idC, 0}, boxAsk{idA, 0})
	if got.instance != tr.instanceNumber() || got.waited != fetchWaited {
		t.Fatalf("instance %x, waited %d", got.instance, got.waited)
	}
	if len(got.boxes) != 2 || got.boxes[0].id != idB || got.boxes[1].id != idA {
		t.Fatalf("boxes: %+v", got.boxes)
	}
	if len(got.boxes[1].packets) != 2 || string(got.boxes[1].packets[0]) != "a1" ||
		string(got.boxes[1].packets[1]) != "a2" {
		t.Fatalf("packets of A: %q", got.boxes[1].packets)
	}
	curA, curB := got.boxes[1].cursor, got.boxes[0].cursor

	// A request that may wait but gets packets at once leaves nothing
	// registered.
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(maxFetchWait, tr.instanceNumber(), boxAsk{idA, 0}), "")
	if got := decodeFetch(t, rec.Body.Bytes()); len(got.boxes) != 1 || tr.registered() != 0 || tr.waitingNow() != 0 {
		t.Fatalf("answered at once: %d boxes, %d registered", len(got.boxes), tr.registered())
	}

	// With the markers nothing comes again. Mutation: a marker one too low
	// would give the last packet twice, as the line below shows.
	if again := tr.fetchMany(t, boxAsk{idA, curA}, boxAsk{idB, curB}); len(again.boxes) != 0 {
		t.Fatalf("got packets again: %+v", again.boxes)
	}
	low := tr.fetchMany(t, boxAsk{idA, curA - 1})
	if len(low.boxes) != 1 || len(low.boxes[0].packets) != 1 || string(low.boxes[0].packets[0]) != "a2" {
		t.Fatalf("a marker one lower: %+v", low.boxes)
	}

	// Only what is new, with a new marker.
	tr.clock.Advance(time.Second)
	tr.post(idB, []byte("b2"))
	next := tr.fetchMany(t, boxAsk{idA, curA}, boxAsk{idB, curB})
	if len(next.boxes) != 1 || next.boxes[0].id != idB || string(next.boxes[0].packets[0]) != "b2" ||
		next.boxes[0].cursor <= curB {
		t.Fatalf("next: %+v", next.boxes)
	}
	// The same markers as the single fetch gives (F25a).
	if _, cursor, _ := tr.fetchAfter(t, idB, ""); cursor != hexUint64(next.boxes[0].cursor) {
		t.Fatalf("GET says %s, fetch %x", cursor, next.boxes[0].cursor)
	}
}

func TestFetchManyUnknownAndEmptyMailboxLookTheSame(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.post(idA, []byte("x"))
	tr.clock.Advance(packetTTL)
	// A is known but empty (expired), C has never been used.
	a := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, tr.instanceNumber(), boxAsk{idA, 0}), "")
	c := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, tr.instanceNumber(), boxAsk{idC, 0}), "")
	if a.Code != http.StatusOK || !bytes.Equal(a.Body.Bytes(), c.Body.Bytes()) {
		t.Fatalf("bodies differ: %x and %x", a.Body.Bytes(), c.Body.Bytes())
	}
	for _, name := range []string{"Content-Length", "Content-Type", "Cache-Control"} {
		if a.Header().Get(name) != c.Header().Get(name) {
			t.Errorf("%s differs", name)
		}
	}
	if a.Body.Len() != fetchResponseHeaderLen {
		t.Fatalf("an empty answer of %d bytes", a.Body.Len())
	}
}

func TestFetchManyWithMarkersFromAnotherStartGivesEverything(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.clock.Advance(time.Hour)
	tr.post(idA, []byte("a1"))
	high := ^uint64(0)
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, tr.instanceNumber()+1, boxAsk{idA, high}), "")
	got := decodeFetch(t, rec.Body.Bytes())
	if len(got.boxes) != 1 || got.instance != tr.instanceNumber() {
		t.Fatalf("another start's marker hid the packet: %+v", got)
	}
	// With this start's instance the same marker hides it.
	if same := tr.fetchMany(t, boxAsk{idA, high}); len(same.boxes) != 0 {
		t.Fatalf("this start's marker did not count: %+v", same.boxes)
	}
}

func TestFetchManyRejectsBadRequests(t *testing.T) {
	tr := newTestRelay(t, nil)
	many := make([]boxAsk, maxFetchMailboxes+1)
	for i := range many {
		var id mailboxID
		binary.BigEndian.PutUint64(id[:], uint64(i+1))
		many[i] = boxAsk{hex.EncodeToString(id[:]), 0}
	}
	good := fetchBody(0, 0, boxAsk{idA, 0})
	badVersion := bytes.Clone(good)
	badVersion[0] = 2
	longWait := bytes.Clone(good)
	longWait[1] = maxFetchWait + 1
	for name, tc := range map[string]struct {
		body []byte
		code int
	}{
		"the most mailboxes": {fetchBody(0, 0, many[:maxFetchMailboxes]...), http.StatusOK},
		"one too many":       {fetchBody(0, 0, many...), http.StatusRequestEntityTooLarge},
		"no mailbox":         {fetchBody(0, 0), http.StatusBadRequest},
		"the same twice":     {fetchBody(0, 0, boxAsk{idA, 0}, boxAsk{idA, 5}), http.StatusBadRequest},
		"another version":    {badVersion, http.StatusBadRequest},
		"too long a wait":    {longWait, http.StatusBadRequest},
		"cut off":            {good[:len(good)-1], http.StatusBadRequest},
		"a byte too many":    {append(bytes.Clone(good), 0), http.StatusBadRequest},
		"empty":              {[]byte{}, http.StatusBadRequest},
		"too large":          {make([]byte, maxFetchBody+1), http.StatusRequestEntityTooLarge},
	} {
		rec := tr.do(http.MethodPost, "/v2/fetch", tc.body, "")
		if rec.Code != tc.code {
			t.Errorf("%s: status %d, want %d", name, rec.Code, tc.code)
		}
		if tc.code != http.StatusOK && bytes.Contains(rec.Body.Bytes(), []byte{0x00, 0x11, 0x22}) {
			t.Errorf("%s: the error echoes the request", name)
		}
	}
	if rec := tr.do(http.MethodGet, "/v2/fetch", nil, ""); rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("GET: status %d", rec.Code)
	}
	if tr.waitingNow() != 0 || tr.registered() != 0 {
		t.Error("something is still held")
	}
}

func TestHeldFetchAnswersWhenAPacketComes(t *testing.T) {
	tr := newTestRelay(t, nil) // a wait of 25 real seconds: must not be needed
	tr.post(idA, []byte("old"))
	cur := tr.fetchMany(t, boxAsk{idA, 0}).boxes[0].cursor

	answer, _ := tr.hold("", fetchBody(maxFetchWait, tr.instanceNumber(), boxAsk{idA, cur}, boxAsk{idB, 0}))
	waitFor(t, "the request to be held", func() bool { return tr.registered() == 2 })
	select {
	case <-answer:
		t.Fatal("answered before a packet came")
	case <-time.After(20 * time.Millisecond):
	}
	// A packet to a mailbox nobody waits for wakes nobody.
	tr.post(idC, []byte("other"))
	select {
	case <-answer:
		t.Fatal("woken by another mailbox")
	case <-time.After(20 * time.Millisecond):
	}

	start := time.Now()
	tr.clock.Advance(time.Second)
	tr.post(idB, []byte("new"))
	var rec *httptest.ResponseRecorder
	select {
	case rec = <-answer:
	case <-time.After(2 * time.Second):
		t.Fatal("not woken by the packet")
	}
	if took := time.Since(start); took > 500*time.Millisecond {
		t.Errorf("answered after %v", took)
	}
	got := decodeFetch(t, rec.Body.Bytes())
	if got.waited != fetchWaited || len(got.boxes) != 1 || got.boxes[0].id != idB ||
		string(got.boxes[0].packets[0]) != "new" {
		t.Fatalf("answer: %+v", got)
	}
	if tr.waitingNow() != 0 || tr.registered() != 0 {
		t.Error("the request is still registered after its answer")
	}
}

func TestHeldFetchAnswersEmptyWhenTheTimeIsUp(t *testing.T) {
	tr := newTestRelay(t, func(c *config) { c.waitUnit = 20 * time.Millisecond })
	start := time.Now()
	answer, _ := tr.hold("", fetchBody(3, tr.instanceNumber(), boxAsk{idA, 0}))
	rec := <-answer
	took := time.Since(start)
	if took < 60*time.Millisecond || took > 2*time.Second {
		t.Errorf("held for %v, want three units of 20 ms", took)
	}
	got := decodeFetch(t, rec.Body.Bytes())
	if rec.Code != http.StatusOK || got.waited != fetchWaited || len(got.boxes) != 0 {
		t.Fatalf("answer: %d %+v", rec.Code, got)
	}
	if tr.waitingNow() != 0 || tr.registered() != 0 {
		t.Error("still registered")
	}
	// Without a wait the answer is at once.
	start = time.Now()
	tr.fetchMany(t, boxAsk{idA, 0})
	if time.Since(start) > 15*time.Millisecond {
		t.Error("a request without a wait was held")
	}
}

func TestHeldFetchIsDroppedWhenTheAppGoesAway(t *testing.T) {
	tr := newTestRelay(t, nil)
	answer, cancel := tr.hold("", fetchBody(maxFetchWait, tr.instanceNumber(), boxAsk{idA, 0}))
	waitFor(t, "the request to be held", func() bool { return tr.waitingNow() == 1 })
	cancel()
	select {
	case rec := <-answer:
		if rec.Body.Len() != 0 {
			t.Errorf("wrote %d bytes to nobody", rec.Body.Len())
		}
	case <-time.After(2 * time.Second):
		t.Fatal("still held after the app went away")
	}
	if tr.waitingNow() != 0 || tr.registered() != 0 {
		t.Error("still registered")
	}
}

func TestTooManyHeldAnswerAtOnceWithoutRefusing(t *testing.T) {
	tr := newTestRelay(t, func(c *config) {
		c.maxWaiting = 3
		c.maxWaitingPer = 2
	})
	const (
		shared = "203.0.113.5:1000"
		other  = "203.0.113.6:1000"
		third  = "203.0.113.7:1000"
	)
	body := func(id string) []byte { return fetchBody(maxFetchWait, tr.instanceNumber(), boxAsk{id, 0}) }
	atOnce := func(from, id string) fetchAnswer {
		t.Helper()
		start := time.Now()
		rec := tr.do(http.MethodPost, "/v2/fetch", body(id), from)
		if rec.Code != http.StatusOK {
			t.Fatalf("status %d: over the cap must not be refused", rec.Code)
		}
		if time.Since(start) > time.Second {
			t.Fatal("held although over the cap")
		}
		return decodeFetch(t, rec.Body.Bytes())
	}

	// Two held from one address: the third from it is answered at once,
	// empty and marked, so that the app pauses.
	a1, _ := tr.hold(shared, body(idA))
	a2, _ := tr.hold(shared, body(idB))
	waitFor(t, "two held", func() bool { return tr.waitingNow() == 2 })
	if got := atOnce(shared, idC); got.waited != fetchDidNotWait || len(got.boxes) != 0 {
		t.Fatalf("over the cap per client: %+v", got)
	}
	// Another address still gets a place: the last of the three in all.
	a3, _ := tr.hold(other, body(idC))
	waitFor(t, "three held", func() bool { return tr.waitingNow() == 3 })
	if got := atOnce(third, idC); got.waited != fetchDidNotWait {
		t.Fatalf("over the cap in all: %+v", got)
	}
	// Over the cap, what is there is still given.
	tr.post(idC, []byte("c"))
	if got := decodeFetch(t, (<-a3).Body.Bytes()); len(got.boxes) != 1 {
		t.Fatalf("the held one: %+v", got)
	}
	if got := atOnce(shared, idC); len(got.boxes) != 1 {
		t.Fatalf("over the cap with a packet: %+v", got)
	}
	if n := tr.stats.waitRefused.Load(); n != 3 {
		t.Errorf("wait_refused = %d", n)
	}

	tr.post(idA, []byte("a"))
	tr.post(idB, []byte("b"))
	<-a1
	<-a2
	total, clients := tr.waiting.size()
	if total != 0 || clients != 0 || tr.registered() != 0 {
		t.Errorf("after all answers: %d held, %d addresses, %d mailboxes", total, clients, tr.registered())
	}
}

func TestMaxWaitingZeroNeverHolds(t *testing.T) {
	tr := newTestRelay(t, func(c *config) { c.maxWaiting = 0 })
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(maxFetchWait, 0, boxAsk{idA, 0}), "")
	if got := decodeFetch(t, rec.Body.Bytes()); got.waited != fetchDidNotWait {
		t.Fatalf("answer: %+v", got)
	}
}

func TestHeldFetchCountsOnceAgainstTheRateLimit(t *testing.T) {
	tr := newTestRelay(t, func(c *config) {
		c.rateLimit = 2
		c.waitUnit = 20 * time.Millisecond
	})
	const from = "203.0.113.9:1000"
	answer, _ := tr.hold(from, fetchBody(3, tr.instanceNumber(), boxAsk{idA, 0}))
	if rec := <-answer; rec.Code != http.StatusOK {
		t.Fatalf("status %d", rec.Code)
	}
	// Held for three units, counted as one request: one more is let in.
	if rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, 0, boxAsk{idA, 0}), from); rec.Code != http.StatusOK {
		t.Fatalf("the second request: status %d", rec.Code)
	}
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(maxFetchWait, 0, boxAsk{idA, 0}), from)
	if rec.Code != http.StatusTooManyRequests || rec.Header().Get("Retry-After") == "" {
		t.Fatalf("the third request: status %d", rec.Code)
	}
	if tr.waitingNow() != 0 {
		t.Error("a refused request is held")
	}
}

func TestShutdownWakesTheHeld(t *testing.T) {
	tr := newTestRelay(t, nil)
	srv := httptest.NewUnstartedServer(nil)
	srv.Config = newHTTPServer(tr.relay)
	srv.Start()
	defer srv.Close()

	type result struct {
		body []byte
		err  error
	}
	done := make(chan result, 1)
	go func() {
		res, err := http.Post(srv.URL+"/v2/fetch", "application/octet-stream",
			bytes.NewReader(fetchBody(maxFetchWait, tr.instanceNumber(), boxAsk{idA, 0})))
		if err != nil {
			done <- result{nil, err}
			return
		}
		defer res.Body.Close()
		b, err := io.ReadAll(res.Body)
		done <- result{b, err}
	}()
	waitFor(t, "the request to be held", func() bool { return tr.waitingNow() == 1 })

	start := time.Now()
	ctx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	if err := srv.Config.Shutdown(ctx); err != nil {
		t.Fatalf("shutdown: %v", err)
	}
	if took := time.Since(start); took > 2*time.Second {
		t.Errorf("the shutdown waited %v for the held request", took)
	}
	r := <-done
	if r.err != nil {
		t.Fatalf("the held request: %v", r.err)
	}
	// Marked, so that the app pauses instead of asking again at once.
	if got := decodeFetch(t, r.body); got.waited != fetchDidNotWait || len(got.boxes) != 0 {
		t.Fatalf("answer: %+v", got)
	}
	// And nothing is held after it.
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(maxFetchWait, 0, boxAsk{idA, 0}), "")
	if got := decodeFetch(t, rec.Body.Bytes()); got.waited != fetchDidNotWait {
		t.Fatalf("held during the shutdown: %+v", got)
	}
}

func TestFetchManyStopsAtTheLargestAnswerAndGivesTheRestNext(t *testing.T) {
	tr := newTestRelay(t, func(c *config) { c.rateLimit = 1000 })
	// 100 packets of 60 000 bytes in each of three mailboxes: 18 MB.
	ids := []string{idA, idB, idC}
	want := map[string]int{}
	for _, id := range ids {
		for i := 0; i < 100; i++ {
			p := packetOf(60000, byte(i))
			if code := tr.post(id, p); code != http.StatusNoContent {
				t.Fatalf("post: %d", code)
			}
			want[id]++
		}
	}
	asks := []boxAsk{{idA, 0}, {idB, 0}, {idC, 0}}
	got := map[string]int{}
	rounds := 0
	for {
		rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(0, tr.instanceNumber(), asks...), "")
		if rec.Body.Len() > maxFetchResponse {
			t.Fatalf("an answer of %d bytes", rec.Body.Len())
		}
		answer := decodeFetch(t, rec.Body.Bytes())
		if len(answer.boxes) == 0 {
			break
		}
		rounds++
		if rounds == 1 && rec.Body.Len() < maxFetchResponse-70000 {
			t.Errorf("the first answer is only %d bytes", rec.Body.Len())
		}
		for _, box := range answer.boxes {
			for _, p := range box.packets {
				// In order, none twice and none skipped.
				if len(p) != 60000 || int(p[0]) != got[box.id] {
					t.Fatalf("%s: packet %d out of order (round %d)", box.id, p[0], rounds)
				}
				got[box.id]++
			}
			for i := range asks {
				if asks[i].id == box.id {
					asks[i].after = box.cursor
				}
			}
		}
		if rounds > 10 {
			t.Fatal("never done")
		}
	}
	if rounds != 3 {
		t.Errorf("%d answers for 18 MB, want 3", rounds)
	}
	for _, id := range ids {
		if got[id] != want[id] {
			t.Errorf("%s: %d of %d packets", id, got[id], want[id])
		}
	}
}

// TestMemoryOfHeldRequests measures what the relay itself keeps for the
// most held requests, each asking for the most mailboxes: the figure in
// README.md. The connections and their buffers come on top.
func TestMemoryOfHeldRequests(t *testing.T) {
	tr := newTestRelay(t, func(c *config) {
		c.maxWaitingPer = defaultMaxWaiting
		c.rateLimit = defaultMaxWaiting + 10
	})
	bodies := make([][]byte, defaultMaxWaiting)
	for n := range bodies {
		asks := make([]boxAsk, maxFetchMailboxes)
		for i := range asks {
			var id mailboxID
			binary.BigEndian.PutUint32(id[:], uint32(n+1))
			binary.BigEndian.PutUint32(id[4:], uint32(i+1))
			asks[i] = boxAsk{hex.EncodeToString(id[:]), 0}
		}
		bodies[n] = fetchBody(maxFetchWait, tr.instanceNumber(), asks...)
	}
	before := liveHeap()
	cancels := make([]func(), len(bodies))
	answers := make([]<-chan *httptest.ResponseRecorder, len(bodies))
	for n, body := range bodies {
		answers[n], cancels[n] = tr.hold("", body)
	}
	waitFor(t, "all to be held", func() bool {
		return tr.waitingNow() == defaultMaxWaiting && tr.registered() == defaultMaxWaiting*maxFetchMailboxes
	})
	heap := liveHeap() - before
	per := heap / defaultMaxWaiting
	t.Logf("%d held requests of %d mailboxes: %d KiB in all, %d KiB each",
		defaultMaxWaiting, maxFetchMailboxes, heap>>10, per>>10)
	// A wide bound: it only stops a change that makes a held request
	// many times dearer without anyone noticing.
	if per > 128<<10 {
		t.Errorf("%d bytes per held request", per)
	}
	// One more is not held.
	rec := tr.do(http.MethodPost, "/v2/fetch", fetchBody(maxFetchWait, 0, boxAsk{idA, 0}), "")
	if got := decodeFetch(t, rec.Body.Bytes()); got.waited != fetchDidNotWait {
		t.Fatal("held over the cap")
	}
	for _, cancel := range cancels {
		cancel()
	}
	for _, a := range answers {
		<-a
	}
	if tr.waitingNow() != 0 || tr.registered() != 0 {
		t.Error("still registered")
	}
	runtime.KeepAlive(bodies)
}

func TestMaxPacketsPerMailboxFitsTheCount(t *testing.T) {
	err := run(context.Background(), []string{"-addr", "127.0.0.1:0", "-max-packets-per-mailbox", "65536"},
		log.New(io.Discard, "", 0), nil)
	if err == nil || !strings.Contains(err.Error(), "max-packets-per-mailbox") {
		t.Fatalf("run: %v", err)
	}
}
