// Command tlsprobe is a test server for the app's TLS client, never run in
// production. It answers the relay's two requests over TLS with a fresh
// self-signed certificate, hands out session tickets as a real server
// does, and counts how many requests came on a resumed TLS session
// (test/chain/tls_resumption_test.dart). The app should never resume: every
// request is a new connection with a full handshake (0004 §9 (b)), so the
// server cannot tie two requests together by their session.
//
// Output on stdout: "port <n>", the certificate as PEM, then "ready".
// GET /stats answers "requests=<n> resumed=<n> versions=<list>", counting
// only /v1/mailbox/ requests. GET /groups answers "groups=<list>": the
// key-exchange groups that clients offered in their TLS hello, in the order
// the first one offered them (0025, T0: is X25519MLKEM768 among them?).
package main

import (
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"flag"
	"fmt"
	"log"
	"math/big"
	"net"
	"net/http"
	"slices"
	"sort"
	"strings"
	"sync"
	"time"
)

func main() {
	tls12 := flag.Bool("tls12", false, "offer TLS 1.2 only")
	flag.Parse()
	p, err := start(*tls12)
	if err != nil {
		log.Fatal(err)
	}
	fmt.Printf("port %d\n%sready\n", p.port, p.certPEM)
	log.Fatal(p.serve())
}

type probe struct {
	port    int
	certPEM []byte
	ln      net.Listener
	srv     *http.Server

	mu       sync.Mutex
	requests int
	resumed  int
	versions map[string]bool
	groups   []string
}

func start(tls12 bool) (*probe, error) {
	cert, certPEM, err := selfSigned()
	if err != nil {
		return nil, err
	}
	p := &probe{versions: map[string]bool{}}
	cfg := &tls.Config{
		Certificates: []tls.Certificate{cert},
		MinVersion:   tls.VersionTLS12,
		// Session tickets stay on (Go's default), as on a real server.
		GetConfigForClient: func(hello *tls.ClientHelloInfo) (*tls.Config, error) {
			p.offered(hello.SupportedCurves)
			return nil, nil
		},
	}
	if tls12 {
		cfg.MaxVersion = tls.VersionTLS12
	}
	ln, err := tls.Listen("tcp", "127.0.0.1:0", cfg)
	if err != nil {
		return nil, err
	}
	p.port = ln.Addr().(*net.TCPAddr).Port
	p.certPEM = certPEM
	p.ln = ln
	mux := http.NewServeMux()
	mux.HandleFunc("/v1/mailbox/", p.mailbox)
	mux.HandleFunc("/stats", p.stats)
	mux.HandleFunc("/groups", p.groupList)
	p.srv = &http.Server{Handler: mux, ReadHeaderTimeout: 10 * time.Second}
	return p, nil
}

func (p *probe) serve() error { return p.srv.Serve(p.ln) }

func (p *probe) mailbox(w http.ResponseWriter, r *http.Request) {
	p.mu.Lock()
	p.requests++
	if r.TLS != nil && r.TLS.DidResume {
		p.resumed++
	}
	if r.TLS != nil {
		p.versions[tls.VersionName(r.TLS.Version)] = true
	}
	p.mu.Unlock()
	if r.Method == http.MethodPost {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	// An empty mailbox: no packets.
	w.Header().Set("Content-Type", "application/octet-stream")
	w.WriteHeader(http.StatusOK)
}

func (p *probe) stats(w http.ResponseWriter, _ *http.Request) {
	p.mu.Lock()
	defer p.mu.Unlock()
	names := make([]string, 0, len(p.versions))
	for v := range p.versions {
		names = append(names, v)
	}
	sort.Strings(names)
	fmt.Fprintf(w, "requests=%d resumed=%d versions=%s",
		p.requests, p.resumed, strings.Join(names, ","))
}

// offered adds the groups of one TLS hello that are not listed yet.
func (p *probe) offered(curves []tls.CurveID) {
	p.mu.Lock()
	defer p.mu.Unlock()
	for _, c := range curves {
		name := c.String()
		if !slices.Contains(p.groups, name) {
			p.groups = append(p.groups, name)
		}
	}
}

func (p *probe) groupList(w http.ResponseWriter, _ *http.Request) {
	p.mu.Lock()
	defer p.mu.Unlock()
	fmt.Fprintf(w, "groups=%s", strings.Join(p.groups, ","))
}

// selfSigned makes a P-256 certificate for localhost, valid for one hour.
func selfSigned() (tls.Certificate, []byte, error) {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	now := time.Now()
	tmpl := &x509.Certificate{
		SerialNumber:          big.NewInt(1),
		Subject:               pkix.Name{CommonName: "localhost"},
		DNSNames:              []string{"localhost"},
		NotBefore:             now.Add(-time.Minute),
		NotAfter:              now.Add(time.Hour),
		KeyUsage:              x509.KeyUsageDigitalSignature | x509.KeyUsageCertSign,
		ExtKeyUsage:           []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
		BasicConstraintsValid: true,
		IsCA:                  true,
	}
	der, err := x509.CreateCertificate(rand.Reader, tmpl, tmpl, &key.PublicKey, key)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	certPEM := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})
	cert := tls.Certificate{Certificate: [][]byte{der}, PrivateKey: key}
	return cert, certPEM, nil
}
