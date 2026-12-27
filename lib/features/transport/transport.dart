import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../chat/chat_files.dart';
import '../chat/chat_image.dart';
import '../chat/chat_image_draft.dart';
import '../chat/chat_text_draft.dart';
import '../chat/message_store.dart';
import '../chat/messaging_service.dart';
import '../chat/pieces.dart';
import '../chat/receipt_payload.dart';
import '../chat/voice_clip.dart';
import '../chat/voice_draft.dart';
import '../contacts/contacts_store.dart';
import '../profile/contact_profiles.dart';
import 'fetch_plan.dart';
import 'history_clock.dart';
import 'incoming_pieces.dart';
import 'relay_client.dart';
import 'transport_settings.dart';

/// What the app last heard from the server.
enum ServerStatus {
  /// No server address is set: nothing is sent or fetched.
  notConfigured,
  ok,

  /// `429` (0004 §10): the app waits for `Retry-After`.
  busy,

  /// `507` (0004 §10): a message waits in the outbox.
  full,

  /// No answer. Messages wait in the outbox.
  unavailable,

  /// Tor is chosen and nothing answers where Orbot should listen (0019):
  /// nothing is sent or fetched, and nothing goes another way.
  noTor,
}

/// The network and the clock, swapped in tests.
final relayClientFactoryProvider = Provider<RelayClient Function(Uri)>(
  (ref) => HttpRelayClient.new,
);

/// The network when the user has chosen Tor (0019 (T2)): through Orbot on
/// this phone, never directly.
final torRelayClientFactoryProvider =
    Provider<RelayClient Function(Uri, TorProxy)>(
      (ref) =>
          (server, tor) => HttpRelayClient(server, tor: tor),
    );
final transportTimerProvider =
    Provider<Timer Function(Duration, void Function())>((ref) => Timer.new);
final transportRandomProvider = Provider<Random>((ref) => Random.secure());

/// The longest a read receipt waits before it is written (0031): a random
/// time from [Transport.receiptShortest] to this, so that the packet does
/// not show exactly when the chat was opened.
final receiptWindowProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 20),
);

/// How long the app may be open before a confirmation packet goes (0029,
/// "Bekräftelsen": a random time within an hour while the app is open).
/// Half a minute in the debug build, so that a meeting can be tried on two
/// phones without keeping them open for an hour.
final confirmationWindowProvider = Provider<Duration>(
  (ref) => kDebugMode ? const Duration(seconds: 30) : Transport.profileWindow,
);

/// Takes the files that come in pieces (0017) in place of the app's own
/// handling ([Transport] keeps a picture and puts it in the chat): a whole
/// file must be saved by the time the call returns, since its pieces
/// leave the inbox then. Null in the app; set in tests.
final receivedFileHandlerProvider =
    Provider<Future<void> Function(ReceivedFile file)?>((ref) => null);

final transportClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// The server address and the fetch interval (0005, item 9).
class TransportSettingsStore extends AsyncNotifier<TransportSettings> {
  @override
  Future<TransportSettings> build() async => TransportSettings.fromMap(
    await ref.read(cryptoServiceProvider).olm.appSettings(),
  );

  Future<void> _last = Future.value();

  /// Saves run one at a time, in the order they were asked for.
  Future<void> save(TransportSettings settings) =>
      _inTurn(() => _write(settings));

  /// Changes the settings as they are when it is this change's turn, so
  /// that a save made meanwhile is not written over (review of #118: the
  /// transport notes on its own which contacts have the profile). Nothing
  /// is saved if [change] gives back what it got.
  Future<void> change(TransportSettings Function(TransportSettings) to) =>
      _inTurn(() async {
        final now = state.value ?? await future;
        final next = to(now);
        if (!identical(next, now)) await _write(next);
      });

  Future<void> _inTurn(Future<void> Function() work) {
    final done = _last.then((_) => work());
    _last = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _write(TransportSettings settings) async {
    final olm = ref.read(cryptoServiceProvider).olm;
    await olm.ensureAccount();
    await olm.saveAppSettings(settings.toMap());
    state = AsyncData(settings);
    // A shorter time takes effect at once (0010 (B)).
    await pruneHistory(
      olm,
      settings.history,
      await historyNow(),
      ref.read(messageStoreProvider.notifier),
    );
  }

  /// The time that old history is removed by ([HistoryClock]): the phone's
  /// clock, unless it has just jumped forward. What to compare with next
  /// time is saved only when it has changed; if that fails, or the phone
  /// does not say how long it has been on, the clock is used as it is.
  Future<DateTime> historyNow() async {
    final now = ref.read(transportClockProvider)();
    final olm = ref.read(cryptoServiceProvider).olm;
    final phone = await ref.read(phoneUptimeProvider)();
    if (phone == null) return now;
    if (!_clockRead) {
      _clock = HistoryClock.parse(await olm.clockNote());
      _clockRead = true;
    }
    final before = _clock;
    final (:time, :next) = HistoryClock.read(before, now, phone);
    if (!identical(next, before)) {
      _clock = next;
      try {
        await olm.saveClockNote(next.note);
      } on Object {
        // Compared with the same in memory; saved the next time it changes.
      }
    }
    return time;
  }

  HistoryClock? _clock;
  bool _clockRead = false;

  /// Takes everything about the contact [contactId] out of the settings,
  /// in its turn among the saves. [write] saves the new settings together
  /// with something else in one write ([Transport.deleteContact]); a save
  /// that waited before it is in them, and one after it starts from them
  /// (review of #107).
  Future<void> removeContact(
    String contactId,
    Future<void> Function(Map<String, String> settings) write,
  ) => _inTurn(() async {
    final next = (state.value ?? await future).withoutContact(contactId);
    await write(next.toMap());
    state = AsyncData(next);
  });

  /// Removes from the history what is older than [length] allows, or all
  /// of it with [HistoryLength.none]. The messages that go from the disk go
  /// from the open chats too ([MessageStore.removeFinishedBefore]): the
  /// settings say "tas bort ur appen". With [HistoryLength.none] the chat
  /// keeps what it shows until the app is closed, as "Teknisk information"
  /// says, and nothing is kept on disk.
  static Future<void> pruneHistory(
    OlmService olm,
    HistoryLength length,
    DateTime now,
    MessageStore store,
  ) async {
    if (!length.keeps) {
      await olm.clearHistory();
      return;
    }
    final cutoff = length.oldestKept(now);
    if (cutoff == null) return; // [HistoryLength.forever]
    await olm.pruneHistory(cutoff);
    store.removeFinishedBefore(cutoff);
  }
}

final transportSettingsProvider =
    AsyncNotifierProvider<TransportSettingsStore, TransportSettings>(
      TransportSettingsStore.new,
    );

/// Whether the text fields ask the keyboard not to learn
/// ([TransportSettings.incognitoKeyboard], F17). On while the settings are
/// not read.
final incognitoKeyboardProvider = Provider<bool>(
  (ref) =>
      ref.watch(transportSettingsProvider).value?.incognitoKeyboard ?? true,
);

class ServerStatusNotifier extends Notifier<ServerStatus> {
  /// Neutral until the server has answered: the chat says "no server"
  /// from the settings, not from this.
  @override
  ServerStatus build() => ServerStatus.ok;

  void set(ServerStatus status) => state = status;
}

/// How many mailboxes the last round asked for; null before the first. A
/// contact has three for each key it is reached with, so more than three
/// after a new meeting (0029).
final class RoundMailboxes extends Notifier<int?> {
  @override
  int? build() => null;

  void set(int mailboxes) => state = mailboxes;
}

final roundMailboxesProvider = NotifierProvider<RoundMailboxes, int?>(
  RoundMailboxes.new,
);

final serverStatusProvider =
    NotifierProvider<ServerStatusNotifier, ServerStatus>(
      ServerStatusNotifier.new,
    );

/// Counts up when a packet from a contact could not be read, so an open
/// chat reads the failure counters again.
class FailureTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final failureTickProvider = NotifierProvider<FailureTick, int>(FailureTick.new);

/// How many files are on their way in from each contact (by `Contact.id`)
/// that has any: some of their pieces have come, not all (0017). An open
/// chat says so.
class IncomingFiles extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => const {};

  void set(Map<String, int> counts) {
    final same =
        counts.length == state.length &&
        counts.entries.every((e) => state[e.key] == e.value);
    if (!same) state = counts;
  }
}

final incomingFilesProvider = NotifierProvider<IncomingFiles, Map<String, int>>(
  IncomingFiles.new,
);

/// How many of [incomingFilesProvider] are voice messages (0018).
final incomingVoiceProvider = NotifierProvider<IncomingFiles, Map<String, int>>(
  IncomingFiles.new,
);

/// One of a contact's mailboxes to fetch. [age] is 0 for today's, 1 for
/// yesterday's and 2 for the day before's.
typedef InboxMailbox = ({Contact contact, Uint8List mailbox, int age});

/// Sends the outbox and fetches the contacts' mailboxes, only while the app
/// is open (0002, 0004 §9 (b)).
///
/// - **Fetching:** each round, every mailbox (today's, yesterday's and the
///   day before's per contact, [MessagingService.inboxMailboxes]) is fetched
///   once, at its own random time in the interval, with its own connection
///   ([planRound]). The round when the app opens is [openingWindow] long,
///   so a short visit fetches everything once.
/// - **The fast mode** (0016 (B4)): with an interval under a minute, all
///   the mailboxes are asked for in one call that the server holds until a
///   packet comes ([isFast]).
/// - **Sending:** right after a message is saved, and again each round. A
///   packet leaves the outbox only when the server answered `204`, and a
///   retry sends the same bytes (0004 §6).
/// - **`429`:** nothing is sent or fetched until `Retry-After` has passed.
/// - **Nothing in the background:** [pause] stops every timer when the app
///   is not in front, including when the phone is locked.
class Transport {
  /// Put in front of a packet that is not format 3, so the Olm service
  /// counts it as malformed: it is never an Olm type (0 or 1).
  static const int notAPacket = 0xff;

  Transport(this._ref) {
    _ref
      ..listen(transportSettingsProvider, (before, now) {
        // Tor turned off or the port changed: what was said about Orbot
        // may no longer hold, and the next call says how it is.
        final was = before?.value;
        final cur = now.value;
        if (was != null &&
            cur != null &&
            (was.tor != cur.tor ||
                was.torPort != cur.torPort ||
                was.server != cur.server)) {
          // A fetch on its way the old way may take minutes on a slow line:
          // given up, and asked for the new way (review of #174).
          for (final abort in _fetching.values) {
            if (!abort.isCompleted) abort.complete();
          }
          // Not in the way of the new ones: one that is still connecting
          // may take a while to end.
          _fetching.clear();
        }
        if (was != null &&
            cur != null &&
            (was.tor != cur.tor || was.torPort != cur.torPort) &&
            _ref.read(serverStatusProvider) == ServerStatus.noTor) {
          _status(ServerStatus.ok);
        }
        // Not for the note that a contact has got the profile (0015):
        // that is saved once per contact within the hour, and a new round
        // each time would cancel the fetches that had not fired yet.
        if (_running && !_onlyProfileSent(before?.value, now.value)) {
          _restart();
        }
        _quietly(_planProfiles());
      })
      // Keeps the contact list loaded while the transport exists. A new
      // contact gets the profile too (0015, the owner's answer 6).
      ..listen(contactsProvider, (before, now) {
        // In the fast mode a new contact's mailboxes are asked for now, not
        // when the held call ends.
        if (_running && _fastMode && !_sameIds(before, now)) _restart();
        _quietly(_planProfiles());
      });
  }

  static bool _sameIds(List<Contact>? before, List<Contact> now) {
    Set<String> ids(List<Contact>? all) => {
      for (final c in all ?? const <Contact>[])
        if (c.olm != null) c.id,
    };
    final (a, b) = (ids(before), ids(now));
    return a.length == b.length && a.containsAll(b);
  }

  static bool _onlyProfileSent(
    TransportSettings? before,
    TransportSettings? now,
  ) {
    if (before == null || now == null) return false;
    final (a, b) = (before.toMap(), now.toMap());
    if (a['profileSentTo'] == b['profileSentTo']) return false;
    a.remove('profileSentTo');
    b.remove('profileSentTo');
    return a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
  }

  final Ref _ref;
  final List<Timer> _timers = [];
  bool _running = false;

  /// Counts rounds: a round started before a restart schedules nothing.
  int _generation = 0;
  bool _restored = false;

  /// Stays true after the first [restoreSaved], also while [reloadSaved]
  /// reads again: what that finds came now, in a call that threw.
  bool _restoredOnce = false;

  /// True when [restoreSaved] has put what was saved before the app was
  /// closed in the chats. What comes after that is new.
  bool get restored => _restoredOnce;

  /// The round that starts when the app opens fetches every mailbox within
  /// [openingWindow], each at a random moment in it, and the next round
  /// then follows the chosen interval (the owner's decision 2026-11-29 after
  /// helhetsgranskningen, b-B3: with "Varje timme" a short visit fetched
  /// almost nothing). A pause and resume within [openingGuard] of the last
  /// round, such as the screen turning off and on, does not start another
  /// one: the normal round continues instead. Except when the opening round
  /// itself was cut short by the pause, before every fetch had fired: then
  /// it is run again at the resume, since nothing was fetched yet.
  static const Duration openingWindow = Duration(seconds: 5);
  static const Duration openingGuard = Duration(seconds: 30);
  bool _opening = false;
  DateTime? _lastRoundAt;

  /// Fetches of the opening round that have not fired yet.
  int _openingPending = 0;
  DateTime? _busyUntil;
  DateTime? _busyFrom;
  Future<void>? _sending;
  bool _sendAgain = false;

  CryptoService get _crypto => _ref.read(cryptoServiceProvider);
  MessagingService get _messaging => _ref.read(messagingServiceProvider);
  DateTime _now() => _ref.read(transportClockProvider)();

  bool get running => _running;

  /// The app is in front: start a round now.
  void resume() {
    if (_running) return;
    _running = true;
    final last = _lastRoundAt;
    // Also when the clock has been set back since.
    if (last == null || _now().difference(last).abs() >= openingGuard) {
      _opening = true;
    }
    _restart();
    _quietly(_planProfiles());
    // Receipts that could not be written when the app left the front.
    for (final id in _readPending.keys.toList()) {
      _planReceipt(id);
    }
  }

  /// The app is not in front: stop every timer. A request already sent is
  /// let finish, except the call that waits at the server in the fast mode,
  /// which is given up.
  void pause() {
    _running = false;
    // An opening round cut short is run again at the next resume, whatever
    // the guard says: its fetches never fired (review of #73).
    if (_openingPending > 0) _opening = true;
    _openingPending = 0;
    _cancelTimers();
    _cancelProfileTimers();
    _cancelConfirmTimers();
    // What was read is written now, while the vault is still open, and
    // goes with the outbox when the app is next in front (0031).
    _cancelReceiptTimers();
    _quietly(_writeReceipts());
    _abortFast();
  }

  /// Gives up the call that waits at the server (0016): the app is no
  /// longer in front, or a new round takes over.
  void _abortFast() {
    final abort = _fastAbort;
    _fastAbort = null;
    if (abort != null && !abort.isCompleted) abort.complete();
  }

  void dispose() => pause();

  /// Messages saved before the app was closed: the inbox (not yet shown)
  /// and the outbox (not yet sent) (0005 (i)). One read at a time: a second
  /// caller joins the one running.
  Future<void> restoreSaved() {
    if (_restored) return Future.value();
    return _restoring ??= _restore().whenComplete(() => _restoring = null);
  }

  Future<void>? _restoring;

  Future<void> _restore() async {
    final olm = _crypto.olm;
    final store = _ref.read(messageStoreProvider.notifier);
    // The history first (0010 (B)): a message that is both there and still
    // in the inbox or the outbox, after a crash, is shown once. Only what the
    // chosen time keeps, even if a round could not prune.
    final length = (await _ref.read(transportSettingsProvider.future)).history;
    final from = length.oldestKept(
      await _ref.read(transportSettingsProvider.notifier).historyNow(),
    );
    // A contact removed after its messages were read here is not put back
    // in a chat (F17, review of #107).
    final removed = _ref.read(contactsProvider.notifier).isRemoved;
    final kept = <String, List<ChatMessage>>{};
    for (final h in await olm.history()) {
      if (!length.keeps || (from != null && h.at.isBefore(from))) continue;
      final id = await _contactId(h.peer);
      kept.putIfAbsent(id, () => []).add(_messaging.historyMessage(h));
    }
    // The files (0017): those that wait to be sent or shown, and those
    // that are history, by the same time as the messages.
    for (final f in await olm.files()) {
      final at = f.keptAt;
      if (at != null &&
          (!length.keeps || (from != null && at.isBefore(from)))) {
        continue;
      }
      final message = _messaging.fileMessage(f);
      final id = await _contactId(f.peer);
      if (message != null) kept.putIfAbsent(id, () => []).add(message);
    }
    for (final MapEntry(key: id, value: messages) in kept.entries) {
      if (!removed(id)) store.addAll(id, messages);
    }
    for (final m in await olm.inbox()) {
      await _addIncoming(await _contactId(m.peer), m);
    }
    for (final o in await olm.outbox()) {
      final message = _messaging.outgoingMessage(o);
      final id = await _contactId(o.peer);
      if (removed(id)) continue;
      if (message != null) store.add(id, message);
      // A file is shown from what is kept of it, which does not say that
      // its pieces were refused.
      final file = o.file;
      if (file != null && o.refused) {
        store.update(
          id,
          ChatMessage.fileMessageId(file, outgoing: true),
          (m) => m.copyWith(refused: true),
        );
      }
    }
    _restored = true; // only after it worked: a failure is tried again
    _restoredOnce = true;
  }

  /// "Radera alla chattar" (F17): removes what waits to be sent (G15), the
  /// whole history, the messages read but not yet shown (as shown and not
  /// kept), and what the chats show. Kept: a message that is written or
  /// arrives while this runs. The contacts and their sessions stay.
  ///
  /// A restore that is running is waited for first, so it cannot add back
  /// what was read before. A send that is running stops before its next
  /// packet; the one on its way to the server may still arrive there. The
  /// history goes last, after the inbox, so that a message the chat keeps
  /// while this runs goes too.
  Future<void> deleteAllChats() async {
    final olm = _crypto.olm;
    final running = _restoring;
    if (running != null) await running.catchError((_) {});
    // No receipt for what is being removed (0031): what was read and not
    // yet written goes with the chats.
    _cancelReceiptTimers();
    _readPending.clear();
    // A profile that waits goes with the rest of the outbox. The contact
    // is noted as not having it, so that it is planned and sent again.
    final profilesLost = <String>{};
    final List<String> cleared;
    _outboxCleared++;
    _clearingOutbox++;
    // Lowered whatever fails below: otherwise no profile, receipt or
    // confirmation is sent until the app is started again (granskningen
    // 2026-12-27).
    try {
      await _ref.read(contactsProvider.notifier).ready;
      final contacts = _ref.read(contactsProvider);
      for (final out in await olm.outbox()) {
        if (_messaging.profileIn(out.text) == null) continue;
        final contact = _contactFor(contacts, out.peer);
        if (contact != null) profilesLost.add(contact.id);
      }
      cleared = await olm.clearOutbox();
    } finally {
      _clearingOutbox--;
    }
    final unsent = cleared.toSet();
    if (profilesLost.isNotEmpty) {
      await _ref
          .read(transportSettingsProvider.notifier)
          .change((s) => s.withProfileNotSentTo(profilesLost));
    }
    final removed = <String>{};
    for (final m in await olm.inbox()) {
      // A contact's profile that waits is kept, not removed (0015).
      if (await _keepProfile(m)) continue;
      await olm.markShown(m.id);
      removed.add(m.id);
    }
    // The pieces of files that waited went with the rest of the inbox.
    await _pieces.forgetEntries(removed);
    // Received files that were not shown yet go as shown and not kept;
    // those that waited to be sent went with the outbox, and the rest go
    // with the history (0017).
    for (final f in await olm.files()) {
      if (!f.outgoing && f.keptAt == null) {
        await olm.markFileShown(f.peer, f.id);
      }
    }
    await olm.clearHistory();
    // A file that is still kept, sent or received after its turn above,
    // stays in its chat.
    final left = {
      for (final f in await olm.files())
        (
          await _contactId(f.peer),
          ChatMessage.fileMessageId(f.id, outgoing: f.outgoing),
        ),
    };
    _ref.read(chatFilesProvider).forgetAll();
    _ref.invalidate(chatTextDraftProvider);
    _ref.read(voicePlayingProvider.notifier).stop().ignore();
    _ref
        .read(messageStoreProvider.notifier)
        .removeWhereIn(
          (contactId, m) => m.file != null
              ? !left.contains((contactId, m.id))
              : m.outgoing
              ? !m.pending || unsent.contains(m.savedId)
              : m.savedId == null || removed.contains(m.savedId),
        );
  }

  /// Counts [deleteAllChats]: a send that started before stops.
  int _outboxCleared = 0;

  /// Above zero while [deleteAllChats] reads and empties the outbox: no
  /// profile is put in it meanwhile.
  int _clearingOutbox = 0;

  /// For tests.
  bool get clearingOutbox => _clearingOutbox > 0;

  /// Removes [contact] (F17, G15): the contact, its sessions, its chat and
  /// history, what waits to be sent to it, and what the settings keep
  /// about it, the last in the same write. The contact leaves the list
  /// first, so nothing more is read from it or sent to it; a packet on its
  /// way to the server may still arrive there. If removing fails, the
  /// saved contacts are listed again and the error is passed on.
  ///
  /// Nothing is said to the contact, and nothing is removed from the
  /// server: what waits there is not fetched and goes after 48 hours.
  Future<void> deleteContact(Contact contact) async {
    final saved = contact.olm;
    if (saved == null) return;
    final running = _restoring;
    if (running != null) await running.catchError((_) {});
    final contacts = _ref.read(contactsProvider.notifier);
    contacts.remove(contact.id);
    try {
      // The settings go in the same write, in their turn among the saves.
      await _ref
          .read(transportSettingsProvider.notifier)
          .removeContact(
            contact.id,
            (settings) => _crypto.olm.removeContact(
              saved.identityKey,
              settings: settings,
            ),
          );
    } catch (_) {
      contacts.keepAfterAll(contact.id);
      try {
        await contacts.reload();
      } catch (_) {}
      rethrow;
    }
    _ref.read(messageStoreProvider.notifier).removeChat(contact.id);
    _ref.read(contactProfilesProvider.notifier).forget(contact.id);
    _ref.read(chatFilesProvider).forgetContact(contact.id);
    _messaging.forgetContact(contact.id);
    _ref.invalidate(chatTextDraftProvider(contact.id));
    _ref.invalidate(chatImageDraftProvider(contact.id));
    // Nothing of theirs is recorded for, or played, any more (0018).
    _ref.invalidate(voiceDraftProvider(contact.id));
    _ref.read(voicePlayingProvider.notifier).stop().ignore();
    await _pieces.forget(contact.id);
  }

  /// Reads the inbox and the outbox again, also after [restoreSaved] has
  /// run: a call that threw may still have saved (olm_service.dart), and
  /// what it saved is shown now, not at the next start (helhetsgranskningen
  /// 2026-11, a-5). If this fails too, the next round tries again.
  Future<void> reloadSaved() async {
    // A read that started before the save landed may finish after it and
    // must not count: wait for it, then read again (review of #78).
    final running = _restoring;
    if (running != null) await running.catchError((_) {});
    _restored = false;
    return restoreSaved();
  }

  /// Adds a read message to the chat. A second message with the same ID is
  /// not shown, so it is removed from the inbox at once: no text stays on
  /// disk that will never be shown (0005 (i)). The same inbox entry read
  /// again, by [reloadSaved], is no duplicate: it stays in the inbox until
  /// the chat has shown it, and is kept in the history then (a-5, the
  /// review of #62).
  Future<void> _addIncoming(String contactId, OlmIncoming m) async {
    // Removed while the packet was read: its message went with it (F17).
    if (_ref.read(contactsProvider.notifier).isRemoved(contactId)) return;
    if (await _keepProfile(m)) return;
    // The packet that confirms a meeting (0029) has nothing to show.
    if (_messaging.isConfirmation(m.text)) {
      await _crypto.olm.markShown(m.id);
      return;
    }
    // A read receipt (0031) has nothing to show either: what it names is
    // marked as read first, so a crash between the two reads it again.
    final receipt = _messaging.receiptIn(m.text);
    if (receipt != null) {
      await _applyReceipt(contactId, m.peer, receipt);
      await _crypto.olm.markShown(m.id);
      return;
    }
    // A piece of a file (0017) is never a message in the chat.
    if (await _pieces.add(contactId, m)) return;
    final store = _ref.read(messageStoreProvider.notifier);
    final message = _messaging.incomingMessage(m);
    if (store.add(contactId, message)) return;
    final sameEntry = store
        .forContact(contactId)
        .any((x) => x.id == message.id && x.savedId == m.id);
    if (!sameEntry) await _crypto.olm.markShown(m.id);
  }

  /// The pieces of files on their way in (0017). OGRANSKAT (0017).
  late final IncomingPieces _pieces = IncomingPieces(
    sha256: _crypto.sha256,
    markShown: (id) => _crypto.olm.markShown(id),
    onFile: _fileEnded,
    now: _now,
    onChange: () {
      _ref.read(incomingFilesProvider.notifier).set(_pieces.waitingByContact);
      _ref
          .read(incomingVoiceProvider.notifier)
          .set(_pieces.voiceWaitingByContact);
    },
  );

  /// A file that came in pieces has ended (0017, "Mottagaren" 4 to 7).
  ///
  /// - A whole picture that the app's own check accepts
  ///   ([ChatImage.checkReceived]), or a whole voice message that it
  ///   accepts ([VoiceClip.check]), is kept ([OlmService.keepFile]) before
  ///   this returns, and is a message in the chat that waits to be shown.
  ///   After a crash the same file comes again: it is kept once, and the
  ///   chat has it once.
  /// - Anything else gives one message that says what happened, until the
  ///   app is closed. Nothing is kept.
  ///
  /// OGRANSKAT (0017).
  Future<void> _fileEnded(ReceivedFile file) async {
    final contacts = _ref.read(contactsProvider.notifier);
    if (contacts.isRemoved(file.contactId)) return;
    final handler = _ref.read(receivedFileHandlerProvider);
    if (handler != null) return handler(file);
    // The saved contacts may not be read yet when the inbox is restored.
    await contacts.ready;
    if (contacts.isRemoved(file.contactId)) return;
    final peer = contacts.byId(file.contactId)?.olm?.identityKey;
    // A whole file and no contact to keep it for: the pieces stay.
    if (peer == null && file.outcome == FileOutcome.whole) {
      throw StateError('No contact for a file');
    }
    final (kind, sentAt, bytes) = (file.kind, file.sentAt, file.bytes);
    // The app's own check of the whole file, by what it says it is.
    final checked = file.outcome != FileOutcome.whole || bytes == null
        ? null
        : switch (kind) {
            PieceKind.image => ChatImage.checkReceived(bytes),
            PieceKind.voice => VoiceClip.check(bytes) == null ? null : bytes,
            null => null,
          };
    final id = ChatMessage.fileMessageId(file.wholeId, outgoing: false);
    final store = _ref.read(messageStoreProvider.notifier);
    if (checked == null || peer == null || kind == null || sentAt == null) {
      store.add(
        file.contactId,
        ChatMessage(
          id: id,
          outgoing: false,
          sentAt: (sentAt ?? _now()).toLocal(),
          text: null,
          file: ChatFile(
            file.wholeId,
            kind: kind ?? PieceKind.image,
            problem: file.outcome == FileOutcome.expired
                ? ChatFileProblem.incomplete
                : ChatFileProblem.unreadable,
          ),
        ),
      );
      return;
    }
    await _crypto.olm.keepFile(
      peer,
      id: file.wholeId,
      kind: kind.wire,
      sentAt: sentAt,
      bytes: checked,
      asksReceipt: file.asksReceipt,
    );
    store.add(
      file.contactId,
      ChatMessage(
        id: id,
        outgoing: false,
        sentAt: sentAt.toLocal(),
        text: null,
        placedAt: sentAt.isAfter(_now()) ? _now() : null,
        shown: false,
        file: ChatFile(file.wholeId, kind: kind),
        asksReceipt: file.asksReceipt,
      ),
    );
  }

  /// A piece of the file [fileId] to [contact] has left the outbox. When
  /// it was the last one the file is sent, and the chat says so.
  Future<void> _pieceSent(
    Contact contact,
    Uint8List peer,
    String fileId,
  ) async {
    final file = (await _crypto.olm.files())
        .where((f) => f.outgoing && f.id == fileId && _same(f.peer, peer))
        .firstOrNull;
    // Still there and without a time: other pieces wait.
    if (file != null && file.keptAt == null) return;
    _ref
        .read(messageStoreProvider.notifier)
        .update(
          contact.id,
          ChatMessage.fileMessageId(fileId, outgoing: true),
          (m) => m.copyWith(pending: false, keptAt: file?.keptAt ?? _now()),
        );
  }

  /// The user's own profile goes to each contact at a random time of its
  /// own within [profileWindow] from when it was changed, or from the
  /// meeting for a new contact, and only while the app is open (0015 (C2)
  /// and the owner's answer 6). So the server never sees one packet to
  /// every contact within a few seconds. What was due while the app was
  /// closed is sent when it opens, spread over [profileCatchUp] or more,
  /// and never two in the same second. While the server does not answer
  /// no profile is encrypted: otherwise they would all wait in the outbox
  /// and go in the same moment when it answers again.
  static const Duration profileWindow = Duration(hours: 1);
  static const Duration profileCatchUp = Duration(minutes: 1);

  final List<Timer> _profileTimers = [];

  /// When each waiting contact (by [Contact.id]) gets the profile. Kept
  /// while the app runs, so a new plan moves nothing; drawn again after a
  /// restart of the app.
  final Map<String, DateTime> _profileDue = {};
  int _profileDueSerial = 0;
  int _profilePlan = 0;

  /// The timers that wait to send the profile, for tests.
  List<Timer> get profileTimers => List.unmodifiable(_profileTimers);

  void _cancelProfileTimers() {
    for (final t in _profileTimers) {
      t.cancel();
    }
    _profileTimers.clear();
  }

  /// Plans a timer for every contact that has not got the profile yet.
  /// Run again whenever the settings or the contacts change: the times
  /// already drawn stay.
  Future<void> _planProfiles() async {
    final plan = ++_profilePlan;
    _cancelProfileTimers();
    if (!_running) return;
    final settings = await _settingsNow();
    final profile = settings.profile;
    if (profile == null || settings.server == null) return;
    await _ref.read(contactsProvider.notifier).ready;
    if (!_running || plan != _profilePlan) return;
    if (_profileDueSerial != profile.serial) {
      _profileDue.clear();
      _profileDueSerial = profile.serial;
    }
    final waiting = [
      for (final c in _ref.read(contactsProvider))
        if (c.olm != null &&
            !settings.profileSentTo.contains(c.id) &&
            !settings.isBlocked(c.id))
          c,
    ];
    _profileDue.removeWhere((id, _) => !waiting.any((c) => c.id == id));
    if (waiting.isEmpty) return;
    final now = _now();
    final random = _ref.read(transportRandomProvider);
    final late = <Contact>[];
    final seconds = <int>{};
    final after = <String, int>{};
    for (final c in waiting) {
      var due = _profileDue[c.id];
      if (due == null) {
        // The hour starts at the change, or at the meeting if that was
        // later. A clock that was wrong then gives a time outside the
        // hour ahead: such a time is drawn from now instead.
        final changed = settings.profileChangedAt ?? now;
        var from = c.verifiedAt.isAfter(changed) ? c.verifiedAt : changed;
        if (from.isAfter(now)) from = now;
        due = from.add(
          Duration(seconds: random.nextInt(profileWindow.inSeconds)),
        );
        _profileDue[c.id] = due;
      }
      final wait = due.difference(now).inSeconds;
      if (wait <= 0) {
        late.add(c);
      } else {
        after[c.id] = _freeSecond(seconds, wait);
      }
    }
    // What is late is spread too: at least two seconds each on average.
    final catchUp = late.length * 2 > profileCatchUp.inSeconds
        ? late.length * 2
        : profileCatchUp.inSeconds;
    for (final c in late) {
      final wait = _freeSecond(seconds, 1 + random.nextInt(catchUp));
      after[c.id] = wait;
      // Kept like the others, so that the next plan moves nothing.
      _profileDue[c.id] = now.add(Duration(seconds: wait));
    }
    final timer = _ref.read(transportTimerProvider);
    final serial = profile.serial;
    for (final MapEntry(key: id, value: wait) in after.entries) {
      _profileTimers.add(
        timer(
          Duration(seconds: wait),
          () => _quietly(_sendProfileTo(id, serial)),
        ),
      );
    }
  }

  /// The settings as they are now. Not the provider's future alone: a
  /// listener runs while the new value is being set, and the future can
  /// still give the one before (seen in CI for #118).
  Future<TransportSettings> _settingsNow() async {
    await null;
    return _ref.read(transportSettingsProvider).value ??
        await _ref.read(transportSettingsProvider.future);
  }

  /// [wanted], or the first second after it that no other profile has.
  static int _freeSecond(Set<int> taken, int wanted) {
    var second = wanted;
    while (!taken.add(second)) {
      second++;
    }
    return second;
  }

  /// Encrypts the profile for one contact, saves it in the outbox, notes
  /// that the contact has it, and sends. After a crash before the note is
  /// saved the contact gets the same profile once more, which changes
  /// nothing there: the number is the same.
  Future<void> _sendProfileTo(String contactId, int serial) async {
    if (!_running) return;
    final store = _ref.read(transportSettingsProvider.notifier);
    final settings = await _settingsNow();
    if (!_running) return;
    final profile = settings.profile;
    if (profile == null ||
        profile.serial != serial ||
        settings.profileSentTo.contains(contactId) ||
        settings.isBlocked(contactId)) {
      return;
    }
    final contact = _ref.read(contactsProvider.notifier).byId(contactId);
    if (contact == null || contact.olm == null) return;
    if (_profilesMustWait() || _clearingOutbox > 0) {
      // The timer is spent: the plan gives this contact a new one.
      _quietly(_planProfiles());
      return;
    }
    final cleared = _outboxCleared;
    try {
      await _messaging.sendProfile(contact: contact, profile: profile);
    } catch (_) {
      _quietly(_planProfiles());
      rethrow;
    }
    if (cleared != _outboxCleared) {
      // The outbox was emptied meanwhile, perhaps with this profile in
      // it: not noted as sent. At worst the contact gets it twice.
      _quietly(_planProfiles());
      return;
    }
    _profileDue.remove(contactId);
    // Saving the note makes the plan again, through the settings listener.
    // Not for a contact removed meanwhile: its id must not come back.
    final contacts = _ref.read(contactsProvider.notifier);
    await store.change(
      (s) =>
          s.profileSerial == serial &&
              !s.profileSentTo.contains(contactId) &&
              !contacts.isRemoved(contactId)
          ? s.withProfileSentTo(contactId)
          : s,
    );
    if (_running) sendSoon();
  }

  /// True while a profile put in the outbox now would not go on its own:
  /// the server did not answer last time or asked the app to wait, or a
  /// send is on its way and may end that way.
  bool _profilesMustWait() {
    if (_isBusy() || _sending != null) return true;
    final status = _ref.read(serverStatusProvider);
    return status == ServerStatus.unavailable ||
        status == ServerStatus.noTor ||
        status == ServerStatus.busy;
  }

  /// If [m] is a contact's profile (0015): keeps it, in a vault entry of
  /// its own and only if its number is the highest so far, and then takes
  /// it off the inbox. It is never a message in the chat and never kept in
  /// the history. After a crash in between, the entry is still in the
  /// inbox and is kept again at the next start. False for anything else.
  Future<bool> _keepProfile(OlmIncoming m) async {
    final profile = _messaging.profileIn(m.text);
    if (profile == null) return false;
    await _ref.read(contactProfilesProvider.notifier).keep(m.peer, profile);
    await _crypto.olm.markShown(m.id);
    return true;
  }

  /// "Ta bort" on a message the server refused: it leaves the outbox and
  /// the chat, a file with all its pieces. Nothing happens if it was taken
  /// by the server meanwhile.
  Future<void> removeRefused(String contactId, ChatMessage message) async {
    final file = message.file?.id;
    final peer = _ref
        .read(contactsProvider.notifier)
        .byId(contactId)
        ?.olm
        ?.identityKey;
    if (peer == null) return;
    // Not while a piece of it may be on its way.
    await _sending?.catchError((_) {});
    final String? entry;
    if (file == null) {
      entry = message.savedId;
    } else {
      entry = (await _crypto.olm.outbox())
          .where((o) => o.file == file && _same(o.peer, peer))
          .firstOrNull
          ?.id;
    }
    if (entry == null) return;
    if ((await _crypto.olm.removeFromOutbox(entry)).isEmpty) return;
    _ref
        .read(messageStoreProvider.notifier)
        .removeWhereIn((id, m) => id == contactId && m.id == message.id);
  }

  /// Sends everything in the outbox, in order. A full mailbox (507) skips
  /// the rest for that contact only, a packet that the server refuses only
  /// that message or file; 429 or no answer stops everything.
  Future<void> sendPending() {
    final running = _sending;
    if (running != null) {
      _sendAgain = true;
      return running;
    }
    return _sending = () async {
      try {
        do {
          _sendAgain = false;
          await _sendOutbox();
        } while (_sendAgain);
      } finally {
        _sending = null;
      }
    }();
  }

  Future<void> _sendOutbox() async {
    if (!_hasServer() || _isBusy()) return;
    await _ref.read(contactsProvider.notifier).ready;
    final contacts = _ref.read(contactsProvider);
    final store = _ref.read(messageStoreProvider.notifier);
    final keep = (await _ref.read(transportSettingsProvider.future)).history;
    final full = <String>{};
    final waits = <String>{};
    final refusedFiles = <String>{};
    final cleared = _outboxCleared;
    final removed = _ref.read(contactsProvider.notifier).isRemoved;
    for (final out in await _crypto.olm.outbox()) {
      final contact = _contactFor(contacts, out.peer);
      if (contact == null ||
          full.contains(contact.id) ||
          waits.contains(contact.id)) {
        continue;
      }
      // Refused before, or a piece of a file that was refused just now.
      if (out.refused || refusedFiles.contains(out.file)) continue;
      // A blocked contact's messages wait in the outbox until it is
      // unblocked (F17). Read for each message, so that a block saved
      // while this loop sends stops the rest (review of #98).
      if ((await _blocked()).contains(contact.id)) continue;
      // 0029: the outer lock is laid now, with today's mailbox and a new
      // nonce, for a contact that is sent to with the meeting's key.
      final sealed = await _crypto.olm.sealForRelay(out, now: _now());
      final Uint8List packet;
      if (sealed != null) {
        packet = sealed;
      } else {
        // Version 3 only for a contact that has it and has no confirmed
        // meeting (no downgrade, 0025). Anything else is left unsent: the
        // packet or the contact is gone, or the state changed just now.
        final fresh = await _freshContact(contact.id);
        if (fresh == null ||
            fresh.addressingKey == null ||
            !fresh.receivesV3 ||
            fresh.meeting == OlmMeetingState.confirmed) {
          continue;
        }
        packet = PacketV3.wrap(
          await _messaging.outgoingMailbox(contact),
          out.packet,
        );
      }
      // Last, with nothing awaited between this and the request (review of
      // #107). "Radera alla chattar" emptied the outbox while this was
      // sending: the rest of what was read from it is not sent (F17, G15).
      if (cleared != _outboxCleared) {
        _sendAgain = true; // what was written after it is still sent
        return;
      }
      if (removed(contact.id)) continue;
      // Made anew for each packet, from the settings as they are now: with
      // Tor turned on, or another server chosen, while this loop sends, the
      // rest goes the new way (kodgranskningen 2026-12-07, finding 6).
      final client = _client();
      if (client == null) return;
      final error = await _call(
        () => client.drop(packet.sublist(1, 17), packet),
      );
      if (error is RelayFull) {
        full.add(contact.id); // keep the order for this contact
        continue;
      }
      if (error is RelayRefused) {
        // Only this message, or this file: what comes after it goes on
        // (granskningen 2026-12-27). Saved before that, since it must not
        // go later ([OlmService.markRefused]).
        final fileId = out.file;
        final id = fileId != null
            ? ChatMessage.fileMessageId(fileId, outgoing: true)
            : _messaging.outgoingMessage(out)?.id;
        if (id != null) {
          await _crypto.olm.markRefused(out.id);
          if (fileId != null) refusedFiles.add(fileId);
          store.update(contact.id, id, (m) => m.copyWith(refused: true));
        } else if (_messaging.isConfirmation(out.text)) {
          // Nothing goes past the packet that confirms a meeting (0029).
          waits.add(contact.id);
        } else {
          // A profile, a receipt, or a message that was sent once already:
          // nothing in the chat says that it waits, so nobody could remove
          // it.
          await _crypto.olm.removeFromOutbox(out.id);
        }
        continue;
      }
      if (error != null) return;
      void shownAsSent() {
        final message = _messaging.outgoingMessage(out);
        if (message != null) {
          store.update(
            contact.id,
            message.id,
            (m) => m.copyWith(
              pending: false,
              clearSavedId: true,
              keptAt: _now(),
              // Where "read" is saved, if the history keeps it (0031).
              historyId: out.id,
            ),
          );
        }
      }

      final fileId = out.file;
      try {
        // A file that is not kept leaves the vault with its last piece
        // (0017): the chat holds it in memory from before that.
        if (fileId != null && !keep.keeps) {
          await _ref
              .read(chatFilesProvider)
              .hold(contact, fileId, outgoing: true);
        }
        // A profile (0015) is never kept in the history.
        await _crypto.olm.markSent(
          out.id,
          keep:
              keep.keeps &&
              _messaging.profileIn(out.text) == null &&
              !_messaging.isConfirmation(out.text) &&
              _messaging.receiptIn(out.text) == null,
        );
      } catch (_) {
        // The call may have saved although it threw (olm_service.dart). If
        // the message has left the outbox it was sent, and the chat says
        // so now, not at the next start (helhetsgranskningen 2026-11, a-5,
        // review of #78). The original error is the one kept.
        if (await _leftOutbox(out.id)) {
          shownAsSent();
          if (fileId != null) {
            try {
              await _pieceSent(contact, out.peer, fileId);
            } catch (_) {}
          }
        }
        rethrow;
      }
      shownAsSent();
      if (fileId != null) await _pieceSent(contact, out.peer, fileId);
    }
    // Another contact's success must not hide a message that waits.
    if (full.isNotEmpty) _status(ServerStatus.full);
  }

  /// True only if the outbox could be read and [id] is no longer in it.
  Future<bool> _leftOutbox(String id) async {
    try {
      return !(await _crypto.olm.outbox()).any((o) => o.id == id);
    } catch (_) {
      return false;
    }
  }

  /// Fetches one mailbox of [contact] and reads every packet in it. Not
  /// for a blocked or a removed contact (F17).
  ///
  /// With [older], the answer is read only after it has completed, and not
  /// at all if it says false: the same contact's older mailbox was not read
  /// to the end. Olm keeps 40 skipped keys, so with a newer packet read
  /// first the oldest of more than 40 before it were lost for good
  /// (granskningen 2026-12-27; 0016, the owner's answer 10). The packets
  /// stay on the server and come in the next round.
  ///
  /// Returns whether the mailbox was read to the end.
  Future<bool> fetch(
    Contact contact,
    Uint8List mailbox, {
    Future<bool>? older,
  }) async {
    final olm = contact.olm;
    if (!_hasServer() || olm == null || _isBusy()) return false;
    final removed = _ref.read(contactsProvider.notifier).isRemoved;
    if (removed(contact.id)) return false;
    if ((await _blocked()).contains(contact.id)) return false;
    final key = _hexOf(mailbox);
    final after = (await _cursors())[key];
    // After the last wait, so that a change of the settings (Tor turned on)
    // meanwhile holds for this request too, as in [_sendOutbox].
    final client = _client(own: true);
    if (client == null) return false;
    // A large answer on a slow line can take longer than the interval. It
    // is not asked for once more meanwhile: the two would share the line,
    // and neither might end.
    final settings = _ref.read(transportSettingsProvider).value;
    final way = (settings?.server, settings?.tor, key);
    if (_fetching.containsKey(way)) return false;
    final abort = _fetching[way] = Completer<void>();
    final started = _now();
    late RelayFetch got;
    try {
      if (await _call(
            () async => got = await client.fetchAfter(
              mailbox,
              after,
              abort: abort.future,
            ),
            givenUp: () => abort.isCompleted,
          ) !=
          null) {
        return false;
      }
      if (older != null && !await older) return false;
    } finally {
      if (identical(_fetching[way], abort)) _fetching.remove(way);
    }
    // Blocked while the fetch was on its way: nothing is read. Fetching
    // removes nothing from the server, so the packets wait there as for
    // any blocked contact (review of #98).
    if ((await _blocked()).contains(contact.id)) return false;
    final (:packets, :cursor) = (packets: got.packets, cursor: got.cursor);
    if (!await _readBox(contact, olm.identityKey, key, packets, cursor)) {
      return false;
    }
    await _boxFetched(contact, key, started);
    return true;
  }

  /// The mailboxes (hex) that [fetch] is asking for now, and which way.
  /// Each is given up when the server, Tor or its port changes.
  final Map<(Uri?, bool?, String), Completer<void>> _fetching = {};

  /// When each mailbox (hex) was last fetched and read to the end.
  final Map<String, DateTime> _fetchedAt = {};

  /// 0029, "Befintliga kontakter": what a contact had before the newest
  /// confirmed meeting is erased 48 hours after the contact was seen to
  /// have switched, and only after every mailbox of the contact has been
  /// fetched once more. OGRANSKAT (0029).
  Future<void> _boxFetched(Contact contact, String key, DateTime at) async {
    _fetchedAt[key] = at;
    final olm = contact.olm;
    if (olm == null) return;
    final fresh = await _freshContact(contact.id);
    if (fresh == null || fresh.meeting != OlmMeetingState.confirmed) return;
    DateTime? oldest;
    for (final box in [
      if (fresh.receivesV3) ...await _messaging.inboxMailboxes(contact),
      for (final m in await _messaging.meetingInbox(contact)) m.mailbox,
    ]) {
      final fetched = _fetchedAt[_hexOf(box)];
      if (fetched == null) return;
      if (oldest == null || fetched.isBefore(oldest)) oldest = fetched;
    }
    if (oldest == null) return;
    if (await _crypto.olm.closeOldLocks(olm.identityKey, fetchedAt: oldest)) {
      await _ref.read(contactsProvider.notifier).reload();
    }
  }

  Future<OlmContact?> _freshContact(String id) async =>
      (await _crypto.olm.contacts()).where((c) => c.id == id).firstOrNull;

  // ---- Read receipts (0031). OGRANSKAT (0031).

  /// The shortest a receipt waits before it is written.
  static const Duration receiptShortest = Duration(seconds: 2);

  /// What this phone has shown and not yet written a receipt for, per
  /// contact: the IDs of texts and of files. In memory only: what is not
  /// written before the app is closed gets no receipt.
  final Map<String, ({Set<String> texts, Set<String> files})> _readPending = {};

  /// What a receipt has been planned or written for since the app started,
  /// per contact, so that the same message is never named twice.
  final Map<String, Set<String>> _receipted = {};
  final Map<String, Timer> _receiptTimers = {};

  /// The timers that wait to write a receipt, for tests.
  Map<String, Timer> get receiptTimers => Map.unmodifiable(_receiptTimers);

  void _cancelReceiptTimers() {
    for (final t in _receiptTimers.values) {
      t.cancel();
    }
    _receiptTimers.clear();
  }

  /// The open chat with [contactId] has shown these messages from the
  /// contact, and each of them asked for a receipt (0031). One receipt is
  /// written for all that is read within a short random time, and only if
  /// read receipts are on, now and when it is written. Nothing for a
  /// blocked or a removed contact.
  Future<void> noteRead(
    String contactId, {
    Iterable<String> texts = const [],
    Iterable<String> files = const [],
  }) async {
    final settings = await _settingsNow();
    if (!settings.readReceipts || settings.isBlocked(contactId)) return;
    if (_ref.read(contactsProvider.notifier).isRemoved(contactId)) return;
    final done = _receipted.putIfAbsent(contactId, () => {});
    final pending = _readPending.putIfAbsent(
      contactId,
      () => (texts: {}, files: {}),
    );
    for (final id in texts) {
      if (_usableReceiptId(id) && done.add('t:$id')) pending.texts.add(id);
    }
    for (final id in files) {
      if (_usableReceiptId(id) && done.add('f:$id')) pending.files.add(id);
    }
    if (pending.texts.isEmpty && pending.files.isEmpty) {
      _readPending.remove(contactId);
      return;
    }
    if (_running) _planReceipt(contactId);
  }

  /// The length of the app's own IDs (`newId`). A receipt names only IDs
  /// of that length or shorter, so that what the contact chose cannot make
  /// the receipt larger than 0031 says: up to [ReceiptPayload.smallIds] in
  /// the smallest packet, and never more than the second smallest.
  static const int receiptIdLength = 32;

  /// Only hex digits, as `newId` makes them: other characters may take
  /// several bytes each in the receipt (granskningen 2026-12-27).
  static bool _usableReceiptId(String id) =>
      id.length <= receiptIdLength && _hexId.hasMatch(id);
  static final _hexId = RegExp(r'^[0-9a-f]+$');

  void _planReceipt(String contactId) {
    if (!_running || _receiptTimers.containsKey(contactId)) return;
    final random = _ref.read(transportRandomProvider);
    final timer = _ref.read(transportTimerProvider);
    final window = _ref.read(receiptWindowProvider);
    final extra = window.inMilliseconds - receiptShortest.inMilliseconds;
    final after =
        receiptShortest +
        Duration(milliseconds: extra > 0 ? random.nextInt(extra + 1) : 0);
    _receiptTimers[contactId] = timer(after, () {
      _receiptTimers.remove(contactId);
      _quietly(
        _writeReceipts(only: contactId).then((_) {
          if (_running) sendSoon();
        }),
      );
    });
  }

  /// Writes the receipts that wait, for [only] or for every contact, and
  /// saves them in the outbox. One writer at a time.
  Future<void> _writeReceipts({String? only}) => _receiptWriting =
      _receiptWriting.catchError((_) {}).then((_) => _writeReceiptsNow(only));
  Future<void> _receiptWriting = Future.value();

  Future<void> _writeReceiptsNow(String? only) async {
    final ids = only == null ? _readPending.keys.toList() : [only];
    for (final id in ids) {
      final pending = _readPending[id];
      if (pending == null) continue;
      final settings = await _settingsNow();
      final contacts = _ref.read(contactsProvider.notifier);
      final contact = contacts.byId(id);
      // Off, blocked or gone since it was read: no receipt, now or later.
      if (!settings.readReceipts ||
          settings.isBlocked(id) ||
          contacts.isRemoved(id) ||
          contact == null ||
          contact.olm == null) {
        _readPending.remove(id);
        continue;
      }
      // "Radera alla chattar" is emptying the outbox: tried again soon.
      if (_clearingOutbox > 0) {
        _planReceipt(id);
        continue;
      }
      final texts = pending.texts.toList();
      final files = pending.files.toList();
      try {
        while (texts.isNotEmpty || files.isNotEmpty) {
          final t = texts.take(ReceiptPayload.maxIds).toList();
          final f = files.take(ReceiptPayload.maxIds - t.length).toList();
          await _messaging.sendReceipt(contact, texts: t, files: f);
          // Saved: these are not written again if a later part fails.
          texts.removeRange(0, t.length);
          files.removeRange(0, f.length);
          pending.texts.removeAll(t);
          pending.files.removeAll(f);
        }
      } catch (_) {
        // One contact's failure (a locked phone) does not stop the
        // others: what is left waits, and is planned again.
        _planReceipt(id);
        continue;
      }
      if (pending.texts.isEmpty && pending.files.isEmpty) {
        _readPending.remove(id);
      }
    }
  }

  /// A receipt from [contactId] (0031): the sent messages it names are
  /// marked as read, in the chat and where they are kept. Only with read
  /// receipts on: the one who has them off sees none. A message that is
  /// not this contact's, not sent yet or not known changes nothing, so a
  /// receipt can never mark more than the contact's own chat.
  Future<void> _applyReceipt(
    String contactId,
    Uint8List peer,
    ReceiptPayload receipt,
  ) async {
    if (!(await _settingsNow()).readReceipts) return;
    final store = _ref.read(messageStoreProvider.notifier);
    final sent = {
      for (final m in store.forContact(contactId))
        if (m.outgoing && !m.pending) m.id: m,
    };
    final historyIds = <String>[];
    final fileIds = <String>[];
    for (final id in receipt.texts) {
      final m = sent[id];
      if (m == null || m.file != null || m.read) continue;
      store.update(contactId, m.id, (m) => m.copyWith(read: true));
      final kept = m.historyId;
      if (kept != null) historyIds.add(kept);
    }
    for (final id in receipt.files) {
      final m = sent[ChatMessage.fileMessageId(id, outgoing: true)];
      if (m == null || m.file == null || m.read) continue;
      store.update(contactId, m.id, (m) => m.copyWith(read: true));
      fileIds.add(id);
    }
    if (historyIds.isEmpty && fileIds.isEmpty) return;
    await _crypto.olm.markRead(peer, messages: historyIds, files: fileIds);
  }

  // ---- The confirmation packet (0029, "Bekräftelsen"). OGRANSKAT (0029).

  final Map<String, Timer> _confirmTimers = {};

  /// The time the app must still be open before each planned confirmation
  /// goes, and when its timer was started. Drawn once: a pause keeps what
  /// is left, so the wait counts the time the app is open and does not
  /// start over each time the screen goes off. Kept in memory only; a new
  /// start of the app draws again.
  final Map<String, Duration> _confirmLeft = {};
  final Map<String, DateTime> _confirmStarted = {};

  /// The clock the timers were started with. Read when they are planned,
  /// since [pause] may run where no provider can be read (on dispose).
  DateTime Function()? _confirmClock;

  /// The timers that wait to send a confirmation packet, for tests.
  Map<String, Timer> get confirmTimers => Map.unmodifiable(_confirmTimers);

  void _cancelConfirmTimers() {
    final now = (_confirmClock ?? DateTime.now)();
    for (final MapEntry(key: id, value: t) in _confirmTimers.entries) {
      t.cancel();
      final left = _confirmLeft[id];
      final started = _confirmStarted.remove(id);
      if (left == null || started == null) continue;
      // Never more than was drawn (a clock set back), never under a second.
      final rest = left - now.difference(started);
      _confirmLeft[id] = rest > left
          ? left
          : rest < const Duration(seconds: 1)
          ? const Duration(seconds: 1)
          : rest;
    }
    _confirmTimers.clear();
  }

  /// Plans a confirmation packet for every contact that is due one, at a
  /// random time within the hour, as the profile (0015 (C2)).
  Future<void> _planConfirmations() async {
    if (!_running) return;
    final settings = await _settingsNow();
    if (!_running || settings.server == null) return;
    final due = {
      for (final c in await _crypto.olm.contacts())
        if (c.confirmationDue && !settings.isBlocked(c.id)) c.id,
    };
    _confirmTimers.removeWhere((id, t) {
      if (due.contains(id)) return false;
      t.cancel();
      return true;
    });
    // Paused while the contacts were read: no timer counts a closed app.
    if (!_running) return;
    _confirmLeft.removeWhere((id, _) => !due.contains(id));
    _confirmStarted.removeWhere((id, _) => !due.contains(id));
    final random = _ref.read(transportRandomProvider);
    final timer = _ref.read(transportTimerProvider);
    final window = _ref.read(confirmationWindowProvider);
    final clock = _ref.read(transportClockProvider);
    _confirmClock = clock;
    for (final id in due) {
      if (_confirmTimers.containsKey(id)) continue;
      final after = _confirmLeft[id] ??= Duration(
        seconds: 1 + random.nextInt(window.inSeconds),
      );
      _confirmStarted[id] = clock();
      _confirmTimers[id] = timer(after, () {
        _confirmTimers.remove(id);
        _confirmLeft.remove(id);
        _confirmStarted.remove(id);
        _quietly(_sendConfirmationTo(id));
      });
    }
  }

  Future<void> _sendConfirmationTo(String id) async {
    if (!_running) return;
    final settings = await _settingsNow();
    if (!_running || settings.isBlocked(id)) return;
    final contact = _ref.read(contactsProvider.notifier).byId(id);
    if (contact == null || contact.olm == null) return;
    final fresh = await _freshContact(id);
    if (fresh == null || !fresh.confirmationDue) return;
    if (_clearingOutbox > 0) {
      _quietly(_planConfirmations());
      return;
    }
    await _messaging.sendConfirmation(contact, asks: fresh.awaitsConfirmation);
    if (_running) sendSoon();
  }

  /// Reads every packet fetched from one mailbox ([key], hex), and then
  /// saves its new marker. False if it stopped before the end, since the
  /// contact was removed or blocked.
  Future<bool> _readBox(
    Contact contact,
    Uint8List identityKey,
    String key,
    List<Uint8List> packets,
    RelayCursor? cursor,
  ) async {
    final removed = _ref.read(contactsProvider.notifier).isRemoved;
    for (final packet in packets) {
      // Removed while the fetch was on its way, or between two packets:
      // nothing more is read, or the packet would save the contact's key
      // again (F17, G15).
      if (removed(contact.id)) return false;
      // Blocked between two packets: the rest waits on the server, as for
      // any blocked contact, and the marker is not moved past it.
      if ((await _blocked()).contains(contact.id)) return false;
      try {
        await _receive(contact, identityKey, _unhex(key), packet);
      } catch (_) {
        // Removed while this packet was read: it was not saved.
        if (removed(contact.id)) return false;
        // The call may have saved although it threw (olm_service.dart): the
        // message is read back from the inbox and shown now, not at the
        // next start (helhetsgranskningen 2026-11, a-5). The rest of the
        // mailbox waits for the next round, as before. A failed read is
        // left for the next round too; the original error is the one kept.
        try {
          await reloadSaved();
        } catch (_) {}
        rethrow;
      }
    }
    // Files whose pieces have waited too long (0017, "Mottagaren" 6),
    // only after a mailbox has been read: what waited on the server while
    // the app was closed has had its chance first. A failure leaves them
    // for the next round.
    try {
      await _pieces.expire();
    } catch (_) {}
    // Every packet is read and saved: the next fetch starts after them
    // (0016, F25a). Only when something came, so an empty mailbox costs no
    // write. If saving fails, the packets come again and are known by
    // their hashes (0004 §6).
    final cursors = await _cursors();
    if (cursor != null && packets.isNotEmpty && cursor != cursors[key]) {
      cursors[key] = cursor;
      try {
        await _crypto.olm.saveRelayCursor(key, cursor.stored);
      } catch (_) {}
      _cursorSaved.add(null);
    }
    return true;
  }

  final _cursorSaved = StreamController<void>.broadcast();

  /// Fires when a mailbox's marker has moved: packets were read from it.
  /// The check in the background (F37, 0030) copies the markers then, so
  /// that what the app has already received gives no notice. The copy goes
  /// one way only: nothing comes back from the background to here.
  Stream<void> get cursorSaved => _cursorSaved.stream;

  /// The saved markers per mailbox (hex), for that copy.
  Future<Map<String, RelayCursor>> savedCursors() async =>
      Map.of(await _cursors());

  /// The saved markers per mailbox (hex), read once. If they cannot be
  /// read, everything is fetched as before F25a and reading is tried again
  /// next time.
  Future<Map<String, RelayCursor>> _cursors() async {
    final cached = _cursorCache;
    if (cached != null) return cached;
    try {
      return _cursorCache = {
        for (final e in (await _crypto.olm.relayCursors()).entries)
          e.key: ?RelayCursor.fromStored(e.value),
      };
    } catch (_) {
      return {};
    }
  }

  Map<String, RelayCursor>? _cursorCache;

  static String _mailboxOf(Uint8List packet) =>
      _hexOf(Uint8List.sublistView(packet, 1, 1 + PacketV3.mailboxIdLength));

  static Uint8List _unhex(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);

  static String _hexOf(Uint8List bytes) =>
      [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

  /// Reads one packet and shows the message, if there is one.
  Future<void> _receive(
    Contact contact,
    Uint8List identityKey,
    Uint8List mailbox,
    Uint8List packet,
  ) async {
    // Not a packet this contact may send: shows nothing (0004 §10). It is
    // passed on behind a byte that is never an Olm type, so it is counted
    // as malformed, once (by the hash of the whole packet), whatever its
    // own first byte is.
    Future<void> broken() => _crypto.olm.receive(
      identityKey,
      Uint8List.fromList([notAPacket, ...packet]),
      onlySaved: true,
    );
    Uint8List inner;
    // 0029, "Mottagning": version 4 is opened with the meeting's key. The
    // packet must come from the mailbox it names.
    OlmOpened? opened;
    if (packet.isNotEmpty && packet[0] == PacketV4.version) {
      opened = await _crypto.olm.openFromRelay(identityKey, mailbox, packet);
      if (opened == null) return broken();
      inner = opened.olmPacket;
      if (contact.olm?.awaitsConfirmation ?? true) {
        // The meeting may have been confirmed by this packet: also a new
        // meeting with a contact that had a confirmed one before.
        await _ref.read(contactsProvider.notifier).reload();
      }
      if (!opened.newest) _quietly(_planConfirmations());
    } else {
      try {
        inner = PacketV3.unwrap(packet);
      } on CryptoException {
        return broken();
      }
      // Version 3 is read only while the contact still has it: not for a
      // contact met with `shaid:3`, and not after it is closed (no
      // downgrade, 0025).
      final fresh = await _freshContact(contact.id);
      if (fresh == null || !fresh.receivesV3) return broken();
      // From the mailbox it names, and that is not one from a meeting's
      // key. (Not "one of today's version 3 mailboxes": a packet fetched
      // just before midnight and read after it would be lost.)
      final here = _hexOf(mailbox);
      if (_mailboxOf(packet) != here) return broken();
      final keyed = await _messaging.meetingInbox(contact);
      if (keyed.any((m) => _hexOf(m.mailbox) == here)) return broken();
      if (fresh.meeting == OlmMeetingState.confirmed) {
        // The contact has not switched yet: confirm again.
        await _crypto.olm.contactUsedOldLock(identityKey);
        _quietly(_planConfirmations());
      }
    }
    final result = await _crypto.olm.receive(
      identityKey,
      inner,
      writtenAt: _messaging.writtenAt,
      onlySaved: true,
    );
    final message = result.message;
    if (message != null) {
      // An ordinary message with the newest key: the contact has switched
      // (an unconfirmed phone sends only its confirmation with it).
      if (opened != null &&
          opened.newest &&
          !_messaging.isConfirmation(message.text) &&
          _messaging.profileIn(message.text) == null) {
        await _crypto.olm.contactHasSwitched(identityKey);
      }
      // The contact's meeting was not confirmed when it wrote this: our
      // confirmation has not reached it, so it is due again.
      if (opened != null && _messaging.asksForConfirmation(message.text)) {
        await _crypto.olm.contactUsedOldLock(identityKey);
        _quietly(_planConfirmations());
      }
      await _addIncoming(contact.id, message);
    } else if (result.failure != OlmReceiveFailure.duplicate &&
        result.failure != OlmReceiveFailure.malformed) {
      _ref.read(failureTickProvider.notifier).bump();
    }
  }

  void _restart() {
    _cancelTimers();
    _abortFast();
    final generation = ++_generation;
    if (_running) unawaited(_round(generation));
  }

  /// One round. A failure (a locked phone, a failed read) is not thrown:
  /// the next round is still planned and tries again.
  Future<void> _round(int generation) async {
    final settings = _ref.read(transportSettingsProvider).value;
    final server = settings?.server;
    var next =
        settings?.fetchEvery ?? TransportSettings.defaultInterval.duration!;
    // "Direkt" has no interval: if the round fails before the call has
    // answered, the next one waits like after a failed call, never zero.
    if (next < fastBelow) next = fastPause;
    bool current() => _running && generation == _generation;
    try {
      // What the history may no longer keep goes first, also before a server
      // is set (0010 (B)). A failure here does not stop the round.
      try {
        // The saved choice, read first: never the default before the
        // settings are loaded (review of #46).
        final saved = await _ref.read(transportSettingsProvider.future);
        await TransportSettingsStore.pruneHistory(
          _crypto.olm,
          saved.history,
          await _ref.read(transportSettingsProvider.notifier).historyNow(),
          _ref.read(messageStoreProvider.notifier),
        );
      } on Object {
        // The text is not kept. The next round tries again.
      }
      // Saved messages are shown even before a server is set.
      await restoreSaved();
      // Old sessions go even when nothing else is saved (0009 (iv)).
      _quietly(_crypto.olm.removeOldSessions());
      if (server == null) {
        _status(ServerStatus.notConfigured);
        return;
      }
      _quietly(sendPending());
      _quietly(_planConfirmations());
      final mailboxes = <InboxMailbox>[];
      // The first round after start waits for the saved contacts.
      await _ref.read(contactsProvider.notifier).ready;
      // A blocked contact's mailboxes are left out of the round, so it is
      // not longer for them (F17). [fetch] checks it again, also after the
      // call to the server.
      final blocked = await _blocked();
      for (final c in _ref.read(contactsProvider)) {
        if (c.olm == null || blocked.contains(c.id)) continue;
        // Listed newest first: today's, yesterday's, the day before's.
        for (final (age, m) in (await _messaging.inboxMailboxes(c)).indexed) {
          mailboxes.add((contact: c, mailbox: m, age: age));
        }
        // 0029: the mailboxes from the meeting's keys.
        for (final m in await _messaging.meetingInbox(c)) {
          mailboxes.add((contact: c, mailbox: m.mailbox, age: m.age));
        }
      }
      if (!current()) return;
      _ref.read(roundMailboxesProvider.notifier).set(mailboxes.length);
      _fastMode = isFast(next, mailboxes.length);
      if (_fastMode) {
        next = await _fastRound(server, mailboxes, current);
        return;
      }
      // With the longer intervals each contact's mailboxes are fetched
      // oldest first, at the times drawn for them (0016, the owner's
      // answer 10): a packet from yesterday is read before today's.
      // The round when the app opens is short; the next one is normal. A
      // round that ends before this point keeps `_opening`, on purpose: at
      // every start the settings listener restarts the first round while
      // the settings load, and the second one must still be the opening
      // round. Without a server, or after a failure, the first round that
      // gets here is the opening round too. (Since F17 the app lock reads
      // the settings at start, so they are often read before this.)
      final opening = _opening;
      _opening = false;
      _lastRoundAt = _now();
      final round = planRound(
        mailboxes,
        opening ? openingWindow : next,
        _ref.read(transportRandomProvider),
      );
      next = round.length;
      _openingPending = opening ? round.requests.length : 0;
      final timer = _ref.read(transportTimerProvider);
      // The requests go at their times whatever the others do; only the
      // reading waits for the contact's older mailboxes.
      final read = <String, Future<bool>>{};
      for (final r in oldestFirst(round.requests)) {
        final (:contact, :mailbox, age: _) = r.item;
        _timers.add(
          timer(r.at, () {
            if (opening && _openingPending > 0) _openingPending--;
            read[contact.id] = fetch(
              contact,
              mailbox,
              older: read[contact.id],
            ).catchError((_) => false);
          }),
        );
      }
    } catch (_) {
      // The text is not kept. The next round tries again.
    } finally {
      if (server != null && current()) {
        _timers.add(_ref.read(transportTimerProvider)(next, _restart));
      }
    }
  }

  /// The fast mode (0016 (B4), F25c): with an interval under a minute the
  /// app asks for all the mailboxes in one call, and the server holds the
  /// answer until a packet comes. The interval itself is then not used.
  ///
  /// With more [mailboxes] than one call takes (85 contacts' worth), the
  /// app fetches each one by itself as with the longer intervals, and the
  /// round is as long as that needs.
  static bool isFast(Duration interval, [int mailboxes = 0]) =>
      interval < fastBelow && mailboxes <= HttpRelayClient.maxFetchMailboxes;
  static const Duration fastBelow = FetchInterval.shortest;

  /// How long the server is asked to hold a call (relay/fetch.go).
  static const Duration fastWait = HttpRelayClient.maxFetchWait;

  /// The pause after an empty answer that the server did not hold, and
  /// after a call that failed: otherwise the app would ask in a tight loop
  /// (0016, the owner's answer 7).
  static const Duration fastPause = Duration(seconds: 30);

  /// The shortest time from one call to the next, whatever the server
  /// answers: with the sends, the app stays under the server's limit of
  /// 120 calls a minute.
  static const Duration fastGap = Duration(seconds: 1);

  /// Completed by [pause]: the call that waits at the server is given up.
  Completer<void>? _fastAbort;

  /// Whether the last round was in the fast mode.
  bool _fastMode = false;

  /// The start of the relay that the last answer in the fast mode was
  /// from, and the server it was. Markers from an earlier start are not
  /// sent: the relay would take every marker in the call as 0, and hand
  /// out everything again, call after call.
  ({Uri server, String instance})? _fastInstance;

  /// The times of [requests], given to each contact's mailboxes oldest
  /// first (0016, the owner's answer 10). Which contact has which times is
  /// as random as before.
  static List<({InboxMailbox item, Duration at})> oldestFirst(
    List<({InboxMailbox item, Duration at})> requests,
  ) {
    final byContact = <String, List<({InboxMailbox item, Duration at})>>{};
    for (final r in requests) {
      byContact.putIfAbsent(r.item.contact.id, () => []).add(r);
    }
    final out = <({InboxMailbox item, Duration at})>[];
    for (final own in byContact.values) {
      final times = [for (final r in own) r.at]..sort();
      final oldest = [for (final r in own) r.item]
        ..sort((a, b) => b.age.compareTo(a.age));
      for (final (i, item) in oldest.indexed) {
        out.add((item: item, at: times[i]));
      }
    }
    return out..sort((a, b) => a.at.compareTo(b.at));
  }

  /// One call in the fast mode: every mailbox in [mailboxes], each
  /// contact's oldest first, with the markers. Returns how long to wait
  /// before the next round.
  Future<Duration> _fastRound(
    Uri server,
    List<InboxMailbox> mailboxes,
    bool Function() current,
  ) async {
    _opening = false;
    _openingPending = 0;
    _lastRoundAt = _now();
    final client = _client(shared: true);
    if (client == null || mailboxes.isEmpty) return fastPause;
    if (_isBusy()) return _busyFor();
    final cursors = await _cursors();
    // Paused or replaced while the markers were read: no call is made.
    if (!current()) return fastPause;
    final asks = <RelayAsk>[];
    final owners = <String, Contact>{};
    // Before the first answer the start of the relay is not known: the
    // newest mailbox's marker is the best guess.
    final known = _fastInstance;
    var instance = known != null && known.server == server
        ? known.instance
        : null;
    var newest = mailboxesPerContact;
    for (final m in _eachOldestFirst(mailboxes)) {
      final key = _hexOf(m.mailbox);
      // The relay refuses a call that names a mailbox twice (400), and then
      // nothing is fetched for anyone. Two contacts with one addressing key
      // share mailboxes; that is refused when a contact is added, but a list
      // saved before may hold it (kodgranskningen 2026-12-07, fynd 1).
      if (owners.containsKey(key)) continue;
      owners[key] = m.contact;
      final after = cursors[key];
      asks.add((mailbox: m.mailbox, after: after));
      if ((known == null || known.server != server) &&
          after != null &&
          m.age < newest) {
        newest = m.age;
        instance = after.instance;
      }
    }
    final abort = _fastAbort = Completer<void>();
    final started = _now();
    late RelayFetchMany got;
    // A call that was given up says nothing about the server.
    final failed = await _call(
      () async => got = await client.fetchMany(
        asks,
        instance: instance,
        wait: fastWait,
        abort: abort.future,
      ),
      givenUp: () => abort.isCompleted,
    );
    if (identical(_fastAbort, abort)) _fastAbort = null;
    // Given up by a pause, or a new round has started: nothing is read.
    if (abort.isCompleted || !current()) return fastPause;
    if (failed != null) return _isBusy() ? _busyFor() : fastPause;
    _fastInstance = (server: server, instance: got.instance);
    final blocked = await _blocked();
    final boxes = {for (final box in got.boxes) _hexOf(box.mailbox): box};
    // A mailbox that is not in the answer had nothing new, if it was asked
    // for before the last one that is: the server answers in the order
    // asked, and an answer that is too long stops there (relay/fetch.go).
    // After the last one it is not known, unless the answer is empty.
    final lastGot = got.boxes.isEmpty
        ? asks.length
        : asks.lastIndexWhere((a) => boxes.containsKey(_hexOf(a.mailbox)));
    // Read in the order asked, oldest first, whatever order the server
    // answered in.
    for (final (i, ask) in asks.indexed) {
      final key = _hexOf(ask.mailbox);
      final box = boxes[key];
      final contact = owners[key];
      final olm = contact?.olm;
      // Blocked while the call was on its way: nothing is read (as
      // [fetch]).
      if (contact == null || olm == null || blocked.contains(contact.id)) {
        continue;
      }
      if (box == null) {
        // Empty counts as fetched too, for the closing of what a contact
        // had before (0029).
        if (i < lastGot) await _boxFetched(contact, key, started);
        continue;
      }
      final (:packets, :cursor, mailbox: _) = box;
      if (await _readBox(contact, olm.identityKey, key, packets, cursor)) {
        await _boxFetched(contact, key, started);
      }
      if (!current()) return fastPause;
    }
    if (got.boxes.isEmpty && !got.waited) return fastPause;
    final took = _now().difference(started);
    // A clock set back meanwhile gives less than nothing: the gap, not the
    // time it was set back.
    if (took.isNegative) return fastGap;
    return took >= fastGap ? Duration.zero : fastGap - took;
  }

  /// Until the server's `Retry-After` has passed.
  Duration _busyFor() {
    final until = _busyUntil;
    if (until == null) return fastPause;
    final wait = until.difference(_now());
    return wait > fastGap ? wait : fastGap;
  }

  /// [mailboxes] by contact, each contact's oldest first.
  static Iterable<InboxMailbox> _eachOldestFirst(
    List<InboxMailbox> mailboxes,
  ) sync* {
    final byContact = <String, List<InboxMailbox>>{};
    for (final m in mailboxes) {
      byContact.putIfAbsent(m.contact.id, () => []).add(m);
    }
    for (final own in byContact.values) {
      yield* own..sort((a, b) => b.age.compareTo(a.age));
    }
  }

  /// Runs [work] in the background. A failure (for example a locked phone
  /// or a failed vault write) leaves everything saved as it was (0004 §6),
  /// and the next round tries again. Its text is not kept.
  static void _quietly(Future<void> work) => unawaited(work.catchError((_) {}));

  /// [sendPending] in the background, for the chat.
  void sendSoon() => _quietly(sendPending());

  /// Whether a server is set. The status says so if not.
  bool _hasServer() {
    if (_ref.read(transportSettingsProvider).value?.server != null) return true;
    _status(ServerStatus.notConfigured);
    return false;
  }

  /// "Prova anslutningen": whether a relay answers at [server], reached as
  /// the settings say (with Tor or not). Asks for a mailbox that is drawn
  /// now and is nobody's, so the server learns nothing about the contacts.
  /// Does not change [serverStatusProvider]: [server] may not be saved.
  Future<ServerStatus> tryServer(Uri server) async {
    final settings = await _ref.read(transportSettingsProvider.future);
    final client = settings.tor
        ? _ref.read(torRelayClientFactoryProvider)(
            server,
            TorProxy(port: settings.torPort, isolation: _torName),
          )
        : _ref.read(relayClientFactoryProvider)(server);
    final random = _ref.read(transportRandomProvider);
    final nobodys = Uint8List.fromList([
      for (var i = 0; i < 16; i++) random.nextInt(256),
    ]);
    try {
      // The marker is on every answer from a relay: without it something
      // else answered.
      final got = await client.fetchAfter(nobodys, null);
      return got.cursor == null ? ServerStatus.unavailable : ServerStatus.ok;
    } on RelayNoProxy {
      return ServerStatus.noTor;
    } on RelayBusy {
      return ServerStatus.busy;
    } on RelayException {
      return ServerStatus.unavailable;
    }
  }

  /// [shared]: the one call of the fast mode. [own]: one mailbox fetched by
  /// itself. Neither: a packet that is sent.
  RelayClient? _client({bool shared = false, bool own = false}) {
    final settings = _ref.read(transportSettingsProvider).value;
    final server = settings?.server;
    if (settings == null || server == null) {
      _status(ServerStatus.notConfigured);
      return null;
    }
    if (!settings.tor) return _ref.read(relayClientFactoryProvider)(server);
    // Through Orbot (0019). In the fast mode every request of this start
    // of the app has the same name for Tor (I1): the one call already
    // names all the mailboxes together. With the longer intervals each
    // request has a name of its own (I2), so that the mailboxes are not
    // tied together by the address the server sees. What is sent follows
    // the settings as they are now, and has a name of its own until the
    // first fast round has begun.
    final fast = shared || (!own && _fastMode && isFast(settings.fetchEvery));
    return _ref.read(torRelayClientFactoryProvider)(
      server,
      TorProxy(
        port: settings.torPort,
        isolation: fast ? () => _torStart : _torName,
      ),
    );
  }

  /// A name for Tor to keep requests apart by: 32 hex digits from the
  /// system's random source. Not a key, and never saved.
  String _torName() {
    final random = _ref.read(transportRandomProvider);
    return [
      for (var i = 0; i < 16; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  late final String _torStart = _torName();

  bool _isBusy() {
    final (from, until) = (_busyFrom, _busyUntil);
    if (from == null || until == null) return false;
    final now = _now();
    // A clock that has been set back says nothing about the wait: the
    // server is asked, and answers `429` again if it is still too soon.
    if (now.isBefore(until) && !now.isBefore(from)) return true;
    _busyUntil = null;
    return false;
  }

  /// Runs one request. Returns null if the server answered as hoped, or
  /// what went wrong; a failure also sets the status.
  Future<RelayException?> _call(
    Future<void> Function() request, {
    bool Function()? givenUp,
  }) async {
    try {
      await request();
      _status(ServerStatus.ok);
      return null;
    } on RelayUnavailable catch (e) {
      if (givenUp != null && givenUp()) return e;
      _status(
        e is RelayNoProxy ? ServerStatus.noTor : ServerStatus.unavailable,
      );
      return e;
    } on RelayBusy catch (e) {
      final now = _busyFrom = _now();
      _busyUntil = now.add(e.retryAfter);
      _status(ServerStatus.busy);
      return e;
    } on RelayFull catch (e) {
      _status(ServerStatus.full);
      return e;
    } on RelayRefused catch (e) {
      // The server answers: only this packet is wrong for it.
      _status(ServerStatus.ok);
      return e;
    }
  }

  void _status(ServerStatus status) =>
      _ref.read(serverStatusProvider.notifier).set(status);

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  /// The blocked contacts (F17), from the saved settings.
  Future<Set<String>> _blocked() async =>
      (await _ref.read(transportSettingsProvider.future)).blockedChats;

  static Contact? _contactFor(List<Contact> contacts, Uint8List peer) {
    for (final c in contacts) {
      final key = c.olm?.identityKey;
      if (key != null && _same(key, peer)) return c;
    }
    return null;
  }

  Future<String> _contactId(Uint8List peer) async {
    final hash = await _crypto.sha256(peer);
    return [for (final b in hash) b.toRadixString(16).padLeft(2, '0')].join();
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

final transportProvider = Provider<Transport>((ref) {
  final transport = Transport(ref);
  ref.onDispose(transport.dispose);
  return transport;
});
