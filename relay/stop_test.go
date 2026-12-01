//go:build unix

package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/hex"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"syscall"
	"testing"
	"time"
)

const stopChildEnv = "SHA_RELAY_STOP_CHILD"

// TestStopChild is the relay as its own process, for
// TestStopSignalAnswersTheHeld, and is skipped otherwise. As main does: it
// runs until SIGTERM, and the process ends when run returns.
func TestStopChild(t *testing.T) {
	if os.Getenv(stopChildEnv) != "1" {
		t.Skip("started only by TestStopSignalAnswersTheHeld")
	}
	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGTERM)
	defer cancel()
	err := run(ctx, []string{"-addr", "127.0.0.1:0", "-rate-limit", "1000"},
		log.New(io.Discard, "", 0), func(port string) { fmt.Printf("ready %s\n", port) })
	if err != nil {
		os.Exit(1)
	}
	os.Exit(0)
}

// A stop signal must let the held requests get their answer before the
// process ends (review of F25b: Serve returns as soon as Shutdown is
// called, and the process was gone within milliseconds). Only a process of
// its own shows it: inside one process the handlers run on after run has
// returned.
func TestStopSignalAnswersTheHeld(t *testing.T) {
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(exe, "-test.run=^TestStopChild$", "-test.count=1", "-test.timeout=0")
	cmd.Env = append(os.Environ(), stopChildEnv+"=1")
	out, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	exited := make(chan error, 1)
	t.Cleanup(func() {
		cmd.Process.Kill()
	})
	lines := bufio.NewScanner(out)
	var port string
	for lines.Scan() {
		if p, ok := strings.CutPrefix(lines.Text(), "ready "); ok {
			port = p
			break
		}
	}
	if port == "" {
		t.Fatalf("the relay process did not start: %v", lines.Err())
	}
	go func() {
		io.Copy(io.Discard, out)
		exited <- cmd.Wait()
	}()

	const held = 40
	type result struct {
		body []byte
		err  error
	}
	results := make(chan result, held)
	for i := 0; i < held; i++ {
		go func(i int) {
			var id mailboxID
			id[0] = byte(i + 1)
			client := &http.Client{Transport: &http.Transport{}}
			res, err := client.Post("http://127.0.0.1:"+port+"/v2/fetch", "application/octet-stream",
				bytes.NewReader(fetchBody(maxFetchWait, 0, boxAsk{hex.EncodeToString(id[:]), 0})))
			if err != nil {
				results <- result{nil, err}
				return
			}
			defer res.Body.Close()
			b, err := io.ReadAll(res.Body)
			results <- result{b, err}
		}(i)
	}
	// The other process cannot be looked into: give the requests time to
	// be held. One that is not held yet is answered at once after the
	// signal with the same mark, or refused a connection, which fails.
	time.Sleep(time.Second)

	start := time.Now()
	if err := cmd.Process.Signal(syscall.SIGTERM); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < held; i++ {
		select {
		case r := <-results:
			if r.err != nil {
				t.Fatalf("a held request got no answer: %v", r.err)
			}
			if got := decodeFetch(t, r.body); got.waited != fetchDidNotWait || len(got.boxes) != 0 {
				t.Fatalf("answer: %+v", got)
			}
		case <-time.After(shutdownTimeout + 5*time.Second):
			t.Fatal("a held request got no answer")
		}
	}
	select {
	case err := <-exited:
		if err != nil {
			t.Fatalf("the relay process: %v", err)
		}
	case <-time.After(shutdownTimeout + 5*time.Second):
		t.Fatal("the relay process did not stop")
	}
	if took := time.Since(start); took > 5*time.Second {
		t.Errorf("stopping took %v", took)
	}
}
