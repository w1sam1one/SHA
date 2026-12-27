package main

import "time"

// Sizes taken from the app's packet formats: version 3 (0004 §4 and §5),
// and version 4, which puts an outer lock around the same Olm message
// (0029). Keep in sync with:
//
//	lib/crypto/src/packet_v4.dart        PacketV4.maxPacketSize = 65740
//	                                     (version 3's largest + 28)
//	lib/crypto/src/olm_wire_format.dart  PacketV3.mailboxIdLength = 16,
//	                                     headerLength = 1 (version) +
//	                                     16 (mailbox id) + 1 (Olm type),
//	                                     maxPacketSize = 65712
//	lib/crypto/src/olm_padding.dart      OlmPadding.buckets.last = 65536
const (
	// mailboxIDLen is the mailbox id length in bytes; in URLs it is hex,
	// mailboxIDLen*2 characters.
	mailboxIDLen = 16

	// olmMaxNormal is the largest normal Olm message (type 1, Olm version
	// 1): ciphertext 65536 (the padded text of 65535 bytes plus one byte of
	// PKCS7) + 45 + a chain index of up to 3 bytes + 3 bytes for the length
	// of the ciphertext.
	olmMaxNormal = 65536 + 45 + 3 + 3

	// olmMaxPreKey is the largest pre-key message (type 0): the normal
	// message + 104 + 3 bytes for its length.
	olmMaxPreKey = olmMaxNormal + 104 + 3

	// outerLock is what packet format 4 adds around the Olm type and the
	// Olm message (0029): the AES-GCM nonce (12) and tag (16).
	outerLock = 12 + 16

	// maxPacketSize is the largest packet the app can produce: header
	// (1 + 16 + 1) + the largest Olm message = 65712 bytes in format 3,
	// and 28 more in format 4 = 65740 bytes. The size of a packet depends
	// on the bucket, the Olm type and the chain index (0004 §4), but the
	// relay does not look at the packet beyond its length.
	maxPacketSize = 1 + mailboxIDLen + 1 + olmMaxPreKey + outerLock
)

// Defaults. See relay/README.md for why each value was chosen.
const (
	// The app's fetch window covers packetTTL: inboxMailboxes asks for
	// today's, yesterday's and the day before's mailbox, so a packet dropped
	// at any time of day D is still fetched until it expires on day D + 2
	// (lib/features/chat/messaging_service.dart).
	packetTTL = 48 * time.Hour

	defaultMaxPacketsPerMailbox = 1000
	defaultMaxMailboxBytes      = 8 << 20   // 8 MiB
	defaultMaxTotalBytes        = 512 << 20 // 512 MiB

	defaultRateLimit  = 120 // requests per client per rateWindow
	rateWindow        = time.Minute
	janitorInterval   = 30 * time.Second
	countersInterval  = 15 * time.Minute
	shutdownTimeout   = 10 * time.Second
	readHeaderTimeout = 5 * time.Second
	readTimeout       = 90 * time.Second // the largest packet at 1 kB/s, 66 s, with some room
	writeTimeout      = 2 * time.Minute  // until an answer starts; then see slowWriter
	writeStall        = 60 * time.Second // for each packet of an answer
	maxWriteTime      = 10 * time.Minute // for a whole answer
	idleTimeout       = 60 * time.Second
	maxHeaderBytes    = 8 << 10 // 8 KiB

	// What the kernel may hold of an answer on its way to one client (Linux
	// doubles it). Left to itself it grows to several MB, and wakes a
	// blocked write only when about a third of that has gone: on a slow
	// line that took longer than writeStall, so a client that kept reading
	// was dropped as one that took nothing (review of #174). It also
	// bounds the memory that slow clients cost.
	writeBuffer = 128 << 10
)
