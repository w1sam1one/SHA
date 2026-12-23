// With "Använd Tor" chosen (0019 (T2), F28), everything to the server goes
// through the Tor client, with the names for Tor of (I1) and (I2). Runs
// with a fake relay; that Orbot and Tor then use different circuits is
// for a real phone.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/two_apps.dart';

Future<void> _choose(
  App app, {
  bool tor = true,
  int port = TorProxy.defaultPort,
  FetchInterval interval = FetchInterval.five,
}) => app.container
    .read(transportSettingsProvider.notifier)
    .save(
      TransportSettings(
        server: app.server,
        tor: tor,
        torPort: port,
        interval: interval,
      ),
    );

final _name = RegExp(r'^[0-9a-f]{32}$');

void main() {
  test('without Tor chosen nothing asks for the Tor client', () async {
    final (alice, bob) = await met();
    await alice.send('hej');
    await bob.fetchAll();
    expect(bob.messages.single.text, 'hej');
    expect(alice.tor, isEmpty);
    expect(bob.tor, isEmpty);
    expect(alice.direct, greaterThan(0));
  });

  test('with Tor chosen, sending and fetching never ask for the network '
      'without it, and use the port that is set', () async {
    final (alice, bob) = await met();
    await _choose(alice, port: 9999);
    await _choose(bob);
    final (aliceBefore, bobBefore) = (alice.direct, bob.direct);
    await alice.send('hej');
    await bob.fetchAll();
    expect(bob.messages.single.text, 'hej');
    expect(alice.direct, aliceBefore);
    expect(bob.direct, bobBefore);
    expect(alice.tor, isNotEmpty);
    expect(alice.tor.map((t) => t.port).toSet(), {9999});
    expect(bob.tor.map((t) => t.port).toSet(), {TorProxy.defaultPort});

    // Turned off again: directly, as before.
    await _choose(alice, tor: false);
    final asked = alice.tor.length;
    await alice.send('igen');
    expect(alice.tor, hasLength(asked));
    expect(alice.direct, greaterThan(aliceBefore));
  });

  test('Tor turned on while the outbox is being sent: the rest goes through '
      'Tor (kodgranskningen 2026-12-07, finding 6)', () async {
    final (alice, bob) = await met();
    for (final text in ['ett', 'två', 'tre']) {
      alice.relay.failDrop = const RelayUnavailable();
      await alice.send(text);
    }
    expect(alice.relay.dropped, isEmpty);
    final direct = alice.direct;
    alice.relay.duringDrop = () => _choose(alice);
    await alice.transport.sendPending();
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.direct, direct + 1, reason: 'only the one on its way');
    expect(alice.tor, hasLength(2));
    await bob.fetchAll();
    expect(bob.texts, ['ett', 'två', 'tre']);
  });

  test('Tor turned on while a mailbox is on its way: that call is given up, '
      'and says nothing about the server (review of #174)', () async {
    final (alice, bob) = await met();
    await alice.send('hej');
    final box = (await bob.messaging.inboxMailboxes(bob.peer)).first;
    final gate = Completer<void>();
    addTearDown(gate.complete);
    bob.relay.duringFetch = () => gate.future;
    final fetching = bob.transport.fetch(bob.peer, box);
    await pumpEventQueue();
    expect(bob.relay.fetches, 1);
    // Something else that is changed does not end it.
    await bob.container
        .read(transportSettingsProvider.notifier)
        .change((s) => s.copyWith(noticeVibrate: true));
    await pumpEventQueue();
    expect(bob.relay.aborted, 0);
    final direct = bob.direct;
    await _choose(bob);
    await fetching;
    expect(bob.relay.aborted, 1);
    expect(bob.status, ServerStatus.ok);
    await bob.transport.fetch(bob.peer, box);
    expect(bob.texts, ['hej']);
    expect(bob.direct, direct);
    expect(bob.tor, hasLength(1));
  });

  test('a call that is slow to give up does not stop the new way, also when '
      'Tor is turned off and on again (review of #174)', () async {
    final (alice, bob) = await met();
    await alice.send('hej');
    final box = (await bob.messaging.inboxMailboxes(bob.peer)).first;
    await _choose(bob);
    bob.relay.slowAbort = Completer<void>();
    bob.relay.duringFetch = () => Completer<void>().future;
    final old = bob.transport.fetch(bob.peer, box);
    await pumpEventQueue();
    await _choose(bob, tor: false);
    await _choose(bob);
    await bob.transport.fetch(bob.peer, box);
    expect(bob.texts, ['hej']);
    bob.relay.slowAbort!.complete();
    await old;
  });

  test('another server chosen while the outbox is being sent: the rest goes '
      'there', () async {
    final servers = <Uri>[];
    final relay = FakeRelay();
    final alice = await App(relay, null, (uri) {
      servers.add(uri);
      return relay;
    }).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    for (final text in ['ett', 'två']) {
      relay.failDrop = const RelayUnavailable();
      await alice.send(text);
    }
    servers.clear();
    final other = Uri.parse('https://annan.test');
    relay.duringDrop = () => alice.container
        .read(transportSettingsProvider.notifier)
        .save(TransportSettings(server: other));
    await alice.transport.sendPending();
    expect(servers, [alice.server, other]);
  });

  test('with the longer intervals every request has a name of its own for '
      'Tor (0019 (I2))', () async {
    final (alice, bob) = await met();
    await _choose(bob);
    await alice.send('hej');
    await bob.fetchAll();
    final names = [
      for (final proxy in bob.tor) ...[proxy.isolation(), proxy.isolation()],
    ];
    expect(names, isNotEmpty);
    expect(names.every(_name.hasMatch), isTrue);
    expect(names.toSet(), hasLength(names.length));
  });

  test('in the fast mode every request of this start of the app has the '
      'same name for Tor (0019 (I1))', () async {
    final (alice, bob) = await met();
    await _choose(bob, interval: FetchInterval.direct);
    final before = bob.direct;
    await bob.send('före');
    bob.transport.resume();
    await pumpEventQueue();
    expect(bob.relay.manyAsks, hasLength(1));
    await alice.send('hej');
    await bob.send('under');
    // What was sent before the first fast round had begun has names of
    // its own. From the one call of the fast mode on, the name is the
    // same.
    final early = bob.tor.first;
    expect(early.isolation(), isNot(early.isolation()));
    final later = bob.tor.skip(1);
    expect(later.length, greaterThanOrEqualTo(2));
    final names = {
      for (final proxy in later) ...[proxy.isolation(), proxy.isolation()],
    };
    expect(names, hasLength(1));
    expect(_name.hasMatch(names.single), isTrue);

    // A longer interval is chosen: what is sent has a name of its own
    // again, at once.
    await _choose(bob);
    await bob.send('efter');
    final after = bob.tor.last;
    expect(after.isolation(), isNot(after.isolation()));
    expect(after.isolation(), isNot(names.single));
    expect(bob.direct, before, reason: 'never without Tor');
  });
}
