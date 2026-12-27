import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/messaging_service.dart';
import '../../l10n/app_texts.dart';
import '../../l10n/texts_en.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'background_platform.dart';
import 'background_state.dart';

/// Why the check in the background could not be turned on (F37, 0030).
/// What the user is told is in `lib/l10n`.
enum BackgroundProblem {
  /// No server is set under Inställningar › Server.
  noServer,

  /// The phone does not let SHA show notifications.
  noPermission,

  /// The phone said no, or the mailboxes could not be worked out.
  unavailable,
}

/// The shortest and the longest time between checks. Android runs a
/// periodic job at most every 15 minutes (0030 (M1)).
const int backgroundShortestMinutes = 15;
const int backgroundLongestMinutes = 24 * 60;

bool isAllowedBackgroundMinutes(int minutes) =>
    minutes >= backgroundShortestMinutes && minutes <= backgroundLongestMinutes;

/// The check in the background (F37, 0030): off from the start.
///
/// - [enable]: the incoming mailboxes for the next days, the markers, the
///   server and the Tor setting are saved outside the vault, and Android
///   is asked to run the check every so often.
/// - [sync]: while the app is open the saved copy follows the app: a new,
///   removed, blocked or unblocked contact, a new server or Tor setting,
///   a new day, and markers that have moved.
/// - [disable]: the job, the saved copy and the notice go.
///
/// The copy goes one way, from the app to the background. Blocked
/// contacts' mailboxes are never saved. Nothing is fetched or decrypted in
/// the background. OGRANSKAT (0030).
class BackgroundService {
  BackgroundService(this._ref) {
    _ref
      // A new, removed, blocked or unblocked contact, another server or
      // Tor setting: written at once, not after a while. If that fails the
      // check is turned off, so that an old list, an old server or a
      // setting without Tor is never left behind.
      ..listen(contactsProvider, (before, now) => _changed())
      ..listen(transportSettingsProvider, (before, now) => _changed())
      // The transport is made again when the identity is reset.
      ..listen(transportProvider, (before, now) {
        unawaited(_moved?.cancel());
        _moved = now.cursorSaved.listen((_) => syncSoon());
      }, fireImmediately: true)
      ..onDispose(() {
        _timer?.cancel();
        unawaited(_moved?.cancel());
      });
  }

  void _changed() {
    if (!_on) return;
    unawaited(sync().catchError((_) => disable().catchError((_) {})));
  }

  final Ref _ref;
  StreamSubscription<void>? _moved;
  Timer? _timer;
  Future<void>? _syncing;

  /// Whether the check is on, as far as the app knows: asked when the app
  /// opens. While it is off nothing is worked out and no timer runs.
  bool _on = false;

  /// Several changes in a row give one write.
  static const Duration settle = Duration(seconds: 2);

  BackgroundPlatform get _platform => _ref.read(backgroundPlatformProvider);

  Future<BackgroundStatus> status() => _platform.status();

  /// Turns the check on, every [minutes]. Null when it is on; else why
  /// not, and it stays as it was.
  Future<BackgroundProblem?> enable(int minutes, String language) async {
    if (!isAllowedBackgroundMinutes(minutes)) {
      return BackgroundProblem.unavailable;
    }
    final settings = await _ref.read(transportSettingsProvider.future);
    if (settings.server == null) return BackgroundProblem.noServer;
    if (!await _platform.askPermission()) return BackgroundProblem.noPermission;
    final state = await _state();
    if (state == null) return BackgroundProblem.noServer;
    await _platform.enable(minutes, language, state.encode());
    _on = true;
    return null;
  }

  Future<void> disable() async {
    _timer?.cancel();
    _on = false;
    await _platform.disable();
  }

  /// The app is open again: the notice has done its part, and the saved
  /// copy gets the days as they are now.
  void opened() => unawaited(_opened().catchError((_) {}));

  Future<void> _opened() async {
    _on = (await _platform.status()).on;
    if (!_on) return;
    await _platform.clearNotice();
    await sync();
  }

  /// The app leaves the screen: a waiting write is made now.
  void closing() {
    if (_timer?.isActive ?? false) {
      _timer?.cancel();
      unawaited(sync().catchError((_) {}));
    }
  }

  void syncSoon() {
    if (!_on) return;
    _timer?.cancel();
    _timer = Timer(settle, () => unawaited(sync().catchError((_) {})));
  }

  /// Saves the copy again if the check is on. One at a time; a call that
  /// comes while one runs gives one more run after it, so the last change
  /// is always written.
  Future<void> sync() {
    final running = _syncing;
    if (running != null) {
      _again = true;
      return running;
    }
    return _syncing = _syncAll().whenComplete(() => _syncing = null);
  }

  bool _again = false;

  Future<void> _syncAll() async {
    do {
      _again = false;
      await _sync();
    } while (_again);
  }

  Future<void> _sync() async {
    if (!_on) return;
    final state = await _state();
    // No server any more: nothing can be asked, and the check goes off.
    if (state == null) return disable();
    await _platform.saveState(state.encode(), _language());
  }

  /// The notice's words follow what is chosen under Utseende, and the
  /// phone's language, also when they change after the check was turned on
  /// (granskningen 2026-12-27).
  String _language() {
    final chosen =
        _ref.read(transportSettingsProvider).value?.language ??
        AppLanguage.system;
    final phone = PlatformDispatcher.instance.locales;
    return AppTexts.forChoice(chosen, phone) is EnTexts ? 'en' : 'sv';
  }

  Future<BackgroundState?> _state() async {
    // The value as it is now: while a change is being told, the future
    // can still hold the settings from before it.
    final TransportSettings settings;
    if (_ref.read(transportSettingsProvider) case AsyncData(:final value)) {
      settings = value;
    } else {
      settings = await _ref.read(transportSettingsProvider.future);
    }
    final server = settings.server;
    if (server == null) return null;
    await _ref.read(contactsProvider.notifier).ready;
    final messaging = _ref.read(messagingServiceProvider);
    final cursors = await _ref.read(transportProvider).savedCursors();
    final boxes = <String, BackgroundBox>{};
    for (final c in _ref.read(contactsProvider)) {
      if (c.olm == null || settings.isBlocked(c.id)) continue;
      for (final m in await messaging.backgroundMailboxes(c)) {
        final id = _hex(m.mailbox);
        boxes[id] = BackgroundBox(
          id: id,
          from: m.from,
          until: m.from.add(const Duration(days: 3)),
          // The app's marker, copied out. Never the other way.
          cursor: cursors[id],
        );
      }
    }
    return BackgroundState(
      server: server,
      torPort: settings.tor ? settings.torPort : null,
      boxes: boxes.values.toList(),
    );
  }

  static String _hex(List<int> bytes) =>
      [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();
}

final backgroundServiceProvider = Provider<BackgroundService>(
  BackgroundService.new,
);
