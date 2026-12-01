// F17 with G15 (the owner's yes 2026-11-30): removing a contact with
// everything saved for it, and emptying the outbox. No new cryptography:
// saved data is taken away. OGRANSKAT (G15), docs/granskning/ogranskat.md.
// Needs the native library (tool/build_native_host.sh).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_service_cases.dart';

final RegExp _entryName = RegExp(r'^h\.[0-9a-f]{16}$');

List<String> _historyEntries(Person p) =>
    p.vault.values.keys.where(_entryName.hasMatch).toList();

Uint8List _addressingKey(int seed) =>
    Uint8List.fromList(List.generate(32, (i) => (i * 7 + seed) & 0xff));

Future<void> _add(Person me, Person peer, String name, int seed) async {
  await me.olm.addContact(
    bundle: await peer.olm.publishBundle(),
    addressingKey: _addressingKey(seed),
    name: name,
    metAt: DateTime.utc(2026, 11, 30),
  );
}

/// Alice knows Bob and Carol. With each: one message sent and kept in the
/// history, and one that waits in the outbox. From Bob: one read but not
/// shown. Returns the packet that waits for Carol.
Future<(Person, Person, Person, OlmOutgoing)> _threePeople([
  CrashingVault? aliceVault,
]) async {
  final alice = await Person(aliceVault).start();
  final bob = await Person().start();
  final carol = await Person().start();
  await _add(alice, bob, 'Bob', 1);
  await _add(alice, carol, 'Carol', 2);
  final sent = await alice.olm.encrypt(bob.key, 'skickat');
  await alice.olm.markSent(sent.id, keep: true);
  await alice.olm.encrypt(bob.key, 'väntar');
  expect(await deliver(bob, alice, sent), 'skickat');
  expect(
    await deliver(alice, bob, await bob.olm.encrypt(alice.key, 'oläst')),
    'oläst',
  );
  final toCarol = await alice.olm.encrypt(carol.key, 'till Carol');
  await alice.olm.markSent(toCarol.id, keep: true);
  final waits = await alice.olm.encrypt(carol.key, 'väntar på Carol');
  expect(_historyEntries(alice), hasLength(2));
  expect(await alice.olm.outbox(), hasLength(2));
  expect(await alice.olm.inbox(), hasLength(1));
  return (alice, bob, carol, waits);
}

void main() {
  test('removeContact removes the contact, its sessions, what waits, what is '
      'read and its history; another contact is untouched', () async {
    final (alice, bob, carol, waits) = await _threePeople();
    await alice.olm.removeContact(bob.key);

    Future<void> check() async {
      expect((await alice.olm.contacts()).map((c) => c.name), ['Carol']);
      expect((alice.savedState['contacts']! as Map).keys, [
        base64.encode(carol.key),
      ]);
      expect((await alice.olm.outbox()).map((o) => o.text), [
        'väntar på Carol',
      ]);
      expect(await alice.olm.inbox(), isEmpty);
      final history = await alice.olm.history();
      expect(history.map((h) => h.text), ['till Carol']);
      expect(history.single.peer, carol.key);
      expect(_historyEntries(alice), hasLength(1));
      expect((alice.savedState['history']! as Map).keys, [
        base64.encode(carol.key),
      ]);
      // Bob's key is nowhere in what is saved.
      expect(
        utf8.decode(alice.vault.values[stateName]!),
        isNot(contains(base64.encode(bob.key))),
      );
    }

    await check();
    alice.restart();
    await check();
    await alice.olm.checkSaved();
    // Carol's session still works, with the packet that waited.
    expect(await deliver(carol, alice, waits), 'väntar på Carol');
    // Nothing can be written to Bob any more.
    await expectLater(
      alice.olm.encrypt(bob.key, 'efteråt'),
      throwsA(isA<CryptoException>()),
    );
  });

  test('removeContact removes what the contact said about itself (0015), '
      'with its vault entry; another contact\'s stays', () async {
    final (alice, bob, carol, _) = await _threePeople();
    await alice.olm.keepContactProfile(bob.key, serial: 1, profile: 'Bobby');
    await alice.olm.keepContactProfile(carol.key, serial: 1, profile: 'Caz');
    expect(_historyEntries(alice), hasLength(4));

    await alice.olm.removeContact(bob.key);
    Future<void> check() async {
      final kept = await alice.olm.contactProfiles();
      expect(kept.map((k) => k.profile), ['Caz']);
      expect(kept.single.peer, carol.key);
      expect(_historyEntries(alice), hasLength(2));
      expect((alice.savedState['profiles']! as Map).keys, [
        base64.encode(carol.key),
      ]);
    }

    await check();
    alice.restart();
    await check();
    await alice.olm.checkSaved();
  });

  test('removeContact with settings saves them in the same write, and a '
      'failed write changes nothing', () async {
    final (alice, bob, _, _) = await _threePeople();
    await alice.olm.saveAppSettings({'blocked': 'x', 'theme': 'dark'});
    // The one history entry of Bob's is deleted, not written: the state is
    // the only write.
    alice.vault.failWriteAt = 0;
    await expectLater(
      alice.olm.removeContact(bob.key, settings: {'theme': 'dark'}),
      throwsA(isA<CryptoException>()),
    );
    alice.restart();
    expect((await alice.olm.contacts()).map((c) => c.name), ['Bob', 'Carol']);
    expect(await alice.olm.appSettings(), {'blocked': 'x', 'theme': 'dark'});

    final writes = alice.vault.writes;
    await alice.olm.removeContact(bob.key, settings: {'theme': 'dark'});
    expect(alice.vault.writes, writes + 1);
    expect((await alice.olm.contacts()).map((c) => c.name), ['Carol']);
    expect(await alice.olm.appSettings(), {'theme': 'dark'});
    // Without settings they are left as they are.
    await alice.olm.removeContact(bob.key);
    expect(await alice.olm.appSettings(), {'theme': 'dark'});
  });

  test('a crash after the history entry is deleted and before the state is '
      'saved: the contact is still there, the history reads as empty, and '
      'removing again works', () async {
    final (alice, bob, carol, _) = await _threePeople();
    alice.vault.failNextWrite = true;
    await expectLater(
      alice.olm.removeContact(bob.key),
      throwsA(isA<CryptoException>()),
    );
    alice.restart();
    expect(_historyEntries(alice), hasLength(1));
    expect((await alice.olm.contacts()).map((c) => c.name), ['Bob', 'Carol']);
    expect((await alice.olm.history()).map((h) => h.text), ['till Carol']);
    await alice.olm.removeContact(bob.key);
    expect((await alice.olm.contacts()).map((c) => c.name), ['Carol']);
    expect((alice.savedState['history']! as Map).keys, [
      base64.encode(carol.key),
    ]);
  });

  test('a removed contact is new again after a new meeting, and both can '
      'read each other', () async {
    final (alice, bob, _, _) = await _threePeople();
    await alice.olm.removeContact(bob.key);
    await _add(alice, bob, 'Bob igen', 1);
    expect((await alice.olm.contacts()).map((c) => c.name), [
      'Bob igen',
      'Carol',
    ]);
    expect(
      await deliver(bob, alice, await alice.olm.encrypt(bob.key, 'igen')),
      'igen',
    );
    expect(
      await deliver(alice, bob, await bob.olm.encrypt(alice.key, 'svar')),
      'svar',
    );
  });

  test('removeContact does nothing without an account or for a contact that '
      'is not saved', () async {
    final nobody = Person();
    await nobody.olm.removeContact(List.filled(32, 1));
    expect(nobody.vault.values, isEmpty);
    final (alice, _, _, _) = await _threePeople();
    await alice.olm.removeContact(List.filled(32, 1));
    expect((await alice.olm.contacts()).map((c) => c.name), ['Bob', 'Carol']);
    expect(await alice.olm.outbox(), hasLength(2));
    await expectLater(
      alice.olm.removeContact(List.filled(31, 1)),
      throwsA(isA<CryptoException>()),
    );
  });

  test('clearOutbox removes everything that waits, for every contact, and '
      'returns the IDs; the sessions go on past the packets', () async {
    final (alice, bob, carol, _) = await _threePeople();
    final waiting = [for (final o in await alice.olm.outbox()) o.id];
    final pickles = alice.savedPickles;
    expect(await alice.olm.clearOutbox(), waiting);
    expect(await alice.olm.outbox(), isEmpty);
    // Nothing else changed: the contacts, the sessions and the history.
    expect(alice.savedPickles, pickles);
    expect(await alice.olm.history(), hasLength(2));
    expect(await alice.olm.inbox(), hasLength(1));
    alice.restart();
    expect(await alice.olm.outbox(), isEmpty);
    expect(await alice.olm.clearOutbox(), isEmpty);
    // The next message is read although the one before it never came.
    expect(
      await deliver(bob, alice, await alice.olm.encrypt(bob.key, 'nästa')),
      'nästa',
    );
    expect(
      await deliver(carol, alice, await alice.olm.encrypt(carol.key, 'nästa')),
      'nästa',
    );
  });

  test('clearOutbox does nothing without an account', () async {
    final nobody = Person();
    expect(await nobody.olm.clearOutbox(), isEmpty);
    expect(nobody.vault.values, isEmpty);
  });
}
