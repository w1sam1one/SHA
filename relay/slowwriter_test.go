package main

import (
	"context"
	"io"
	"log"
	"net"
	"net/http"
	"strconv"
	"strings"
	"syscall"
	"testing"
	"time"
)

// fullMailbox starts a relay over TCP with a full mailbox, and returns its
// address and the size of a GET's body. The server's own writeTimeout is
// short, as the two minutes are for a slow line.
func fullMailbox(t *testing.T, stall, most time.Duration) (*testRelay, string, int) {
	t.Helper()
	tr := newTestRelay(t, func(c *config) {
		c.writeStall = stall
		c.maxWriteTime = most
	})
	size := 0
	for tr.post(idA, packetOf(maxPacketSize, 7)) == http.StatusNoContent {
		size += 4 + maxPacketSize
	}
	if size < 7<<20 {
		t.Fatalf("only %d bytes in the mailbox", size)
	}
	srv := newHTTPServer(tr.relay)
	srv.WriteTimeout = 200 * time.Millisecond
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	go srv.Serve(ln)
	t.Cleanup(func() { srv.Close() })
	return tr, ln.Addr().String(), size
}

// readSlowly sends request and reads the answer in steps, with a pause
// between them. Returns how much came.
func readSlowly(t *testing.T, addr, request string, step int, pause time.Duration) int {
	t.Helper()
	// The small receive buffer is set before the connection is made. Set
	// afterwards, the client takes back room it has already offered, and on
	// loopback, where one segment is larger than the buffer, the kernel then
	// waits on a timer (200 ms, doubled each time) that no slow line has.
	d := net.Dialer{Control: func(_, _ string, raw syscall.RawConn) error {
		var set error
		if err := raw.Control(func(fd uintptr) {
			set = syscall.SetsockoptInt(int(fd), syscall.SOL_SOCKET, syscall.SO_RCVBUF, 16<<10)
		}); err != nil {
			return err
		}
		return set
	}}
	c, err := d.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if _, err := io.WriteString(c, request); err != nil {
		t.Fatal(err)
	}
	total := 0
	buf := make([]byte, step)
	for {
		n, err := io.ReadFull(c, buf)
		total += n
		if err != nil {
			return total
		}
		time.Sleep(pause)
	}
}

const getA = "GET /v1/mailbox/" + idA + " HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n"

// Kodgranskningen 2026-12-07, finding 3: before, the answer was cut off
// when writeTimeout had passed, however well the client kept reading.
func TestSlowClientGetsAFullMailbox(t *testing.T) {
	_, addr, size := fullMailbox(t, 5*time.Second, time.Minute)
	ask := fetchBody(0, 0, boxAsk{idA, 0})
	for name, request := range map[string]string{
		"GET": getA,
		"POST /v2/fetch": "POST /v2/fetch HTTP/1.1\r\nHost: x\r\nConnection: close\r\nContent-Length: " +
			strconv.Itoa(len(ask)) + "\r\n\r\n" + string(ask),
	} {
		start := time.Now()
		got := readSlowly(t, addr, request, 256<<10, 25*time.Millisecond)
		if took := time.Since(start); took < 400*time.Millisecond {
			t.Fatalf("%s: took only %v, says nothing about the timeout", name, took)
		}
		if got < size {
			t.Errorf("%s: got %d of %d bytes", name, got, size)
		}
	}
}

// Review of #174: with the kernel's own buffer of several MB, a write woke
// only after more than a second at this pace (about 2 MB a second), and the
// client was dropped although it never stopped reading. Uses the server's
// own buffer (newHTTPServer), as in production.
func TestSteadySlowClientIsNotTakenForOneThatTakesNothing(t *testing.T) {
	_, addr, size := fullMailbox(t, 300*time.Millisecond, time.Minute)
	if got := readSlowly(t, addr, getA, 32<<10, 16*time.Millisecond); got < size {
		t.Fatalf("got %d of %d bytes", got, size)
	}
}

func TestClientThatTakesNothingIsDropped(t *testing.T) {
	tr, addr, _ := fullMailbox(t, 200*time.Millisecond, time.Minute)
	c, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	_ = c.(*net.TCPConn).SetReadBuffer(16 << 10)
	if _, err := io.WriteString(c, getA); err != nil {
		t.Fatal(err)
	}
	waitFor(t, "the relay to give up", func() bool { return tr.stats.writeErrors.Load() == 1 })
}

func TestAnswerHasALongestTime(t *testing.T) {
	_, addr, size := fullMailbox(t, 5*time.Second, 300*time.Millisecond)
	if got := readSlowly(t, addr, getA, 64<<10, 20*time.Millisecond); got >= size {
		t.Fatalf("got all %d bytes, well after the longest time", got)
	}
}

// A number of MiB that wraps around as bytes, to one that looks allowed
// (2^44 + 8 MiB is 8 MiB again), is refused.
func TestAbsurdSizeFlagsAreRefused(t *testing.T) {
	for _, args := range [][]string{
		{"-max-mailbox-mib", "17592186044424"},
		{"-max-total-mib", "17592186044928"},
		{"-max-mailbox-mib", "0"},
		{"-max-total-mib", "-1"},
	} {
		ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
		err := run(ctx, append([]string{"-addr", "127.0.0.1:0"}, args...), log.New(io.Discard, "", 0), nil)
		cancel()
		if err == nil || !strings.Contains(err.Error(), "-mib") {
			t.Errorf("%v: %v", args, err)
		}
	}
}
