import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ids.dart';
import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport.dart';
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
/// - A message counts as shown when it is in this view: it is then removed
///   from the inbox on disk (0005 (i)).
/// - The failure counters are read, shown while the chat is open, and then
///   taken off the saved counters (0004 §10).
class ChatController extends Notifier<ChatView> {
  ChatController(this.contactId);

  final String contactId;
  OlmFailureCounts _shown = const OlmFailureCounts();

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
    final id = newId();
    try {
      final (_, message) = await messaging.send(
        contact: contact,
        text: trimmed,
        id: id,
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
    try {
      final (_, message) = await messaging.sendImage(
        contact: contact,
        image: image,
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
    try {
      final (_, message) = await messaging.sendVoice(
        contact: contact,
        clip: clip,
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

  Future<void> _markShown() async {
    final olm = ref.read(cryptoServiceProvider).olm;
    // Read before any await: the chat may close meanwhile, and the store
    // must then still follow the disk (review of #61). The store and the
    // clock live as long as the app.
    final store = ref.read(messageStoreProvider.notifier);
    final now = ref.read(transportClockProvider);
    final messages = state.messages;
    if (!messages.any((m) => !m.outgoing && !m.shown)) return;
    final files = ref.read(chatFilesProvider);
    final contact = ref.read(contactsProvider.notifier).byId(contactId);
    // Kept in the history if the settings say so (0010 (B)).
    final keep = (await ref.read(transportSettingsProvider.future)).history;
    if (!ref.mounted) return;
    for (final m in messages) {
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
    }
  }

  /// One read at a time, so the same counts are never added twice.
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
    if (contact == null || key == null) return;
    final olm = ref.read(cryptoServiceProvider).olm;
    final counts = await olm.failureCounts(key);
    if (!ref.mounted) return;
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
