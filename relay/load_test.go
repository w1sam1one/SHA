//go:build unix

package main

import (
	"bufio"
	"bytes"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"io"
	"log"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"os"
	"os/exec"
	"runtime"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"syscall"
	"testing"
	"time"
)

// Load test of the relay (F22), with the standard library only. The
// benchmarks run only with -bench; plain `go test ./...` runs
// TestCountingConnCountsBothWays and skips TestLoadRelayChild. Run them from
// relay/ with
//
//	go test -run '^$' -bench . -benchtime 3s -count 3 -cpu 1,2,4 -timeout 30m
//
// DRIFT.md ("Lasttest") has the results and what they mean for a small VPS.
//
// The rate limit: every request here comes from 127.0.0.1, so the default
// 120 requests per minute would stop the test at once. loadConfig raises it
// to 2^30 per minute. The limiter still runs for every request, as in
// production (a map lookup under its mutex); it just never says no, and
// checkRelay makes sure no request was refused.

const (
	// loadHost is the server name in SNI, in the certificate and in Host:
	// a name of typical length.
	loadHost = "relay.example.se"

	// typicalPacket is a short text message in packet format 3: the header
	// 1 + 16 + 1, then a normal Olm message for the smallest bucket (256)
	// with a chain index under 128: 256 + 45 + 1 (chain index) + 2 (length
	// of the ciphertext). limits.go has the pieces.
	typicalPacket = 1 + mailboxIDLen + 1 + 256 + 45 + 1 + 2

	// loadParallelism is the number of client goroutines per -cpu.
	loadParallelism = 4

	// First byte of the mailbox ids: empty fetches never hit a mailbox
	// that a drop has used.
	emptyKind = 0xe0
	dropKind  = 0xd0

	loadChildEnv = "SHA_RELAY_LOAD_CHILD"
)

var (
	x25519Only         = []tls.CurveID{tls.X25519}
	typicalPacketBytes = bytes.Repeat([]byte{0x5a}, typicalPacket)
)

// loadConfig is the default config with a rate limit that never trips (see
// above).
func loadConfig() config {
	cfg := defaultConfig(log.New(io.Discard, "", 0))
	cfg.rateLimit = 1 << 30
	return cfg
}

func checkRelay(tb testing.TB, r *relay) {
	tb.Helper()
	if n := r.stats.rejectedRate.Load(); n != 0 {
		tb.Errorf("%d requests hit the rate limit", n)
	}
	if n := r.stats.serverErrors.Load(); n != 0 {
		tb.Errorf("%d server errors", n)
	}
}

// --- Certificates ---

type loadCerts struct {
	server tls.Certificate // the leaf and the intermediate, as sent
	root   *x509.Certificate
}

var loadCertsOnce = sync.OnceValues(newLoadCerts)

func mustLoadCerts(tb testing.TB) *loadCerts {
	tb.Helper()
	c, err := loadCertsOnce()
	if err != nil {
		tb.Fatal(err)
	}
	return c
}

// newLoadCerts makes a chain shaped like a Let's Encrypt ECDSA certificate:
// a P-256 leaf for loadHost, an intermediate and a root. The server sends
// the leaf and the intermediate, and the client trusts only the root, so it
// checks two signatures, as a phone does. All keys are P-256, and a real
// leaf has more extensions (SCTs, CRL address, policy), so a real chain is
// larger (DRIFT.md).
func newLoadCerts() (*loadCerts, error) {
	notBefore := time.Now().Add(-time.Hour)
	type issuer struct {
		cert *x509.Certificate
		key  *ecdsa.PrivateKey
	}
	issue := func(tmpl *x509.Certificate, parent *issuer) (*issuer, error) {
		key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
		if err != nil {
			return nil, err
		}
		tmpl.NotBefore, tmpl.NotAfter = notBefore, notBefore.Add(48*time.Hour)
		parentCert, parentKey := tmpl, key
		if parent != nil {
			parentCert, parentKey = parent.cert, parent.key
		}
		der, err := x509.CreateCertificate(rand.Reader, tmpl, parentCert, &key.PublicKey, parentKey)
		if err != nil {
			return nil, err
		}
		cert, err := x509.ParseCertificate(der)
		if err != nil {
			return nil, err
		}
		return &issuer{cert, key}, nil
	}
	org := []string{"SHA load test"}
	root, err := issue(&x509.Certificate{
		SerialNumber:          big.NewInt(1),
		Subject:               pkix.Name{Organization: org, CommonName: "SHA load test root"},
		KeyUsage:              x509.KeyUsageCertSign | x509.KeyUsageCRLSign,
		BasicConstraintsValid: true,
		IsCA:                  true,
	}, nil)
	if err != nil {
		return nil, err
	}
	inter, err := issue(&x509.Certificate{
		SerialNumber:          big.NewInt(2),
		Subject:               pkix.Name{Organization: org, CommonName: "SHA load test E1"},
		KeyUsage:              x509.KeyUsageDigitalSignature | x509.KeyUsageCertSign | x509.KeyUsageCRLSign,
		ExtKeyUsage:           []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
		BasicConstraintsValid: true,
		IsCA:                  true,
		MaxPathLenZero:        true,
	}, root)
	if err != nil {
		return nil, err
	}
	leaf, err := issue(&x509.Certificate{
		SerialNumber: big.NewInt(3),
		Subject:      pkix.Name{CommonName: loadHost},
		DNSNames:     []string{loadHost},
		KeyUsage:     x509.KeyUsageDigitalSignature,
		ExtKeyUsage:  []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
	}, inter)
	if err != nil {
		return nil, err
	}
	return &loadCerts{
		server: tls.Certificate{
			Certificate: [][]byte{leaf.cert.Raw, inter.cert.Raw},
			PrivateKey:  leaf.key,
			Leaf:        leaf.cert,
		},
		root: root.cert,
	}, nil
}

// --- Server and client ---

type loadServer struct {
	relay      *relay
	tls, plain *httptest.Server
}

// startLoadServer runs one relay with its real handler and http.Server
// settings (newHTTPServer: timeouts, header limit, suppressed error log)
// twice: behind TLS, terminated by Go, and in plain HTTP, as the relay
// itself sees requests behind nginx.
func startLoadServer(tb testing.TB, certs *loadCerts, tickets bool) *loadServer {
	r := newRelay(loadConfig())
	start := func(withTLS bool) *httptest.Server {
		ts := httptest.NewUnstartedServer(nil)
		ts.Config = newHTTPServer(r)
		if withTLS {
			ts.TLS = &tls.Config{
				Certificates:           []tls.Certificate{certs.server},
				MinVersion:             tls.VersionTLS12,
				SessionTicketsDisabled: !tickets,
			}
			ts.StartTLS()
		} else {
			ts.Start()
		}
		tb.Cleanup(ts.Close)
		return ts
	}
	return &loadServer{relay: r, tls: start(true), plain: start(false)}
}

type loadClient struct {
	http *http.Client
	base string
}

// noResume makes the client offer session tickets, as a phone's TLS
// library does, so the relay sends one, but never resume a session: every
// new connection is a full handshake, as the app intends (0004 §9 (b)).
type noResume struct{}

func (noResume) Get(string) (*tls.ClientSessionState, bool) { return nil, false }
func (noResume) Put(string, *tls.ClientSessionState)        {}

func loadClientTLS(root *x509.Certificate, curves []tls.CurveID) *tls.Config {
	pool := x509.NewCertPool()
	pool.AddCert(root)
	return &tls.Config{
		RootCAs:            pool,
		ServerName:         loadHost,
		CurvePreferences:   curves,
		ClientSessionCache: noResume{},
	}
}

func newLoadClient(base string, root *x509.Certificate, s loadScenario) *loadClient {
	return &loadClient{base: base, http: &http.Client{Transport: &http.Transport{
		TLSClientConfig: loadClientTLS(root, s.curves),
		// The app opens a new connection for every request (0004 §9 (b)).
		DisableKeepAlives:   !s.keepAlive,
		DisableCompression:  true, // no Accept-Encoding, like the app
		MaxIdleConnsPerHost: 1024,
	}}}
}

func (c *loadClient) close() { c.http.CloseIdleConnections() }

// do sends one request without User-Agent and Accept-Encoding, like the app
// (relay_client.dart), and reads the whole answer.
func (c *loadClient) do(method, id string, body []byte) (status, size int, err error) {
	var rd io.Reader
	if body != nil {
		rd = bytes.NewReader(body)
	}
	req, err := http.NewRequest(method, c.base+"/v1/mailbox/"+id, rd)
	if err != nil {
		return 0, 0, err
	}
	req.Host = loadHost
	req.Header.Set("User-Agent", "")
	if body != nil {
		req.Header.Set("Content-Type", "application/octet-stream")
	}
	resp, err := c.http.Do(req)
	if err != nil {
		return 0, 0, err
	}
	defer resp.Body.Close()
	n, err := io.Copy(io.Discard, resp.Body)
	return resp.StatusCode, int(n), err
}

// loadSeq numbers mailboxes across the whole test process, so a drop never
// lands in a mailbox that already holds a packet, even in a relay process
// that serves several benchmarks.
var loadSeq atomic.Uint64

func loadMailbox(kind byte) string {
	var id [mailboxIDLen]byte
	id[0] = kind
	binary.BigEndian.PutUint64(id[8:], loadSeq.Add(1))
	return hex.EncodeToString(id[:])
}

// --- Scenarios ---

type loadScenario struct {
	name      string
	tls       bool
	keepAlive bool
	curves    []tls.CurveID // nil: Go's default, with X25519MLKEM768 first
	drop      bool          // POST a typicalPacket to a new mailbox, then GET it
}

var loadScenarios = []loadScenario{
	{name: "empty/tls-keepalive", tls: true, keepAlive: true, curves: x25519Only},
	{name: "empty/tls-newconn", tls: true, curves: x25519Only},
	{name: "empty/tls-newconn-mlkem", tls: true},
	{name: "empty/http-newconn"},
	{name: "drop-fetch/tls-keepalive", tls: true, keepAlive: true, curves: x25519Only, drop: true},
	{name: "drop-fetch/tls-newconn", tls: true, curves: x25519Only, drop: true},
}

// requests is the number of requests in one op.
func (s loadScenario) requests() int {
	if s.drop {
		return 2
	}
	return 1
}

// op does one empty fetch, or one drop and the fetch of that packet, and
// checks the answers.
func (s loadScenario) op(c *loadClient) error {
	if !s.drop {
		status, size, err := c.do(http.MethodGet, loadMailbox(emptyKind), nil)
		if err == nil && (status != http.StatusOK || size != 0) {
			err = fmt.Errorf("empty fetch: status %d, %d bytes", status, size)
		}
		return err
	}
	id := loadMailbox(dropKind)
	status, _, err := c.do(http.MethodPost, id, typicalPacketBytes)
	if err == nil && status != http.StatusNoContent {
		err = fmt.Errorf("drop: status %d", status)
	}
	if err != nil {
		return err
	}
	status, size, err := c.do(http.MethodGet, id, nil)
	if err == nil && (status != http.StatusOK || size != 4+typicalPacket) {
		err = fmt.Errorf("fetch: status %d, %d bytes", status, size)
	}
	return err
}

func (s *loadServer) url(sc loadScenario) string {
	if sc.tls {
		return s.tls.URL
	}
	return s.plain.URL
}

// runLoad runs s from loadParallelism goroutines per -cpu and reports
// requests per second.
func runLoad(b *testing.B, s loadScenario, c *loadClient) {
	b.SetParallelism(loadParallelism)
	b.ResetTimer()
	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			if err := s.op(c); err != nil {
				b.Error(err)
				return
			}
		}
	})
	b.StopTimer()
	b.ReportMetric(float64(b.N*s.requests())/b.Elapsed().Seconds(), "req/s")
}

// BenchmarkLoad runs the test's client and the relay in one process. With
// -cpu 1 they share one core, so the relay alone does more: see
// BenchmarkRelayProcess.
func BenchmarkLoad(b *testing.B) {
	certs := mustLoadCerts(b)
	for _, s := range loadScenarios {
		b.Run(s.name, func(b *testing.B) {
			srv := startLoadServer(b, certs, true)
			c := newLoadClient(srv.url(s), certs.root, s)
			defer c.close()
			if err := s.op(c); err != nil { // warm up, and check once
				b.Fatal(err)
			}
			runLoad(b, s, c)
			checkRelay(b, srv.relay)
		})
	}
}

// --- The relay in a process of its own ---

// BenchmarkRelayProcess runs the relay in a process of its own with
// GOMAXPROCS=1 (TestLoadRelayChild) and reads that process's CPU time, user
// and system, before and after: relay-cpu-us/req is the relay's CPU time per
// request, and req/s/core what one fully used core would serve at that
// cost. -cpu applies to the client only.
//
// Every run (each b.N) gets a new relay process, as BenchmarkLoad gets a new
// relay: drop-fetch leaves one packet per op, kept for 48 hours, and a
// shared relay would fill up across runs. One run of more than about a
// million drop-fetch ops (-benchtime 1000000x) still reaches the default
// 512 MiB cap (514 bytes counted per packet) and fails with 507.
func BenchmarkRelayProcess(b *testing.B) {
	for _, s := range loadScenarios {
		b.Run(s.name, func(b *testing.B) {
			child := startLoadChild(b)
			c := newLoadClient(child.url(s), child.root, s)
			defer c.close()
			if err := s.op(c); err != nil {
				b.Fatal(err)
			}
			before := child.cpu(b)
			runLoad(b, s, c)
			used := child.cpu(b) - before
			if used <= 0 {
				return // too short to measure; the next, longer run reports
			}
			perReq := float64(used.Nanoseconds()) / 1e3 / float64(b.N*s.requests())
			b.ReportMetric(perReq, "relay-cpu-us/req")
			b.ReportMetric(1e6/perReq, "req/s/core")
		})
	}
}

type loadChild struct {
	tlsURL, plainURL string
	root             *x509.Certificate
	in               io.Writer
	out              *bufio.Scanner
}

func (c *loadChild) url(s loadScenario) string {
	if s.tls {
		return c.tlsURL
	}
	return c.plainURL
}

// startLoadChild starts this test binary again, running only
// TestLoadRelayChild.
func startLoadChild(b *testing.B) *loadChild {
	b.Helper()
	exe, err := os.Executable()
	if err != nil {
		b.Fatal(err)
	}
	cmd := exec.Command(exe, "-test.run=^TestLoadRelayChild$", "-test.count=1", "-test.timeout=0")
	cmd.Env = append(os.Environ(), loadChildEnv+"=1", "GOMAXPROCS=1")
	cmd.Stderr = os.Stderr
	in, err := cmd.StdinPipe()
	if err != nil {
		b.Fatal(err)
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		b.Fatal(err)
	}
	if err := cmd.Start(); err != nil {
		b.Fatal(err)
	}
	c := &loadChild{in: in, out: bufio.NewScanner(out)}
	b.Cleanup(func() {
		in.Close() // the relay process stops when its input ends
		// The rest of its output is its test result, with the errors from
		// checkRelay if there were any.
		var rest strings.Builder
		for c.out.Scan() {
			rest.WriteString(c.out.Text() + "\n")
		}
		if err := cmd.Wait(); err != nil {
			b.Errorf("relay process: %v\n%s", err, rest.String())
		}
	})
	if !c.out.Scan() {
		b.Fatalf("relay process did not start: %v", c.out.Err())
	}
	f := strings.Fields(c.out.Text())
	if len(f) != 4 || f[0] != "ready" {
		b.Fatalf("relay process: unexpected line %q", c.out.Text())
	}
	der, err := base64.StdEncoding.DecodeString(f[3])
	if err != nil {
		b.Fatal(err)
	}
	if c.root, err = x509.ParseCertificate(der); err != nil {
		b.Fatal(err)
	}
	c.tlsURL, c.plainURL = f[1], f[2]
	return c
}

// cpu asks the relay process for its CPU time so far.
func (c *loadChild) cpu(b *testing.B) time.Duration {
	b.Helper()
	if _, err := io.WriteString(c.in, "cpu\n"); err != nil {
		b.Fatal(err)
	}
	if !c.out.Scan() {
		b.Fatalf("relay process: %v", c.out.Err())
	}
	ns, err := strconv.ParseInt(strings.TrimPrefix(c.out.Text(), "cpu "), 10, 64)
	if err != nil {
		b.Fatal(err)
	}
	return time.Duration(ns)
}

// TestLoadRelayChild is the relay process for BenchmarkRelayProcess, and is
// skipped otherwise. It prints "ready <https URL> <http URL> <root
// certificate>", answers each "cpu" line on its input with its CPU time,
// and stops when the input ends.
func TestLoadRelayChild(t *testing.T) {
	if os.Getenv(loadChildEnv) != "1" {
		t.Skip("started only by BenchmarkRelayProcess")
	}
	certs := mustLoadCerts(t)
	srv := startLoadServer(t, certs, true)
	fmt.Printf("ready %s %s %s\n", srv.tls.URL, srv.plain.URL,
		base64.StdEncoding.EncodeToString(certs.root.Raw))
	in := bufio.NewScanner(os.Stdin)
	for in.Scan() {
		if in.Text() == "cpu" {
			fmt.Printf("cpu %d\n", processCPU().Nanoseconds())
		}
	}
	checkRelay(t, srv.relay)
}

// processCPU is this process's CPU time, user and system.
func processCPU() time.Duration {
	var ru syscall.Rusage
	if err := syscall.Getrusage(syscall.RUSAGE_SELF, &ru); err != nil {
		return 0
	}
	return time.Duration(ru.Utime.Nano() + ru.Stime.Nano())
}

// --- Bytes on the wire ---

// byteCount is what the client sent and received.
type byteCount struct{ sent, received atomic.Int64 }

// countingConn counts the bytes that pass through it. Around the TCP
// connection it counts TLS records, which is what TCP carries (without
// TCP/IP headers); around the tls.Conn it counts HTTP, headers and body.
type countingConn struct {
	net.Conn
	n *byteCount
}

func (c countingConn) Read(p []byte) (int, error) {
	n, err := c.Conn.Read(p)
	c.n.received.Add(int64(n))
	return n, err
}

func (c countingConn) Write(p []byte) (int, error) {
	n, err := c.Conn.Write(p)
	c.n.sent.Add(int64(n))
	return n, err
}

func TestCountingConnCountsBothWays(t *testing.T) {
	client, server := net.Pipe()
	defer client.Close()
	defer server.Close()
	var n byteCount
	c := countingConn{client, &n}
	go func() {
		io.ReadFull(server, make([]byte, 5))
		server.Write([]byte("seven!!"))
	}()
	if _, err := c.Write([]byte("hello")); err != nil {
		t.Fatal(err)
	}
	if _, err := io.ReadFull(c, make([]byte, 7)); err != nil {
		t.Fatal(err)
	}
	if s, r := n.sent.Load(), n.received.Load(); s != 5 || r != 7 {
		t.Fatalf("sent %d, received %d; want 5 and 7", s, r)
	}
}

// fetchRequest is an empty fetch with the headers of the app's dart:io
// client as relay_client.dart sets them: host, no user-agent, no
// accept-encoding, and connection: close, since every request has its own
// connection. dart:io writes header names in lower case and content-length:
// 0 on a GET; that part is not checked against the app here.
func fetchRequest(id string, closeConn bool) string {
	var s strings.Builder
	s.WriteString("GET /v1/mailbox/" + id + " HTTP/1.1\r\n")
	s.WriteString("content-length: 0\r\n")
	if closeConn {
		s.WriteString("connection: close\r\n")
	}
	s.WriteString("host: " + loadHost + "\r\n\r\n")
	return s.String()
}

func readEmptyFetch(r *bufio.Reader) error {
	resp, err := http.ReadResponse(r, nil)
	if err != nil {
		return err
	}
	n, err := io.Copy(io.Discard, resp.Body)
	resp.Body.Close()
	if err == nil && (resp.StatusCode != http.StatusOK || n != 0) {
		err = fmt.Errorf("empty fetch: status %d, %d bytes", resp.StatusCode, n)
	}
	return err
}

// BenchmarkWireBytes counts the bytes of one empty fetch in both directions
// ("up" is from the phone to the relay): on the TCP connection (tls-*, the
// TLS records) and inside TLS (http-*, headers and body). tcp-segs/op is
// the number of TCP segments both ways, from /proc/net/snmp (Linux only; it
// counts the whole machine, so other traffic adds to it). cert-chain-B is
// the size of the certificates the relay sends in a handshake.
func BenchmarkWireBytes(b *testing.B) {
	certs := mustLoadCerts(b)
	cases := []struct {
		name    string
		newConn bool
		curves  []tls.CurveID
		tickets bool
	}{
		{"existing-conn", false, x25519Only, true},
		{"newconn-x25519", true, x25519Only, true},
		{"newconn-x25519-notickets", true, x25519Only, false},
		{"newconn-x25519mlkem768", true, nil, true},
	}
	for _, tc := range cases {
		b.Run(tc.name, func(b *testing.B) {
			srv := startLoadServer(b, certs, tc.tickets)
			addr := srv.tls.Listener.Addr().String()
			cfg := loadClientTLS(certs.root, tc.curves)
			var wire, plain byteCount

			var fetch func() error
			if tc.newConn {
				fetch = func() error {
					raw, err := net.Dial("tcp", addr)
					if err != nil {
						return err
					}
					// Closed without a close_notify of its own. That the
					// app's close(force: true) does the same is assumed,
					// not checked against dart:io.
					defer raw.Close()
					hc := countingConn{tls.Client(countingConn{raw, &wire}, cfg), &plain}
					if _, err := io.WriteString(hc, fetchRequest(loadMailbox(emptyKind), true)); err != nil {
						return err
					}
					br := bufio.NewReader(hc)
					if err := readEmptyFetch(br); err != nil {
						return err
					}
					// On to the relay's close_notify, so that it is counted.
					_, err = io.Copy(io.Discard, br)
					return err
				}
			} else {
				raw, err := net.Dial("tcp", addr)
				if err != nil {
					b.Fatal(err)
				}
				defer raw.Close()
				hc := countingConn{tls.Client(countingConn{raw, &wire}, cfg), &plain}
				br := bufio.NewReader(hc)
				fetch = func() error {
					if _, err := io.WriteString(hc, fetchRequest(loadMailbox(emptyKind), false)); err != nil {
						return err
					}
					return readEmptyFetch(br)
				}
				// The handshake and the first request are not counted.
				if err := fetch(); err != nil {
					b.Fatal(err)
				}
				for _, n := range []*byteCount{&wire, &plain} {
					n.sent.Store(0)
					n.received.Store(0)
				}
			}

			segs0, segsOK := tcpOutSegs()
			b.ResetTimer()
			for i := 0; i < b.N; i++ {
				if err := fetch(); err != nil {
					b.Fatal(err)
				}
			}
			b.StopTimer()
			segs1, ok := tcpOutSegs()
			per := func(n *atomic.Int64) float64 { return float64(n.Load()) / float64(b.N) }
			b.ReportMetric(per(&wire.sent), "tls-up-B/op")
			b.ReportMetric(per(&wire.received), "tls-down-B/op")
			b.ReportMetric(per(&plain.sent), "http-up-B/op")
			b.ReportMetric(per(&plain.received), "http-down-B/op")
			if segsOK && ok {
				b.ReportMetric(float64(segs1-segs0)/float64(b.N), "tcp-segs/op")
			}
			if tc.newConn {
				chain := 0
				for _, der := range certs.server.Certificate {
					chain += len(der)
				}
				b.ReportMetric(float64(chain), "cert-chain-B")
			}
			checkRelay(b, srv.relay)
		})
	}
}

// tcpOutSegs reads the machine's count of TCP segments sent. Over loopback
// both ends are on this machine, so it counts both directions.
func tcpOutSegs() (int64, bool) {
	data, err := os.ReadFile("/proc/net/snmp")
	if err != nil {
		return 0, false
	}
	var names []string
	for _, line := range strings.Split(string(data), "\n") {
		fields := strings.Fields(line)
		if len(fields) == 0 || fields[0] != "Tcp:" {
			continue
		}
		if names == nil {
			names = fields
			continue
		}
		for i, name := range names {
			if name == "OutSegs" && i < len(fields) {
				n, err := strconv.ParseInt(fields[i], 10, 64)
				return n, err == nil
			}
		}
	}
	return 0, false
}

// --- Memory ---

// BenchmarkMemory measures the heap that stored packets of typicalPacket
// bytes take after a garbage collection, next to what the store counts
// towards -max-total-mib, and the heap per client in the rate limiter's
// table. Go's own overhead (the heap may grow to about twice what is live
// before a collection, without GOMEMLIMIT) comes on top.
func BenchmarkMemory(b *testing.B) {
	for _, tc := range []struct {
		name               string
		mailboxes, packets int
	}{
		{"1-packet-per-mailbox", 100_000, 1},
		{"10-packets-per-mailbox", 10_000, 10},
	} {
		b.Run(tc.name, func(b *testing.B) {
			var heap, counted float64
			for i := 0; i < b.N; i++ {
				b.StopTimer()
				before := liveHeap()
				b.StartTimer()
				s := newStore(storeLimits{
					ttl:                  packetTTL,
					maxPacketsPerMailbox: tc.packets,
					maxMailboxBytes:      defaultMaxMailboxBytes,
					maxTotalBytes:        1 << 40,
				}, time.Now())
				now := time.Now()
				var id mailboxID
				for m := 0; m < tc.mailboxes; m++ {
					binary.BigEndian.PutUint64(id[8:], uint64(m))
					for p := 0; p < tc.packets; p++ {
						if err := s.put(id, typicalPacketBytes, now); err != nil {
							b.Fatal(err)
						}
					}
				}
				b.StopTimer()
				heap += float64(liveHeap() - before)
				counted += float64(s.stats().bytes)
				runtime.KeepAlive(s)
				b.StartTimer()
			}
			n := float64(b.N * tc.mailboxes * tc.packets)
			b.ReportMetric(heap/n, "heap-B/packet")
			b.ReportMetric(counted/n, "counted-B/packet")
		})
	}
	b.Run("rate-limit-table", func(b *testing.B) {
		const clients = 100_000
		var heap float64
		for i := 0; i < b.N; i++ {
			b.StopTimer()
			before := liveHeap()
			b.StartTimer()
			l := newRateLimiter(defaultRateLimit, rateWindow)
			now := time.Now()
			for c := 0; c < clients; c++ {
				var a [4]byte
				binary.BigEndian.PutUint32(a[:], 0x0a000000+uint32(c))
				l.allow(clientKey(netip.AddrFrom4(a)), now)
			}
			b.StopTimer()
			heap += float64(liveHeap() - before)
			runtime.KeepAlive(l)
			b.StartTimer()
		}
		b.ReportMetric(heap/float64(b.N*clients), "heap-B/client")
	})
}

// liveHeap is the heap in use after a full garbage collection.
func liveHeap() int64 {
	runtime.GC()
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	return int64(m.HeapAlloc)
}
