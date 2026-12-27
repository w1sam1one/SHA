import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_vodozemac/flutter_vodozemac.dart' as fv;
import 'package:vodozemac/vodozemac.dart';

import 'entropy.dart';
import 'hashing.dart';
import 'key_vault.dart';
import 'meeting_code_text.dart';
import 'meeting_key.dart';
import 'olm_padding.dart';
import 'olm_service.dart';
import 'packet_v4.dart';
import 'types.dart';
import 'wipe.dart';
import 'wire_format.dart';

/// Default [OlmService] (P3 in docs/ROADMAP.md).
///
/// - **One vault entry** ([stateName]) holds everything: the account pickle,
///   the session pickles per contact with their numbers, the hashes of
///   handled packets, the outbox, the received messages not yet shown and
///   the failure counters (0005 (A)). Every change is one [KeyVault.write],
///   so it is saved completely or not at all.
/// - **The pickle key** is 32 bytes from [MixedEntropy] in its own entry
///   ([pickleKeyName], 0004 §6). Pickles are encrypted by vodozemac with it,
///   and the vault entry is encrypted again by the Keystore.
/// - **Every attempt starts from the saved pickle** (0004 §6): an account or
///   session is unpickled for one attempt and thrown away if it fails, so a
///   failed decrypt cannot change what is saved.
/// - **The library's error text is never kept.** It can contain keys
///   (0003, R4). Failures become an [OlmReceiveFailure] or a fixed
///   [CryptoException].
///
/// OGRANSKAT (0004 §6). See [OlmService].
final class ShaOlmService implements OlmService {
  ShaOlmService({
    required this._vault,
    required this._entropy,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String stateName = 'olm.state.v1';
  static const String pickleKeyName = 'olm.pickle-key.v1';

  /// Hashes of handled packets are kept this long. The relay keeps a packet
  /// for 48 hours (`relay/limits.go`); the margin covers a wrong clock.
  static const Duration keepHashes = Duration(hours: 72);

  /// Shown one-time keys that no session has used are removed after this
  /// long (0004 §8 (a)); the owner may choose another number of days.
  static const Duration keepUnusedOneTimeKeys = Duration(days: 30);

  /// How long the relay keeps a packet (`relay/limits.go`, `packetTTL`).
  static const Duration relayKeepsPackets = Duration(hours: 48);

  /// For a clock that is wrong, ours or the contact's (0009, the owner's
  /// decision 2026-11-18).
  static const Duration clockMargin = Duration(hours: 24);

  /// Messages per history entry (0010 (B)). A full entry is left as it is
  /// and a new one is started, so a write stays small.
  static const int historyEntrySize = 100;

  /// How many vault names the state keeps reserved for large messages
  /// and files (0017).
  static const int spareEntries = maxAtOnce + 1;

  /// The most messages [encryptAll] takes: the pieces of the largest file
  /// (0017, (M1)). One more name is kept spare for the file itself.
  static const int maxAtOnce = 20;

  /// A received text of this many characters or more is kept in a vault
  /// entry of its own, not in the state (0017). A text this long is always
  /// in the largest packet size; a shorter one in other alphabets can be
  /// there too, and stays in the state.
  static const int largeText = 16384;

  /// Conditions 4 and 5 of rule (iv) in 0009, in milliseconds.
  static final int _oldAfter = (relayKeepsPackets + clockMargin).inMilliseconds;

  final KeyVault _vault;
  final MixedEntropy _entropy;
  final DateTime Function() _clock;
  final Sha256Hasher _hasher = Sha256Hasher();
  final Random _ids = Random.secure();
  final MeetingKey _meeting = MeetingKey();
  final PacketV4 _v4 = PacketV4();

  /// 0029, "Bekräftelsen": the confirmation packet is sent again this often
  /// while it is needed.
  static const Duration confirmAgainAfter = Duration(hours: 24);

  /// Scanned codes waiting for the user's answer (0029). Only in memory:
  /// a closed sheet or a restart leaves nothing behind.
  final Map<String, _Pending> _pending = {};

  /// 0029, rules 1 and 2: how long a shown code is paired with a first
  /// scanned code, and how long a bound code is shown again as a reply.
  static const Duration meetingWindow = Duration(minutes: 10);

  /// 0029, rules 3 and 6: how long a free code can be answered, and when
  /// it is erased.
  static const Duration keepFreeCodes = Duration(minutes: 30);

  /// 0029, rule 6: a bound code of a meeting that never was confirmed.
  static const Duration keepBoundCodes = Duration(days: 30);

  /// The state as last saved, or null if it must be read again.
  _State? _saved;
  Uint8List? _pickleKey;
  Future<void> _tail = Future.value();

  /// What the entries of large messages hold, by vault name, so that the
  /// outbox and the inbox are not decrypted again at every reading.
  final Map<String, _Large> _large = {};

  /// True once nothing is left under the spare names (see [_reserved]).
  bool _spareClean = false;

  /// Runs [action] after every earlier call has finished, so two calls never
  /// work on the same state.
  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action());
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Runs [action] (the vault's reset) with no call in progress, then
  /// forgets everything held in memory. Used by `resetIdentity()`.
  Future<void> discardAfter(Future<void> Function() action) =>
      _serial(() async {
        try {
          await action();
        } finally {
          _forget();
        }
      });

  void _forget() {
    for (final p in _pending.values) {
      p.secret.destroy();
    }
    _pending.clear();
    _saved = null;
    _large.clear();
    _oldestIn.clear();
    _spareClean = false;
    final key = _pickleKey;
    if (key != null) wipe(key);
    _pickleKey = null;
  }

  @override
  Future<Uint8List?> identityKey() => _serial(() async {
    final state = await _load();
    return state == null ? null : base64.decode(state.identityKey);
  });

  @override
  Future<Uint8List> ensureAccount() => _serial(() async {
    final state = await _load();
    if (state != null) return base64.decode(state.identityKey);
    return _createAccount();
  });

  @override
  Future<Uint8List> createAccount() => _serial(_createAccount);

  Future<Uint8List> _createAccount() async {
    await _init();
    if (await _load() != null) {
      throw const CryptoException('An Olm account already exists');
    }
    final key = await _loadOrMakePickleKey();
    final account = Account();
    final state = _State(
      account: account.toPickleEncrypted(key),
      identityKey: base64.encode(account.curve25519Key.toBytes()),
    );
    await _save(state);
    return base64.decode(state.identityKey);
  }

  @override
  Future<OlmContactBundle> publishBundle() => _serial(() async {
    final (state, key) = await _require();
    final next = state.copy();
    final oneTimeKey = _newOneTimeKey(next, key);
    // Save before the key is shown (0004 §6): a shown key must survive.
    await _save(next);
    return OlmContactBundle(
      identityKey: base64.decode(state.identityKey),
      oneTimeKey: oneTimeKey,
    );
  });

  /// Makes a one-time key in [next] (not saved yet), after cleaning up the
  /// shown keys nobody used.
  Uint8List _newOneTimeKey(_State next, Uint8List key) {
    _removeUnusedShownKeys(next, key, _keyCutoff());
    final account = _accountFrom(next.account, key);
    final Curve25519PublicKey oneTimeKey;
    try {
      account.generateOneTimeKeys(1);
      oneTimeKey = account.oneTimeKeys.values.single;
      account.markKeysAsPublished();
    } catch (_) {
      throw const CryptoException('Could not make a one-time key');
    }
    next
      ..account = account.toPickleEncrypted(key)
      ..shown[oneTimeKey.toBase64()] = _now();
    return oneTimeKey.toBytes();
  }

  // ---- The meeting's code and key (0029). OGRANSKAT (0029). ----

  MeetingCode _ownCode(_State state, _OwnCode code) => MeetingCode(
    identityKey: base64.decode(state.identityKey),
    oneTimeKey: base64.decode(code.oneTimeKey),
    secret: base64.decode(code.secret),
  );

  /// Rule 6: free codes are erased after 30 minutes. A bound code goes when
  /// its meeting is confirmed or replaced, when the contact is removed, and
  /// after 30 days at the latest. True if anything was removed.
  bool _cleanCodes(_State next, int now) {
    final before = next.codes.length;
    next.codes.removeWhere((c) {
      if (c.boundTo == null) {
        return now - c.made >= keepFreeCodes.inMilliseconds;
      }
      if (now - c.boundAt! >= keepBoundCodes.inMilliseconds) return true;
      final meetings = next.contacts[c.peer]?.meetings ?? const <_Meeting>[];
      return !meetings.any((m) => m.code == c.oneTimeKey && !m.confirmed);
    });
    return next.codes.length != before;
  }

  @override
  Future<OlmShownMeetingCode> showMeetingCode({bool fresh = false}) =>
      _serial(() async {
        final (state, key) = await _require();
        final next = state.copy();
        final now = _now();
        final cleaned = _cleanCodes(next, now);
        if (!fresh) {
          // Rule 1: the latest code bound by scanning a first code, while
          // the other person may not have it yet.
          final replies =
              next.codes
                  .where(
                    (c) =>
                        c.boundBy == _OwnCode.byScan &&
                        now - c.boundAt! < meetingWindow.inMilliseconds,
                  )
                  .toList()
                ..sort((a, b) => b.boundAt!.compareTo(a.boundAt!));
          if (replies.isNotEmpty) {
            final reply = replies.first;
            if (cleaned) await _save(next);
            final own = _ownCode(next, reply);
            try {
              return OlmShownMeetingCode(
                text: MeetingCodeText(
                  code: own,
                  replyMark: _unhex(reply.boundTo!)
                      .sublist(0, MeetingKey.replyMarkLength),
                ).text,
                isReply: true,
                verificationCode: reply.digits,
              );
            } finally {
              own.destroy();
            }
          }
        }
        final oneTimeKey = _newOneTimeKey(next, key);
        final secret = await _entropy.bytes(
          MeetingCode.secretLength,
          purpose: 'meeting-secret',
        );
        final code = _OwnCode(
          oneTimeKey: _b64(oneTimeKey),
          secret: _b64(secret),
          made: now,
        );
        wipe(secret);
        next.codes.add(code);
        // Save before the code is shown (0029): a shown code must survive.
        await _save(next);
        final own = _ownCode(next, code);
        try {
          return OlmShownMeetingCode(
            text: MeetingCodeText(
              code: own,
              replyMark: Uint8List(MeetingKey.replyMarkLength),
            ).text,
            isReply: false,
          );
        } finally {
          own.destroy();
        }
      });

  @override
  Future<OlmPendingMeeting> scanMeetingCode(String text, {String? sentText}) =>
      _serial(() async {
        final MeetingCodeText scanned;
        try {
          scanned = MeetingCodeText.parse(text);
        } on CryptoException {
          throw const OlmMeetingException(OlmMeetingProblem.damaged);
        }
        MeetingCodeText? sent;
        try {
          if (sentText != null) {
            try {
              sent = MeetingCodeText.parse(sentText);
            } on CryptoException {
              throw const OlmMeetingException(OlmMeetingProblem.damaged);
            }
          }
          return await _pair(scanned, sent);
        } finally {
          scanned.code.destroy();
          sent?.code.destroy();
        }
      });

  /// Rules 2 to 5 of 0029 for a parsed code. The caller wipes the codes.
  Future<OlmPendingMeeting> _pair(
    MeetingCodeText scanned,
    MeetingCodeText? sent,
  ) async {
    final (state, key) = await _require();
    final peerKey = _b64(scanned.code.identityKey);
    if (peerKey == state.identityKey) {
      throw const OlmMeetingException(OlmMeetingProblem.ownCode);
    }
    final now = _now();
    final peerDigest = _hex(await _meeting.replyDigest(scanned.code));
    final free = state.codes.where((c) => c.boundTo == null).toList()
      ..sort((a, b) => b.made.compareTo(a.made));
    _OwnCode? own;
    var by = _OwnCode.byScan;
    if (sent != null) {
      // Rule 5: the code that was sent in the same exchange.
      final sentKey = _b64(sent.code.oneTimeKey);
      for (final c in state.codes) {
        if (c.oneTimeKey == sentKey &&
            (c.boundTo == null || c.boundTo == peerDigest)) {
          own = c;
        }
      }
      if (own == null) {
        throw const OlmMeetingException(OlmMeetingProblem.notThisMeeting);
      }
      by = _OwnCode.byNfc;
    } else {
      final mark = _hex(scanned.replyMark);
      Future<bool> answered(_OwnCode c) async {
        final code = _ownCode(state, c);
        try {
          return _hex(await _meeting.replyMark(code)) == mark;
        } finally {
          code.destroy();
        }
      }

      // A code already bound to exactly this code is used again. A
      // reply must still carry that code's mark (rule 3): the other
      // phone may have paired its code with another of ours.
      for (final c in state.codes) {
        if (c.boundTo == peerDigest && (scanned.isFirst || await answered(c))) {
          own = c;
        }
      }
      if (own != null) {
        by = scanned.isFirst ? own.boundBy! : _OwnCode.byReply;
      } else if (scanned.isFirst) {
        // Rule 2: the own code shown last, if it is fresh enough.
        if (free.isNotEmpty &&
            now - free.first.made < meetingWindow.inMilliseconds) {
          own = free.first;
        }
      } else {
        // Rule 3: the mark must be that of one of the own free codes.
        for (final c in free) {
          if (now - c.made >= keepFreeCodes.inMilliseconds) continue;
          if (await answered(c)) own = c;
        }
        if (own == null) {
          throw const OlmMeetingException(OlmMeetingProblem.notThisMeeting);
        }
        by = _OwnCode.byReply;
      }
    }
    var isNew = false;
    if (own == null) {
      // Rule 2, no fresh code of our own: a new one for this scan. Only
      // its one-time key is saved now; the code itself when the user
      // accepts.
      final next = state.copy();
      _cleanCodes(next, now);
      final oneTimeKey = _newOneTimeKey(next, key);
      final secret = await _entropy.bytes(
        MeetingCode.secretLength,
        purpose: 'meeting-secret',
      );
      own = _OwnCode(
        oneTimeKey: _b64(oneTimeKey),
        secret: _b64(secret),
        made: now,
      );
      wipe(secret);
      await _save(next);
      isNew = true;
    }
    final ownCode = _ownCode(state, own);
    try {
      final digits = await _meeting.verificationCode(ownCode, scanned.code);
      final secret = await _meeting.combine(ownCode, scanned.code);
      final id = _newId();
      // One open question per person: an older one for the same
      // identity key is dropped, so two sheets cannot both be accepted.
      _pending.removeWhere((_, p) {
        if (_b64(p.peer.identityKey) != peerKey) return false;
        p.secret.destroy();
        return true;
      });
      _pending[id] = _Pending(
        peer: OlmContactBundle(
          identityKey: scanned.code.identityKey,
          oneTimeKey: scanned.code.oneTimeKey,
        ),
        peerDigest: peerDigest,
        own: own,
        isNew: isNew,
        by: by,
        digits: digits,
        secret: secret,
      );
      return OlmPendingMeeting(
        id: id,
        identityKey: Uint8List.fromList(scanned.code.identityKey),
        verificationCode: digits,
        peerHasOurCode: by != _OwnCode.byScan,
        knownContact: state.contacts[peerKey]?.profile != null,
      );
    } finally {
      ownCode.destroy();
    }
  }

  @override
  Future<OlmContact> acceptMeeting(
    OlmPendingMeeting meeting, {
    String? name,
    required DateTime metAt,
  }) => _serial(() async {
    final pending = _pending[meeting.id];
    if (pending == null) throw const CryptoException('No such meeting');
    final (state, key) = await _require();
    final peerKey = _b64(pending.peer.identityKey);
    final next = state.copy();
    final now = _now();
    _Profile? profile;
    if (next.contacts[peerKey]?.profile == null) {
      final trimmed = name?.trim() ?? '';
      if (trimmed.isEmpty) {
        throw const CryptoException('A contact needs a name');
      }
      profile = _Profile(
        addressingKey: null,
        name: trimmed,
        metAt: metAt.toUtc().millisecondsSinceEpoch,
      );
    }
    // Rule 4: a bound code is never used with another code.
    var code = next.codes
        .where((c) => c.oneTimeKey == pending.own.oneTimeKey)
        .firstOrNull;
    if (!pending.isNew &&
        code?.boundTo == null &&
        now - pending.own.made >= keepFreeCodes.inMilliseconds) {
      // The free code became too old while the sheet was open (rule 3).
      throw const OlmMeetingException(OlmMeetingProblem.notThisMeeting);
    }
    if (code == null) {
      code = _OwnCode(
        oneTimeKey: pending.own.oneTimeKey,
        secret: pending.own.secret,
        made: pending.own.made,
      );
      next.codes.add(code);
    } else if (code.boundTo != null && code.boundTo != pending.peerDigest) {
      throw const OlmMeetingException(OlmMeetingProblem.notThisMeeting);
    }
    _startSessionIn(next, key, pending.peer, profile);
    code
      ..boundTo = pending.peerDigest
      ..boundAt ??= now
      ..boundBy = pending.by
      ..peer = peerKey
      ..digits = pending.digits;
    // What was sent and held for the replaced meeting goes out again with
    // the new key, in the same order (0029, "Bekräftelsen").
    for (final o in next.outbox) {
      if (o.peer == peerKey && o.held != null) {
        o
          ..held = null
          ..again = true;
      }
    }
    // A confirmation packet is owed after every accepted meeting, also if
    // the contact's own arrives first (0029, "Bekräftelsen").
    next.contact(peerKey)
      ..confirmSent = null
      ..confirmAgain = true;
    // A new meeting replaces one that was not confirmed (0029).
    next.contact(peerKey).meetings
      ..removeWhere((m) => !m.confirmed)
      ..add(
        _Meeting(
          ikm: _b64(pending.secret.ikm),
          transcript: _b64(pending.secret.transcript),
          ownIsLow: pending.secret.ownIsLow,
          code: code.oneTimeKey,
          at: now,
          peerScanned: pending.by != _OwnCode.byScan,
        ),
      );
    _cleanCodes(next, now);
    await _save(next);
    _pending.remove(meeting.id)?.secret.destroy();
    return (await _contactOf(peerKey, next.contacts[peerKey]!))!;
  });

  @override
  Future<void> cancelMeeting(OlmPendingMeeting meeting) => _serial(() async {
    _pending.remove(meeting.id)?.secret.destroy();
  });

  /// Cleans up shown one-time keys nobody used in time (0004 §8 (a)), and
  /// returns how many were forgotten. A key that a session already used is
  /// gone from the account, and removing it makes the library panic and
  /// leaves that account object unusable. So each removal is tried on a
  /// fresh account from the pickle, and only one that worked is kept.
  int _removeUnusedShownKeys(_State next, Uint8List key, int cutoff) {
    final expired = [...next.shown.entries.where((e) => e.value < cutoff)];
    for (final old in expired) {
      final candidate = _accountFrom(next.account, key);
      try {
        wipe(candidate.removeOneTimeKey(old.key)); // the removed private key
        next.account = candidate.toPickleEncrypted(key);
      } catch (_) {
        // Already used: nothing to remove. The object is dropped.
      }
      next.shown.remove(old.key);
    }
    return expired.length;
  }

  /// Shown keys from before this time (ms) are forgotten.
  int _keyCutoff() => _now() - keepUnusedOneTimeKeys.inMilliseconds;

  @override
  Future<void> startSession(OlmContactBundle peer) =>
      _serial(() => _startSession(peer, null));

  @override
  Future<OlmContact> addContact({
    required OlmContactBundle bundle,
    required List<int> addressingKey,
    required String name,
    required DateTime metAt,
  }) => _serial(() async {
    if (addressingKey.length != olmKeyLength) {
      throw const CryptoException('Addressing keys must be 32 bytes');
    }
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw const CryptoException('A contact needs a name');
    await _startSession(
      bundle,
      _Profile(
        addressingKey: _b64(addressingKey),
        name: trimmed,
        metAt: metAt.toUtc().millisecondsSinceEpoch,
      ),
    );
    final saved = _saved!.contacts[_b64(bundle.identityKey)]!;
    return (await _contactOf(_b64(bundle.identityKey), saved))!;
  });

  @override
  Future<List<OlmContact>> contacts() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    final out = <OlmContact>[];
    for (final e in state.contacts.entries) {
      final c = await _contactOf(e.key, e.value);
      if (c != null) out.add(c);
    }
    return out
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  });

  @override
  Future<void> checkSaved() => _serial(() async {
    final state = await _load();
    if (state == null) return;
    final (_, key) = await _require();
    _account(state, key);
    for (final contact in state.contacts.values) {
      for (final session in contact.sessions) {
        _session(session, key);
      }
    }
  });

  @override
  Future<String> verificationCode(List<int> peerIdentityKey) =>
      _serial(() async {
        final (state, _) = await _require();
        return verificationDigits(
          await _hasher.hash([
            ...utf8.encode('SHA/v2/verification-code'),
            ...sortedConcat(
              base64.decode(state.identityKey),
              _keyBytes(peerIdentityKey),
            ),
          ]),
        );
      });

  /// Starts an outbound session from [peer]'s bundle, and records [profile]
  /// when the contact is added from a scan. One one-time key gives at most
  /// one session (0006, 0004 §2): the same QR display scanned twice gives
  /// no second session.
  Future<void> _startSession(OlmContactBundle peer, _Profile? profile) async {
    final (state, key) = await _require();
    final next = state.copy();
    if (_startSessionIn(next, key, peer, profile)) await _save(next);
  }

  /// [_startSession] on [next], which the caller saves. True if [next] was
  /// changed.
  bool _startSessionIn(
    _State next,
    Uint8List key,
    OlmContactBundle peer,
    _Profile? profile,
  ) {
    final state = next;
    final peerKey = _b64(peer.identityKey);
    if (peerKey == state.identityKey) {
      throw const CryptoException('Cannot start a session with yourself');
    }
    final known = state.contacts[peerKey]?.profile;
    if (profile != null &&
        known != null &&
        known.addressingKey != profile.addressingKey) {
      // The addressing key only changes with a new identity, and then the
      // Olm key changes too. A different one here is not the same person's
      // code (0004 §3).
      throw const CryptoException(
        'The scanned code does not match the contact',
      );
    }
    if (profile != null && known == null && profile.addressingKey != null) {
      // The mailboxes come from the addressing key, so two contacts with one
      // key share mailboxes: one's packets are tried as the other's and then
      // counted as seen, and the fast mode's call is refused by the relay.
      // The key is in the QR code, so anyone who has met that contact knows
      // it (kodgranskningen 2026-12-07, fynd 1; a question for G6).
      for (final e in state.contacts.entries) {
        if (e.key != peerKey &&
            e.value.profile?.addressingKey == profile.addressingKey) {
          throw const CryptoException(
            'The addressing key belongs to another contact',
          );
        }
      }
    }
    final oneTimeKey = _b64(peer.oneTimeKey);
    if (state.contacts[peerKey]?.usedOneTimeKeys.contains(oneTimeKey) ??
        false) {
      if (profile != null && known == null) {
        next.contact(peerKey).profile = profile;
        return true;
      }
      return false;
    }
    final account = _account(state, key);
    final Session session;
    try {
      session = account.createOutboundSession(
        identityKey: Curve25519PublicKey.fromBytes(peer.identityKey),
        oneTimeKey: Curve25519PublicKey.fromBytes(peer.oneTimeKey),
      );
    } catch (_) {
      throw const CryptoException('The scanned keys are not usable');
    }
    final contact = next.contact(peerKey)
      ..usedOneTimeKeys.add(oneTimeKey)
      ..sessions.add(
        _Session(
          id: session.sessionId,
          pickle: session.toPickleEncrypted(key),
          number: next.nextNumber(),
          // Never sent on yet: counted from now (0009, condition 3).
          sent: _now(),
        ),
      );
    if (profile != null) contact.profile ??= profile;
    return true;
  }

  @override
  Future<OlmOutgoing> encrypt(
    List<int> peer,
    String text, {
    bool confirmation = false,
  }) => _serial(() async {
    final (state, key) = await _require();
    final peerKey = _peerKey(peer);
    final next = state.copy();
    final contact = next.contacts[peerKey];
    if (contact == null || contact.sessions.isEmpty) {
      throw const CryptoException('No session with this contact');
    }
    final chosen = contact.chosen;
    final session = _session(chosen, key);
    // 1. Pad (0004 §4 (A)) and encrypt in memory.
    final message = session.encrypt(OlmPadding.pad(text));
    final packet = Uint8List.fromList([
      message.messageType,
      ...base64.decode(base64.normalize(message.ciphertext)),
    ]);
    final outgoing = _Outgoing(
      id: _newId(),
      peer: peerKey,
      packet: base64.encode(packet),
      text: text,
      session: chosen.id,
      confirm: confirmation,
    );
    if (confirmation) {
      // Noted when it is written, so that a second one is not made while
      // this one waits for the server.
      contact
        ..confirmSent = _now()
        ..confirmAgain = false;
    }
    chosen.pickle = session.toPickleEncrypted(key);
    next.outbox.add(outgoing);
    // 2. Save the session and the packet in one write. Only then may the
    // packet leave the phone: an unsaved send would let the next message
    // reuse the same message key (0004 §6).
    await _save(next);
    return outgoing.toPublic();
  });

  /// OGRANSKAT (0017): the order of the writes is new.
  ///
  /// 1. Every text is encrypted in memory, in order, on the same session.
  /// 2. Each packet is written to a vault entry of its own, under a name
  ///    the saved state already lists as spare.
  /// 3. The state is saved once, with the session, the outbox and the
  ///    names. Only then may a packet leave the phone.
  ///
  /// A crash before 3 leaves the session as it was and the packets under
  /// spare names: they were never sent, are never read, and are removed
  /// or written over later. So no message key is used for two packets
  /// that leave the phone (0004 §6).
  @override
  Future<List<OlmOutgoing>> encryptAll(
    List<int> peer,
    List<String> texts, {
    OlmNewFile? file,
  }) => _serial(() async {
    if (texts.isEmpty) {
      // A file with no pieces would be kept and never sent.
      if (file != null) throw const CryptoException('A file needs pieces');
      return const [];
    }
    if (texts.length > maxAtOnce) {
      throw const CryptoException('Too many messages at once');
    }
    if (file != null) _checkFile(file.id, file.kind, file.bytes);
    final (loaded, key) = await _require();
    final state = await _reserved(loaded, texts.length + 1);
    final peerKey = _peerKey(peer);
    final next = state.copy();
    if (file != null && _fileIn(next, peerKey, file.id, true) != null) {
      throw const CryptoException('This file is already kept');
    }
    final contact = next.contacts[peerKey];
    if (contact == null || contact.sessions.isEmpty) {
      throw const CryptoException('No session with this contact');
    }
    final chosen = contact.chosen;
    final session = _session(chosen, key);
    final made = <_Outgoing>[];
    final packets = <Uint8List>[];
    for (final (i, text) in texts.indexed) {
      final message = session.encrypt(OlmPadding.pad(text));
      packets.add(
        Uint8List.fromList([
          message.messageType,
          ...base64.decode(base64.normalize(message.ciphertext)),
        ]),
      );
      made.add(
        _Outgoing(
          id: _newId(),
          peer: peerKey,
          packet: '',
          text: '',
          session: chosen.id,
          entry: state.spare[i],
          file: file?.id,
        ),
      );
    }
    chosen.pickle = session.toPickleEncrypted(key);
    for (final (i, out) in made.indexed) {
      await _writeLarge(out.entry!, _Large.packet(out.id, packets[i]));
    }
    next.spare.removeWhere((name) => made.any((o) => o.entry == name));
    next.outbox.addAll(made);
    if (file != null) {
      // The whole file, for this phone's own chat (0017): under a
      // spare name too, and listed by the same write of the state.
      final kept = _File(
        id: file.id,
        peer: peerKey,
        outgoing: true,
        kind: file.kind,
        sentAt: file.sentAt.toUtc().millisecondsSinceEpoch,
        entry: state.spare[texts.length],
      );
      await _writeFile(kept, file.bytes);
      next.spare.remove(kept.entry);
      next.files.add(kept);
    }
    await _save(next);
    return [
      for (final (i, out) in made.indexed)
        OlmOutgoing(
          id: out.id,
          peer: base64.decode(peerKey),
          // A copy: the one in memory is the outbox's own.
          packet: Uint8List.fromList(packets[i]),
          text: '',
          file: out.file,
        ),
    ];
  });

  @override
  Future<List<OlmOutgoing>> outbox() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    final out = <OlmOutgoing>[];
    final lost = <String>[];
    for (final o in state.outbox) {
      // Sent, and waiting for the meeting to be confirmed (0029).
      if (o.held != null) continue;
      final name = o.entry;
      if (name == null) {
        out.add(o.toPublic());
        continue;
      }
      // An entry that is gone or damaged: there is no packet to send, and
      // the message leaves the outbox.
      final packet = (await _readLarge(name, o.id))?.packet;
      if (packet == null) {
        lost.add(name);
        continue;
      }
      out.add(
        OlmOutgoing(
          id: o.id,
          peer: base64.decode(o.peer),
          packet: Uint8List.fromList(packet),
          text: '',
          file: o.file,
          refused: o.refused,
        ),
      );
    }
    if (lost.isEmpty) return out;
    // A file with a lost piece can never arrive whole: its other pieces
    // are not sent either ([_dropLost]).
    final gone = _withLostPieces(state, lost);
    await _dropLost(state, lost);
    return [
      for (final o in out)
        if (!gone.contains(o.id)) o,
    ];
  });

  /// The IDs of the outbox messages that are pieces of the same files as
  /// the messages whose entries ([names]) are lost.
  static Set<String> _withLostPieces(_State state, List<String> names) {
    bool lost(_Outgoing o) => names.contains(o.entry);
    return {
      for (final o in state.outbox)
        if (o.file != null &&
            state.outbox.any(
              (l) => lost(l) && l.peer == o.peer && l.file == o.file,
            ))
          o.id,
    };
  }

  static _File? _fileIn(_State state, String peer, String id, bool outgoing) =>
      state.files
          .where((f) => f.peer == peer && f.id == id && f.outgoing == outgoing)
          .firstOrNull;

  static void _checkFile(String id, String kind, Uint8List bytes) {
    if (id.isEmpty || id.length > 64 || kind.isEmpty || kind.length > 16) {
      throw const CryptoException('Not a file ID or kind');
    }
    if (bytes.isEmpty || bytes.length > OlmService.maxFileBytes) {
      throw const CryptoException('Not a file size that is kept');
    }
  }

  /// Writes the entry of [file]. Never kept in memory: a file is large,
  /// and whoever shows it reads it when needed.
  Future<void> _writeFile(_File file, Uint8List bytes) async {
    final entry = _FileEntry.encode(file, bytes);
    try {
      await _vault.write(file.entry, entry);
    } catch (_) {
      // It may have been written all the same.
      _spareClean = false;
      rethrow;
    } finally {
      wipe(entry);
    }
  }

  @override
  Future<bool> keepFile(
    List<int> peer, {
    required String id,
    required String kind,
    required DateTime sentAt,
    required Uint8List bytes,
    bool asksReceipt = false,
  }) => _serial(() async {
    _checkFile(id, kind, bytes);
    // No pickle key needed: nothing is encrypted or read with Olm.
    final loaded = await _load();
    if (loaded == null) return false;
    final peerKey = _peerKey(peer);
    if (!loaded.contacts.containsKey(peerKey)) return false;
    if (_fileIn(loaded, peerKey, id, false) != null) return false;
    final state = await _reserved(loaded, 1);
    final next = state.copy();
    final kept = _File(
      id: id,
      peer: peerKey,
      outgoing: false,
      kind: kind,
      sentAt: sentAt.toUtc().millisecondsSinceEpoch,
      entry: state.spare.first,
      asksReceipt: asksReceipt,
    );
    // The entry first, under a name the saved state lists as spare, and
    // then the state: as for a large message (0017).
    await _writeFile(kept, bytes);
    next.spare.remove(kept.entry);
    next.files.add(kept);
    await _save(next);
    return true;
  });

  @override
  Future<List<OlmFile>> files() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    return [for (final f in state.files) f.toPublic()];
  });

  @override
  Future<Uint8List?> fileBytes(
    List<int> peer,
    String id, {
    required bool outgoing,
  }) => _serial(() async {
    final state = await _load();
    if (state == null) return null;
    final file = _fileIn(state, _peerKey(peer), id, outgoing);
    if (file == null) return null;
    final Uint8List? entry;
    try {
      entry = await _vault.read(file.entry);
    } on CryptoException catch (e) {
      if (e.kind == CryptoErrorKind.corrupt) return null;
      rethrow;
    }
    if (entry == null) return null;
    try {
      return _FileEntry.decode(file, entry);
    } finally {
      wipe(entry);
    }
  });

  @override
  Future<void> markFileShown(List<int> peer, String id, {bool keep = false}) =>
      _serial(() async {
        final state = await _load();
        if (state == null) return;
        final peerKey = _peerKey(peer);
        final waiting = _fileIn(state, peerKey, id, false);
        if (waiting == null || waiting.at != null) return;
        final next = state.copy();
        final file = _fileIn(next, peerKey, id, false)!;
        if (keep) {
          file.at = _now();
          await _save(next);
          return;
        }
        next.files.remove(file);
        next.spare.add(file.entry);
        await _save(next);
        await _dropLarge([file.entry]);
      });

  /// [state], or a saved copy of it with at least [count] spare names
  /// (only a state from before F26a has too few: every save fills them
  /// up). The first call since the app started also removes what a crash
  /// may have left under the spare names.
  Future<_State> _reserved(_State state, int count) async {
    var reserved = state;
    if (reserved.spare.length < count) {
      await _save(reserved.copy());
      reserved = (await _load())!;
    }
    if (!_spareClean) {
      for (final name in reserved.spare) {
        await _vault.delete(name);
        _large.remove(name);
      }
      _spareClean = true;
    }
    return reserved;
  }

  Future<void> _writeLarge(String name, _Large large) async {
    final bytes = large.encode();
    try {
      await _vault.write(name, bytes);
    } catch (_) {
      // It may have been written all the same, and earlier ones were.
      _spareClean = false;
      rethrow;
    } finally {
      wipe(bytes);
    }
    _large[name] = large;
  }

  /// What the entry [name] holds, if it was written for the message [id].
  /// Null if it is not there or cannot be read. Any other failure, such as
  /// a locked phone, is passed on.
  Future<_Large?> _readLarge(String name, String id) async {
    final known = _large[name];
    if (known != null) return known.id == id ? known : null;
    final Uint8List? bytes;
    try {
      bytes = await _vault.read(name);
    } on CryptoException catch (e) {
      if (e.kind == CryptoErrorKind.corrupt) return null;
      rethrow;
    }
    if (bytes == null) return null;
    final _Large? large;
    try {
      large = _Large.decode(bytes);
    } finally {
      wipe(bytes);
    }
    if (large == null || large.id != id) return null;
    return _large[name] = large;
  }

  /// Removes the entries of messages the saved state no longer lists.
  /// Their names are spare again in that state, so an entry that cannot be
  /// removed now is removed or written over later.
  Future<void> _dropLarge(Iterable<String?> names) async {
    for (final name in names) {
      if (name == null) continue;
      _large.remove(name);
      try {
        await _vault.delete(name);
      } on CryptoException {
        _spareClean = false;
      }
    }
  }

  @override
  Future<void> markSent(String id, {bool keep = false}) => _serial(() async {
    // No pickle key needed: the outbox can be cleared even if it is lost.
    var state = await _load();
    if (state == null) return;
    final sent = state.outbox.where((o) => o.id == id).firstOrNull;
    final sealed = _sealedWith.remove(id);
    if (sent == null) return;
    // Sealed with a meeting that a new one has replaced since: the contact
    // cannot open it, so it stays in the outbox and goes again.
    if (sealed != null &&
        !(state.contacts[sent.peer]?.meetings.any((m) => m.code == sealed) ??
            false)) {
      return;
    }
    // A message from [encryptAll] has no text to keep. One that is sent
    // again after a new meeting was kept the first time.
    if (keep && sent.entry == null && !sent.again) {
      // In the history before it leaves the outbox (0010 (B)).
      await _keepInHistory(sent.peer, id: id, text: sent.text, outgoing: true);
      state = (await _load())!;
    }
    final next = state.copy();
    final now = _now();
    // 0029, "Bekräftelsen": to a new contact whose meeting is not
    // confirmed, what is sent stays here, to be sent again if the meeting
    // is replaced by a new one.
    final hold = _sendsOnlyOnUnconfirmed(next.contacts[sent.peer]);
    if (hold) {
      next.outbox.firstWhere((o) => o.id == id)
        ..held = now
        ..again = false
        ..text = '';
    } else {
      next.outbox.removeWhere((o) => o.id == id);
      if (sent.entry != null) next.spare.add(sent.entry!);
    }
    if (sent.confirm) {
      next.contacts[sent.peer]
        ?..confirmSent = now
        ..confirmAgain = false;
    }
    // The last piece of a file (0017): the file is history from now, or
    // goes, in the same write.
    String? gone;
    final file = sent.file == null
        ? null
        : _fileIn(next, sent.peer, sent.file!, true);
    if (file != null &&
        file.at == null &&
        !sent.again &&
        !next.outbox.any(
          (o) => o.peer == sent.peer && o.file == sent.file && o.held == null,
        )) {
      if (keep) {
        file.at = _now();
      } else {
        next.files.remove(file);
        next.spare.add(file.entry);
        gone = file.entry;
      }
    }
    // 0009 (iv), condition 3: the relay has our latest packet on the
    // session from now, so a message that made it old no longer counts. A
    // packet saved before F2 has no session: then every session with the
    // contact counts as sent on now. OGRANSKAT (0009).
    for (final s in next.contacts[sent.peer]?.sessions ?? const <_Session>[]) {
      if (sent.session == null || s.id == sent.session) {
        s
          ..sent = _now()
          ..qualified = null;
      }
    }
    final released = _releaseHeld(next, now, null);
    await _save(next);
    await _dropLarge([if (!hold) sent.entry, gone, ...released]);
  });

  // ---- Sending and receiving with the meeting's key (0029). ----

  /// Which meeting (its own code) each outbox entry was last sealed with,
  /// in memory: [markSent] must not count a packet as sent with a meeting
  /// that was replaced between the sealing and the answer.
  final Map<String, String> _sealedWith = {};

  MeetingSecret _secretOf(_Meeting m) => MeetingSecret(
    ikm: base64.decode(m.ikm),
    transcript: base64.decode(m.transcript),
    ownIsLow: m.ownIsLow,
  );

  static _Meeting? _unconfirmed(_Contact c) =>
      c.meetings.where((m) => !m.confirmed).lastOrNull;

  /// The confirmed meeting that was accepted last. The list is in the
  /// order the meetings were accepted, and at most the last one is
  /// unconfirmed, so the clock is not asked.
  static _Meeting? _newestConfirmed(_Contact c) =>
      c.meetings.where((m) => m.confirmed).lastOrNull;

  static bool _v3Open(_Contact c) =>
      c.profile?.addressingKey != null && !c.v3Closed;

  /// The meeting whose key a packet goes out with, or null for version 3
  /// (0029, "Bekräftelsen"): the confirmation packet goes with the new
  /// key, everything else with what the phone has seen work.
  static _Meeting? _sendMeeting(_Contact c, {required bool confirm}) {
    final pending = _unconfirmed(c);
    if (confirm && pending != null) return pending;
    final confirmed = _newestConfirmed(c);
    if (confirmed != null) return confirmed;
    if (_v3Open(c)) return null;
    return pending;
  }

  /// True for a new contact: nothing but an unconfirmed meeting to send on.
  static bool _sendsOnlyOnUnconfirmed(_Contact? c) =>
      c != null &&
      _unconfirmed(c) != null &&
      _newestConfirmed(c) == null &&
      !_v3Open(c);

  /// Lets go of what was sent and held for a meeting to be confirmed: for
  /// [peer] now, and for anyone after 48 hours (the relay keeps a packet
  /// no longer). Gives the vault names to remove after the state is saved.
  List<String> _releaseHeld(_State next, int now, String? peer) {
    final names = <String>[];
    next.outbox.removeWhere((o) {
      final held = o.held;
      if (held == null) return false;
      if (o.peer != peer && now - held < relayKeepsPackets.inMilliseconds) {
        return false;
      }
      if (o.entry != null) {
        next.spare.add(o.entry!);
        names.add(o.entry!);
      }
      return true;
    });
    return names;
  }

  @override
  Future<Uint8List?> sealForRelay(OlmOutgoing out, {required DateTime now}) =>
      _serial(() async {
        final state = await _load();
        if (state == null) return null;
        final saved = state.outbox.where((o) => o.id == out.id).firstOrNull;
        final contact = state.contacts[_peerKey(out.peer)];
        if (saved == null || contact == null) return null;
        final meeting = _sendMeeting(contact, confirm: saved.confirm);
        if (meeting == null) return null;
        _sealedWith[saved.id] = meeting.code;
        final secret = _secretOf(meeting);
        final keys = await _meeting.keys(secret);
        try {
          final mailbox = await _meeting.mailboxId(
            keys.sendMailboxKey,
            WireFormat.epochOf(now),
          );
          return await _v4.seal(keys.sendKey, mailbox, out.packet);
        } finally {
          keys.destroy();
          secret.destroy();
        }
      });

  @override
  Future<List<({Uint8List mailbox, int age})>> meetingMailboxes(
    List<int> peer, {
    required DateTime now,
  }) => _serial(() async {
    final state = await _load();
    final contact = state?.contacts[_peerKey(peer)];
    if (contact == null) return const [];
    final today = WireFormat.epochOf(now);
    final out = <({Uint8List mailbox, int age})>[];
    for (final m in contact.meetings) {
      final secret = _secretOf(m);
      final keys = await _meeting.keys(secret);
      try {
        for (var age = 0; age < 3; age++) {
          out.add((
            mailbox: await _meeting.mailboxId(
              keys.receiveMailboxKey,
              today - age,
            ),
            age: age,
          ));
        }
      } finally {
        keys.destroy();
        secret.destroy();
      }
    }
    return out;
  });

  @override
  Future<OlmOpened?> openFromRelay(
    List<int> peer,
    Uint8List fetchedFrom,
    Uint8List packet,
  ) => _serial(() async {
    final state = await _load();
    final peerKey = _peerKey(peer);
    final contact = state?.contacts[peerKey];
    if (state == null || contact == null) return null;
    for (var i = contact.meetings.length - 1; i >= 0; i--) {
      final secret = _secretOf(contact.meetings[i]);
      final keys = await _meeting.keys(secret);
      final Uint8List olmPacket;
      try {
        olmPacket = await _v4.open(keys.receiveKey, fetchedFrom, packet);
      } on CryptoException {
        continue;
      } finally {
        keys.destroy();
        secret.destroy();
      }
      final next = state.copy();
      final c = next.contacts[peerKey]!;
      final m = c.meetings[i];
      final now = _now();
      var changed = false;
      var released = const <String>[];
      if (!m.confirmed) {
        // The meeting is confirmed: this phone has seen its key work.
        m
          ..confirmed = true
          ..confirmedAt = now;
        // What the contact had before is closed only after it is seen to
        // have switched to this key.
        c.switchedAt = null;
        released = _releaseHeld(next, now, peerKey);
        _cleanCodes(next, now);
        changed = true;
      }
      final newest = identical(_newestConfirmed(c), m);
      if (!newest && !c.confirmAgain) {
        // The contact still sends with an older key.
        c.confirmAgain = true;
        changed = true;
      }
      if (changed) {
        await _save(next);
        await _dropLarge(released);
      }
      return OlmOpened(olmPacket: olmPacket, newest: newest);
    }
    return null;
  });

  @override
  Future<void> contactHasSwitched(List<int> peer) => _serial(() async {
    final state = await _load();
    final peerKey = _peerKey(peer);
    final contact = state?.contacts[peerKey];
    if (state == null || contact == null || contact.switchedAt != null) return;
    final newest = _newestConfirmed(contact);
    if (newest == null) return;
    final hasOld =
        _v3Open(contact) ||
        contact.meetings.any((m) => m.confirmed && !identical(m, newest));
    if (!hasOld) return;
    final next = state.copy();
    next.contacts[peerKey]!.switchedAt = _now();
    await _save(next);
  });

  @override
  Future<void> contactUsedOldLock(List<int> peer) => _serial(() async {
    final state = await _load();
    final peerKey = _peerKey(peer);
    final contact = state?.contacts[peerKey];
    if (state == null ||
        contact == null ||
        contact.confirmAgain ||
        _newestConfirmed(contact) == null) {
      return;
    }
    final next = state.copy();
    next.contacts[peerKey]!.confirmAgain = true;
    await _save(next);
  });

  @override
  Future<bool> closeOldLocks(List<int> peer, {required DateTime fetchedAt}) =>
      _serial(() async {
        final state = await _load();
        final peerKey = _peerKey(peer);
        final contact = state?.contacts[peerKey];
        final switched = contact?.switchedAt;
        if (state == null || contact == null || switched == null) {
          return false;
        }
        if (fetchedAt.toUtc().millisecondsSinceEpoch - switched <
            relayKeepsPackets.inMilliseconds) {
          return false;
        }
        final next = state.copy();
        final c = next.contacts[peerKey]!;
        final newest = _newestConfirmed(c);
        if (newest == null) return false;
        final before = c.meetings.length;
        c.meetings.removeWhere((m) => m.confirmed && !identical(m, newest));
        final closesV3 = _v3Open(c);
        if (c.meetings.length == before && !closesV3) return false;
        c
          ..v3Closed = true
          ..switchedAt = null
          ..confirmAgain = false;
        await _save(next);
        return true;
      });

  @override
  Future<OlmReceiveResult> receive(
    List<int> peer,
    Uint8List packet, {
    DateTime? Function(String text)? writtenAt,
    bool onlySaved = false,
  }) => _serial(() async {
    final (loaded, key) = await _require();
    if (onlySaved && !loaded.contacts.containsKey(_peerKey(peer))) {
      throw const CryptoException('No such contact');
    }
    // A name for the message, should it be a large one (see [_keep]).
    final state = await _reserved(loaded, 1);
    final peerKey = _peerKey(peer);
    final hash = _hex(await _hasher.hash(packet));

    // 1. Skip packets already handled: the relay hands out the same
    // packet on every fetch for 48 hours (0004 §6).
    if (state.seen.containsKey(hash)) {
      return const OlmReceiveResult.failed(OlmReceiveFailure.duplicate);
    }
    final next = state.copy()..seen[hash] = _now();

    final type = packet.isEmpty ? -1 : packet[0];
    if (packet.length < 2 || (type != 0 && type != 1)) {
      next.contact(peerKey).malformed++;
      await _save(next);
      return const OlmReceiveResult.failed(OlmReceiveFailure.malformed);
    }
    final ciphertext = base64
        .encode(Uint8List.sublistView(packet, 1))
        .replaceAll('=', '');

    // 2. Decrypt in memory: the saved sessions first, newest number
    // first, each from its saved pickle (0004 §6).
    final contact = next.contact(peerKey);
    var failure = OlmReceiveFailure.unreadable;
    for (final saved in contact.byNumber) {
      final session = _session(saved, key);
      final String text;
      try {
        text = OlmPadding.unpad(
          session.decrypt(messageType: type, ciphertext: ciphertext),
        );
      } catch (e) {
        // Classify only; the text itself is dropped here.
        final kind = _classify(e);
        if (type == 1 && kind != OlmReceiveFailure.unreadable) {
          failure = kind;
        }
        continue;
      }
      saved
        ..pickle = session.toPickleEncrypted(key)
        ..number = next.nextNumber();
      _markOld(contact, saved.id, _timeOf(text, writtenAt));
      return _keep(next, peerKey, hash, text);
    }

    // A first message no saved session could read: try a new inbound
    // session, checked against the contact's identity key (0004 §6).
    if (type == 0) {
      final account = _account(state, key);
      ({Session session, String plaintext})? inbound;
      try {
        inbound = account.createInboundSession(
          theirIdentityKey: Curve25519PublicKey.fromBytes(
            base64.decode(peerKey),
          ),
          preKeyMessageBase64: ciphertext,
        );
      } catch (_) {
        // Whatever the error, the account in memory is dropped: the
        // binding can fail after the one-time key was removed (0004 §6).
        // A type 0 message is always "unreadable" (0004 §10).
        inbound = null;
      }
      if (inbound != null) {
        next.account = account.toPickleEncrypted(key);
        final text = OlmPadding.unpad(inbound.plaintext);
        final id = inbound.session.sessionId;
        contact.sessions.add(
          _Session(
            id: id,
            pickle: inbound.session.toPickleEncrypted(key),
            number: next.nextNumber(),
            // Never sent on: counted from now (0009, condition 3).
            sent: _now(),
          ),
        );
        _markOld(contact, id, _timeOf(text, writtenAt));
        // Outside the try: a failed save must reach the caller as an
        // error, never turn into "unreadable".
        return _keep(next, peerKey, hash, text);
      }
      failure = OlmReceiveFailure.unreadable;
    }

    // No message: save the hash and the counter together (0005, item 8).
    switch (failure) {
      case OlmReceiveFailure.tooLate:
        contact.tooLate++;
      case OlmReceiveFailure.gapTooBig:
        contact.gapTooBig++;
      default:
        contact.unreadable++;
    }
    await _save(next);
    return OlmReceiveResult.failed(failure);
  });

  /// When the contact wrote [text], by the contact's clock, or null. The
  /// app's function reads it; if that fails, the time is unknown, which
  /// only keeps sessions longer.
  static DateTime? _timeOf(
    String text,
    DateTime? Function(String text)? writtenAt,
  ) {
    try {
      return writtenAt?.call(text);
    } catch (_) {
      return null;
    }
  }

  /// 0009 (iv), condition 4: the contact wrote a message on [readOn] at
  /// [writtenAt] (the contact's clock). Each other session where that is
  /// more than 48 h at the relay and 24 h for clocks after our latest packet
  /// is old from now on our clock, unless it already was: only the first
  /// such message counts (condition 5). [_removeOld] removes it later.
  /// OGRANSKAT (0009).
  void _markOld(_Contact contact, String readOn, DateTime? writtenAt) {
    if (writtenAt == null) return;
    final at = writtenAt.millisecondsSinceEpoch;
    for (final s in contact.sessions) {
      if (s.id == readOn || s.qualified != null) continue;
      final sent = s.sent;
      if (sent != null && at > sent + _oldAfter) s.qualified = _now();
    }
  }

  /// Rule (iv) in 0009: removes every session that all of this holds for,
  /// and returns how many.
  ///
  /// 1. It is not the one we send on (the highest number, 0006 (b)).
  /// 2. Nothing in the outbox is encrypted on it. A packet saved before F2
  ///    has no session, and then keeps every session with its contact.
  /// 3. and 4. A message from the contact made it old ([_markOld]), and
  ///    nothing was sent on it after that ([markSent] clears the mark).
  /// 5. It has been old for 48 h + 24 h on our clock: everything the
  ///    contact sent on it before has been fetched or has left the relay.
  ///
  /// OGRANSKAT (0009).
  int _removeOld(_State next) {
    final now = _now();
    var removed = 0;
    for (final MapEntry(key: peer, value: contact) in next.contacts.entries) {
      if (contact.sessions.length < 2) continue;
      final chosen = contact.chosen;
      final waiting = {
        for (final o in next.outbox)
          if (o.peer == peer) o.session,
      };
      contact.sessions.removeWhere((s) {
        final since = s.qualified;
        final old =
            !identical(s, chosen) &&
            !waiting.contains(s.id) &&
            !waiting.contains(null) &&
            since != null &&
            now - since >= _oldAfter;
        if (old) removed++;
        return old;
      });
    }
    return removed;
  }

  /// 3. Saves the session, the account, the message and the hash in one
  /// write; 4. only then is the message returned to be shown (0004 §6).
  Future<OlmReceiveResult> _keep(
    _State next,
    String peerKey,
    String hash,
    String text,
  ) async {
    if (text.length < largeText) {
      final incoming = _Incoming(
        id: hash,
        peer: peerKey,
        text: text,
        at: _now(),
      );
      next.inbox.add(incoming);
      await _save(next);
      return OlmReceiveResult.message(incoming.toPublic(text));
    }
    // A large text (a piece of a file, 0017) goes into a vault entry of
    // its own first, under a name the saved state lists as spare, and the
    // state is saved after. A crash in between leaves the session and the
    // hashes as they were, so the packet is read again from the relay, and
    // the entry is removed or written over. OGRANSKAT (0017).
    final name = next.spare.removeAt(0);
    await _writeLarge(name, _Large.text(hash, text));
    final incoming = _Incoming(
      id: hash,
      peer: peerKey,
      text: '',
      at: _now(),
      entry: name,
    );
    next.inbox.add(incoming);
    await _save(next);
    return OlmReceiveResult.message(incoming.toPublic(text));
  }

  @override
  Future<void> markRefused(String id) => _serial(() async {
    final state = await _load();
    final one = state?.outbox.where((o) => o.id == id).firstOrNull;
    if (state == null || one == null) return;
    final file = one.file;
    final next = state.copy();
    for (final o in next.outbox) {
      if (o.id == id ||
          (file != null && o.file == file && o.peer == one.peer)) {
        o.refused = true;
      }
    }
    await _save(next);
  });

  /// OGRANSKAT (G15). The packets are dropped unsent. The sessions are left
  /// as they are: their chains have moved past the packets, and what 0009
  /// keeps about the latest packet sent on each (`sent`, `qualified`) only
  /// changes when the relay has taken a packet.
  @override
  Future<List<String>> clearOutbox() => _serial(() async {
    // No pickle key needed, as for [markSent].
    final state = await _load();
    if (state == null || state.outbox.isEmpty) return const [];
    final ids = [for (final o in state.outbox) o.id];
    final names = [
      for (final o in state.outbox) ?o.entry,
      // The files whose pieces these were (0017).
      for (final f in state.files)
        if (f.outgoing && f.at == null) f.entry,
    ];
    await _save(
      state.copy()
        ..outbox.clear()
        ..files.removeWhere((f) => f.outgoing && f.at == null)
        ..spare.addAll(names),
    );
    await _dropLarge(names);
    return ids;
  });

  /// OGRANSKAT (G15), as [clearOutbox].
  @override
  Future<List<String>> removeFromOutbox(String id) => _serial(() async {
    final state = await _load();
    final one = state?.outbox.where((o) => o.id == id).firstOrNull;
    if (state == null || one == null) return const [];
    final file = one.file;
    bool goes(_Outgoing o) =>
        o.id == id || (file != null && o.file == file && o.peer == one.peer);
    bool fileGoes(_File f) =>
        file != null &&
        f.outgoing &&
        f.at == null &&
        f.id == file &&
        f.peer == one.peer;
    final names = [
      for (final o in state.outbox)
        if (goes(o)) ?o.entry,
      for (final f in state.files)
        if (fileGoes(f)) f.entry,
    ];
    final ids = [
      for (final o in state.outbox)
        if (goes(o)) o.id,
    ];
    await _save(
      state.copy()
        ..outbox.removeWhere(goes)
        ..files.removeWhere(fileGoes)
        ..spare.addAll(names),
    );
    await _dropLarge(names);
    return ids;
  });

  /// OGRANSKAT (G15). The history's vault entries are deleted first and
  /// the state saved after, as in [_pruneHistory]: a crash leaves at most
  /// a name the state still lists, never an entry it does not, and the
  /// contact is then still there to be removed again. Everything else goes
  /// in the one write of the state. The handled packets' hashes stay their
  /// 72 hours (they do not say whose they were), and so do the one-time
  /// keys of ours that the contact was shown. What is removed may stay on
  /// the flash memory, as for the history (0004 §7).
  @override
  Future<void> removeContact(List<int> peer, {Map<String, String>? settings}) =>
      _serial(() async {
        final state = await _load();
        if (state == null) return;
        final peerKey = _peerKey(peer);
        final next = state.copy();
        for (final ref in next.history[peerKey] ?? const <_HistoryRef>[]) {
          await _vault.delete(ref.name);
        }
        next.history.remove(peerKey);
        // What the contact said about itself (0015) goes the same way.
        final profile = next.profiles.remove(peerKey);
        if (profile != null) await _vault.delete(profile);
        next.contacts.remove(peerKey);
        next.codes.removeWhere((c) => c.peer == peerKey);
        // Large messages (0017): their names are spare again in the same
        // write, and the entries are removed after it.
        final names = [
          for (final o in next.outbox)
            if (o.peer == peerKey) ?o.entry,
          for (final m in next.inbox)
            if (m.peer == peerKey) ?m.entry,
          for (final f in next.files)
            if (f.peer == peerKey) f.entry,
        ];
        next.spare.addAll(names);
        next.files.removeWhere((f) => f.peer == peerKey);
        next.outbox.removeWhere((o) => o.peer == peerKey);
        next.inbox.removeWhere((m) => m.peer == peerKey);
        if (settings != null) {
          next.settings
            ..clear()
            ..addAll(settings);
        }
        await _save(next);
        await _dropLarge(names);
      });

  @override
  Future<List<OlmIncoming>> inbox() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    final out = <OlmIncoming>[];
    final lost = <String>[];
    for (final m in state.inbox) {
      final text = await _textOf(m);
      // An entry that is gone or damaged: there is nothing to show, and
      // the message leaves the inbox.
      if (text != null) {
        out.add(m.toPublic(text));
      } else {
        lost.add(m.entry!);
      }
    }
    await _dropLost(state, lost);
    return out;
  });

  /// Takes the large messages whose entries ([names]) cannot be read, now
  /// or later, off the outbox and the inbox, so that they do not stay in
  /// the state for good. A locked phone never ends here: that is an error
  /// before this. OGRANSKAT (0017).
  Future<void> _dropLost(_State state, List<String> names) async {
    if (names.isEmpty) return;
    // A file with a lost piece can never arrive whole: its other pieces
    // and the file itself go too.
    final pieces = _withLostPieces(state, names);
    final spoiled = [
      for (final f in state.files)
        if (f.outgoing &&
            state.outbox.any(
              (o) =>
                  pieces.contains(o.id) && o.peer == f.peer && o.file == f.id,
            ))
          f,
    ];
    final all = {
      ...names,
      for (final o in state.outbox)
        if (pieces.contains(o.id)) ?o.entry,
      for (final f in spoiled) f.entry,
    }.toList();
    final next = state.copy()
      ..outbox.removeWhere(
        (o) => names.contains(o.entry) || pieces.contains(o.id),
      )
      ..inbox.removeWhere((m) => names.contains(m.entry))
      ..files.removeWhere((f) => spoiled.any((s) => s.entry == f.entry))
      ..spare.addAll(all);
    try {
      await _save(next);
    } on CryptoException {
      // Reading must not fail because of this: the next reading tries
      // again.
      return;
    }
    await _dropLarge(all);
  }

  Future<String?> _textOf(_Incoming m) async {
    final name = m.entry;
    if (name == null) return m.text;
    return (await _readLarge(name, m.id))?.text;
  }

  @override
  Future<void> markShown(String id, {bool keep = false}) => _serial(() async {
    var state = await _load();
    if (state == null) return;
    final shown = state.inbox.where((m) => m.id == id).firstOrNull;
    if (shown == null) return;
    if (keep) {
      // In the history before it leaves the inbox (0010 (B)). A large
      // text whose entry is gone has nothing to keep.
      final text = await _textOf(shown);
      if (text != null) {
        await _keepInHistory(shown.peer, id: id, text: text, outgoing: false);
        state = (await _load())!;
      }
    }
    final next = state.copy()..inbox.removeWhere((m) => m.id == id);
    if (shown.entry != null) next.spare.add(shown.entry!);
    await _save(next);
    await _dropLarge([shown.entry]);
  });

  @override
  Future<List<OlmHistoryItem>> history() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    final out = <OlmHistoryItem>[];
    for (final MapEntry(key: peer, value: refs) in state.history.entries) {
      for (final ref in refs) {
        for (final i in await _readEntry(ref.name) ?? const <_HistoryItem>[]) {
          out.add(
            OlmHistoryItem(
              id: i.id,
              peer: base64.decode(peer),
              text: i.text,
              outgoing: i.outgoing,
              at: DateTime.fromMillisecondsSinceEpoch(i.at, isUtc: true),
              read: i.read,
            ),
          );
        }
      }
    }
    return out;
  });

  /// Only a flag is written (0031): the entries that hold one of the
  /// messages are written whole again, as when the history is pruned, and
  /// the state only if a file changed. A crash between the two leaves some
  /// of them unmarked, never one marked that was not named.
  @override
  Future<void> markRead(
    List<int> peer, {
    List<String> messages = const [],
    List<String> files = const [],
  }) => _serial(() async {
    final state = await _load();
    if (state == null) return;
    final peerKey = _peerKey(peer);
    if (messages.isNotEmpty) {
      final wanted = messages.toSet();
      for (final ref in state.history[peerKey] ?? const <_HistoryRef>[]) {
        final items = await _readEntry(ref.name);
        if (items == null) continue;
        var changed = false;
        for (final i in items) {
          if (i.outgoing && !i.read && wanted.contains(i.id)) {
            i.read = true;
            changed = true;
          }
        }
        if (!changed) continue;
        final bytes = _encodeEntry(items);
        try {
          await _vault.write(ref.name, bytes);
        } finally {
          wipe(bytes);
        }
      }
    }
    if (files.isEmpty) return;
    final next = state.copy();
    var changed = false;
    for (final id in files.toSet()) {
      final file = _fileIn(next, peerKey, id, true);
      // Not one whose pieces still wait to be sent: it cannot be read.
      if (file == null || file.read || file.at == null) continue;
      file.read = true;
      changed = true;
    }
    if (changed) await _save(next);
  });

  @override
  Future<void> pruneHistory(DateTime olderThan) =>
      _serial(() => _pruneHistory(olderThan.millisecondsSinceEpoch));

  @override
  Future<void> clearHistory() => _serial(() => _pruneHistory(null));

  /// Keeps one message in the history (0010 (B)), in two writes and in this
  /// order:
  ///
  /// 1. the state, with a new entry's random name reserved, or the newest
  ///    time of the entry moved forward. So the state never knows less than
  ///    the entries hold: no entry is left that the state does not list, and
  ///    pruning never removes a message too early;
  /// 2. the entry itself, written whole.
  ///
  /// The caller takes the message off the inbox or the outbox only after
  /// this, so a crash cannot lose it. A message already in the entry, or in
  /// the one before it, kept before a crash, is not kept again.
  ///
  /// OGRANSKAT (0004 §7): the history shares the vault's key (0010 (B)).
  Future<void> _keepInHistory(
    String peer, {
    required String id,
    required String text,
    required bool outgoing,
  }) async {
    final state = (await _load())!;
    final now = _now();
    final refs = state.history[peer] ?? const <_HistoryRef>[];
    final last = refs.isEmpty ? null : refs.last;
    final items = last == null ? null : await _readEntry(last.name);
    if (items != null && items.any((i) => i.id == id)) return;
    // A retry after a crash can come after a full entry was written and a
    // new one started for the next message (review of #46).
    if (refs.length > 1) {
      final before = await _readEntry(refs[refs.length - 2].name);
      if (before != null && before.any((i) => i.id == id)) return;
    }
    final next = state.copy();
    final nextRefs = next.history.putIfAbsent(peer, () => []);
    final _HistoryRef ref;
    final List<_HistoryItem> kept;
    var changed = true;
    if (items == null || items.length >= historyEntrySize) {
      // None yet, full, or damaged: a damaged entry is never written over.
      ref = _HistoryRef(name: _newEntryName(state), newest: now);
      nextRefs.add(ref);
      kept = [];
    } else {
      ref = nextRefs.last;
      kept = items;
      changed = ref.newest < now;
      if (changed) ref.newest = now;
    }
    if (changed) await _save(next);
    kept.add(_HistoryItem(id: id, outgoing: outgoing, at: now, text: text));
    final bytes = _encodeEntry(kept);
    // Not known while it is written: a write that throws may have saved.
    _oldestIn.remove(ref.name);
    try {
      await _vault.write(ref.name, bytes);
    } finally {
      wipe(bytes);
    }
    _noteOldest(ref.name, kept);
  }

  /// When the oldest message in each history entry was kept (ms), for the
  /// entries read or written since the app started. Pruning runs every round
  /// and would otherwise read and decrypt the whole history each time
  /// (kodgranskningen 2026-12-07, finding 8). Only in memory: the first
  /// pruning after a start reads the entries once.
  final Map<String, int> _oldestIn = {};

  void _noteOldest(String name, List<_HistoryItem> items) {
    if (items.isEmpty) {
      _oldestIn.remove(name);
      return;
    }
    _oldestIn[name] = items.map((i) => i.at).reduce((a, b) => a < b ? a : b);
  }

  /// Removes what was kept before [cutoff] (ms), or everything if it is
  /// null. A whole entry's vault entry is deleted first and the state saved
  /// after, so a crash leaves at most a name the state still lists, never an
  /// entry it does not. A removed entry may stay on the flash memory, readable
  /// with the vault's key. OGRANSKAT (0004 §7).
  Future<void> _pruneHistory(int? cutoff) async {
    final state = await _load();
    if (state == null || (state.history.isEmpty && state.files.isEmpty)) {
      return;
    }
    final next = state.copy();
    var changed = false;
    for (final refs in next.history.values) {
      for (final ref in [...refs]) {
        if (cutoff == null || ref.newest < cutoff) {
          await _vault.delete(ref.name);
          _oldestIn.remove(ref.name);
          refs.remove(ref);
          changed = true;
          continue;
        }
        final oldest = _oldestIn[ref.name];
        if (oldest != null && oldest >= cutoff) continue;
        final items = await _readEntry(ref.name);
        if (items == null) continue;
        final left = [
          for (final i in items)
            if (i.at >= cutoff) i,
        ];
        if (left.length == items.length) {
          _noteOldest(ref.name, items);
          continue;
        }
        final bytes = _encodeEntry(left);
        _oldestIn.remove(ref.name);
        try {
          await _vault.write(ref.name, bytes);
        } finally {
          wipe(bytes);
        }
        _noteOldest(ref.name, left);
      }
    }
    next.history.removeWhere((_, refs) => refs.isEmpty);
    // The files that are history (0017), by the time they were kept. One
    // that still waits to be sent or shown stays, like a message in the
    // outbox or the inbox. Their names are spare in the same write, and
    // the entries are removed after it.
    final names = [
      for (final f in next.files)
        if (f.at != null && (cutoff == null || f.at! < cutoff)) f.entry,
    ];
    if (names.isNotEmpty) {
      next.files.removeWhere((f) => names.contains(f.entry));
      next.spare.addAll(names);
      changed = true;
    }
    if (changed) await _save(next);
    await _dropLarge(names);
  }

  /// The messages in a history entry: empty if it is not there (a name
  /// reserved before a crash), null if it cannot be read.
  Future<List<_HistoryItem>?> _readEntry(String name) async {
    final Uint8List? bytes;
    try {
      bytes = await _vault.read(name);
    } on CryptoException catch (e) {
      // One damaged file must not stop the app (review of #46). Any other
      // failure, such as a locked phone, is passed on and tried again.
      if (e.kind == CryptoErrorKind.corrupt) return null;
      rethrow;
    }
    if (bytes == null) return [];
    try {
      final j = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if (j['v'] != 1) return null;
      return [
        for (final i in j['items']! as List<Object?>)
          _HistoryItem.fromJson(i! as Map<String, Object?>),
      ];
    } catch (_) {
      return null;
    } finally {
      wipe(bytes);
    }
  }

  static Uint8List _encodeEntry(List<_HistoryItem> items) => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': 1,
        'items': [for (final i in items) i.toJson()],
      }),
    ),
  );

  /// OGRANSKAT (0004 §7): as the history, the entry shares the vault's key,
  /// and an entry written over may stay on the flash memory.
  @override
  Future<bool> keepContactProfile(
    List<int> peer, {
    required int serial,
    required String profile,
  }) => _serial(() async {
    final key = _peerKey(peer);
    final state = await _load();
    if (state == null || !state.contacts.containsKey(key)) return false;
    var name = state.profiles[key];
    if (name == null) {
      // The state first, with the name reserved, so that no entry is left
      // that the state does not list (as the history, 0010 (B)).
      name = _newEntryName(state);
      await _save(state.copy()..profiles[key] = name);
    } else {
      // The number is in the entry, written whole: after a crash between
      // the two writes the same profile is simply kept again.
      final kept = await _readProfile(name);
      if (kept != null && kept.serial >= serial) return false;
    }
    final bytes = Uint8List.fromList(
      utf8.encode(jsonEncode({'v': 1, 'r': serial, 'p': profile})),
    );
    try {
      await _vault.write(name, bytes);
    } finally {
      wipe(bytes);
    }
    return true;
  });

  @override
  Future<List<OlmContactProfile>> contactProfiles() => _serial(() async {
    final state = await _load();
    if (state == null) return const [];
    final out = <OlmContactProfile>[];
    for (final MapEntry(key: peer, value: name) in state.profiles.entries) {
      final kept = await _readProfile(name);
      if (kept == null) continue;
      out.add(
        OlmContactProfile(
          peer: base64.decode(peer),
          serial: kept.serial,
          profile: kept.profile,
        ),
      );
    }
    return out;
  });

  /// The profile in a vault entry: null if it is not there (a name reserved
  /// before a crash) or cannot be read. Any other failure, such as a locked
  /// phone, is passed on.
  Future<({int serial, String profile})?> _readProfile(String name) async {
    final Uint8List? bytes;
    try {
      bytes = await _vault.read(name);
    } on CryptoException catch (e) {
      if (e.kind == CryptoErrorKind.corrupt) return null;
      rethrow;
    }
    if (bytes == null) return null;
    try {
      final j = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if (j['v'] != 1) return null;
      return (serial: j['r']! as int, profile: j['p']! as String);
    } catch (_) {
      return null;
    } finally {
      wipe(bytes);
    }
  }

  /// A random vault name: it says nothing about the contact or the time
  /// (0010 (B)), nor whether the entry holds history or a contact's profile
  /// (0015). Vault names are file names, at most 64 characters.
  String _newEntryName(_State state) {
    final taken = {
      for (final refs in state.history.values)
        for (final r in refs) r.name,
      ...state.profiles.values,
      ...state.spare,
      for (final o in state.outbox) ?o.entry,
      for (final m in state.inbox) ?m.entry,
      for (final f in state.files) f.entry,
    };
    while (true) {
      final name = 'h.${_hex(List.generate(8, (_) => _ids.nextInt(256)))}';
      if (!taken.contains(name)) return name;
    }
  }

  @override
  Future<int> removeOldSessions() => _serial(() async {
    final state = await _load();
    if (state == null) return 0;
    final next = state.copy();
    // Removing a session reads no pickle, so the sessions go first and are
    // saved whatever happens to the keys below.
    final removed = _removeOld(next);
    // The meeting codes whose time is out go here too (0029, rule 6).
    final cleaned = _cleanCodes(next, _now());
    // And what was held for a meeting nobody confirmed in 48 hours.
    final waiting = next.outbox.length;
    final released = _releaseHeld(next, _now(), null);
    if (removed > 0 || cleaned || next.outbox.length != waiting) {
      await _save(next);
    }
    await _dropLarge(released);
    // Shown one-time keys nobody used in time go here too, not only when
    // the QR code is shown again (helhetsgranskningen 2026-11, a-2). Only
    // then is the pickle key needed (review of #79).
    final cutoff = _keyCutoff();
    if (next.shown.values.any((at) => at < cutoff)) {
      final (_, key) = await _require();
      if (_removeUnusedShownKeys(next, key, cutoff) > 0) await _save(next);
    }
    return removed;
  });

  @override
  Future<OlmFailureCounts> failureCounts(List<int> peer) => _serial(() async {
    final state = await _load();
    final c = state?.contacts[_peerKey(peer)];
    return OlmFailureCounts(
      unreadable: c?.unreadable ?? 0,
      tooLate: c?.tooLate ?? 0,
      gapTooBig: c?.gapTooBig ?? 0,
      malformed: c?.malformed ?? 0,
    );
  });

  @override
  Future<void> clearFailureCounts(List<int> peer, OlmFailureCounts shown) =>
      _serial(() async {
        final (state, _) = await _require();
        final c = state.contacts[_peerKey(peer)];
        if (c == null) return;
        int less(int now, int seen) => now > seen ? now - seen : 0;
        final next = state.copy();
        next.contacts[_peerKey(peer)]!
          ..unreadable = less(c.unreadable, shown.unreadable)
          ..tooLate = less(c.tooLate, shown.tooLate)
          ..gapTooBig = less(c.gapTooBig, shown.gapTooBig)
          ..malformed = less(c.malformed, shown.malformed);
        await _save(next);
      });

  @override
  Future<Map<String, String>> appSettings() => _serial(() async {
    final state = await _load();
    return {...?state?.settings};
  });

  @override
  Future<void> saveAppSettings(Map<String, String> settings) =>
      _serial(() async {
        final (state, _) = await _require();
        final next = state.copy();
        next.settings
          ..clear()
          ..addAll(settings);
        await _save(next);
      });

  @override
  Future<Map<String, String>> relayCursors() => _serial(() async {
    final state = await _load();
    return {
      for (final e in (state?.cursors ?? const <String, _Cursor>{}).entries)
        e.key: e.value.value,
    };
  });

  @override
  Future<void> saveRelayCursor(String mailbox, String cursor) =>
      _serial(() async {
        final (state, _) = await _require();
        final next = state.copy()
          ..cursors[mailbox] = _Cursor(value: cursor, at: _now());
        await _save(next);
      });

  @override
  Future<String?> clockNote() => _serial(() async => (await _load())?.clock);

  @override
  Future<void> saveClockNote(String note) => _serial(() async {
    final (state, _) = await _require();
    await _save(state.copy()..clock = note);
  });

  // ---------------------------------------------------------------------

  /// Loads the native library once per process (flutter_rust_bridge throws
  /// on a second init). On Android the APK carries it; for `flutter test`
  /// on a computer, `tool/build_native_host.sh` builds it.
  static Future<void> _init() async {
    if (isInitialized()) return;
    try {
      if (Platform.isAndroid) {
        await fv.init();
      } else {
        await fv.init(
          libraryPath:
              Platform.environment['VODOZEMAC_LIB_DIR'] ?? 'build/native/',
        );
      }
    } catch (_) {
      throw const CryptoException(
        'The Olm library could not be loaded',
        CryptoErrorKind.unavailable,
      );
    }
  }

  Future<_State?> _load() async {
    final saved = _saved;
    if (saved != null) return saved;
    final bytes = await _vault.read(stateName);
    if (bytes == null) return null;
    try {
      final state = _State.decode(bytes);
      // 0009 (iv), condition 3: a session saved before F2 has no time for
      // our latest packet on it. That packet reached the relay before now,
      // so now is no earlier than the real time, and can only make the
      // session wait longer. OGRANSKAT (0009).
      state.fillMissingSentTimes(_now());
      return _saved = state;
    } catch (_) {
      throw const CryptoException(
        'Saved Olm state is damaged',
        CryptoErrorKind.corrupt,
      );
    } finally {
      wipe(bytes);
    }
  }

  Future<(_State, Uint8List)> _require() async {
    await _init();
    final state = await _load();
    if (state == null) throw const CryptoException('No Olm account');
    final key = _pickleKey ??= await _vault.read(pickleKeyName);
    if (key == null || key.length != 32) {
      throw const CryptoException(
        'Olm pickle key missing',
        CryptoErrorKind.keyInvalidated,
      );
    }
    return (state, key);
  }

  Future<Uint8List> _loadOrMakePickleKey() async {
    final existing = await _vault.read(pickleKeyName);
    if (existing != null && existing.length == 32) {
      return _pickleKey = existing;
    }
    final key = await _entropy.bytes(32, purpose: 'olm-pickle-key');
    await _vault.write(pickleKeyName, key);
    return _pickleKey = key;
  }

  /// One vault write for the whole state. If it fails, the state in memory
  /// is dropped and read again next time, so memory never runs ahead of
  /// what is on disk.
  Future<void> _save(_State next) async {
    final cutoff = _now() - keepHashes.inMilliseconds;
    next.seen.removeWhere((_, at) => at < cutoff);
    next.cursors.removeWhere((_, c) => c.at < cutoff);
    _removeOld(next);
    // Names for large messages, reserved before any entry is written, so
    // that no entry is left that the state does not list (0017).
    while (next.spare.length < spareEntries) {
      next.spare.add(_newEntryName(next));
    }
    final bytes = next.encode();
    try {
      await _vault.write(stateName, bytes);
    } catch (_) {
      _saved = null;
      // The write may or may not have happened: an entry written just
      // before it may be under a spare name.
      _spareClean = false;
      rethrow;
    } finally {
      wipe(bytes);
    }
    _saved = next;
  }

  Account _account(_State state, Uint8List key) =>
      _accountFrom(state.account, key);

  Account _accountFrom(String pickle, Uint8List key) {
    try {
      return Account.fromPickleEncrypted(pickle: pickle, pickleKey: key);
    } catch (_) {
      throw const CryptoException(
        'Saved Olm account cannot be read',
        CryptoErrorKind.corrupt,
      );
    }
  }

  Session _session(_Session saved, Uint8List key) {
    try {
      return Session.fromPickleEncrypted(pickle: saved.pickle, pickleKey: key);
    } catch (_) {
      throw const CryptoException(
        'Saved Olm session cannot be read',
        CryptoErrorKind.corrupt,
      );
    }
  }

  /// Sorts a library error into a fixed kind by its wording (vodozemac
  /// 0.11.2, `src/olm/session/mod.rs:83-87`). The text is not kept.
  static OlmReceiveFailure _classify(Object error) {
    final text = error.toString(); // wording only: never kept or shown
    if (text.contains("can't be created")) return OlmReceiveFailure.tooLate;
    if (text.contains('message gap was too big')) {
      return OlmReceiveFailure.gapTooBig;
    }
    return OlmReceiveFailure.unreadable;
  }

  Future<OlmContact?> _contactOf(String peer, _Contact c) async {
    final p = c.profile;
    if (p == null) return null;
    final identityKey = base64.decode(peer);
    return OlmContact(
      id: _hex(await _hasher.hash(identityKey)),
      identityKey: identityKey,
      addressingKey: p.addressingKey == null
          ? null
          : base64.decode(p.addressingKey!),
      name: p.name,
      metAt: DateTime.fromMillisecondsSinceEpoch(p.metAt, isUtc: true),
      meeting: c.meetings.isEmpty
          ? OlmMeetingState.none
          : c.meetings.any((m) => m.confirmed)
          ? OlmMeetingState.confirmed
          : OlmMeetingState.unconfirmed,
      receivesV3: _v3Open(c),
      awaitsConfirmation: _unconfirmed(c) != null,
      peerHasScanned: _unconfirmed(c)?.peerScanned ?? false,
      confirmationDue:
          (_unconfirmed(c) != null || c.confirmAgain) &&
          (c.confirmSent == null ||
              _now() - c.confirmSent! >= confirmAgainAfter.inMilliseconds),
    );
  }

  /// The 20-digit code both people compare (0004 §1): the app's existing
  /// function, unchanged, with the two Olm identity keys as input.
  /// OGRANSKAT (0004 §1).
  static String verificationDigits(List<int> digest) {
    // Four groups of five digits, each from 5 bytes (as in Signal's safety
    // numbers); the modulo bias is below 2^-20 per group.
    final buffer = StringBuffer();
    for (var g = 0; g < 4; g++) {
      var value = 0;
      for (var i = 0; i < 5; i++) {
        value = value * 256 + digest[g * 5 + i];
      }
      buffer.write((value % 100000).toString().padLeft(5, '0'));
    }
    return buffer.toString();
  }

  /// `min(a, b) || max(a, b)` in byte order, as `X25519KeyAgreement` does.
  static Uint8List sortedConcat(List<int> a, List<int> b) {
    var cmp = 0;
    for (var i = 0; i < a.length && i < b.length && cmp == 0; i++) {
      cmp = a[i] - b[i];
    }
    if (cmp == 0) cmp = a.length - b.length;
    return Uint8List.fromList(cmp <= 0 ? [...a, ...b] : [...b, ...a]);
  }

  List<int> _keyBytes(List<int> key) {
    if (key.length != olmKeyLength) {
      throw const CryptoException('Olm keys must be 32 bytes');
    }
    return key;
  }

  String _peerKey(List<int> peer) {
    if (peer.length != olmKeyLength) {
      throw const CryptoException('Olm keys must be 32 bytes');
    }
    return _b64(peer);
  }

  int _now() => _clock().millisecondsSinceEpoch;

  String _newId() => _hex(List.generate(16, (_) => _ids.nextInt(256)));

  static String _b64(List<int> bytes) => base64.encode(bytes);

  static Uint8List _unhex(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);

  static String _hex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Everything in the vault entry. Changed only on a [copy], which is saved
/// as a whole or thrown away.
final class _State {
  _State({
    required this.account,
    required this.identityKey,
    this.counter = 0,
    Map<String, _Contact>? contacts,
    Map<String, int>? seen,
    List<_Outgoing>? outbox,
    List<_Incoming>? inbox,
    Map<String, int>? shown,
    Map<String, String>? settings,
    Map<String, List<_HistoryRef>>? history,
    Map<String, _Cursor>? cursors,
    Map<String, String>? profiles,
    List<String>? spare,
    List<_File>? files,
    List<_OwnCode>? codes,
    this.clock,
  }) : history = history ?? {},
       codes = codes ?? [],
       spare = spare ?? [],
       files = files ?? [],
       profiles = profiles ?? {},
       cursors = cursors ?? {},
       contacts = contacts ?? {},
       seen = seen ?? {},
       outbox = outbox ?? [],
       inbox = inbox ?? [],
       shown = shown ?? {},
       settings = settings ?? {};

  factory _State.decode(Uint8List bytes) {
    final j = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    if (j['v'] != 1) throw const FormatException('version');
    return _State(
      account: j['account']! as String,
      identityKey: j['identityKey']! as String,
      counter: j['counter']! as int,
      contacts: {
        for (final e in (j['contacts']! as Map<String, Object?>).entries)
          e.key: _Contact.fromJson(e.value! as Map<String, Object?>),
      },
      seen: Map<String, int>.from(j['seen']! as Map<String, Object?>),
      outbox: [
        for (final o in j['outbox']! as List<Object?>)
          _Outgoing.fromJson(o! as Map<String, Object?>),
      ],
      inbox: [
        for (final m in j['inbox']! as List<Object?>)
          _Incoming.fromJson(m! as Map<String, Object?>),
      ],
      shown: Map<String, int>.from(j['shown']! as Map<String, Object?>),
      // Missing in states saved before P6.
      settings: Map<String, String>.from(
        (j['settings'] as Map<String, Object?>?) ?? const {},
      ),
      // Missing in states saved before F3.
      history: {
        for (final e
            in ((j['history'] as Map<String, Object?>?) ?? const {}).entries)
          e.key: [
            for (final r in e.value! as List<Object?>)
              _HistoryRef.fromJson(r! as Map<String, Object?>),
          ],
      },
      // Missing in states saved before F25a.
      cursors: {
        for (final e
            in ((j['cursors'] as Map<String, Object?>?) ?? const {}).entries)
          e.key: _Cursor.fromJson(e.value! as Map<String, Object?>),
      },
      // Missing in states saved before F24a.
      profiles: Map<String, String>.from(
        (j['profiles'] as Map<String, Object?>?) ?? const {},
      ),
      // Missing in states saved before F26a.
      spare: List<String>.from((j['spare'] as List<Object?>?) ?? const []),
      // Missing in states saved before F26b.
      files: [
        for (final f in (j['files'] as List<Object?>?) ?? const [])
          _File.fromJson(f! as Map<String, Object?>),
      ],
      // Missing in states saved before F33.
      codes: [
        for (final c in (j['codes'] as List<Object?>?) ?? const [])
          _OwnCode.fromJson(c! as Map<String, Object?>),
      ],
      // Missing in states saved before 2026-12-27.
      clock: j['clock'] as String?,
    );
  }

  String account;
  final String identityKey;

  /// Gives each session its number (0006 (b)): the highest is sent on.
  int counter;
  final Map<String, _Contact> contacts;

  /// SHA-256 (hex) of handled packets -> when, in ms since the epoch.
  final Map<String, int> seen;
  final List<_Outgoing> outbox;
  final List<_Incoming> inbox;

  /// One-time keys shown in a QR code (base64) -> when, in ms (0004 §8).
  final Map<String, int> shown;

  /// The app's settings (0005, item 9).
  final Map<String, String> settings;

  /// The history entries per contact, oldest first (0010 (B)).
  final Map<String, List<_HistoryRef>> history;

  /// The relay's marker per mailbox (hex), 0016 F25a.
  final Map<String, _Cursor> cursors;

  /// Per contact (identity key, base64), the vault name of the entry with
  /// what the contact has sent about itself (0015, item 6).
  final Map<String, String> profiles;

  /// Vault names reserved for large messages (0017). An entry under one of
  /// them is left from a crash, and is never read.
  final List<String> spare;

  /// The files kept whole (0017), each in a vault entry of its own.
  final List<_File> files;

  /// The phone's own meeting codes, free and bound (0029).
  final List<_OwnCode> codes;

  /// See [OlmService.saveClockNote].
  String? clock;

  int nextNumber() => ++counter;

  /// See [ShaOlmService._load].
  void fillMissingSentTimes(int now) {
    for (final c in contacts.values) {
      for (final s in c.sessions) {
        s.sent ??= now;
      }
    }
    // Missing in states saved before F26a.
    for (final m in inbox) {
      m.at ??= now;
    }
  }

  _Contact contact(String peer) => contacts.putIfAbsent(peer, _Contact.new);

  Map<String, Object?> toJson() => {
    'v': 1,
    'account': account,
    'identityKey': identityKey,
    'counter': counter,
    'contacts': {for (final e in contacts.entries) e.key: e.value.toJson()},
    'seen': seen,
    'outbox': [for (final o in outbox) o.toJson()],
    'inbox': [for (final m in inbox) m.toJson()],
    'shown': shown,
    'settings': settings,
    'history': {
      for (final e in history.entries)
        e.key: [for (final r in e.value) r.toJson()],
    },
    'cursors': {for (final e in cursors.entries) e.key: e.value.toJson()},
    'profiles': profiles,
    'spare': spare,
    'files': [for (final f in files) f.toJson()],
    'codes': [for (final c in codes) c.toJson()],
    'clock': ?clock,
  };

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  _State copy() => _State.decode(encode());
}

final class _Contact {
  _Contact({
    List<_Session>? sessions,
    this.unreadable = 0,
    this.tooLate = 0,
    this.gapTooBig = 0,
    this.malformed = 0,
    this.profile,
    List<String>? usedOneTimeKeys,
    List<_Meeting>? meetings,
    this.switchedAt,
    this.confirmSent,
    this.confirmAgain = false,
    this.v3Closed = false,
  }) : sessions = sessions ?? [],
       meetings = meetings ?? [],
       usedOneTimeKeys = usedOneTimeKeys ?? [];

  factory _Contact.fromJson(Map<String, Object?> j) => _Contact(
    sessions: [
      for (final s in j['sessions']! as List<Object?>)
        _Session.fromJson(s! as Map<String, Object?>),
    ],
    profile: j['profile'] == null
        ? null
        : _Profile.fromJson(j['profile']! as Map<String, Object?>),
    usedOneTimeKeys: List<String>.from(j['usedOneTimeKeys']! as List<Object?>),
    unreadable: j['unreadable']! as int,
    tooLate: j['tooLate']! as int,
    gapTooBig: j['gapTooBig']! as int,
    malformed: j['malformed']! as int,
    // Missing in states saved before F33.
    meetings: [
      for (final m in (j['meetings'] as List<Object?>?) ?? const [])
        _Meeting.fromJson(m! as Map<String, Object?>),
    ],
    switchedAt: j['switchedAt'] as int?,
    confirmSent: j['confirmSent'] as int?,
    confirmAgain: (j['confirmAgain'] as bool?) ?? false,
    v3Closed: (j['v3Closed'] as bool?) ?? false,
  );

  final List<_Session> sessions;

  /// The keys from meetings (0029): at most an unconfirmed one beside what
  /// is confirmed.
  final List<_Meeting> meetings;

  /// When the contact was seen to send with the newest confirmed meeting's
  /// key (ms); what it had before is closed 48 hours later (0029).
  int? switchedAt;

  /// When a confirmation packet was last sent (ms).
  int? confirmSent;

  /// The contact still sends with what it had before: confirm again.
  bool confirmAgain;

  /// Version 3 and the mailboxes from the addressing key are closed.
  bool v3Closed;
  int unreadable;
  int tooLate;
  int gapTooBig;
  int malformed;

  /// Set when the contact was added from a scan (P4); null for a peer that
  /// only appears in packets.
  _Profile? profile;

  /// The contact's one-time keys (base64) that already gave a session here.
  final List<String> usedOneTimeKeys;

  /// The session to send on: the highest number (0006 (b)).
  _Session get chosen => byNumber.first;

  List<_Session> get byNumber =>
      [...sessions]..sort((a, b) => b.number.compareTo(a.number));

  Map<String, Object?> toJson() => {
    'sessions': [for (final s in sessions) s.toJson()],
    'unreadable': unreadable,
    'tooLate': tooLate,
    'gapTooBig': gapTooBig,
    'malformed': malformed,
    'profile': profile?.toJson(),
    'usedOneTimeKeys': usedOneTimeKeys,
    'meetings': [for (final m in meetings) m.toJson()],
    'switchedAt': switchedAt,
    'confirmSent': confirmSent,
    'confirmAgain': confirmAgain,
    'v3Closed': v3Closed,
  };
}

/// One of the phone's own meeting codes (0029): the one-time key and the
/// secret. Free until [boundTo] is set.
final class _OwnCode {
  _OwnCode({
    required this.oneTimeKey,
    required this.secret,
    required this.made,
    this.boundTo,
    this.boundAt,
    this.boundBy,
    this.peer,
    this.digits,
  });

  factory _OwnCode.fromJson(Map<String, Object?> j) => _OwnCode(
    oneTimeKey: j['oneTimeKey']! as String,
    secret: j['secret']! as String,
    made: j['made']! as int,
    boundTo: j['boundTo'] as String?,
    boundAt: j['boundAt'] as int?,
    boundBy: j['boundBy'] as String?,
    peer: j['peer'] as String?,
    digits: j['digits'] as String?,
  );

  /// Bound by scanning a first code (rule 2): the other may not have this
  /// code yet, so it is shown again as a reply.
  static const String byScan = 'scan';

  /// Bound by scanning a reply (rule 3): the other has this code.
  static const String byReply = 'reply';

  /// Bound over NFC (rule 5): the other has this code.
  static const String byNfc = 'nfc';

  final String oneTimeKey;
  final String secret;
  final int made;

  /// SHA-256("SHA/v4/reply" || the other code), hex. Its first 8 bytes are
  /// the reply mark.
  String? boundTo;
  int? boundAt;
  String? boundBy;

  /// The contact (identity key, base64) the code is bound for.
  String? peer;

  /// The verification code of the meeting, shown again beside a reply.
  String? digits;

  Map<String, Object?> toJson() => {
    'oneTimeKey': oneTimeKey,
    'secret': secret,
    'made': made,
    'boundTo': boundTo,
    'boundAt': boundAt,
    'boundBy': boundBy,
    'peer': peer,
    'digits': digits,
  };
}

/// What a contact keeps from one meeting (0029, "Nycklarna").
final class _Meeting {
  _Meeting({
    required this.ikm,
    required this.transcript,
    required this.ownIsLow,
    required this.code,
    required this.at,
    this.confirmed = false,
    this.confirmedAt,
    this.peerScanned = false,
  });

  factory _Meeting.fromJson(Map<String, Object?> j) => _Meeting(
    ikm: j['ikm']! as String,
    transcript: j['t']! as String,
    ownIsLow: j['low']! as bool,
    code: j['code']! as String,
    at: j['at']! as int,
    confirmed: j['confirmed']! as bool,
    confirmedAt: j['confirmedAt'] as int?,
    peerScanned: (j['peer'] as bool?) ?? false,
  );

  final String ikm;
  final String transcript;
  final bool ownIsLow;

  /// The own code's one-time key (base64): which own code it was made with.
  final String code;
  final int at;
  bool confirmed;
  int? confirmedAt;

  /// True when the contact had this phone's code when the meeting was
  /// accepted (a reply code, or NFC): both have scanned.
  final bool peerScanned;

  Map<String, Object?> toJson() => {
    'ikm': ikm,
    't': transcript,
    'low': ownIsLow,
    'code': code,
    'at': at,
    'confirmed': confirmed,
    'confirmedAt': confirmedAt,
    'peer': peerScanned,
  };
}

/// A scanned code waiting for the user's answer.
final class _Pending {
  _Pending({
    required this.peer,
    required this.peerDigest,
    required this.own,
    required this.isNew,
    required this.by,
    required this.digits,
    required this.secret,
  });

  final OlmContactBundle peer;
  final String peerDigest;
  final _OwnCode own;
  final bool isNew;
  final String by;
  final String digits;
  final MeetingSecret secret;
}

/// What the QR code and the meeting gave: kept with the contact (0005, 3).
final class _Profile {
  _Profile({
    required this.addressingKey,
    required this.name,
    required this.metAt,
  });

  factory _Profile.fromJson(Map<String, Object?> j) => _Profile(
    addressingKey: j['addressingKey'] as String?,
    name: j['name']! as String,
    metAt: j['metAt']! as int,
  );

  /// Null for a contact met with `shaid:3` (0029).
  final String? addressingKey;
  final String name;
  final int metAt;

  Map<String, Object?> toJson() => {
    'addressingKey': addressingKey,
    'name': name,
    'metAt': metAt,
  };
}

final class _Session {
  _Session({
    required this.id,
    required this.pickle,
    required this.number,
    this.sent,
    this.qualified,
  });

  factory _Session.fromJson(Map<String, Object?> j) => _Session(
    id: j['id']! as String,
    pickle: j['pickle']! as String,
    number: j['number']! as int,
    // Missing in states saved before F2.
    sent: j['sent'] as int?,
    qualified: j['qualified'] as int?,
  );

  final String id;
  String pickle;
  int number;

  /// When the relay took our latest packet on this session, or when it was
  /// made if we never sent on it, in ms on our clock (0009, `sentS`).
  int? sent;

  /// When a message from the contact first made this session old, in ms on
  /// our clock, or null (0009, `qualifiedAt`).
  int? qualified;

  Map<String, Object?> toJson() => {
    'id': id,
    'pickle': pickle,
    'number': number,
    'sent': sent,
    'qualified': qualified,
  };
}

final class _Outgoing {
  _Outgoing({
    required this.id,
    required this.peer,
    required this.packet,
    required this.text,
    required this.session,
    this.entry,
    this.file,
    this.confirm = false,
    this.held,
    this.again = false,
    this.refused = false,
  });

  factory _Outgoing.fromJson(Map<String, Object?> j) => _Outgoing(
    id: j['id']! as String,
    peer: j['peer']! as String,
    packet: j['packet']! as String,
    text: j['text']! as String,
    // Missing in states saved before F2.
    session: j['session'] as String?,
    // Missing in states saved before F26a.
    entry: j['entry'] as String?,
    // Missing in states saved before F26b.
    file: j['file'] as String?,
    // Missing in states saved before F33.
    confirm: (j['confirm'] as bool?) ?? false,
    held: j['held'] as int?,
    again: (j['again'] as bool?) ?? false,
    // Missing in states saved before F39.
    refused: (j['refused'] as bool?) ?? false,
  );

  final String id;
  final String peer;
  final String packet;
  String text;

  /// The packet that confirms a meeting (0029): it goes with the new
  /// meeting's key before the meeting is confirmed.
  final bool confirm;

  /// When it was sent (ms), for a packet that stays until the meeting is
  /// confirmed (0029, "Bekräftelsen"). Not in [OlmService.outbox].
  int? held;

  /// Sent before, and due again after a new meeting: not kept in the
  /// history a second time.
  bool again;

  /// The relay refused it for good ([OlmService.markRefused]).
  bool refused;

  /// The ID of the file this is a piece of, if it is kept (0017).
  final String? file;

  /// The id of the session [packet] is encrypted on; null if it was saved
  /// before F2 (0009, condition 2).
  final String? session;

  /// The vault name of the entry with the packet, for a message from
  /// `encryptAll` (0017). [packet] and [text] are then empty.
  final String? entry;

  OlmOutgoing toPublic() => OlmOutgoing(
    id: id,
    peer: base64.decode(peer),
    packet: base64.decode(packet),
    text: text,
    refused: refused,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'peer': peer,
    'packet': packet,
    'text': text,
    'session': session,
    if (entry != null) 'entry': entry,
    if (file != null) 'file': file,
    if (confirm) 'confirm': true,
    if (held != null) 'held': held,
    if (again) 'again': true,
    if (refused) 'refused': true,
  };
}

/// A file kept whole (0017) as the state lists it. The bytes are in the
/// vault entry [entry].
final class _File {
  _File({
    required this.id,
    required this.peer,
    required this.outgoing,
    required this.kind,
    required this.sentAt,
    required this.entry,
    this.at,
    this.read = false,
    this.asksReceipt = false,
  });

  factory _File.fromJson(Map<String, Object?> j) => _File(
    id: j['id']! as String,
    peer: j['peer']! as String,
    outgoing: j['out']! as bool,
    kind: j['kind']! as String,
    sentAt: j['t']! as int,
    entry: j['entry']! as String,
    at: j['at'] as int?,
    read: j['read'] == true,
    asksReceipt: j['asks'] == true,
  );

  final String id;
  final String peer;
  final bool outgoing;
  final String kind;

  /// By the sender's clock, in ms.
  final int sentAt;
  final String entry;

  /// When it became history, in ms on our clock. Null while it waits to
  /// be sent (its pieces are in the outbox) or to be shown.
  int? at;

  /// A sent file: the contact has said that it was shown (0031).
  bool read;

  /// A received file: the contact asked to be told when it is shown (0031).
  final bool asksReceipt;

  OlmFile toPublic() => OlmFile(
    id: id,
    peer: base64.decode(peer),
    outgoing: outgoing,
    kind: kind,
    sentAt: DateTime.fromMillisecondsSinceEpoch(sentAt, isUtc: true),
    keptAt: at == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(at!, isUtc: true),
    read: read,
    asksReceipt: asksReceipt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'peer': peer,
    'out': outgoing,
    'kind': kind,
    't': sentAt,
    'entry': entry,
    if (at != null) 'at': at,
    if (read) 'read': true,
    if (asksReceipt) 'asks': true,
  };
}

/// The vault entry of a kept file: a mark, which way it went, its ID and
/// then the bytes as they are. The ID and the way are inside, so an entry
/// is never taken for another file's.
abstract final class _FileEntry {
  static const List<int> _mark = [0x53, 0x48, 0x41, 0x66, 0x01]; // "SHAf", 1

  static Uint8List encode(_File file, Uint8List bytes) {
    final id = utf8.encode(file.id);
    final head = _mark.length + 3;
    return Uint8List(head + id.length + bytes.length)
      ..setAll(0, _mark)
      ..[_mark.length] = file.outgoing ? 1 : 0
      ..[_mark.length + 1] = id.length >> 8
      ..[_mark.length + 2] = id.length & 0xFF
      ..setAll(head, id)
      ..setAll(head + id.length, bytes);
  }

  /// The bytes, if [entry] was written for [file]. Null for anything else.
  static Uint8List? decode(_File file, Uint8List entry) {
    final head = _mark.length + 3;
    if (entry.length < head) return null;
    for (final (i, b) in _mark.indexed) {
      if (entry[i] != b) return null;
    }
    if (entry[_mark.length] != (file.outgoing ? 1 : 0)) return null;
    final length = (entry[_mark.length + 1] << 8) | entry[_mark.length + 2];
    final id = utf8.encode(file.id);
    if (length != id.length || entry.length <= head + length) return null;
    for (final (i, b) in id.indexed) {
      if (entry[head + i] != b) return null;
    }
    return Uint8List.fromList(Uint8List.sublistView(entry, head + length));
  }
}

final class _Incoming {
  _Incoming({
    required this.id,
    required this.peer,
    required this.text,
    this.at,
    this.entry,
  });

  factory _Incoming.fromJson(Map<String, Object?> j) => _Incoming(
    id: j['id']! as String,
    peer: j['peer']! as String,
    text: j['text']! as String,
    // Both missing in states saved before F26a.
    at: j['at'] as int?,
    entry: j['entry'] as String?,
  );

  final String id;
  final String peer;
  final String text;

  /// When it was read, in ms on our clock.
  int? at;

  /// The vault name of the entry with the text, for a large one (0017).
  /// [text] is then empty.
  final String? entry;

  /// [text] is the message's own, or what its entry holds.
  OlmIncoming toPublic(String text) => OlmIncoming(
    id: id,
    peer: base64.decode(peer),
    text: text,
    receivedAt: DateTime.fromMillisecondsSinceEpoch(at ?? 0, isUtc: true),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'peer': peer,
    'text': text,
    if (at != null) 'at': at,
    if (entry != null) 'entry': entry,
  };
}

/// What the vault entry of a large message holds (0017): the packet of one
/// that waits to be sent, or the text of one that was read. The message's
/// ID is inside, so an entry is never taken for another message's.
final class _Large {
  _Large.packet(this.id, Uint8List this.packet) : text = null;
  _Large.text(this.id, String this.text) : packet = null;

  final String id;
  final Uint8List? packet;
  final String? text;

  Uint8List encode() => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'v': 1,
        if (packet != null) 'out': id,
        if (packet != null) 'packet': base64.encode(packet!),
        if (text != null) 'in': id,
        if (text != null) 'text': text,
      }),
    ),
  );

  /// Null for anything else.
  static _Large? decode(Uint8List bytes) {
    try {
      final j = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      if (j['v'] != 1) return null;
      final (out, packet) = (j['out'], j['packet']);
      if (out is String && packet is String) {
        return _Large.packet(out, base64.decode(packet));
      }
      final (id, text) = (j['in'], j['text']);
      if (id is String && text is String) return _Large.text(id, text);
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// One history entry in the state: its vault name, and a time no earlier
/// than the newest message in it, in ms on our clock (0010 (B)).
final class _HistoryRef {
  _HistoryRef({required this.name, required this.newest});

  factory _HistoryRef.fromJson(Map<String, Object?> j) =>
      _HistoryRef(name: j['name']! as String, newest: j['newest']! as int);

  final String name;
  int newest;

  Map<String, Object?> toJson() => {'name': name, 'newest': newest};
}

/// One message in a history entry.
final class _HistoryItem {
  _HistoryItem({
    required this.id,
    required this.outgoing,
    required this.at,
    required this.text,
    this.read = false,
  });

  factory _HistoryItem.fromJson(Map<String, Object?> j) => _HistoryItem(
    id: j['id']! as String,
    outgoing: j['out']! as bool,
    at: j['at']! as int,
    text: j['text']! as String,
    read: j['read'] == true,
  );

  final String id;
  final bool outgoing;
  final int at;
  final String text;

  /// A sent message: the contact has said that it was shown (0031).
  bool read;

  Map<String, Object?> toJson() => {
    'id': id,
    'out': outgoing,
    'at': at,
    'text': text,
    if (read) 'read': true,
  };
}

/// The relay's marker for one mailbox, and when it was saved (ms).
final class _Cursor {
  _Cursor({required this.value, required this.at});

  factory _Cursor.fromJson(Map<String, Object?> j) =>
      _Cursor(value: j['v']! as String, at: j['at']! as int);

  final String value;
  final int at;

  Map<String, Object?> toJson() => {'v': value, 'at': at};
}
