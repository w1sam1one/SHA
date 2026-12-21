import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/messaging_service.dart';
import '../contacts/contacts_store.dart';
import '../transport/relay_client.dart';
import '../transport/transport.dart';
import 'push_platform.dart';

/// Why notifications could not be turned on (F35, 0024). What the user is
/// told is in `lib/l10n`.
enum PushProblem {
  /// No server is set under Inställningar › Server.
  noServer,

  /// No app on the phone takes UnifiedPush registrations: install ntfy.
  noDistributor,

  /// The phone does not let SHA show notifications.
  noPermission,

  /// ntfy gave no push address in time, or said no.
  noEndpoint,

  /// ntfy is set to another server than this relay's own push server.
  wrongServer,

  /// The server has no push turned on.
  serverOff,

  /// The server did not answer.
  unavailable,
}

/// The network for push, swapped in tests: the server, and Orbot's port
/// when Tor is chosen (0019): then the registration goes through Orbot as
/// everything else, never another way.
final pushRelayFactoryProvider = Provider<PushRelay Function(Uri, int?)>(
  (ref) =>
      (server, torPort) => HttpRelayClient(
        server,
        tor: torPort == null
            ? null
            : TorProxy(port: torPort, isolation: _isolationName),
      ),
);

/// A name for Tor of its own for each registration (0019 (I2)).
String _isolationName() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

final pushClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How long [PushService.enable] waits for ntfy's push address.
final pushEndpointWaitProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 20),
);

/// Notifications when the app is closed (F35, 0024): off from the start.
///
/// - [enable]: ntfy gives SHA a push address, and the relay is told which
///   incoming mailboxes are this phone's for today and the next 3 days.
/// - [refresh]: each time the app opens, the same again with the days as
///   they are then (at most every [refreshEvery]). If the app is not opened
///   for 4 days, the mailboxes run out and the notices stop until it is.
/// - [disable]: the relay and ntfy are told, and the notice goes.
///
/// Blocked contacts' mailboxes are never sent. Nothing is fetched or
/// decrypted in the background. OGRANSKAT (0024).
class PushService {
  PushService(this._ref) {
    // A new, removed, blocked or unblocked contact: the relay is told now,
    // not at the next opening.
    _ref
      ..listen(contactsProvider, (before, now) {
        if (!_sameIds(before, now)) _soon();
      })
      ..listen(transportSettingsProvider, (before, now) {
        final was = before?.value?.blockedChats;
        final cur = now.value?.blockedChats;
        if (was != null && cur != null && !_sameSet(was, cur)) _soon();
      });
  }

  static bool _sameIds(List<Contact>? a, List<Contact> b) =>
      a != null &&
      _sameSet({for (final c in a) c.id}, {for (final c in b) c.id});

  static bool _sameSet(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  void _soon() => unawaited(refresh(force: true).catchError((_) {}));

  final Ref _ref;

  static const Duration refreshEvery = Duration(minutes: 30);

  /// The registration that sends nothing new is not sent more often.
  DateTime? _lastRefresh;
  Future<void>? _refreshing;

  PushPlatform get _platform => _ref.read(pushPlatformProvider);

  Future<PushStatus> status() => _platform.status();

  /// Turns notifications on. Null when they are on; else why not, and they
  /// stay off.
  Future<PushProblem?> enable(String language) async {
    final settings = await _ref.read(transportSettingsProvider.future);
    if (settings.server == null) return PushProblem.noServer;
    final distributors = await _platform.distributors();
    if (distributors.isEmpty) return PushProblem.noDistributor;
    if (!await _platform.askPermission()) return PushProblem.noPermission;
    // ntfy if it is there; the standard lets the user pick, but SHA's own
    // server is ntfy (0024 (N1)).
    final distributor = distributors.contains(ntfy) ? ntfy : distributors.first;
    await _platform.register(distributor, language);
    PushProblem? problem;
    try {
      final endpoint = await _waitForEndpoint();
      problem = endpoint == null
          ? PushProblem.noEndpoint
          : await _register(endpoint);
    } catch (_) {
      problem = PushProblem.unavailable;
    }
    if (problem != null) {
      // The registration at ntfy goes too: nothing half on.
      await _platform.unregister();
      return problem;
    }
    _lastRefresh = _ref.read(pushClockProvider)();
    return null;
  }

  static const ntfy = 'io.heckel.ntfy';

  Future<String?> _waitForEndpoint() async {
    final clock = _ref.read(pushClockProvider);
    final until = clock().add(_ref.read(pushEndpointWaitProvider));
    while (true) {
      final s = await _platform.status();
      if (s.endpoint != null) return s.endpoint;
      if (!s.on || s.failed != null) return null;
      if (!clock().isBefore(until)) return null;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  /// Each time the app opens: if notifications are on, ntfy is asked again
  /// (UnifiedPush AND_3) and the relay gets the mailboxes for the days as
  /// they are now. Errors are dropped: the next opening tries again.
  Future<void> refresh({bool force = false}) {
    return _refreshing ??= _refresh(force)
        .whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh(bool force) async {
    final now = _ref.read(pushClockProvider)();
    final last = _lastRefresh;
    if (!force && last != null && now.difference(last) < refreshEvery) return;
    final s = await _platform.status();
    final distributor = s.distributor;
    if (!s.on || distributor == null || s.endpoint == null) return;
    await _platform.clearNotice();
    // AND_3: register again with the same token. ntfy answers with the
    // address, a new one if it lost the old.
    await _platform.register(distributor, s.language);
    final endpoint = await _waitForEndpoint();
    if (endpoint == null) return;
    if (await _register(endpoint) == null) _lastRefresh = now;
  }

  /// Turns notifications off. The relay is told when it can be reached;
  /// otherwise it forgets the address within 6 days by itself.
  Future<void> disable() async {
    final s = await _platform.status();
    final endpoint = s.endpoint;
    await _platform.unregister();
    _lastRefresh = null;
    if (endpoint == null) return;
    final relay = await _relay();
    if (relay == null) return;
    try {
      await relay.unregisterPush(endpoint);
    } on RelayException {
      // Forgotten by itself when the days run out.
    }
  }

  Future<PushRelay?> _relay() async {
    final settings = await _ref.read(transportSettingsProvider.future);
    final server = settings.server;
    if (server == null) return null;
    return _ref.read(pushRelayFactoryProvider)(
      server,
      settings.tor ? settings.torPort : null,
    );
  }

  Future<PushProblem?> _register(String endpoint) async {
    final settings = await _ref.read(transportSettingsProvider.future);
    final relay = await _relay();
    if (relay == null) return PushProblem.noServer;
    await _ref.read(contactsProvider.notifier).ready;
    final messaging = _ref.read(messagingServiceProvider);
    final boxes = <PushBox>[];
    for (final c in _ref.read(contactsProvider)) {
      if (c.olm == null || settings.isBlocked(c.id)) continue;
      boxes.addAll(await messaging.pushMailboxes(c));
    }
    // No contacts yet: ntfy's address is kept, and the relay is told at
    // the next opening.
    if (boxes.isEmpty) return null;
    try {
      for (var i = 0; i < boxes.length; i += HttpRelayClient.maxPushBoxes) {
        await relay.registerPush(
          endpoint,
          boxes.sublist(i, min(i + HttpRelayClient.maxPushBoxes, boxes.length)),
        );
      }
    } on RelayPushWrongServer {
      return PushProblem.wrongServer;
    } on RelayPushOff {
      return PushProblem.serverOff;
    } on RelayException {
      return PushProblem.unavailable;
    }
    return null;
  }
}

final pushServiceProvider = Provider<PushService>(PushService.new);
