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
	"os"
	"strings"
	"sync"
	"testing"
	"time"
)

const (
	testPushBase = "https://push.example/"
	testTopic    = "upAbCdEf012345"
)

func testEndpoint(topic string) string { return testPushBase + topic + "?up=1" }

func pushRegisterBody(endpoint string, items ...pushItem) []byte {
	var b bytes.Buffer
	b.WriteByte(pushVersion)
	binary.Write(&b, binary.BigEndian, uint16(len(endpoint)))
	b.WriteString(endpoint)
	binary.Write(&b, binary.BigEndian, uint16(len(items)))
	for _, it := range items {
		b.Write(it.id[:])
		b.WriteByte(byte(it.days))
	}
	return b.Bytes()
}

func pushUnregisterBody(endpoint string) []byte {
	var b bytes.Buffer
	b.WriteByte(pushVersion)
	binary.Write(&b, binary.BigEndian, uint16(len(endpoint)))
	b.WriteString(endpoint)
	return b.Bytes()
}

func box(n byte) mailboxID {
	var id mailboxID
	for i := range id {
		id[i] = n + byte(i)
	}
	return id
}

func TestPushTopicOf(t *testing.T) {
	cfg, err := parsePushConfig(testPushBase, defaultPushLocal, "")
	if err != nil {
		t.Fatal(err)
	}
	for _, ok := range []string{
		testEndpoint(testTopic),
		testPushBase + testTopic,
		testPushBase + "up" + strings.Repeat("a", 62),
		testPushBase + "up_-09azAZxxxxxx",
	} {
		if _, got := cfg.topicOf(ok); !got {
			t.Errorf("topicOf(%q) refused", ok)
		}
	}
	for _, bad := range []string{
		"https://other.example/" + testTopic,          // another server
		"http://push.example/" + testTopic,            // not https
		"https://push.example.evil/" + testTopic,      // prefix trick
		testPushBase + "xy" + testTopic[2:],           // not an UnifiedPush topic
		testPushBase + "upshort",                      // too short
		testPushBase + "up" + strings.Repeat("a", 63), // too long for ntfy
		testPushBase + "up/../../admin12345",          // a path
		testPushBase + testTopic + "?up=1&x=2",        // other query
		testPushBase + testTopic + "/json",            // ntfy's subscribe path
		testPushBase + "up%2Fabcdefghijkl",            // escaped
	} {
		if topic, got := cfg.topicOf(bad); got {
			t.Errorf("topicOf(%q) = %q, want refused", bad, topic)
		}
	}
}

func TestParsePushConfig(t *testing.T) {
	if cfg, err := parsePushConfig("", "http://10.0.0.1:1", ""); err != nil || cfg.base != "" {
		t.Fatalf("off: %v %+v", err, cfg)
	}
	for _, c := range []struct{ base, local, token string }{
		{"http://push.example/", defaultPushLocal, ""},
		{"https://push.example", defaultPushLocal, ""},
		{"https://push.example/?a=1", defaultPushLocal, ""},
		{testPushBase, "http://10.10.30.66:2586", ""},
		{testPushBase, "https://127.0.0.1:2586", ""},
		{testPushBase, "http://ntfy.sh", ""},
		{testPushBase, "http://127.0.0.1:2586/x", ""},
		{testPushBase, defaultPushLocal, "a\nb"},
	} {
		if _, err := parsePushConfig(c.base, c.local, c.token); err == nil {
			t.Errorf("parsePushConfig(%q, %q, %q) accepted", c.base, c.local, c.token)
		}
	}
	for _, local := range []string{defaultPushLocal, "http://[::1]:2586", "http://localhost:2586/"} {
		if _, err := parsePushConfig(testPushBase, local, "tk"); err != nil {
			t.Errorf("parsePushConfig local %q: %v", local, err)
		}
	}
}

// pushClock is a time the test moves, and timers that fire when it does.
type pushClock struct {
	mu     sync.Mutex
	t      time.Time
	timers []pushTimer
}

type pushTimer struct {
	at time.Time
	f  func()
}

func (c *pushClock) now() time.Time {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.t
}

func (c *pushClock) after(d time.Duration, f func()) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.timers = append(c.timers, pushTimer{c.t.Add(d), f})
}

func (c *pushClock) advance(d time.Duration) {
	c.mu.Lock()
	c.t = c.t.Add(d)
	var due []func()
	kept := c.timers[:0]
	for _, tm := range c.timers {
		if !c.t.Before(tm.at) {
			due = append(due, tm.f)
		} else {
			kept = append(kept, tm)
		}
	}
	c.timers = kept
	c.mu.Unlock()
	for _, f := range due {
		f()
	}
}

type sentLog struct {
	mu     sync.Mutex
	topics []string
	cond   chan struct{}
}

func newSentLog() *sentLog { return &sentLog{cond: make(chan struct{}, 100)} }

func (s *sentLog) send(topic string) {
	s.mu.Lock()
	s.topics = append(s.topics, topic)
	s.mu.Unlock()
	s.cond <- struct{}{}
}

func (s *sentLog) count() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return len(s.topics)
}

// waitFor waits until n signals are sent, and then a little for more.
func (s *sentLog) waitFor(t *testing.T, n int) {
	t.Helper()
	deadline := time.After(5 * time.Second)
	for s.count() < n {
		select {
		case <-s.cond:
		case <-deadline:
			t.Fatalf("sent %d signals, want %d", s.count(), n)
		}
	}
	time.Sleep(20 * time.Millisecond)
	if got := s.count(); got != n {
		t.Fatalf("sent %d signals, want %d", got, n)
	}
}

func newTestRegistry(clock *pushClock, sent *sentLog) *pushRegistry {
	cfg, _ := parsePushConfig(testPushBase, defaultPushLocal, "")
	p := newPushRegistry(cfg, clock.now, sent.send)
	p.after = clock.after
	return p
}

func TestPushSignalAtMostOncePerGap(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	sent := newSentLog()
	p := newTestRegistry(clock, sent)
	if a, r := p.register(testTopic, []pushItem{{box(1), 0}, {box(2), 3}}); a != 2 || r != 0 {
		t.Fatalf("register = %d, %d", a, r)
	}
	p.notify(box(1))
	sent.waitFor(t, 1)
	// Two more packets within the minute, to both mailboxes: one signal
	// when the minute has passed, not two.
	clock.advance(10 * time.Second)
	p.notify(box(1))
	p.notify(box(2))
	sent.waitFor(t, 1)
	clock.advance(49 * time.Second)
	sent.waitFor(t, 1)
	clock.advance(time.Second)
	sent.waitFor(t, 2)
	// A mailbox nobody registered gives nothing.
	p.notify(box(9))
	clock.advance(2 * time.Minute)
	sent.waitFor(t, 2)
	p.notify(box(2))
	sent.waitFor(t, 3)
	if sent.topics[0] != testTopic {
		t.Fatalf("topic %q", sent.topics[0])
	}
}

func TestPushNeverReplacesAnother(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	sent := newSentLog()
	p := newTestRegistry(clock, sent)
	for i := 0; i < maxEndpointsPerMailbox; i++ {
		if a, _ := p.register(testTopic+string(rune('a'+i)), []pushItem{{box(1), 0}}); a != 1 {
			t.Fatalf("endpoint %d refused", i)
		}
	}
	if a, r := p.register("upSomeoneElse123", []pushItem{{box(1), 0}, {box(2), 0}}); a != 1 || r != 1 {
		t.Fatalf("fifth endpoint: accepted %d refused %d, want 1 and 1", a, r)
	}
	// One already there may register again: it only moves its time.
	if a, r := p.register(testTopic+"a", []pushItem{{box(1), 3}}); a != 1 || r != 0 {
		t.Fatalf("again: %d %d", a, r)
	}
	if _, entries := p.size(); entries != maxEndpointsPerMailbox+1 {
		t.Fatalf("entries %d", entries)
	}
	p.notify(box(1))
	sent.waitFor(t, maxEndpointsPerMailbox)
}

func TestPushTotalCap(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	p := newTestRegistry(clock, newSentLog())
	p.cfg.maxEntries = 3
	if a, r := p.register(testTopic, []pushItem{{box(1), 0}, {box(2), 0}, {box(3), 0}, {box(4), 0}}); a != 3 || r != 1 {
		t.Fatalf("cap: %d %d", a, r)
	}
}

func TestPushForgottenAfterTheDay(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	sent := newSentLog()
	p := newTestRegistry(clock, sent)
	p.register(testTopic, []pushItem{{box(1), 0}, {box(2), 3}})
	// Today's mailbox: at most a day left of it, and 48 hours more.
	clock.advance(72*time.Hour - time.Second)
	p.sweep()
	if _, entries := p.size(); entries != 2 {
		t.Fatalf("entries %d before the time is up", entries)
	}
	clock.advance(time.Second)
	p.sweep()
	if _, entries := p.size(); entries != 1 {
		t.Fatalf("entries %d after today's is up", entries)
	}
	p.notify(box(1))
	sent.waitFor(t, 0)
	clock.advance(72 * time.Hour)
	p.sweep()
	if eps, entries := p.size(); eps != 0 || entries != 0 {
		t.Fatalf("left: %d endpoints, %d entries", eps, entries)
	}
}

func TestPushUnregister(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	sent := newSentLog()
	p := newTestRegistry(clock, sent)
	p.register(testTopic, []pushItem{{box(1), 0}})
	p.register("upOtherPhone1234", []pushItem{{box(1), 0}})
	p.notify(box(1))
	sent.waitFor(t, 2)
	clock.advance(30 * time.Second)
	p.notify(box(1)) // waits for the minute
	p.unregister(testTopic)
	clock.advance(time.Minute)
	sent.waitFor(t, 3) // only the other phone's
	if sent.topics[2] != "upOtherPhone1234" {
		t.Fatalf("signal after unregister went to %q", sent.topics[2])
	}
	if eps, entries := p.size(); eps != 1 || entries != 1 {
		t.Fatalf("left: %d endpoints, %d entries", eps, entries)
	}
}

// fakeNtfy is the ntfy server on this machine: it records what the relay
// sent.
type fakeNtfy struct {
	mu   sync.Mutex
	reqs []recorded
	got  chan struct{}
	srv  *httptest.Server
}

type recorded struct {
	method, path, query, auth, cache, firebase string
	body                                       []byte
}

func newFakeNtfy(t *testing.T) *fakeNtfy {
	f := &fakeNtfy{got: make(chan struct{}, 100)}
	f.srv = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		f.mu.Lock()
		f.reqs = append(f.reqs, recorded{r.Method, r.URL.Path, r.URL.RawQuery,
			r.Header.Get("Authorization"), r.Header.Get("Cache"), r.Header.Get("Firebase"), body})
		f.mu.Unlock()
		f.got <- struct{}{}
	}))
	t.Cleanup(f.srv.Close)
	return f
}

func (f *fakeNtfy) wait(t *testing.T) recorded {
	t.Helper()
	select {
	case <-f.got:
	case <-time.After(5 * time.Second):
		t.Fatal("ntfy got nothing")
	}
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.reqs[len(f.reqs)-1]
}

func pushRelay(t *testing.T, ntfy *fakeNtfy, token string) *relay {
	t.Helper()
	cfg := defaultConfig(log.New(io.Discard, "", 0))
	pc, err := parsePushConfig(testPushBase, ntfy.srv.URL, token)
	if err != nil {
		t.Fatal(err)
	}
	cfg.push = pc
	return newRelay(cfg)
}

func do(t *testing.T, h http.Handler, method, path string, body []byte) *httptest.ResponseRecorder {
	t.Helper()
	req := httptest.NewRequest(method, path, bytes.NewReader(body))
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestPushEndToEnd(t *testing.T) {
	ntfy := newFakeNtfy(t)
	r := pushRelay(t, ntfy, "tk_secret")
	h := r.handler()
	id := box(7)
	rec := do(t, h, http.MethodPost, "/v2/push/register", pushRegisterBody(testEndpoint(testTopic), pushItem{id, 0}))
	if rec.Code != http.StatusOK || !bytes.Equal(rec.Body.Bytes(), []byte{0, 1, 0, 0}) {
		t.Fatalf("register: %d %x", rec.Code, rec.Body.Bytes())
	}
	if rec := do(t, h, http.MethodPost, "/v1/mailbox/"+hex.EncodeToString(id[:]), []byte("packet")); rec.Code != http.StatusNoContent {
		t.Fatalf("post: %d", rec.Code)
	}
	got := ntfy.wait(t)
	want := recorded{http.MethodPost, "/" + testTopic, "", "Bearer tk_secret", "no", "no", nil}
	if got.method != want.method || got.path != want.path || got.query != want.query ||
		got.auth != want.auth || got.cache != want.cache || got.firebase != want.firebase || len(got.body) != 0 {
		t.Fatalf("ntfy got %+v, want %+v", got, want)
	}
	// Unregistered: the next packet, a minute later, gives nothing.
	if rec := do(t, h, http.MethodPost, "/v2/push/unregister", pushUnregisterBody(testEndpoint(testTopic))); rec.Code != http.StatusNoContent {
		t.Fatalf("unregister: %d", rec.Code)
	}
	if eps, _ := r.push.size(); eps != 0 {
		t.Fatalf("%d endpoints after unregister", eps)
	}
}

func TestPushRequestsRefused(t *testing.T) {
	ntfy := newFakeNtfy(t)
	h := pushRelay(t, ntfy, "").handler()
	ok := pushRegisterBody(testEndpoint(testTopic), pushItem{box(1), 0})
	cases := []struct {
		name string
		path string
		body []byte
		code int
	}{
		{"foreign server", "/v2/push/register", pushRegisterBody("https://ntfy.sh/"+testTopic, pushItem{box(1), 0}), http.StatusForbidden},
		{"foreign unregister", "/v2/push/unregister", pushUnregisterBody("https://ntfy.sh/" + testTopic), http.StatusForbidden},
		{"version", "/v2/push/register", append([]byte{2}, ok[1:]...), http.StatusBadRequest},
		{"days ahead", "/v2/push/register", pushRegisterBody(testEndpoint(testTopic), pushItem{box(1), maxPushDaysAhead + 1}), http.StatusBadRequest},
		{"no mailboxes", "/v2/push/register", pushRegisterBody(testEndpoint(testTopic)), http.StatusBadRequest},
		{"short", "/v2/push/register", ok[:len(ok)-1], http.StatusBadRequest},
		{"long", "/v2/push/register", append(append([]byte{}, ok...), 0), http.StatusBadRequest},
		{"unregister extra", "/v2/push/unregister", append(pushUnregisterBody(testEndpoint(testTopic)), 0), http.StatusBadRequest},
		{"too large", "/v2/push/register", make([]byte, maxPushBody+1), http.StatusRequestEntityTooLarge},
		{"empty", "/v2/push/register", nil, http.StatusBadRequest},
	}
	for _, c := range cases {
		if rec := do(t, h, http.MethodPost, c.path, c.body); rec.Code != c.code {
			t.Errorf("%s: %d, want %d", c.name, rec.Code, c.code)
		}
	}
	if rec := do(t, h, http.MethodGet, "/v2/push/register", nil); rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("GET: %d", rec.Code)
	}
}

func TestPushOffByDefault(t *testing.T) {
	h := newRelay(defaultConfig(log.New(io.Discard, "", 0))).handler()
	body := pushRegisterBody(testEndpoint(testTopic), pushItem{box(1), 0})
	for _, p := range []string{"/v2/push/register", "/v2/push/unregister"} {
		if rec := do(t, h, http.MethodPost, p, body); rec.Code != http.StatusNotFound {
			t.Errorf("%s with push off: %d, want 404", p, rec.Code)
		}
		// The body is read before the answer, so the connection is not
		// reset under the app (seen as "no answer" in push_chain_test).
		left := bytes.NewReader(body)
		req := httptest.NewRequest(http.MethodPost, p, left)
		h.ServeHTTP(httptest.NewRecorder(), req)
		if left.Len() != 0 {
			t.Errorf("%s with push off: %d bytes left unread", p, left.Len())
		}
	}
}

// TestPushLogsHoldNoTopicsOrMailboxIDs runs the whole program with push on
// and checks that no log line names an endpoint, topic, token or mailbox.
func TestPushLogsHoldNoTopicsOrMailboxIDs(t *testing.T) {
	ntfy := newFakeNtfy(t)
	logs := &syncBuffer{}
	logger := log.New(logs, "relay: ", log.LstdFlags|log.LUTC)
	dir := t.TempDir()
	tokenFile := dir + "/token"
	const token = "tk_SECRETTOKENMARKER"
	if err := os.WriteFile(tokenFile, []byte(token+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	ports := make(chan string, 1)
	done := make(chan error, 1)
	go func() {
		done <- run(ctx, []string{"-addr", "127.0.0.1:0", "-push-base", testPushBase,
			"-push-local", ntfy.srv.URL, "-push-token-file", tokenFile}, logger, func(p string) { ports <- p })
	}()
	var port string
	select {
	case port = <-ports:
	case err := <-done:
		t.Fatalf("run: %v", err)
	case <-time.After(10 * time.Second):
		t.Fatal("server did not start")
	}
	base := "http://127.0.0.1:" + port
	id := box(3)
	post := func(path string, body []byte) {
		res, err := http.Post(base+path, "application/octet-stream", bytes.NewReader(body))
		if err != nil {
			t.Fatal(err)
		}
		io.Copy(io.Discard, res.Body)
		res.Body.Close()
	}
	post("/v2/push/register", pushRegisterBody(testEndpoint(testTopic), pushItem{id, 1}))
	post("/v2/push/register", pushRegisterBody("https://ntfy.sh/"+testTopic, pushItem{id, 1}))
	post("/v1/mailbox/"+hex.EncodeToString(id[:]), []byte("packet"))
	if got := ntfy.wait(t); got.auth != "Bearer "+token {
		t.Fatalf("token not used: %q", got.auth)
	}
	post("/v2/push/unregister", pushUnregisterBody(testEndpoint(testTopic)))
	cancel()
	if err := <-done; err != nil {
		t.Fatalf("run: %v", err)
	}
	out := logs.String()
	for _, want := range []string{"push=true", "push_registered=1", "push_sent=1", "push_rejected=1", "push_unregistered=1"} {
		if !strings.Contains(out, want) {
			t.Errorf("log lacks %q:\n%s", want, out)
		}
	}
	for _, s := range []string{testTopic, "push.example", "ntfy.sh", token, hex.EncodeToString(id[:]), ntfy.srv.URL} {
		if strings.Contains(out, s) {
			t.Errorf("log contains %q:\n%s", s, out)
		}
	}
}

func TestPushBoxesPerEndpointCap(t *testing.T) {
	clock := &pushClock{t: time.Unix(1_800_000_000, 0)}
	p := newTestRegistry(clock, newSentLog())
	items := make([]pushItem, maxBoxesPerEndpoint+1)
	for i := range items {
		binary.BigEndian.PutUint16(items[i].id[:2], uint16(i))
	}
	if a, r := p.register(testTopic, items); a != maxBoxesPerEndpoint || r != 1 {
		t.Fatalf("cap per endpoint: %d %d", a, r)
	}
}

func TestPushNeverFollowsRedirects(t *testing.T) {
	elsewhere := newFakeNtfy(t)
	redirect := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, elsewhere.srv.URL+r.URL.Path, http.StatusTemporaryRedirect)
	}))
	t.Cleanup(redirect.Close)
	cfg, err := parsePushConfig(testPushBase, redirect.URL, "")
	if err != nil {
		t.Fatal(err)
	}
	var stats counters
	newPushSender(cfg, &stats).send(testTopic)
	if stats.pushErrors.Load() != 1 || stats.pushSent.Load() != 0 {
		t.Fatalf("errors %d sent %d", stats.pushErrors.Load(), stats.pushSent.Load())
	}
	select {
	case <-elsewhere.got:
		t.Fatal("the redirect was followed")
	case <-time.After(100 * time.Millisecond):
	}
}
