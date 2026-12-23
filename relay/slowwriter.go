package main

import (
	"net/http"
	"time"
)

// slowWriter writes an answer to a client on a slow line (kodgranskningen
// 2026-12-07, finding 3). The server's writeTimeout counts from the request
// and would cut a full mailbox off for everyone slower than 0.6 Mbit/s, and
// the app would then ask for the same answer again and again until the
// packets expired. Here the client gets stall for each write (at most one
// packet) instead, so one that takes nothing is still dropped, and most for
// the whole answer, so that nobody can hold it open for ever.
type slowWriter struct {
	w     http.ResponseWriter
	rc    *http.ResponseController
	stall time.Duration
	end   time.Time
}

func newSlowWriter(w http.ResponseWriter, stall, most time.Duration) *slowWriter {
	// The real clock, not the relay's own: the deadline is the network's.
	return &slowWriter{w: w, rc: http.NewResponseController(w), stall: stall, end: time.Now().Add(most)}
}

func (s *slowWriter) Write(b []byte) (int, error) {
	deadline := time.Now().Add(s.stall)
	if deadline.After(s.end) {
		deadline = s.end
	}
	// Not supported by the recorder in tests: the server's own timeout is
	// then the one that holds, as before.
	_ = s.rc.SetWriteDeadline(deadline)
	return s.w.Write(b)
}
