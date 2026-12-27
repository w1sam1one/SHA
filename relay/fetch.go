package main

import (
	"encoding/binary"
	"errors"
	"io"
	"net/http"
	"net/netip"
	"strconv"
	"sync"
	"time"
)

// POST /v2/fetch (0016 (B4), F25b): several mailboxes in one request, and
// the relay may hold the answer until a packet comes. Still only fetch: the
// relay never contacts the app, it only answers later.
//
// Request body, all integers big-endian:
//
//	version   1 byte   fetchVersion
//	wait      1 byte   seconds to wait when nothing is new, 0–maxFetchWait
//	count     2 bytes  mailboxes, 1–maxFetchMailboxes
//	instance  8 bytes  the instance the markers came from (0 at first)
//	count ×   16 bytes mailbox id, 8 bytes marker
//
// The mailbox ids are in the body, not in the address, so a proxy's log of
// addresses never holds them. Markers from another start count as 0.
//
// Response body:
//
//	instance  8 bytes  this start's
//	waited    1 byte   fetchWaited, or fetchDidNotWait when a wait was
//	                   asked for and the relay answered at once instead
//	                   (too many waiting, or shutting down)
//	then, for each mailbox with new packets, in the order asked:
//	  id      16 bytes
//	  marker  8 bytes  to ask with next time
//	  count   2 bytes
//	  count × 4 bytes length, the packet
//
// An unknown mailbox and an empty one give the same: nothing. At most
// maxFetchResponse bytes; if there is more, the answer stops between two
// packets and the app asks again.
const (
	fetchVersion      = 1
	maxFetchWait      = 25 // seconds
	maxFetchMailboxes = 256
	fetchHeaderLen    = 1 + 1 + 2 + 8
	fetchItemLen      = mailboxIDLen + 8
	maxFetchBody      = fetchHeaderLen + maxFetchMailboxes*fetchItemLen
	maxFetchResponse  = 8 << 20 // 8 MiB

	fetchDidNotWait = 0
	fetchWaited     = 1

	// maxFetchPacketsPerMailbox is what the two bytes of the count hold.
	maxFetchPacketsPerMailbox = 1<<16 - 1

	defaultMaxWaiting          = 2000
	defaultMaxWaitingPerClient = 50
)

type fetchItem struct {
	id    mailboxID
	after uint64
}

type fetchResult struct {
	id      mailboxID
	cursor  uint64
	packets [][]byte
}

// waiter is one held request. wake has room for one signal, so a put never
// blocks on it.
type waiter struct {
	wake chan struct{}
}

func newWaiter() *waiter { return &waiter{wake: make(chan struct{}, 1)} }

// waitRoom counts the held requests, in total and per client. A client's
// entry is there only while it has a request held, and is deleted with the
// last one: no address is kept after the connection.
type waitRoom struct {
	max, maxPerClient int

	mu      sync.Mutex
	total   int
	clients map[netip.Prefix]int
	closed  bool
	closing chan struct{}
}

func newWaitRoom(max, maxPerClient int) *waitRoom {
	return &waitRoom{
		max:          max,
		maxPerClient: maxPerClient,
		clients:      make(map[netip.Prefix]int),
		closing:      make(chan struct{}),
	}
}

// enter takes a place, or reports that there is none (or that the relay is
// shutting down).
func (w *waitRoom) enter(key netip.Prefix) bool {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.closed || w.total >= w.max || w.clients[key] >= w.maxPerClient {
		return false
	}
	w.total++
	w.clients[key]++
	return true
}

func (w *waitRoom) leave(key netip.Prefix) {
	w.mu.Lock()
	defer w.mu.Unlock()
	w.total--
	if w.clients[key] <= 1 {
		delete(w.clients, key)
	} else {
		w.clients[key]--
	}
}

// close wakes every held request, and lets no new one wait: the shutdown
// waits a shorter time than a request may be held.
func (w *waitRoom) close() {
	w.mu.Lock()
	defer w.mu.Unlock()
	if !w.closed {
		w.closed = true
		close(w.closing)
	}
}

func (w *waitRoom) size() (total, clients int) {
	w.mu.Lock()
	defer w.mu.Unlock()
	return w.total, len(w.clients)
}

var errBadFetch = errors.New("invalid fetch request")

// parseFetch reads a request body. instance is the one the markers belong
// to.
func parseFetch(body []byte) (wait int, instance uint64, items []fetchItem, err error) {
	if len(body) < fetchHeaderLen || body[0] != fetchVersion {
		return 0, 0, nil, errBadFetch
	}
	wait = int(body[1])
	count := int(binary.BigEndian.Uint16(body[2:4]))
	instance = binary.BigEndian.Uint64(body[4:12])
	if wait > maxFetchWait || count < 1 || count > maxFetchMailboxes ||
		len(body) != fetchHeaderLen+count*fetchItemLen {
		return 0, 0, nil, errBadFetch
	}
	items = make([]fetchItem, count)
	seen := make(map[mailboxID]struct{}, count)
	for i := range items {
		b := body[fetchHeaderLen+i*fetchItemLen:]
		copy(items[i].id[:], b[:mailboxIDLen])
		items[i].after = binary.BigEndian.Uint64(b[mailboxIDLen:fetchItemLen])
		// The same mailbox twice would give its packets twice.
		if _, twice := seen[items[i].id]; twice {
			return 0, 0, nil, errBadFetch
		}
		seen[items[i].id] = struct{}{}
	}
	return wait, instance, items, nil
}

func (r *relay) handleFetch(w http.ResponseWriter, req *http.Request) {
	// Counted once against the limit per client, when it comes: not again
	// for the time it is held.
	if !r.allow(w, req) {
		return
	}
	if req.ContentLength > maxFetchBody {
		r.stats.rejectedFetch.Add(1)
		writeError(w, http.StatusRequestEntityTooLarge, "request too large")
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, req.Body, maxFetchBody))
	if err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			r.stats.rejectedFetch.Add(1)
			writeError(w, http.StatusRequestEntityTooLarge, "request too large")
			return
		}
		r.stats.readErrors.Add(1)
		writeError(w, http.StatusBadRequest, "could not read request")
		return
	}
	wait, instance, items, err := parseFetch(body)
	if err != nil {
		r.stats.rejectedFetch.Add(1)
		writeError(w, http.StatusBadRequest, "invalid fetch request")
		return
	}
	if instance != binary.BigEndian.Uint64(r.instance[:]) {
		for i := range items {
			items[i].after = 0
		}
	}

	waited := byte(fetchWaited)
	var held *waiter
	leave := func() {}
	if wait > 0 {
		key := clientKey(r.ips.clientAddr(req))
		if r.waiting.enter(key) {
			leave = sync.OnceFunc(func() { r.waiting.leave(key) })
			defer leave()
			held = newWaiter()
		} else {
			// Not 429: behind a shared address that would shut everyone
			// out. The app pauses when the answer is empty.
			waited = fetchDidNotWait
			r.stats.waitRefused.Add(1)
		}
	}

	// With held, the look and the registration are one step in the store:
	// a packet that comes in between is not missed.
	results := r.store.fetch(items, r.cfg.now(), maxFetchResponse-fetchResponseHeaderLen, held)
	if len(results) == 0 && held != nil {
		r.stats.held.Add(1)
		gone := r.hold(req, items, held, wait, &waited)
		if gone {
			// The app went away (pause): nobody to answer.
			return
		}
		results = r.store.fetch(items, r.cfg.now(), maxFetchResponse-fetchResponseHeaderLen, nil)
	}
	// The wait is over: a client that reads the answer slowly does not keep
	// a place, and its address, for as long as that takes.
	leave()
	r.writeFetch(w, waited, results)
}

// hold waits until a packet comes to one of the mailboxes, the time is up
// or the relay shuts down (then waited is set to fetchDidNotWait). True if
// the app went away meanwhile. However it ends, the registration in the
// store is taken away.
func (r *relay) hold(req *http.Request, items []fetchItem, held *waiter, wait int, waited *byte) (gone bool) {
	defer r.store.forget(items, held)
	timer := time.NewTimer(time.Duration(wait) * r.cfg.waitUnit)
	defer timer.Stop()
	select {
	case <-held.wake:
	case <-timer.C:
	case <-r.waiting.closing:
		*waited = fetchDidNotWait
	case <-req.Context().Done():
		return true
	}
	return false
}

const fetchResponseHeaderLen = 8 + 1

func (r *relay) writeFetch(w http.ResponseWriter, waited byte, results []fetchResult) {
	size := fetchResponseHeaderLen
	for _, res := range results {
		size += mailboxIDLen + 8 + 2
		for _, p := range res.packets {
			size += 4 + len(p)
		}
	}
	h := w.Header()
	noStore(w)
	h.Set("Content-Type", "application/octet-stream")
	h.Set("Content-Length", strconv.Itoa(size))
	w.WriteHeader(http.StatusOK)

	out := newSlowWriter(w, r.cfg.writeStall, r.cfg.maxWriteTime)
	write := func(b []byte) bool {
		if _, err := out.Write(b); err != nil {
			r.stats.writeErrors.Add(1)
			return false
		}
		return true
	}
	var head [fetchResponseHeaderLen]byte
	copy(head[:8], r.instance[:])
	head[8] = waited
	if !write(head[:]) {
		return
	}
	var box [mailboxIDLen + 8 + 2]byte
	var prefix [4]byte
	for _, res := range results {
		copy(box[:mailboxIDLen], res.id[:])
		binary.BigEndian.PutUint64(box[mailboxIDLen:], res.cursor)
		binary.BigEndian.PutUint16(box[mailboxIDLen+8:], uint16(len(res.packets)))
		if !write(box[:]) {
			return
		}
		for _, p := range res.packets {
			binary.BigEndian.PutUint32(prefix[:], uint32(len(p)))
			if !write(prefix[:]) || !write(p) {
				return
			}
		}
	}
	r.stats.fetchedMany.Add(1)
}
