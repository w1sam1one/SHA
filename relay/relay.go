package main

import (
	"crypto/rand"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"io"
	"log"
	"net/http"
	"net/netip"
	"strconv"
	"sync/atomic"
	"time"
)

type config struct {
	limits         storeLimits
	rateLimit      int           // requests per client per rateWindow
	maxWaiting     int           // held requests in all (0016, F25b)
	maxWaitingPer  int           // held requests per client
	waitUnit       time.Duration // one second; shorter in tests
	trustedProxies []netip.Prefix
	push           pushConfig // 0024, F35: off when push.base is ""
	now            func() time.Time
	logger         *log.Logger
}

func defaultConfig(logger *log.Logger) config {
	return config{
		limits: storeLimits{
			ttl:                  packetTTL,
			maxPacketsPerMailbox: defaultMaxPacketsPerMailbox,
			maxMailboxBytes:      defaultMaxMailboxBytes,
			maxTotalBytes:        defaultMaxTotalBytes,
		},
		rateLimit:     defaultRateLimit,
		maxWaiting:    defaultMaxWaiting,
		maxWaitingPer: defaultMaxWaitingPerClient,
		waitUnit:      time.Second,
		now:           time.Now,
		logger:        logger,
	}
}

// counters are the only per-request information the relay keeps: totals,
// with no address, mailbox id or packet attached.
type counters struct {
	stored, fetched, health                  atomic.Int64
	fetchedMany, held, waitRefused           atomic.Int64
	rejectedFetch                            atomic.Int64
	rejectedCursor                           atomic.Int64
	rejectedID, rejectedSize, rejectedEmpty  atomic.Int64
	rejectedRate, rejectedFull, rejectedHead atomic.Int64
	expired, readErrors, writeErrors         atomic.Int64
	serverErrors                             atomic.Int64
	pushRegistered, pushUnregistered         atomic.Int64
	pushRejected, pushSent, pushDropped      atomic.Int64
	pushErrors                               atomic.Int64
}

type relay struct {
	cfg   config
	store *store
	// instance is random and new at every start (0016, F25a): markers from
	// an earlier start mean nothing, and the packets are gone anyway.
	instance [8]byte
	limiter  *rateLimiter
	waiting  *waitRoom
	ips      ipResolver
	log      *log.Logger
	stats    counters
	push     *pushRegistry // nil when push is off
}

func newRelay(cfg config) *relay {
	var instance [8]byte
	rand.Read(instance[:]) // never fails (crypto/rand, Go 1.24 and later)
	r := &relay{
		cfg:      cfg,
		instance: instance,
		store:    newStore(cfg.limits, cfg.now()),
		limiter:  newRateLimiter(cfg.rateLimit, rateWindow),
		waiting:  newWaitRoom(cfg.maxWaiting, cfg.maxWaitingPer),
		ips:      ipResolver{trusted: cfg.trustedProxies},
		log:      cfg.logger,
	}
	if cfg.push.base != "" {
		sender := newPushSender(cfg.push, &r.stats)
		r.push = newPushRegistry(cfg.push, cfg.now, sender.send)
	}
	return r
}

// handler serves exactly four routes, and two more for push (0024, F35),
// which answer 404 when push is off. Anything else is 404, or 405 for a
// known path with another method.
func (r *relay) handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("POST /v1/mailbox/{id}", r.handlePost)
	mux.HandleFunc("GET /v1/mailbox/{id}", r.handleGet)
	mux.HandleFunc("POST /v2/fetch", r.handleFetch)
	mux.HandleFunc("GET /healthz", r.handleHealth)
	if r.push != nil {
		mux.HandleFunc("POST /v2/push/register", r.handlePushRegister)
		mux.HandleFunc("POST /v2/push/unregister", r.handlePushUnregister)
	} else {
		mux.HandleFunc("POST /v2/push/register", handlePushOff)
		mux.HandleFunc("POST /v2/push/unregister", handlePushOff)
	}
	return r.recoverPanics(mux)
}

// POST /v1/mailbox/{id}: the body is one packet, raw bytes.
func (r *relay) handlePost(w http.ResponseWriter, req *http.Request) {
	if !r.allow(w, req) {
		return
	}
	id, ok := parseMailboxID(req.PathValue("id"))
	if !ok {
		r.stats.rejectedID.Add(1)
		writeError(w, http.StatusBadRequest, "invalid mailbox id")
		return
	}
	if req.ContentLength > maxPacketSize {
		r.stats.rejectedSize.Add(1)
		writeError(w, http.StatusRequestEntityTooLarge, "packet too large")
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, req.Body, maxPacketSize))
	if err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			r.stats.rejectedSize.Add(1)
			writeError(w, http.StatusRequestEntityTooLarge, "packet too large")
			return
		}
		r.stats.readErrors.Add(1)
		writeError(w, http.StatusBadRequest, "could not read packet")
		return
	}
	if len(body) == 0 {
		r.stats.rejectedEmpty.Add(1)
		writeError(w, http.StatusBadRequest, "empty packet")
		return
	}
	if err := r.store.put(id, body, r.cfg.now()); err != nil {
		r.stats.rejectedFull.Add(1)
		writeError(w, http.StatusInsufficientStorage, err.Error())
		return
	}
	r.stats.stored.Add(1)
	if r.push != nil {
		r.push.notify(id)
	}
	noStore(w)
	w.WriteHeader(http.StatusNoContent)
}

// GET /v1/mailbox/{id}: all stored packets, oldest first, each as a 4-byte
// big-endian length followed by the packet. An unknown mailbox and an empty
// one give the same response: 200 with an empty body.
//
// With ?after=<marker>&instance=<instance> (0016, F25a) only packets that
// came after the marker are sent, if the instance is this start's;
// otherwise all of them. Every 200 has the marker to ask with next time
// (Sha-Cursor) and the instance (Sha-Instance), both as 16 hex digits.
func (r *relay) handleGet(w http.ResponseWriter, req *http.Request) {
	if req.Method == http.MethodHead {
		// The mux lets HEAD through on GET routes; only GET is offered.
		r.stats.rejectedHead.Add(1)
		w.Header().Set("Allow", http.MethodGet)
		writeError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	if !r.allow(w, req) {
		return
	}
	id, ok := parseMailboxID(req.PathValue("id"))
	if !ok {
		r.stats.rejectedID.Add(1)
		writeError(w, http.StatusBadRequest, "invalid mailbox id")
		return
	}
	after, ok := r.parseAfter(req)
	if !ok {
		r.stats.rejectedCursor.Add(1)
		writeError(w, http.StatusBadRequest, "invalid cursor")
		return
	}
	packets, cursor := r.store.get(id, r.cfg.now(), after)
	size := 0
	for _, p := range packets {
		size += 4 + len(p)
	}
	h := w.Header()
	noStore(w)
	h.Set("Content-Type", "application/octet-stream")
	h.Set("Content-Length", strconv.Itoa(size))
	h.Set(cursorHeader, hexUint64(cursor))
	h.Set(instanceHeader, hex.EncodeToString(r.instance[:]))
	w.WriteHeader(http.StatusOK)
	var prefix [4]byte
	for _, p := range packets {
		binary.BigEndian.PutUint32(prefix[:], uint32(len(p)))
		if _, err := w.Write(prefix[:]); err != nil {
			r.stats.writeErrors.Add(1)
			return
		}
		if _, err := w.Write(p); err != nil {
			r.stats.writeErrors.Add(1)
			return
		}
	}
	r.stats.fetched.Add(1)
}

func (r *relay) handleHealth(w http.ResponseWriter, req *http.Request) {
	if req.Method == http.MethodHead {
		w.Header().Set("Allow", http.MethodGet)
		writeError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	r.stats.health.Add(1)
	noStore(w)
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	io.WriteString(w, "ok\n")
}

// allow applies the per-client rate limit, before anything else is read.
func (r *relay) allow(w http.ResponseWriter, req *http.Request) bool {
	ok, wait := r.limiter.allow(clientKey(r.ips.clientAddr(req)), r.cfg.now())
	if ok {
		return true
	}
	r.stats.rejectedRate.Add(1)
	secs := int((wait + time.Second - 1) / time.Second)
	if secs < 1 {
		secs = 1
	}
	w.Header().Set("Retry-After", strconv.Itoa(secs))
	writeError(w, http.StatusTooManyRequests, "too many requests")
	return false
}

// recoverPanics answers 500 without letting net/http log the panic, because
// its log line includes the client's address.
func (r *relay) recoverPanics(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		defer func() {
			if v := recover(); v != nil {
				if v == http.ErrAbortHandler {
					panic(v)
				}
				r.stats.serverErrors.Add(1)
				r.log.Print("error: request handler panicked (details suppressed)")
				writeError(w, http.StatusInternalServerError, "internal error")
			}
		}()
		next.ServeHTTP(w, req)
	})
}

// janitor drops expired packets and forgotten rate-limit entries, and logs
// the counters now and then.
func (r *relay) janitor(stop <-chan struct{}) {
	sweep := time.NewTicker(janitorInterval)
	report := time.NewTicker(countersInterval)
	defer sweep.Stop()
	defer report.Stop()
	for {
		select {
		case <-stop:
			return
		case <-sweep.C:
			r.sweep()
		case <-report.C:
			r.logCounters()
		}
	}
}

func (r *relay) sweep() {
	now := r.cfg.now()
	r.stats.expired.Add(int64(r.store.sweep(now)))
	r.limiter.sweep(now)
	if r.push != nil {
		r.push.sweep()
	}
}

// logCounters writes totals only: no address, mailbox id or packet.
func (r *relay) logCounters() {
	s := r.store.stats()
	c := &r.stats
	waiting, _ := r.waiting.size()
	endpoints, entries := 0, 0
	if r.push != nil {
		endpoints, entries = r.push.size()
	}
	r.log.Printf("counters: stored=%d fetched=%d fetched_many=%d held=%d wait_refused=%d waiting=%d "+
		"rejected_fetch=%d health=%d rejected_id=%d rejected_size=%d "+
		"rejected_empty=%d rejected_rate=%d rejected_full=%d rejected_head=%d rejected_cursor=%d expired=%d "+
		"read_errors=%d write_errors=%d server_errors=%d mailboxes=%d packets=%d bytes=%d "+
		"push_registered=%d push_unregistered=%d push_rejected=%d push_sent=%d push_dropped=%d "+
		"push_errors=%d push_endpoints=%d push_entries=%d",
		c.stored.Load(), c.fetched.Load(), c.fetchedMany.Load(), c.held.Load(),
		c.waitRefused.Load(), waiting, c.rejectedFetch.Load(),
		c.health.Load(), c.rejectedID.Load(),
		c.rejectedSize.Load(), c.rejectedEmpty.Load(), c.rejectedRate.Load(),
		c.rejectedFull.Load(), c.rejectedHead.Load(), c.rejectedCursor.Load(), c.expired.Load(),
		c.readErrors.Load(), c.writeErrors.Load(), c.serverErrors.Load(),
		s.mailboxes, s.packets, s.bytes,
		c.pushRegistered.Load(), c.pushUnregistered.Load(), c.pushRejected.Load(),
		c.pushSent.Load(), c.pushDropped.Load(), c.pushErrors.Load(), endpoints, entries)
}

// suppressedErrors replaces net/http's own error log, whose lines can contain
// the client's address (for example "http: panic serving <addr>").
type suppressedErrors struct{ r *relay }

func (s suppressedErrors) Write(p []byte) (int, error) {
	s.r.stats.serverErrors.Add(1)
	s.r.log.Print("error: http server error (details suppressed)")
	return len(p), nil
}

// parseMailboxID accepts exactly mailboxIDLen bytes as hex, either case.
func parseMailboxID(s string) (mailboxID, bool) {
	var id mailboxID
	if len(s) != 2*mailboxIDLen {
		return id, false
	}
	if _, err := hex.Decode(id[:], []byte(s)); err != nil {
		return id, false
	}
	return id, true
}

const (
	cursorHeader   = "Sha-Cursor"
	instanceHeader = "Sha-Instance"
)

// parseAfter reads ?after= and ?instance=. Both or neither: then the
// marker, or 0 (everything) when the instance is another start's. False
// for anything malformed.
func (r *relay) parseAfter(req *http.Request) (uint64, bool) {
	q := req.URL.Query()
	after, hasAfter := q["after"]
	inst, hasInst := q["instance"]
	if !hasAfter && !hasInst {
		return 0, true
	}
	if len(after) != 1 || len(inst) != 1 {
		return 0, false
	}
	cursor, ok := parseHexUint64(after[0])
	if !ok {
		return 0, false
	}
	instance, ok := parseHexUint64(inst[0])
	if !ok {
		return 0, false
	}
	if instance != binary.BigEndian.Uint64(r.instance[:]) {
		return 0, true
	}
	return cursor, true
}

// parseHexUint64 accepts exactly 16 hex digits, either case.
func parseHexUint64(s string) (uint64, bool) {
	var b [8]byte
	if len(s) != 16 {
		return 0, false
	}
	if _, err := hex.Decode(b[:], []byte(s)); err != nil {
		return 0, false
	}
	return binary.BigEndian.Uint64(b[:]), true
}

func hexUint64(v uint64) string {
	var b [8]byte
	binary.BigEndian.PutUint64(b[:], v)
	return hex.EncodeToString(b[:])
}

func noStore(w http.ResponseWriter) {
	h := w.Header()
	h.Set("Cache-Control", "no-store")
	h.Set("X-Content-Type-Options", "nosniff")
}

// writeError sends a fixed message. It never echoes the request.
func writeError(w http.ResponseWriter, code int, msg string) {
	noStore(w)
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(code)
	io.WriteString(w, msg+"\n")
}
