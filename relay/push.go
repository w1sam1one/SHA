package main

import (
	"encoding/binary"
	"errors"
	"io"
	"net/http"
	"net/url"
	"strings"
	"sync"
	"time"
)

// Push (0024, F35): an empty signal to the phone through the owner's own
// ntfy server, only for those who turn notifications on in the app. Off
// unless the relay is started with -push-base.
//
// The phone, while SHA is open, registers its incoming mailboxes for today
// and the next 3 days together with its push address (endpoint), which the
// ntfy app on the phone gave it. The list is in RAM only. When a packet
// comes to one of those mailboxes the relay sends an empty POST to the
// endpoint's topic on the ntfy server on this machine (-push-local, always
// a loopback address), at most one per endpoint and pushMinGap. The signal
// carries no mailbox id, no count and no time.
//
// POST /v2/push/register, all integers big-endian:
//
//	version   1 byte   pushVersion
//	length    2 bytes  of the endpoint, 1–maxEndpointLen
//	endpoint  UTF-8    must start with -push-base
//	count     2 bytes  mailboxes, 1–maxPushMailboxes
//	count ×   16 bytes mailbox id, 1 byte days ahead (0 = today, up to
//	                   maxPushDaysAhead)
//
// Answer 200 with accepted (2 bytes) and refused (2 bytes): a mailbox is
// refused when it already has maxEndpointsPerMailbox other endpoints, or
// the relay holds maxPushEntries. A registration never replaces another
// endpoint's. 403 if the endpoint is not on this relay's push server.
//
// POST /v2/push/unregister: version, length and endpoint as above. The
// endpoint is forgotten for every mailbox. 204 whether it was known or not.
const (
	pushVersion            = 1
	maxEndpointLen         = 1000 // UnifiedPush AND_3, "Endpoint"
	maxPushMailboxes       = 512
	maxPushDaysAhead       = 3 // 0024, the owner's answer 4
	maxEndpointsPerMailbox = 4 // 0024, "Vem som får anmäla"
	maxBoxesPerEndpoint    = 512
	defaultMaxPushEntries  = 20000
	pushMinGap             = time.Minute // 0024: at most one signal a minute
	pushKeepAfterDay       = 48 * time.Hour
	pushItemLen            = mailboxIDLen + 1
	maxPushBody            = 1 + 2 + maxEndpointLen + 2 + maxPushMailboxes*pushItemLen
	pushSendTimeout        = 10 * time.Second
	maxPushSending         = 8
	defaultPushLocal       = "http://127.0.0.1:2586"
	minTopicLen            = 12
	maxTopicLen            = 64 // ntfy's own limit, "up" included
)

type pushConfig struct {
	base       string // public base of the ntfy server, "https://…/"; "" = off
	local      string // where the relay reaches the same server, loopback only
	token      string // bearer token for ntfy; "" = none
	minGap     time.Duration
	maxEntries int
}

// parsePushConfig checks the flags. base must be https and end in "/";
// local must be http on a loopback address, so the relay never calls out.
func parsePushConfig(base, local, token string) (pushConfig, error) {
	cfg := pushConfig{base: base, local: strings.TrimSuffix(local, "/"), token: token,
		minGap: pushMinGap, maxEntries: defaultMaxPushEntries}
	if base == "" {
		return pushConfig{}, nil
	}
	b, err := url.Parse(base)
	if err != nil || b.Scheme != "https" || b.Host == "" || !strings.HasSuffix(base, "/") ||
		b.RawQuery != "" || b.Fragment != "" || b.User != nil {
		return pushConfig{}, errors.New("config: -push-base must be https://host/ and end in /")
	}
	l, err := url.Parse(cfg.local)
	if err != nil || l.Scheme != "http" || (l.Path != "" && l.Path != "/") || l.User != nil {
		return pushConfig{}, errors.New("config: -push-local must be http://127.0.0.1:port")
	}
	switch l.Hostname() {
	case "127.0.0.1", "::1", "localhost":
	default:
		return pushConfig{}, errors.New("config: -push-local must be a loopback address")
	}
	if strings.ContainsAny(token, "\r\n") {
		return pushConfig{}, errors.New("config: the push token must be one line")
	}
	return cfg, nil
}

// topicOf gives the ntfy topic of an endpoint on this relay's push server:
// base + "up" + 12–62 letters, digits, - or _, and optionally "?up=1"
// (ntfy's UnifiedPush addresses). ok is false for anything else.
func (c pushConfig) topicOf(endpoint string) (topic string, ok bool) {
	rest, found := strings.CutPrefix(endpoint, c.base)
	if !found {
		return "", false
	}
	rest = strings.TrimSuffix(rest, "?up=1")
	if !strings.HasPrefix(rest, "up") || len(rest) < 2+minTopicLen || len(rest) > maxTopicLen {
		return "", false
	}
	for _, ch := range rest {
		if !(ch >= 'a' && ch <= 'z' || ch >= 'A' && ch <= 'Z' || ch >= '0' && ch <= '9' || ch == '-' || ch == '_') {
			return "", false
		}
	}
	return rest, true
}

type pushEndpoint struct {
	topic   string
	boxes   map[mailboxID]time.Time // when each is forgotten
	last    time.Time               // last signal
	pending bool                    // a signal waits for minGap to pass
}

// pushRegistry holds who wants a signal for which mailbox, in RAM only.
type pushRegistry struct {
	cfg   pushConfig
	now   func() time.Time
	send  func(topic string) // in its own goroutine
	after func(d time.Duration, f func())

	mu      sync.Mutex
	byBox   map[mailboxID][]*pushEndpoint
	byTopic map[string]*pushEndpoint
	entries int // mailbox–endpoint pairs
}

func newPushRegistry(cfg pushConfig, now func() time.Time, send func(string)) *pushRegistry {
	return &pushRegistry{
		cfg: cfg, now: now, send: send,
		after:   func(d time.Duration, f func()) { time.AfterFunc(d, f) },
		byBox:   make(map[mailboxID][]*pushEndpoint),
		byTopic: make(map[string]*pushEndpoint),
	}
}

type pushItem struct {
	id   mailboxID
	days int
}

// register adds topic to each mailbox, or moves its forget time later.
func (p *pushRegistry) register(topic string, items []pushItem) (accepted, refused int) {
	now := p.now()
	p.mu.Lock()
	defer p.mu.Unlock()
	ep := p.byTopic[topic]
	if ep == nil {
		ep = &pushEndpoint{topic: topic, boxes: make(map[mailboxID]time.Time)}
	}
	for _, it := range items {
		// The mailbox's day ends at most days+1 days from now; it is kept
		// 48 hours longer, while packets dropped in it may still be there.
		until := now.Add(time.Duration(it.days+1)*24*time.Hour + pushKeepAfterDay)
		if old, ok := ep.boxes[it.id]; ok {
			if until.After(old) {
				ep.boxes[it.id] = until
			}
			accepted++
			continue
		}
		if len(p.byBox[it.id]) >= maxEndpointsPerMailbox || p.entries >= p.cfg.maxEntries ||
			len(ep.boxes) >= maxBoxesPerEndpoint {
			refused++
			continue
		}
		ep.boxes[it.id] = until
		p.byBox[it.id] = append(p.byBox[it.id], ep)
		p.entries++
		accepted++
	}
	if len(ep.boxes) > 0 {
		p.byTopic[topic] = ep
	}
	return accepted, refused
}

// unregister forgets topic for every mailbox.
func (p *pushRegistry) unregister(topic string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	ep := p.byTopic[topic]
	if ep == nil {
		return
	}
	for id := range ep.boxes {
		p.dropLocked(id, ep)
	}
	delete(p.byTopic, topic)
}

func (p *pushRegistry) dropLocked(id mailboxID, ep *pushEndpoint) {
	delete(ep.boxes, id)
	eps := p.byBox[id]
	for i, e := range eps {
		if e == ep {
			eps[i] = eps[len(eps)-1]
			eps[len(eps)-1] = nil
			eps = eps[:len(eps)-1]
			p.entries--
			break
		}
	}
	if len(eps) == 0 {
		delete(p.byBox, id)
	} else {
		p.byBox[id] = eps
	}
}

// notify signals every endpoint registered for id: at once, or when minGap
// has passed since its last signal. Signals in between become one.
func (p *pushRegistry) notify(id mailboxID) {
	now := p.now()
	p.mu.Lock()
	defer p.mu.Unlock()
	for _, ep := range p.byBox[id] {
		if until := ep.boxes[id]; !now.Before(until) {
			continue
		}
		if ep.pending {
			continue
		}
		wait := ep.last.Add(p.cfg.minGap).Sub(now)
		if ep.last.IsZero() || wait <= 0 {
			ep.last = now
			go p.send(ep.topic)
			continue
		}
		ep.pending = true
		p.after(wait, func() {
			p.mu.Lock()
			ep.pending = false
			ep.last = p.now()
			live := p.byTopic[ep.topic] == ep
			p.mu.Unlock()
			if live {
				p.send(ep.topic)
			}
		})
	}
}

// sweep forgets mailboxes whose time is up, and endpoints with none left.
func (p *pushRegistry) sweep() {
	now := p.now()
	p.mu.Lock()
	defer p.mu.Unlock()
	for topic, ep := range p.byTopic {
		for id, until := range ep.boxes {
			if !now.Before(until) {
				p.dropLocked(id, ep)
			}
		}
		if len(ep.boxes) == 0 {
			delete(p.byTopic, topic)
		}
	}
}

func (p *pushRegistry) size() (endpoints, entries int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	return len(p.byTopic), p.entries
}

// pushSender posts the empty signal to the local ntfy server. It never uses
// a proxy from the environment, and never logs the topic.
type pushSender struct {
	cfg    pushConfig
	client *http.Client
	slots  chan struct{}
	stats  *counters
}

func newPushSender(cfg pushConfig, stats *counters) *pushSender {
	tr := &http.Transport{Proxy: nil, MaxIdleConns: 4, IdleConnTimeout: 30 * time.Second}
	return &pushSender{
		cfg: cfg,
		// Never follow a redirect: the relay calls nothing but -push-local.
		client: &http.Client{Transport: tr, Timeout: pushSendTimeout,
			CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }},
		slots: make(chan struct{}, maxPushSending),
		stats: stats,
	}
}

func (s *pushSender) send(topic string) {
	select {
	case s.slots <- struct{}{}:
	default:
		s.stats.pushDropped.Add(1)
		return
	}
	defer func() { <-s.slots }()
	req, err := http.NewRequest(http.MethodPost, s.cfg.local+"/"+topic, http.NoBody)
	if err != nil {
		s.stats.pushErrors.Add(1)
		return
	}
	// ntfy: keep nothing in its cache and send nothing on to Firebase.
	req.Header.Set("Cache", "no")
	req.Header.Set("Firebase", "no")
	if s.cfg.token != "" {
		req.Header.Set("Authorization", "Bearer "+s.cfg.token)
	}
	res, err := s.client.Do(req)
	if err != nil {
		s.stats.pushErrors.Add(1)
		return
	}
	io.Copy(io.Discard, io.LimitReader(res.Body, 4096))
	res.Body.Close()
	if res.StatusCode/100 != 2 {
		s.stats.pushErrors.Add(1)
		return
	}
	s.stats.pushSent.Add(1)
}

// readPushEndpoint reads version, length and endpoint from the front of b.
func readPushEndpoint(b []byte) (endpoint string, rest []byte, ok bool) {
	if len(b) < 3 || b[0] != pushVersion {
		return "", nil, false
	}
	n := int(binary.BigEndian.Uint16(b[1:3]))
	if n < 1 || n > maxEndpointLen || len(b) < 3+n {
		return "", nil, false
	}
	return string(b[3 : 3+n]), b[3+n:], true
}

func parsePushItems(b []byte) ([]pushItem, bool) {
	if len(b) < 2 {
		return nil, false
	}
	n := int(binary.BigEndian.Uint16(b[:2]))
	b = b[2:]
	if n < 1 || n > maxPushMailboxes || len(b) != n*pushItemLen {
		return nil, false
	}
	items := make([]pushItem, n)
	for i := range items {
		copy(items[i].id[:], b[:mailboxIDLen])
		days := int(b[mailboxIDLen])
		if days > maxPushDaysAhead {
			return nil, false
		}
		items[i].days = days
		b = b[pushItemLen:]
	}
	return items, true
}

// readPushBody reads at most maxPushBody bytes; false (after answering)
// when it could not.
func (r *relay) readPushBody(w http.ResponseWriter, req *http.Request) ([]byte, bool) {
	if req.ContentLength > maxPushBody {
		r.stats.pushRejected.Add(1)
		writeError(w, http.StatusRequestEntityTooLarge, "body too large")
		return nil, false
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, req.Body, maxPushBody))
	if err != nil {
		var tooLarge *http.MaxBytesError
		if errors.As(err, &tooLarge) {
			r.stats.pushRejected.Add(1)
			writeError(w, http.StatusRequestEntityTooLarge, "body too large")
			return nil, false
		}
		r.stats.readErrors.Add(1)
		writeError(w, http.StatusBadRequest, "could not read body")
		return nil, false
	}
	return body, true
}

// pushTopic reads the endpoint and checks it is on this relay's push
// server; false (after answering) when not.
func (r *relay) pushTopic(w http.ResponseWriter, body []byte) (string, []byte, bool) {
	endpoint, rest, ok := readPushEndpoint(body)
	if !ok {
		r.stats.pushRejected.Add(1)
		writeError(w, http.StatusBadRequest, "invalid push request")
		return "", nil, false
	}
	topic, ok := r.cfg.push.topicOf(endpoint)
	if !ok {
		r.stats.pushRejected.Add(1)
		writeError(w, http.StatusForbidden, "push endpoint not on this server")
		return "", nil, false
	}
	return topic, rest, true
}

func (r *relay) handlePushRegister(w http.ResponseWriter, req *http.Request) {
	if !r.allow(w, req) {
		return
	}
	body, ok := r.readPushBody(w, req)
	if !ok {
		return
	}
	topic, rest, ok := r.pushTopic(w, body)
	if !ok {
		return
	}
	items, ok := parsePushItems(rest)
	if !ok {
		r.stats.pushRejected.Add(1)
		writeError(w, http.StatusBadRequest, "invalid push request")
		return
	}
	accepted, refused := r.push.register(topic, items)
	r.stats.pushRegistered.Add(1)
	var out [4]byte
	binary.BigEndian.PutUint16(out[:2], uint16(accepted))
	binary.BigEndian.PutUint16(out[2:], uint16(refused))
	noStore(w)
	w.Header().Set("Content-Type", "application/octet-stream")
	w.WriteHeader(http.StatusOK)
	w.Write(out[:])
}

func (r *relay) handlePushUnregister(w http.ResponseWriter, req *http.Request) {
	if !r.allow(w, req) {
		return
	}
	body, ok := r.readPushBody(w, req)
	if !ok {
		return
	}
	topic, rest, ok := r.pushTopic(w, body)
	if !ok {
		return
	}
	if len(rest) != 0 {
		r.stats.pushRejected.Add(1)
		writeError(w, http.StatusBadRequest, "invalid push request")
		return
	}
	r.push.unregister(topic)
	r.stats.pushUnregistered.Add(1)
	noStore(w)
	w.WriteHeader(http.StatusNoContent)
}

// handlePushOff answers 404 when push is off, after reading the body: a
// server that closes the connection with the body unread can reset it, and
// the app would then see "no answer" instead of "no push here".
func handlePushOff(w http.ResponseWriter, req *http.Request) {
	_, _ = io.Copy(io.Discard, http.MaxBytesReader(w, req.Body, maxPushBody))
	http.NotFound(w, req)
}
