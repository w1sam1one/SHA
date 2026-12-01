package main

import (
	"errors"
	"sync"
	"time"
)

// Bytes counted against the memory caps on top of the packet itself: an
// estimate of the slice header, expiry time and map entry.
const (
	packetOverhead  = 64
	mailboxOverhead = 128
)

var (
	errMailboxFull = errors.New("mailbox full")
	errStoreFull   = errors.New("store full")
)

type mailboxID [mailboxIDLen]byte

type storedPacket struct {
	data    []byte // never modified after it is stored
	expires time.Time
	cursor  uint64 // its marker (0016, F25a): larger than every earlier one
}

type mailbox struct {
	packets []storedPacket // arrival order, so also expiry order
	bytes   int64          // packet bytes + packetOverhead each
}

type storeLimits struct {
	ttl                  time.Duration
	maxPacketsPerMailbox int
	maxMailboxBytes      int64
	maxTotalBytes        int64
}

// store keeps packets in RAM only. Nothing is ever written to disk.
type store struct {
	limits storeLimits

	mu        sync.Mutex
	mailboxes map[mailboxID]*mailbox
	total     int64 // bytes counted against limits.maxTotalBytes
	packets   int

	// Markers (0016, F25a): microseconds since start, and always larger
	// than the last one given in the whole store. A time, not a count, so
	// that a marker does not show how much traffic the relay has.
	start      time.Time
	lastCursor uint64

	// Held requests (0016, F25b), by the mailboxes they ask for. A mailbox
	// is here only while a request is held for it.
	waiters map[mailboxID][]*waiter
}

func newStore(limits storeLimits, start time.Time) *store {
	return &store{
		limits:    limits,
		mailboxes: make(map[mailboxID]*mailbox),
		start:     start,
		waiters:   make(map[mailboxID][]*waiter),
	}
}

// nextCursorLocked gives the marker for a packet arriving at now.
func (s *store) nextCursorLocked(now time.Time) uint64 {
	c := uint64(0)
	if d := now.Sub(s.start); d > 0 {
		c = uint64(d.Microseconds())
	}
	if c <= s.lastCursor {
		c = s.lastCursor + 1
	}
	s.lastCursor = c
	return c
}

// put stores data in the mailbox. When a cap is reached the new packet is
// rejected and the stored ones are kept: dropping old packets instead would
// lose messages without anyone noticing, while a rejected send can be retried.
func (s *store) put(id mailboxID, data []byte, now time.Time) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	mb := s.mailboxes[id]
	if mb != nil {
		s.expireLocked(id, mb, now)
		mb = s.mailboxes[id]
	}
	cost := int64(len(data)) + packetOverhead
	newMailbox := int64(0)
	if mb == nil {
		newMailbox = mailboxOverhead
	}
	count, used := 0, int64(0)
	if mb != nil {
		count, used = len(mb.packets), mb.bytes
	}
	if count >= s.limits.maxPacketsPerMailbox || used+cost > s.limits.maxMailboxBytes {
		return errMailboxFull
	}
	if s.total+cost+newMailbox > s.limits.maxTotalBytes {
		return errStoreFull
	}
	if mb == nil {
		mb = &mailbox{}
		s.mailboxes[id] = mb
	}
	// A copy of exactly the packet's length. The caller's slice comes from
	// io.ReadAll, whose buffer starts at 512 bytes and grows in steps, so a
	// one-byte packet would otherwise hold on to about 570 bytes while
	// counting as 65 (helhetsgranskningen 2026-11). The caps above are only
	// worth something if what is kept is what is counted.
	packet := make([]byte, len(data))
	copy(packet, data)
	mb.packets = append(mb.packets, storedPacket{
		data:    packet,
		expires: now.Add(s.limits.ttl),
		cursor:  s.nextCursorLocked(now),
	})
	mb.bytes += cost
	s.total += cost + newMailbox
	s.packets++
	// Wake the requests held for this mailbox. Never blocks: one signal is
	// enough, and a waiter that already has one keeps it.
	for _, w := range s.waiters[id] {
		select {
		case w.wake <- struct{}{}:
		default:
		}
	}
	return nil
}

// fetch returns, for each item in order, the mailbox's packets after its
// marker, until budget bytes (4 + the packet, each, and 26 per mailbox) are
// used: then it stops between two packets, and the marker returned for that
// mailbox is the last packet's that fits. Mailboxes with nothing new are
// left out. If nothing at all is new and held is not nil, held is
// registered for every mailbox asked for, in the same step, so that a
// packet put right after wakes it.
func (s *store) fetch(items []fetchItem, now time.Time, budget int, held *waiter) []fetchResult {
	s.mu.Lock()
	defer s.mu.Unlock()

	var out []fetchResult
	for _, item := range items {
		mb := s.mailboxes[item.id]
		if mb == nil {
			continue
		}
		s.expireLocked(item.id, mb, now)
		if s.mailboxes[item.id] == nil {
			continue
		}
		first := len(mb.packets)
		for first > 0 && mb.packets[first-1].cursor > item.after {
			first--
		}
		if first == len(mb.packets) {
			continue
		}
		budget -= fetchResultHeaderLen
		res := fetchResult{id: item.id}
		for _, p := range mb.packets[first:] {
			if budget < 4+len(p.data) {
				budget = -1
				break
			}
			budget -= 4 + len(p.data)
			res.packets = append(res.packets, p.data)
			res.cursor = p.cursor
		}
		if len(res.packets) > 0 {
			out = append(out, res)
		}
		if budget < 0 {
			break
		}
	}
	if len(out) == 0 && held != nil {
		for _, item := range items {
			s.waiters[item.id] = append(s.waiters[item.id], held)
		}
	}
	return out
}

// forget takes held out of the mailboxes it was registered for.
func (s *store) forget(items []fetchItem, held *waiter) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, item := range items {
		ws := s.waiters[item.id]
		for i, w := range ws {
			if w == held {
				ws[i] = ws[len(ws)-1]
				ws[len(ws)-1] = nil
				ws = ws[:len(ws)-1]
				break
			}
		}
		if len(ws) == 0 {
			delete(s.waiters, item.id)
		} else {
			s.waiters[item.id] = ws
		}
	}
}

const fetchResultHeaderLen = mailboxIDLen + 8 + 2

// get returns the mailbox's packets after the marker after, in arrival
// order, and the marker to ask with next time: the last packet's, or after
// itself when there is none. They are not removed: they expire after the
// TTL. An unknown mailbox and an empty one both give nil and after.
func (s *store) get(id mailboxID, now time.Time, after uint64) ([][]byte, uint64) {
	s.mu.Lock()
	defer s.mu.Unlock()

	mb := s.mailboxes[id]
	if mb == nil {
		return nil, after
	}
	s.expireLocked(id, mb, now)
	if s.mailboxes[id] == nil {
		return nil, after
	}
	// Markers grow in arrival order, so the new packets are at the end.
	first := len(mb.packets)
	for first > 0 && mb.packets[first-1].cursor > after {
		first--
	}
	if first == len(mb.packets) {
		return nil, after
	}
	out := make([][]byte, 0, len(mb.packets)-first)
	for _, p := range mb.packets[first:] {
		out = append(out, p.data)
	}
	return out, mb.packets[len(mb.packets)-1].cursor
}

// sweep removes every expired packet and empty mailbox. Returns how many
// packets were removed.
func (s *store) sweep(now time.Time) int {
	s.mu.Lock()
	defer s.mu.Unlock()

	removed := 0
	for id, mb := range s.mailboxes {
		removed += s.expireLocked(id, mb, now)
	}
	return removed
}

// expireLocked drops the mailbox's expired packets and deletes it when
// empty. Returns the number of packets dropped.
func (s *store) expireLocked(id mailboxID, mb *mailbox, now time.Time) int {
	n := 0
	for n < len(mb.packets) && !now.Before(mb.packets[n].expires) {
		cost := int64(len(mb.packets[n].data)) + packetOverhead
		mb.bytes -= cost
		s.total -= cost
		n++
	}
	if n > 0 {
		// Shift and clear so the dropped packets can be garbage collected.
		kept := copy(mb.packets, mb.packets[n:])
		clear(mb.packets[kept:])
		mb.packets = mb.packets[:kept]
		s.packets -= n
	}
	if len(mb.packets) == 0 {
		delete(s.mailboxes, id)
		s.total -= mailboxOverhead
	}
	return n
}

type storeStats struct {
	mailboxes int
	packets   int
	bytes     int64
}

func (s *store) stats() storeStats {
	s.mu.Lock()
	defer s.mu.Unlock()
	return storeStats{mailboxes: len(s.mailboxes), packets: s.packets, bytes: s.total}
}
