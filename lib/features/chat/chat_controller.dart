import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'chat_files.dart';
import 'chat_image.dart';
import 'message_store.dart';
import 'messaging_service.dart';
import 'voice_clip.dart';

/// What an open chat shows: the messages and the collected failures
/// (0004 §10), which the chat says with `failureNotices` in `lib/l10n`.
class ChatView {
  const ChatView({
    required this.messages,
    this.failures = const OlmFailureCounts(),
  });

  final List<ChatMessage> messages;
  final OlmFailureCounts failures;
}

/// One open conversation. Auto-disposed when the chat closes.
///
/// - A message counts as shown when it is in this view and the view is
///   [inFront]: it is then removed from the inbox on disk (0005 (i)).
/// - The failure counters are read, shown while the chat is open, and then
///   taken off the saved counters (0004 §10).
class ChatController extends Notifier<ChatView> {
  ChatController(this.contactId);

  final String contactId;
  OlmFailureCounts _shown = const OlmFailureCounts();

  /// Whether the user can see the chat: not while another page is open over
  /// it or the app is in the background. What arrives meanwhile is not
  /// shown and not read (rule 1 in 0031; granskningen 2026-12-27). The
  /// page says so ([setInFront]).
  bool get inFront => _inFront;
  bool _inFront = true;

  void setInFront(bool value) {
    if (value == _inFront) return;
    _inFront = value;
    if (!value) return;
    _quietly(_markShown());
    _quietly(_readFailures());
  }

  Contact get _contact {
    final contact = ref.read(contactsProvider.notifier).byId(contactId);
    if (contact == null) throw StateError('Unknown contact');
    return contact;
  }

  @override
  ChatView build() {
    ref.listen(messageStoreProvider.select((all) => all[contactId]), (_, list) {
      state = ChatView(messages: list ?? const [], failures: state.failures);
      _quietly(_markShown());
    });
    ref.listen(failureTickProvider, (_, _) => _quietly(_readFailures()));
    scheduleMicrotask(() {
      _quietly(_markShown());
      _quietly(_readFailures());
    });
    return ChatView(
      messages: ref.read(messageStoreProvider.notifier).forContact(contactId),
    );
  }

  /// Everything is read from [ref] before the await: the chat may close
  /// while the message is encrypted, and this controller is then disposed
  /// (helhetsgranskningen 2026-11, b-B1). The store and the transport live
  /// as long as the app, so the message still reaches the chat and the
  /// server.
  ///
  /// Throws only if nothing was saved, as far as can be known: then the
  /// text may be sent again without the contact getting it twice
  /// (kodgranskningen 2026-12-07, finding 7).
  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final messaging = ref.read(messagingServiceProvider);
    final store = ref.read(messageStoreProvider.notifier);
    final transport = ref.read(transportProvider);
    final contact = _contact;
    final settings = ref.read(transportSettingsProvider.future);
    final id = newId();
    try {
      final (_, message) = await messaging.send(
        contact: contact,
        text: trimmed,
        id: id,
        asksReceipt: await _asksReceipt(settings),
      );
      store.add(contactId, message);
    } on MessageTooLongException {
      rethrow; // nothing was written
    } catch (_) {
      // The call may have saved although it threw (olm_service.dart): the
      // message is read back from the outbox, shown now and sent soon, not
      // at the next start or round (helhetsgranskningen 2026-11, a-5). A
      // failure there is left for the next round. Read back before it is
      // sent: a message that has left the outbox would not be found.
      try {
        await transport.reloadSaved();
      } catch (_) {}
      transport.sendSoon();
      final saved = store
          .forContact(contactId)
          .any((m) => m.outgoing && m.id == id);
      if (!saved) rethrow;
      return;
    }
    transport.sendSoon();
  }

  /// Sends the picture [image], which the phone has remade
  /// (`ChatImagePlatform`), as [send] does a text (0017). Throws
  /// `ChatImageException` for a picture the app's own check refuses.
  Future<void> sendImage(Uint8List image) async {
    final messaging = ref.read(messagingServiceProvider);
    final store = ref.read(messageStoreProvider.notifier);
    final transport = ref.read(transportProvider);
    final contact = _contact;
    final settings = ref.read(transportSettingsProvider.future);
    try {
      final (_, message) = await messaging.sendImage(
        contact: contact,
        image: image,
        asksReceipt: await _asksReceipt(settings),
      );
      store.add(contactId, message);
    } on ChatImageException {
      rethrow; // nothing was written
    } catch (_) {
      // As in [send]: the pieces and the picture may have been saved.
      transport.reloadSaved().ignore();
      transport.sendSoon();
      rethrow;
    }
    transport.sendSoon();
  }

  /// Sends the voice message [clip], which the phone has recorded
  /// (`VoiceRecorderPlatform`), as [sendImage] does a picture (0018).
  /// Throws `VoiceException` for a file the app's own check refuses.
  Future<void> sendVoice(Uint8List clip) async {
    final messaging = ref.read(messagingServiceProvider);
    final store = ref.read(messageStoreProvider.notifier);
    final transport = ref.read(transportProvider);
    final contact = _contact;
    final settings = ref.read(transportSettingsProvider.future);
    try {
      final (_, message) = await messaging.sendVoice(
        contact: contact,
        clip: clip,
        asksReceipt: await _asksReceipt(settings),
      );
      store.add(contactId, message);
    } on VoiceException {
      rethrow; // nothing was written
    } catch (_) {
      // As in [send]: the pieces and the file may have been saved.
      transport.reloadSaved().ignore();
      transport.sendSoon();
      rethrow;
    }
    transport.sendSoon();
  }

  /// Whether what is sent now asks for a read receipt (0031): only with
  /// read receipts on. Settings that cannot be read ask for nothing.
  static Future<bool> _asksReceipt(Future<TransportSettings> settings) async {
    try {
      return (await settings).readReceipts;
    } catch (_) {
      return false;
    }
  }

  /// One pass at a time. Every message that is marked changes the store,
  /// which asks for the messages to be marked again: started at once, each
  /// of those passes went through all that was still unshown, and a chat
  /// opened with some twenty unread messages never finished (found with
  /// 0031). A pass asked for while one runs is run once after it.
  Future<void> _markShown() {
    final running = _marking;
    if (running != null) {
      _markAgain = true;
      return running;
    }
    return _marking = () async {
      try {
        do {
          _markAgain = false;
          await _markShownOnce();
        } while (_markAgain && ref.mounted);
      } finally {
        _marking = null;
      }
    }();
  }

  Future<void>? _marking;
  bool _markAgain = false;

  Future<void> _markShownOnce() async {
    final olm = ref.read(cryptoServiceProvider).olm;
    // Read before any await: the chat may close meanwhile, and the store
    // must then still follow the disk (review of #61). The store and the
    // clock live as long as the app.
    final store = ref.read(messageStoreProvider.notifier);
    final now = ref.read(transportClockProvider);
    final messages = state.messages;
    if (!messages.any((m) => !m.outgoing && !m.shown)) return;
    final files = ref.read(chatFilesProvider);
    final transport = ref.read(transportProvider);
    final contact = ref.read(contactsProvider.notifier).byId(contactId);
    // What was shown now and asked for a receipt (0031): only a message
    // that the chat really shows, never one that could not be read.
    final readTexts = <String>[];
    final readFiles = <String>[];
    void noteRead() {
      if (readTexts.isEmpty && readFiles.isEmpty) return;
      _quietly(
        transport.noteRead(contactId, texts: readTexts, files: readFiles),
      );
    }

    // Kept in the history if the settings say so (0010 (B)).
    final keep = (await ref.read(transportSettingsProvider.future)).history;
    if (!ref.mounted) return;
    try {
      for (final m in messages) {
        // Covered meanwhile: the rest is marked when the chat is back.
        if (!_inFront) return;
        final file = m.file;
        final peer = contact?.olm?.identityKey;
        if (file != null && !m.outgoing && !m.shown) {
          // A received file (0017): history from now, or held in memory
          // before it leaves the vault.
          if (contact == null || peer == null) continue;
          if (!keep.keeps) {
            await files.hold(contact, file.id, outgoing: false);
          }
          await olm.markFileShown(peer, file.id, keep: keep.keeps);
          store.update(
            contactId,
            m.id,
            (m) => m.copyWith(shown: true, keptAt: now()),
          );
          if (m.asksReceipt && file.problem == null) readFiles.add(file.id);
          continue;
        }
        final saved = m.savedId;
        if (m.outgoing || m.shown || saved == null) continue;
        await olm.markShown(saved, keep: keep.keeps);
        store.update(
          contactId,
          m.id,
          (m) => m.copyWith(shown: true, clearSavedId: true, keptAt: now()),
        );
        if (m.asksReceipt && m.text != null) readTexts.add(m.id);
      }
    } finally {
      // Also when a later message failed: what was shown was shown.
      noteRead();
    }
  }

  /// A failure (a locked phone) leaves the message or counter saved, and
  /// the next change tries again. The text is not kept.
  static void _quietly(Future<void> work) => unawaited(work.catchError((_) {}));

  /// One read at a time, so the same counts are never added twice. A failed
  /// read does not stop the next one.
  Future<void> _readFailures() =>
      _reading = _reading.then((_) => _readFailuresNow()).catchError((_) {});
  Future<void> _reading = Future.value();

  Future<void> _readFailuresNow() async {
    final contact = ref.read(contactsProvider.notifier).byId(contactId);
    final key = contact?.olm?.identityKey;
    if (contact == null || key == null || !_inFront) return;
    final olm = ref.read(cryptoServiceProvider).olm;
    final counts = await olm.failureCounts(key);
    if (!ref.mounted || !_inFront) return;
    if (counts.unreadable + counts.tooLate + counts.gapTooBig == 0) return;
    _shown = OlmFailureCounts(
      unreadable: _shown.unreadable + counts.unreadable,
      tooLate: _shown.tooLate + counts.tooLate,
      gapTooBig: _shown.gapTooBig + counts.gapTooBig,
    );
    state = ChatView(messages: state.messages, failures: _shown);
    await olm.clearFailureCounts(key, counts);
  }
}

final chatProvider = NotifierProvider.autoDispose
    .family<ChatController, ChatView, String>(ChatController.new);
