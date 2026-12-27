// Two apps for the transport tests (P6) and the whole chain (P7): each has
// its own vault, a relay (fake or real), fake timers and a clock it can
// move. Needs the native library (tool/build_native_host.sh).
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/messaging_service.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/transport/history_clock.dart';
import 'package:sha/features/transport/incoming_pieces.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import 'in_memory_vault.dart';

String hex(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

/// The relay's two functions in memory. [failDrop] and [failFetch] answer
/// the next call with an error instead.
final class FakeRelay implements RelayClient, RelayNewsClient {
  @override
  Future<RelayNews> hasNew(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) async {
    final got = await fetchAfter(mailboxId, after, abort: abort);
    return (found: got.packets.isNotEmpty, cursor: got.cursor!);
  }

  final Map<String, List<Uint8List>> boxes = {};
  final List<Uint8List> dropped = [];
  RelayException? failDrop;
  RelayException? failFetch;
  int fetches = 0;

  /// The mailboxes (hex) fetched one by one, in order.
  final List<String> fetched = [];

  /// Runs once, inside the next drop or fetch, before it answers: a test
  /// can change something while a call is on its way.
  Future<void> Function()? duringDrop;
  Future<void> Function()? duringFetch;

  /// Mailboxes (hex) that answer 507 to every drop.
  final Set<String> full = {};

  @override
  Future<void> drop(Uint8List mailboxId, Uint8List packet) async {
    final during = duringDrop;
    duringDrop = null;
    await during?.call();
    final e = failDrop;
    failDrop = null;
    if (e != null) throw e;
    if (full.contains(hex(mailboxId))) throw const RelayFull();
    dropped.add(packet);
    boxes.putIfAbsent(hex(mailboxId), () => []).add(packet);
  }

  @override
  Future<List<Uint8List>> fetch(Uint8List mailboxId) async {
    fetches++;
    fetched.add(hex(mailboxId));
    final during = duringFetch;
    duringFetch = null;
    await during?.call();
    final e = failFetch;
    failFetch = null;
    if (e != null) throw e;
    return [...?boxes[hex(mailboxId)]];
  }

  /// Changes at every "start" of the relay (0016, F25a).
  String instance = '0000000000000001';

  /// The markers asked with, in order, and how many packets were handed
  /// out by [fetchAfter].
  final List<RelayCursor?> asked = [];
  int handedOut = 0;

  /// Markers like the relay's (F25a), counted per mailbox here: the number
  /// of packets handed out so far. Another instance gives everything.
  @override
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) async {
    asked.add(after);
    final all = await Future.any([
      fetch(mailboxId),
      if (abort != null)
        abort.then((_) async {
          await slowAbort?.future;
          aborted++;
          throw const RelayUnavailable();
        }),
    ]);
    final from = after == null || after.instance != instance
        ? 0
        : int.parse(after.cursor, radix: 16).clamp(0, all.length);
    handedOut += all.length - from;
    return RelayFetch(
      all.sublist(from),
      RelayCursor.tryParse(
        instance,
        all.length.toRadixString(16).padLeft(16, '0'),
      ),
    );
  }

  /// What [fetchMany] was asked, call by call, and the waits asked for.
  final List<List<RelayAsk>> manyAsks = [];
  final List<Duration> manyWaits = [];
  final List<String?> manyInstances = [];

  /// What the next answers of [fetchMany] say about having waited.
  bool waited = true;

  /// While set, [fetchMany] is held, as at the server, until it is
  /// completed or the call is given up.
  Completer<void>? hold;

  /// While set, a [fetchAfter] that is given up does not end until it is
  /// completed, as one that is still connecting.
  Completer<void>? slowAbort;

  /// Calls that were given up.
  int aborted = 0;

  @override
  Future<RelayFetchMany> fetchMany(
    List<RelayAsk> asks, {
    String? instance,
    Duration wait = Duration.zero,
    Future<void>? abort,
  }) async {
    manyAsks.add(asks);
    manyWaits.add(wait);
    manyInstances.add(instance);
    // As the relay: one instance for the whole call, the first marker's if
    // none is given, and with another one every marker counts as 0.
    final sent =
        instance ??
        asks
            .map((a) => a.after?.instance)
            .firstWhere((i) => i != null, orElse: () => null);
    final during = duringFetch;
    duringFetch = null;
    await during?.call();
    final e = failFetch;
    failFetch = null;
    if (e != null) throw e;
    final held = hold;
    if (held != null) {
      var gaveUp = false;
      await Future.any([
        held.future,
        if (abort != null) abort.then((_) => gaveUp = true),
      ]);
      if (gaveUp) {
        aborted++;
        throw const RelayUnavailable();
      }
    }
    final out = <RelayBox>[];
    for (final ask in asks) {
      final all = boxes[hex(ask.mailbox)] ?? const <Uint8List>[];
      final after = ask.after;
      final from =
          after == null ||
              sent != this.instance ||
              after.instance != this.instance
          ? 0
          : int.parse(after.cursor, radix: 16).clamp(0, all.length);
      if (from == all.length) continue;
      handedOut += all.length - from;
      out.add((
        mailbox: ask.mailbox,
        cursor: RelayCursor.tryParse(
          this.instance,
          all.length.toRadixString(16).padLeft(16, '0'),
        )!,
        packets: all.sublist(from),
      ));
    }
    // Newest first, unlike the asks: the app sorts, not the server.
    return RelayFetchMany(
      out.reversed.toList(),
      instance: this.instance,
      waited: waited,
    );
  }
}

final class FakeTimer implements Timer {
  FakeTimer(this.after, this.callback);

  final Duration after;
  final void Function() callback;
  bool _active = true;

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// One phone: its own vault, the shared relay, fake timers and a clock.
/// With [olmOnAppClock] the Olm service uses [now] too, and with
/// [messagingOnAppClock] the messaging service (the mailbox days); otherwise
/// they use the computer's clock.
final class App {
  App(
    this.relay, [
    InMemoryVault? vault,
    RelayClient Function(Uri)? client,
    this.olmOnAppClock = false,
    this.messagingOnAppClock = false,
  ]) : vault = vault ?? InMemoryVault(),
       _client = client ?? ((_) => relay) {
    _container();
  }

  final bool olmOnAppClock;
  final bool messagingOnAppClock;

  /// Takes the files that come in pieces (0017), if set before the first
  /// one ends. Null: the app does as it does on its own.
  Future<void> Function(ReceivedFile file)? onFile;

  /// The fake relay, or one that is never used when [client] is given.
  final FakeRelay relay;
  final RelayClient Function(Uri) _client;
  Uri server = Uri.parse('https://server.test');
  final InMemoryVault vault;
  final List<FakeTimer> timers = [];

  /// How many times the transport asked for the network without Tor, and
  /// what it asked for with Tor (0019).
  int direct = 0;
  final List<TorProxy> tor = [];
  DateTime now = DateTime.utc(2026, 11, 16, 12);

  /// The phone's time since it started (`HistoryClock`), if set before
  /// [newContainer] or [restart]. Null: the phone does not say.
  Duration Function()? elapsed;

  /// How many times the phone has been started.
  int boots = 1;

  /// The longest a read receipt waits (0031), if set before
  /// [newContainer] or [restart]. Null: the app's own.
  Duration? receiptWindow;
  late ProviderContainer container;
  late PublicIdentity identity;

  void _container() => newContainer();

  void newContainer() {
    container = ProviderContainer(
      overrides: [
        keyVaultProvider.overrideWithValue(vault),
        if (olmOnAppClock)
          cryptoServiceProvider.overrideWith(
            (ref) => ShaCryptoService(
              vault: ref.watch(keyVaultProvider),
              clock: () => now,
            ),
          ),
        if (messagingOnAppClock)
          messagingServiceProvider.overrideWith(
            (ref) => MessagingService(
              ref.watch(cryptoServiceProvider),
              clock: () => now,
            ),
          ),
        relayClientFactoryProvider.overrideWithValue((uri) {
          direct++;
          return _client(uri);
        }),
        // With Tor chosen (0019): the same relay, and what the transport
        // asked for is kept in [tor].
        torRelayClientFactoryProvider.overrideWithValue((uri, proxy) {
          tor.add(proxy);
          return _client(uri);
        }),
        receivedFileHandlerProvider.overrideWith((ref) => onFile),
        if (receiptWindow != null)
          receiptWindowProvider.overrideWithValue(receiptWindow!),
        transportTimerProvider.overrideWithValue((d, f) {
          final t = FakeTimer(d, f);
          timers.add(t);
          return t;
        }),
        transportClockProvider.overrideWithValue(() => now),
        phoneUptimeProvider.overrideWithValue(() async {
          final time = elapsed?.call();
          return time == null ? null : (boot: boots, elapsed: time);
        }),
        transportRandomProvider.overrideWithValue(Random(7)),
      ],
    );
    addTearDown(container.dispose);
  }

  Future<App> start() async {
    identity = await crypto.createIdentity();
    await crypto.olm.ensureAccount();
    await container
        .read(transportSettingsProvider.notifier)
        .save(TransportSettings(server: server));
    return this;
  }

  /// The app starting again on the same vault.
  Future<void> restart() async {
    container.dispose();
    _container();
    await container.read(transportSettingsProvider.future);
    await container.read(contactsProvider.notifier).ready;
  }

  CryptoService get crypto => container.read(cryptoServiceProvider);
  Transport get transport => container.read(transportProvider);
  MessagingService get messaging => container.read(messagingServiceProvider);
  ServerStatus get status => container.read(serverStatusProvider);
  List<Contact> get contacts => container.read(contactsProvider);
  Contact get peer => contacts.single;
  List<ChatMessage> get messages =>
      container.read(messageStoreProvider.notifier).forContact(peer.id);

  Future<void> send(String text) async {
    final (_, message) = await messaging.send(contact: peer, text: text);
    container.read(messageStoreProvider.notifier).add(peer.id, message);
    await transport.sendPending();
  }

  Future<void> fetchAll() async {
    for (final c in contacts) {
      for (final m in await messaging.inboxMailboxes(c)) {
        await transport.fetch(c, m);
      }
      // The mailboxes from the meeting's keys (0029), oldest first.
      for (final m in (await messaging.meetingInbox(c)).reversed) {
        await transport.fetch(c, m.mailbox);
      }
    }
  }

  List<String?> get texts => [for (final m in messages) m.text];
}

/// A vault whose writes fail while [failWrites] is set.
final class FailingVault extends InMemoryVault {
  bool failWrites = false;

  /// The next write lands, and then throws anyway, once: like a failed fsync
  /// of the directory after the file was written.
  bool throwAfterNextWrite = false;

  /// The next read throws, once.
  bool failNextRead = false;

  @override
  Future<Uint8List?> read(String name) async {
    if (failNextRead) {
      failNextRead = false;
      throw const CryptoException('locked', CryptoErrorKind.deviceLocked);
    }
    return super.read(name);
  }

  int? _okLeft;

  /// Lets [n] more writes through, then sets [failWrites].
  void failWritesAfter(int n) => _okLeft = n;

  @override
  Future<void> write(String name, Uint8List value) async {
    final left = _okLeft;
    if (left != null) {
      if (left == 0) {
        _okLeft = null;
        failWrites = true;
      } else {
        _okLeft = left - 1;
      }
    }
    if (failWrites) {
      throw const CryptoException('crash', CryptoErrorKind.unavailable);
    }
    await super.write(name, value);
    if (throwAfterNextWrite) {
      throwAfterNextWrite = false;
      throw const CryptoException(
        'crash after the write',
        CryptoErrorKind.unavailable,
      );
    }
  }
}

/// Alice and Bob meet and scan each other's codes.
Future<(App, App)> met() async {
  final relay = FakeRelay();
  final alice = await App(relay).start();
  final bob = await App(relay).start();
  await exchange(alice, bob);
  return (alice, bob);
}

Future<void> exchange(App alice, App bob) async {
  final aliceCode = await alice.crypto.olm.publishBundle();
  final bobCode = await bob.crypto.olm.publishBundle();
  await alice.container
      .read(contactsProvider.notifier)
      .addScanned(
        bundle: bobCode,
        addressingKey: bob.identity,
        name: 'Bob',
        metAt: alice.now,
      );
  await bob.container
      .read(contactsProvider.notifier)
      .addScanned(
        bundle: aliceCode,
        addressingKey: alice.identity,
        name: 'Alice',
        metAt: bob.now,
      );
}

/// Two apps on one relay, with the Olm service and the messages on the
/// app's clock ([App.now]).
Future<(App, App)> twoOnAppClock() async {
  final relay = FakeRelay();
  final alice = await App(relay, null, null, true, true).start();
  final bob = await App(relay, null, null, true, true).start();
  return (alice, bob);
}

/// A meeting with `shaid:3` (0029): [a] shows, [b] scans and accepts, [b]
/// shows the reply, and [a] scans and accepts. New contacts get the names
/// "Alice" (for [a]) and "Bob" (for [b]).
Future<void> meet(App a, App b) async {
  await halfMeet(a, b);
  final reply = await b.crypto.olm.showMeetingCode();
  final atA = await a.crypto.olm.scanMeetingCode(reply.text);
  await a.crypto.olm.acceptMeeting(
    atA,
    name: atA.knownContact ? null : 'Bob',
    metAt: a.now,
  );
  await a.container.read(contactsProvider.notifier).reload();
}

/// Only [b] scans [a]'s code and accepts.
Future<void> halfMeet(App a, App b) async {
  final shown = await a.crypto.olm.showMeetingCode(fresh: true);
  final atB = await b.crypto.olm.scanMeetingCode(shown.text);
  await b.crypto.olm.acceptMeeting(
    atB,
    name: atB.knownContact ? null : 'Alice',
    metAt: b.now,
  );
  await b.container.read(contactsProvider.notifier).reload();
}
