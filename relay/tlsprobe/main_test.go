package main

import (
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"io"
	"net/http"
	"testing"
)

// get makes one request on a new connection, like the app.
func get(t *testing.T, p *probe, cache tls.ClientSessionCache, path string) string {
	t.Helper()
	roots := x509.NewCertPool()
	if !roots.AppendCertsFromPEM(p.certPEM) {
		t.Fatal("bad certificate")
	}
	tr := &http.Transport{
		TLSClientConfig:   &tls.Config{RootCAs: roots, ClientSessionCache: cache},
		DisableKeepAlives: true,
	}
	defer tr.CloseIdleConnections()
	resp, err := (&http.Client{Transport: tr}).Get(fmt.Sprintf("https://localhost:%d%s", p.port, path))
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return string(body)
}

func startProbe(t *testing.T, tls12 bool) *probe {
	t.Helper()
	p, err := start(tls12)
	if err != nil {
		t.Fatal(err)
	}
	go p.serve()
	t.Cleanup(func() { p.srv.Close() })
	return p
}

const mailbox = "/v1/mailbox/00112233445566778899aabbccddeeff"

// The probe must see a resumed session when a client does resume; otherwise
// the app's test would pass whatever the app does.
func TestProbeSeesResumption(t *testing.T) {
	for _, tc := range []struct {
		name  string
		tls12 bool
		want  string
	}{
		{"tls13", false, "requests=3 resumed=2 versions=TLS 1.3"},
		{"tls12", true, "requests=3 resumed=2 versions=TLS 1.2"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			p := startProbe(t, tc.tls12)
			cache := tls.NewLRUClientSessionCache(4)
			for range 3 {
				get(t, p, cache, mailbox)
			}
			if got := get(t, p, nil, "/stats"); got != tc.want {
				t.Fatalf("stats = %q, want %q", got, tc.want)
			}
		})
	}
}

func TestProbeWithoutResumption(t *testing.T) {
	p := startProbe(t, false)
	for range 3 {
		get(t, p, nil, mailbox)
	}
	if got, want := get(t, p, nil, "/stats"), "requests=3 resumed=0 versions=TLS 1.3"; got != want {
		t.Fatalf("stats = %q, want %q", got, want)
	}
}

// getWith makes one request on a new connection with the given key-exchange
// groups, as a client that offers only those would.
func getWith(t *testing.T, p *probe, groups []tls.CurveID, path string) string {
	t.Helper()
	roots := x509.NewCertPool()
	if !roots.AppendCertsFromPEM(p.certPEM) {
		t.Fatal("bad certificate")
	}
	tr := &http.Transport{
		TLSClientConfig:   &tls.Config{RootCAs: roots, CurvePreferences: groups},
		DisableKeepAlives: true,
	}
	defer tr.CloseIdleConnections()
	resp, err := (&http.Client{Transport: tr}).Get(fmt.Sprintf("https://localhost:%d%s", p.port, path))
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return string(body)
}

// /groups lists the key-exchange groups that clients offered, in the order
// the first client offered them, for the app's test of hybrid TLS (0025,
// T0). The probe must report what the client really sends, or the app's
// test would pass whatever the app does.
func TestProbeReportsOfferedGroups(t *testing.T) {
	// Go's client sends its groups in an order of its own, whatever order
	// CurvePreferences has, and Go 1.27.5 moved P-384 first. This setting
	// keeps the order from before that, so that the test can compare with
	// one fixed order in every Go version. Older Go versions ignore it.
	// /groups still lists exactly what the client's hello contained.
	t.Setenv("GODEBUG", "tlsdemote256ecc=0")
	for _, tc := range []struct {
		name   string
		groups []tls.CurveID
		want   string
	}{
		{"classical", []tls.CurveID{tls.X25519, tls.CurveP256, tls.CurveP384}, "groups=X25519,CurveP256,CurveP384"},
		{"hybrid", []tls.CurveID{tls.X25519MLKEM768, tls.X25519}, "groups=X25519MLKEM768,X25519"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			p := startProbe(t, false)
			getWith(t, p, tc.groups, mailbox)
			if got := getWith(t, p, tc.groups, "/groups"); got != tc.want {
				t.Fatalf("groups = %q, want %q", got, tc.want)
			}
		})
	}
}

// A second client with other groups adds only the new ones, after the first
// client's, so the app's test sees every group any request offered.
func TestProbeGroupsAcrossClients(t *testing.T) {
	p := startProbe(t, false)
	getWith(t, p, []tls.CurveID{tls.X25519}, mailbox)
	getWith(t, p, []tls.CurveID{tls.X25519MLKEM768, tls.X25519}, mailbox)
	if got, want := getWith(t, p, []tls.CurveID{tls.X25519}, "/groups"), "groups=X25519,X25519MLKEM768"; got != want {
		t.Fatalf("groups = %q, want %q", got, want)
	}
}
