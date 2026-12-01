// F24a in docs/ROADMAP.md, 0015: a profile travels as an ordinary Olm
// message through the server, is kept in a vault entry of its own, and is
// never a message in the chat or in the history. Needs the native library
// (tool/build_native_host.sh).
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/profile/contact_profiles.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/two_apps.dart';

extension on App {
  Future<void> sendProfile(int serial, String name) async {
    await messaging.sendProfile(
      contact: peer,
      profile: Profile(serial: serial, name: name),
    );
    await transport.sendPending();
  }

  Map<String, Profile> get profiles => container.read(contactProfilesProvider);

  String? get peerName => profiles[peer.id]?.name;
}

void main() {
  test('a profile goes Alice → server → Bob: kept for the contact, no '
      'message in the chat, nothing left in the inbox or the outbox', () async {
    final (alice, bob) = await met();
    await alice.sendProfile(1, 'Sara');
    expect(alice.relay.dropped, hasLength(1));
    expect(alice.relay.dropped.single[0], 3, reason: 'packet format 3');
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(alice.messages, isEmpty);

    final ticks = bob.container.read(failureTickProvider);
    await bob.fetchAll();
    expect(bob.peerName, 'Sara');
    expect(bob.profiles[bob.peer.id]!.serial, 1);
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.container.read(failureTickProvider), ticks);
    // The name Bob gave is the contact's name, as before (0015, item 8).
    expect(bob.peer.name, 'Alice');
  });

  test('a profile is the same size on the server as a short message', () async {
    final (alice, _) = await met();
    await alice.send('hej');
    await alice.sendProfile(1, 'Sara');
    expect(alice.relay.dropped[1].length, alice.relay.dropped[0].length);
  });

  test('neither side keeps a profile in the history', () async {
    final (alice, bob) = await met();
    for (final app in [alice, bob]) {
      await app.container
          .read(transportSettingsProvider.notifier)
          .save(
            TransportSettings(
              server: app.server,
              history: HistoryLength.forever,
            ),
          );
    }
    await alice.sendProfile(1, 'Sara');
    await bob.fetchAll();
    expect(await alice.crypto.olm.history(), isEmpty);
    expect(await bob.crypto.olm.history(), isEmpty);
    // A message beside it is kept as usual.
    await alice.send('hej');
    expect((await alice.crypto.olm.history()).single.outgoing, isTrue);
  });

  test('the highest number is kept, whatever order they come in', () async {
    final (alice, bob) = await met();
    await alice.sendProfile(2, 'Sara');
    await bob.fetchAll();
    await alice.sendProfile(1, 'Äldre');
    await bob.fetchAll();
    expect(bob.peerName, 'Sara');
    await alice.sendProfile(3, 'Sara S');
    await bob.fetchAll();
    expect(bob.peerName, 'Sara S');
    // No name: the contact has removed it.
    await alice.sendProfile(4, '');
    await bob.fetchAll();
    expect(bob.peerName, '');
    expect(bob.messages, isEmpty);
  });

  test('the kept profile is read back when the app starts again', () async {
    final (alice, bob) = await met();
    await alice.sendProfile(5, 'Sara');
    await bob.fetchAll();
    await bob.restart();
    await bob.container.read(contactProfilesProvider.notifier).ready;
    expect(bob.peerName, 'Sara');
    expect(bob.profiles[bob.peer.id]!.serial, 5);
  });

  test('what the contact sends is cleaned before it is kept', () async {
    final (alice, bob) = await met();
    await alice.sendProfile(1, 'Sara\u202e${'x' * 60}');
    await bob.fetchAll();
    expect(bob.peerName, 'Sara${'x' * 36}');
  });

  test('a profile read but not yet kept (a crash in between) is kept at '
      'the next start, and never shown', () async {
    final (alice, bob) = await met();
    await alice.sendProfile(1, 'Sara');
    // Read by the Olm layer only, as if the app stopped right after.
    final packet = alice.relay.dropped.single;
    await bob.crypto.olm.receive(
      bob.peer.olm!.identityKey,
      packet.sublist(17),
      writtenAt: bob.messaging.writtenAt,
    );
    expect(await bob.crypto.olm.inbox(), hasLength(1));
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.peerName, 'Sara');
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
  });

  test('"Radera alla chattar" keeps a waiting profile', () async {
    final (alice, bob) = await met();
    await alice.send('hej');
    await alice.sendProfile(1, 'Sara');
    for (final packet in alice.relay.dropped) {
      await bob.crypto.olm.receive(
        bob.peer.olm!.identityKey,
        packet.sublist(17),
        writtenAt: bob.messaging.writtenAt,
      );
    }
    expect(await bob.crypto.olm.inbox(), hasLength(2));
    await bob.transport.deleteAllChats();
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.peerName, 'Sara');
    expect(bob.messages, isEmpty);
  });

  test('a profile counts as written by the contact (0009 (iv))', () async {
    final (alice, _) = await met();
    final out = await alice.messaging.sendProfile(
      contact: alice.peer,
      profile: const Profile(serial: 1, name: 'Sara'),
    );
    expect(alice.messaging.writtenAt(out.text), isNotNull);
    expect(alice.messaging.outgoingMessage(out), isNull);
  });
}
