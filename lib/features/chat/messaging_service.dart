import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../contacts/contacts_store.dart';
import '../profile/profile.dart';
import 'chat_image.dart';
import 'confirmation_payload.dart';
import 'message_payload.dart';
import 'message_store.dart';
import 'pieces.dart';
import 'receipt_payload.dart';
import 'voice_clip.dart';

/// Thrown for a message that cannot be sent (e.g. too long).
class MessageTooLongException implements Exception {
  const MessageTooLongException();
}

/// Messages with Olm (P6): the text goes into a [MessagePayload], which the
/// Olm service pads, encrypts and saves in the outbox before anything
/// leaves the phone (0004 §4 and §6). The mailbox IDs come from the
/// contact's addressing key (0004 §3 (A)).
class MessagingService {
  MessagingService(this._crypto, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  /// In UTF-16 units (`String.length`), which bounds the size of the
  /// payload. An emoji is two or more. The chat's text field counts the
  /// same way.
  static const int maxTextLength = 4000;

  final CryptoService _crypto;
  final DateTime Function() _clock;
  final Map<String, Future<ConversationKeys>> _keys = {};

  /// Encrypts [text] for [contact] and saves it in the outbox. Send the
  /// packet only after this returns. [id] is the message's ID in the chat;
  /// one is made if none is given. With [asksReceipt] the message asks to
  /// be told when it has been shown (0031).
  Future<(OlmOutgoing, ChatMessage)> send({
    required Contact contact,
    required String text,
    String? id,
    bool asksReceipt = false,
  }) async {
    if (text.length > maxTextLength) throw const MessageTooLongException();
    final olm = contact.olm;
    if (olm == null) throw const CryptoException('Contact has no session');
    final payload = MessagePayload(
      id: id ?? newId(),
      sentAt: _clock(),
      text: text,
      asksReceipt: asksReceipt,
    );
    final out = await _crypto.olm.encrypt(olm.identityKey, payload.encode());
    return (out, outgoingMessage(out)!);
  }

  /// Sends the picture [image] to [contact] (0017, "Avsändaren" 3 and 4):
  /// split in pieces, each an ordinary Olm message, all encrypted and
  /// saved in the outbox together with the whole picture before anything
  /// leaves the phone. Send the packets only after this returns.
  ///
  /// Throws [ChatImageException], before anything is written, for a
  /// picture that [ChatImage.checkMade] refuses.
  ///
  /// OGRANSKAT (0017).
  Future<(List<OlmOutgoing>, ChatMessage)> sendImage({
    required Contact contact,
    required Uint8List image,
    bool asksReceipt = false,
  }) async {
    if (ChatImage.checkMade(image) == null) throw const ChatImageException();
    return _sendFile(contact, image, PieceKind.image, asksReceipt: asksReceipt);
  }

  /// Sends the voice message [clip] to [contact] (0018, "Så skulle det
  /// fungera" 5), as [sendImage] does a picture: the same pieces, with
  /// the kind "röst". How long it is is not sent: the one who gets it
  /// counts it from the file ([VoiceClip.check]).
  ///
  /// Throws [VoiceException], before anything is written, for a file that
  /// [VoiceClip.check] refuses.
  ///
  /// OGRANSKAT (0017).
  Future<(List<OlmOutgoing>, ChatMessage)> sendVoice({
    required Contact contact,
    required Uint8List clip,
    bool asksReceipt = false,
  }) async {
    if (VoiceClip.check(clip) == null) throw const VoiceException();
    return _sendFile(contact, clip, PieceKind.voice, asksReceipt: asksReceipt);
  }

  Future<(List<OlmOutgoing>, ChatMessage)> _sendFile(
    Contact contact,
    Uint8List bytes,
    PieceKind kind, {
    required bool asksReceipt,
  }) async {
    final olm = contact.olm;
    if (olm == null) throw const CryptoException('Contact has no session');
    final id = newId();
    final sentAt = _clock();
    final pieces = Pieces.split(
      bytes: bytes,
      kind: kind,
      wholeId: id,
      sentAt: sentAt,
      hash: await _crypto.sha256(bytes),
      newId: newId,
      asksReceipt: asksReceipt,
    );
    final out = await _crypto.olm.encryptAll(olm.identityKey, [
      for (final piece in pieces) piece.encode(),
    ], file: OlmNewFile(id: id, kind: kind.wire, sentAt: sentAt, bytes: bytes));
    return (
      out,
      ChatMessage(
        id: ChatMessage.fileMessageId(id, outgoing: true),
        outgoing: true,
        sentAt: sentAt.toLocal(),
        text: null,
        pending: true,
        file: ChatFile(id, kind: kind),
      ),
    );
  }

  /// The chat's ID of a text message: the ID inside the encryption, which
  /// the one who wrote it chose. One that looks like a file's
  /// ([ChatMessage.fileMessageId]) is not used, so that a contact's text
  /// can never take the place of a file in the chat (review of #133): the
  /// entry's own ID, [saved], is used instead.
  static String _textId(String? written, String saved) =>
      written == null || written.startsWith(ChatMessage.filePrefix)
      ? saved
      : written;

  /// Where a contact's message is in the chat: by when it was written, but
  /// never later than when this phone had it. A contact's clock that is fast
  /// kept its messages below everything written after them (granskningen
  /// 2026-12-27). One that is slow cannot be told from a message that came
  /// late.
  static DateTime _place(DateTime? written, DateTime had) =>
      written == null || written.isAfter(had) ? had : written;

  /// The message that is a kept file (0017); null for a file of a kind
  /// this version of the app does not know.
  ChatMessage? fileMessage(OlmFile f) {
    final kind = PieceKind.of(f.kind);
    if (kind == null) return null;
    final kept = f.keptAt;
    return ChatMessage(
      id: ChatMessage.fileMessageId(f.id, outgoing: f.outgoing),
      outgoing: f.outgoing,
      sentAt: f.sentAt.toLocal(),
      text: null,
      pending: f.outgoing && kept == null,
      shown: f.outgoing || kept != null,
      keptAt: kept,
      file: ChatFile(f.id, kind: kind),
      placedAt: f.outgoing ? null : _place(f.sentAt, kept ?? _clock()),
      read: f.outgoing && kept != null && f.read,
      asksReceipt: !f.outgoing && f.asksReceipt,
    );
  }

  /// Encrypts [profile] for [contact] and saves it in the outbox (0015,
  /// item 3): an ordinary Olm message on the same session, with the same
  /// padding. Send the packet only after this returns.
  Future<OlmOutgoing> sendProfile({
    required Contact contact,
    required Profile profile,
  }) async {
    final olm = contact.olm;
    if (olm == null) throw const CryptoException('Contact has no session');
    final payload = ProfilePayload(
      id: newId(),
      sentAt: _clock(),
      profile: profile,
    );
    return _crypto.olm.encrypt(olm.identityKey, payload.encode());
  }

  /// The packet that confirms a meeting (0029, "Bekräftelsen"), saved in
  /// the outbox. OGRANSKAT (0029).
  Future<OlmOutgoing> sendConfirmation(
    Contact contact, {
    required bool asks,
  }) async {
    final olm = contact.olm;
    if (olm == null) throw const CryptoException('Contact has no session');
    final payload = ConfirmationPayload(
      id: newId(),
      sentAt: _clock(),
      asks: asks,
    );
    return _crypto.olm.encrypt(
      olm.identityKey,
      payload.encode(),
      confirmation: true,
    );
  }

  /// A read receipt for [contact] (0031), saved in the outbox: an ordinary
  /// Olm message on the same session, with the same padding. [texts] and
  /// [files] are the IDs the contact chose, at most
  /// [ReceiptPayload.maxIds] together.
  Future<OlmOutgoing> sendReceipt(
    Contact contact, {
    List<String> texts = const [],
    List<String> files = const [],
  }) async {
    final olm = contact.olm;
    if (olm == null) throw const CryptoException('Contact has no session');
    final payload = ReceiptPayload(
      id: newId(),
      sentAt: _clock(),
      texts: texts,
      files: files,
    );
    return _crypto.olm.encrypt(olm.identityKey, payload.encode());
  }

  /// The receipt in an Olm message's text; null if it is not one. A
  /// receipt is never shown as a message and never kept in the history.
  ReceiptPayload? receiptIn(String text) => ReceiptPayload.decode(text);

  /// True for the text of a confirmation packet: never shown, never kept.
  bool isConfirmation(String text) => ConfirmationPayload.decode(text) != null;

  /// True for a confirmation packet whose sender has not seen ours.
  bool asksForConfirmation(String text) =>
      ConfirmationPayload.decode(text)?.asks ?? false;

  /// The profile in an Olm message's text; null if it is not one. A
  /// profile is never shown as a message and never kept in the history.
  Profile? profileIn(String text) => ProfilePayload.decode(text)?.profile;

  /// The message in an outbox entry; null if it is not a payload.
  ChatMessage? outgoingMessage(OlmOutgoing out) {
    final p = MessagePayload.decode(out.text);
    if (p == null) return null;
    return ChatMessage(
      id: _textId(p.id, out.id),
      outgoing: true,
      sentAt: p.sentAt.toLocal(),
      text: p.text,
      savedId: out.id,
      pending: true,
      refused: out.refused,
    );
  }

  /// The message in an inbox entry. A message that Olm read but that is not
  /// a payload is shown as one that could not be read.
  ChatMessage incomingMessage(OlmIncoming m) {
    final p = MessagePayload.decode(m.text);
    return ChatMessage(
      id: _textId(p?.id, m.id),
      outgoing: false,
      sentAt: p?.sentAt.toLocal() ?? _clock(),
      text: p?.text,
      savedId: m.id,
      placedAt: _place(p?.sentAt, m.receivedAt),
      shown: false,
      // A receipt names the ID the contact chose. One that looks like a
      // file's is not the chat's ID of this message ([_textId]), so it is
      // never asked for.
      asksReceipt:
          p != null &&
          p.asksReceipt &&
          !p.id.startsWith(ChatMessage.filePrefix),
    );
  }

  /// A message from the history (0010 (B)): sent or shown, nothing waits.
  ChatMessage historyMessage(OlmHistoryItem h) {
    final p = MessagePayload.decode(h.text);
    return ChatMessage(
      id: _textId(p?.id, h.id),
      outgoing: h.outgoing,
      sentAt: (p?.sentAt ?? h.at).toLocal(),
      text: p?.text,
      keptAt: h.at,
      placedAt: h.outgoing ? null : _place(p?.sentAt, h.at),
      read: h.outgoing && h.read,
      historyId: h.outgoing ? h.id : null,
    );
  }

  /// When the contact wrote [text], an Olm message's text, by the contact's
  /// own clock (the payload's `t`); null if it is not a payload. The Olm
  /// service needs it to remove old sessions (0009 (iv), condition 4).
  /// A profile (0015) counts as written by the contact too.
  DateTime? writtenAt(String text) =>
      MessagePayload.decode(text)?.sentAt ??
      ProfilePayload.decode(text)?.sentAt ??
      ConfirmationPayload.decode(text)?.sentAt ??
      ReceiptPayload.decode(text)?.sentAt;

  /// Today's mailbox for messages to [contact].
  Future<Uint8List> outgoingMailbox(Contact contact) async => _crypto.mailboxId(
    await _keysFor(contact),
    MessageDirection.outgoing,
    WireFormat.epochOf(_clock()),
  );

  /// Mailbox IDs to fetch for [contact]'s messages: today's, yesterday's and
  /// the day before's. The relay keeps a packet for 48 hours from when it
  /// was dropped, so a packet dropped late on day D can still be there well
  /// into day D + 2; with only two days fetched it was never fetched if the
  /// app was not opened on day D + 1 (helhetsgranskningen 2026-11).
  /// The extra day also covers clock skew between the phones.
  Future<List<Uint8List>> inboxMailboxes(Contact contact) async {
    // A contact met with `shaid:3` has no addressing key (0029): all its
    // mailboxes come from the meeting's key ([meetingInbox]).
    // After version 3 is closed for a contact they are not asked for.
    final olm = contact.olm;
    if (olm != null && (olm.addressingKey == null || !olm.receivesV3)) {
      return const [];
    }
    final keys = await _keysFor(contact);
    final today = WireFormat.epochOf(_clock());
    return [
      for (final epoch in [today, today - 1, today - 2])
        await _crypto.mailboxId(keys, MessageDirection.incoming, epoch),
    ];
  }

  /// The mailboxes for [contact]'s packets of version 4 (0029): three days
  /// for every meeting key the contact still has.
  Future<List<({Uint8List mailbox, int age})>> meetingInbox(
    Contact contact,
  ) async {
    final olm = contact.olm;
    if (olm == null) return const [];
    return _crypto.olm.meetingMailboxes(olm.identityKey, now: _clock());
  }

  /// Destroys the cached conversation keys of a contact that is removed.
  void forgetContact(String contactId) =>
      _keys.remove(contactId)?.then(_crypto.forget, onError: (_) {}).ignore();

  /// The mailboxes the check in the background asks about (F37, 0030, the
  /// owner's answer 3): [contact]'s incoming mailboxes for the days the
  /// app fetches now (today's and the two before) and for the next
  /// [backgroundDaysAhead] days, each with the start of its day. The same
  /// mailboxes that [inboxMailboxes] and [meetingInbox] give on those
  /// days. OGRANSKAT (0030).
  Future<List<({Uint8List mailbox, DateTime from})>> backgroundMailboxes(
    Contact contact,
  ) async {
    final olm = contact.olm;
    if (olm == null) return const [];
    final out = <({Uint8List mailbox, DateTime from})>[];
    final now = _clock();
    final today = WireFormat.epochOf(now);
    DateTime startOf(int epoch) => DateTime.fromMillisecondsSinceEpoch(
      epoch * Duration.millisecondsPerDay,
      isUtc: true,
    );
    if (olm.addressingKey != null && olm.receivesV3) {
      final keys = await _keysFor(contact);
      for (var days = -2; days <= backgroundDaysAhead; days++) {
        out.add((
          mailbox: await _crypto.mailboxId(
            keys,
            MessageDirection.incoming,
            today + days,
          ),
          from: startOf(today + days),
        ));
      }
    }
    for (var days = 0; days <= backgroundDaysAhead; days++) {
      final on = now.add(Duration(days: days));
      for (final m in await _crypto.olm.meetingMailboxes(
        olm.identityKey,
        now: on,
      )) {
        // Today all three ages; a coming day only its own new mailbox.
        if (days == 0 || m.age == 0) {
          out.add((
            mailbox: m.mailbox,
            from: startOf(WireFormat.epochOf(on) - m.age),
          ));
        }
      }
    }
    return out;
  }

  /// 0030, the owner's answer 3: 3 days ahead.
  static const int backgroundDaysAhead = 3;

  /// Destroys all cached conversation keys.
  void dispose() {
    for (final pending in _keys.values) {
      pending.then(_crypto.forget, onError: (_) {});
    }
    _keys.clear();
  }

  Future<ConversationKeys> _keysFor(Contact contact) async {
    // No addressing key (0029): there are no version 3 mailboxes, and the
    // identity key must never stand in for one.
    final olm = contact.olm;
    if (olm != null && olm.addressingKey == null) {
      throw const CryptoException('Contact has no version 3 mailboxes');
    }
    final cached = _keys[contact.id];
    if (cached != null) return cached;
    final pending = _crypto.conversationKeys(contact.identity);
    _keys[contact.id] = pending;
    try {
      return await pending;
    } catch (_) {
      _keys.remove(contact.id)?.ignore();
      rethrow;
    }
  }
}

final messagingServiceProvider = Provider<MessagingService>((ref) {
  final service = MessagingService(ref.watch(cryptoServiceProvider));
  ref.onDispose(service.dispose);
  return service;
});
