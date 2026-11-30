package main

import (
	"bytes"
	"net/http"
	"testing"
	"time"
)

// F25a (0016): the marker and the instance.

// fetchAfter is GET with an optional query; returns the packets and the
// two headers.
func (tr *testRelay) fetchAfter(t *testing.T, id, query string) ([][]byte, string, string) {
	t.Helper()
	path := "/v1/mailbox/" + id
	if query != "" {
		path += "?" + query
	}
	rec := tr.do(http.MethodGet, path, nil, "")
	if rec.Code != http.StatusOK {
		t.Fatalf("GET %s: status %d", path, rec.Code)
	}
	return decodeFrames(t, rec.Body.Bytes()), rec.Header().Get(cursorHeader), rec.Header().Get(instanceHeader)
}

func TestCursorGivesOnlyNewPackets(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.post(idA, []byte("1"))
	tr.post(idA, []byte("2"))
	got, cursor, inst := tr.fetchAfter(t, idA, "")
	if len(got) != 2 || len(cursor) != 16 || len(inst) != 16 {
		t.Fatalf("first fetch: %d packets, cursor %q, instance %q", len(got), cursor, inst)
	}
	tr.clock.Advance(time.Second)
	tr.post(idA, []byte("3"))
	got, next, _ := tr.fetchAfter(t, idA, "after="+cursor+"&instance="+inst)
	if len(got) != 1 || !bytes.Equal(got[0], []byte("3")) {
		t.Fatalf("after the marker: %q, want only packet 3", got)
	}
	if next <= cursor {
		t.Fatalf("marker did not grow: %s then %s", cursor, next)
	}
	got, again, _ := tr.fetchAfter(t, idA, "after="+next+"&instance="+inst)
	if len(got) != 0 || again != next {
		t.Fatalf("nothing new: %d packets, marker %s, want 0 and %s", len(got), again, next)
	}
	// Without the marker, everything as before F25a.
	if all := tr.fetch(t, idA); len(all) != 3 {
		t.Fatalf("without after: %d packets, want 3", len(all))
	}
}

func TestCursorAlwaysGrowsInTheWholeRelay(t *testing.T) {
	tr := newTestRelay(t, nil)
	// The clock stands still: the markers must grow anyway, also across
	// mailboxes.
	var last string
	for i, id := range []string{idA, idB, idA, idB} {
		tr.post(id, []byte{byte(i)})
		_, c, _ := tr.fetchAfter(t, id, "")
		if c <= last {
			t.Fatalf("packet %d: marker %s not after %s", i, c, last)
		}
		last = c
	}
}

func TestCursorIsTimeSinceStart(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.clock.Advance(3 * time.Second)
	tr.post(idA, []byte("x"))
	_, c, _ := tr.fetchAfter(t, idA, "")
	if want := hexUint64(3_000_000); c != want {
		t.Fatalf("marker %s, want %s (3 s in microseconds)", c, want)
	}
}

func TestCursorFromAnotherStartGivesEverything(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.post(idA, []byte("1"))
	_, cursor, inst := tr.fetchAfter(t, idA, "")
	other := "0000000000000000"
	if inst == other {
		other = "0000000000000001"
	}
	got, _, _ := tr.fetchAfter(t, idA, "after="+cursor+"&instance="+other)
	if len(got) != 1 {
		t.Fatalf("another instance: %d packets, want all (1)", len(got))
	}
	if newTestRelay(t, nil).instance == tr.instance {
		t.Fatal("two starts gave the same instance")
	}
}

func TestUnknownAndEmptyMailboxLookTheSameWithCursor(t *testing.T) {
	tr := newTestRelay(t, nil)
	tr.post(idA, []byte("1"))
	_, cursor, inst := tr.fetchAfter(t, idA, "")
	q := "after=" + cursor + "&instance=" + inst
	a := tr.do(http.MethodGet, "/v1/mailbox/"+idA+"?"+q, nil, "")
	b := tr.do(http.MethodGet, "/v1/mailbox/"+idB+"?"+q, nil, "")
	if a.Code != b.Code || a.Body.Len() != 0 || b.Body.Len() != 0 {
		t.Fatalf("responses differ: %d/%d, %d/%d bytes", a.Code, b.Code, a.Body.Len(), b.Body.Len())
	}
	for _, h := range []string{cursorHeader, instanceHeader, "Content-Length"} {
		if a.Header().Get(h) != b.Header().Get(h) {
			t.Fatalf("header %s differs", h)
		}
	}
}

func TestBadCursorIsRejected(t *testing.T) {
	tr := newTestRelay(t, nil)
	ok := "0000000000000001"
	for _, q := range []string{
		"after=" + ok,
		"instance=" + ok,
		"after=1&instance=" + ok,
		"after=" + ok + "&instance=zz00000000000000",
		"after=" + ok + "&after=" + ok + "&instance=" + ok,
		"after=&instance=",
	} {
		rec := tr.do(http.MethodGet, "/v1/mailbox/"+idA+"?"+q, nil, "")
		if rec.Code != http.StatusBadRequest {
			t.Errorf("%s: status %d, want 400", q, rec.Code)
		}
		if bytes.Contains(rec.Body.Bytes(), []byte(ok)) {
			t.Errorf("%s: the answer echoes the request", q)
		}
	}
	if got := tr.stats.rejectedCursor.Load(); got != 6 {
		t.Fatalf("rejected_cursor = %d, want 6", got)
	}
}
