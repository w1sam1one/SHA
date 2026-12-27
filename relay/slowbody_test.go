package main

import (
	"bufio"
	"fmt"
	"net"
	"net/http"
	"testing"
	"time"
)

// A packet that does not come in time is not called wrong (400): the app
// sends it again (review of #177).
func TestSlowPacketIsATimeout(t *testing.T) {
	tr := newTestRelay(t, nil)
	srv := newHTTPServer(tr.relay)
	if srv.ReadTimeout != readTimeout {
		t.Fatalf("ReadTimeout is %v", srv.ReadTimeout)
	}
	srv.ReadTimeout = 200 * time.Millisecond
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	go srv.Serve(ln)
	t.Cleanup(func() { srv.Close() })
	c, err := net.Dial("tcp", ln.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	fmt.Fprintf(c, "POST /v1/mailbox/%s HTTP/1.1\r\nHost: x\r\nContent-Length: 1000\r\n\r\nhalf", idA)
	c.SetReadDeadline(time.Now().Add(5 * time.Second))
	res, err := http.ReadResponse(bufio.NewReader(c), nil)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusRequestTimeout {
		t.Fatalf("status %d", res.StatusCode)
	}
}
