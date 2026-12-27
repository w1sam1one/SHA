package main

import (
	"io"
	"net"
	"strconv"
	"testing"
	"time"
)

// A client that reads its answer slowly gives its place among those who wait
// back when the wait is over, not when the whole answer has been read
// (granskningen 2026-12-27).
func TestSlowAnswerKeepsNoPlace(t *testing.T) {
	tr, addr, _ := fullMailbox(t, time.Minute, 10*time.Minute)
	ask := fetchBody(25, 0, boxAsk{idA, 0})
	c, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	io.WriteString(c, "POST /v2/fetch HTTP/1.1\r\nHost: x\r\nContent-Length: "+
		strconv.Itoa(len(ask))+"\r\n\r\n"+string(ask))
	// The answer has begun, and nothing more is read of it.
	c.SetReadDeadline(time.Now().Add(5 * time.Second))
	if _, err := io.ReadFull(c, make([]byte, len("HTTP/1.1 200"))); err != nil {
		t.Fatal(err)
	}
	if n := tr.waitingNow(); n != 0 {
		t.Fatalf("%d places still taken", n)
	}
}
