// With "Använd Tor" chosen (0019 (T2), F28), everything to the server goes
// through the Tor client, with the names for Tor of (I1) and (I2). Runs
// with a fake relay; that Orbot and Tor then use different circuits is
// for a real phone.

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
    bob.transport.resume();
    await pumpEventQueue();
    expect(bob.relay.manyAsks, hasLength(1));
    await alice.send('hej');
    await bob.transport.sendPending();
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
    await bob.transport.sendPending();
    final after = bob.tor.last;
    expect(after.isolation(), isNot(after.isolation()));
    expect(after.isolation(), isNot(names.single));
    expect(bob.direct, before, reason: 'never without Tor');
  });
}
