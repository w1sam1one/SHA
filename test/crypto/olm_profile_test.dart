// F24a in docs/ROADMAP.md, 0015 item 6: what a contact has sent about
// itself is kept in a vault entry of its own with a random name, as the
// history, and the highest running number is the one kept. Needs the
// native library (tool/build_native_host.sh).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_service_cases.dart';

final RegExp entryName = RegExp(r'^h\.[0-9a-f]{16}$');

List<String> entries(Person p) =>
    p.vault.values.keys.where(entryName.hasMatch).toList();

Map<String, Object?> knownProfiles(Person p) =>
    (p.savedState['profiles'] as Map<String, Object?>?) ?? const {};

Future<List<(int, String)>> kept(Person p) async => [
  for (final k in await p.olm.contactProfiles()) (k.serial, k.profile),
];

void main() {
  test('a profile is kept in an entry with a random name, outside the '
      'state, and read back after a restart', () async {
    final (alice, bob) = await established();
    expect(await bob.olm.contactProfiles(), isEmpty);
    expect(
      await bob.olm.keepContactProfile(alice.key, serial: 1, profile: 'Sara'),
      isTrue,
    );
    final names = entries(bob);
    expect(names, hasLength(1));
    expect(knownProfiles(bob), {base64.encode(alice.key): names.single});
    // Nothing in the name points at the contact, and the profile is not in
    // the state entry.
    final keyHex = [
      for (final b in alice.key.take(8)) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    expect(names.single, isNot(contains(keyHex)));
    expect(utf8.decode(bob.vault.values[stateName]!), isNot(contains('Sara')));

    bob.restart();
    final back = await bob.olm.contactProfiles();
    expect(back.single.peer, alice.key);
    expect(back.single.serial, 1);
    expect(back.single.profile, 'Sara');
  });

  test('the highest number is kept: an older or equal one changes nothing, '
      'and a newer one is written over the same entry', () async {
    final (alice, bob) = await established();
    await bob.olm.keepContactProfile(alice.key, serial: 5, profile: 'fem');
    final name = entries(bob).single;
    for (final (serial, text) in [(4, 'fyra'), (5, 'fem igen'), (-1, 'x')]) {
      expect(
        await bob.olm.keepContactProfile(
          alice.key,
          serial: serial,
          profile: text,
        ),
        isFalse,
        reason: '$serial',
      );
    }
    expect(await kept(bob), [(5, 'fem')]);
    expect(
      await bob.olm.keepContactProfile(alice.key, serial: 6, profile: 'sex'),
      isTrue,
    );
    expect(await kept(bob), [(6, 'sex')]);
    expect(entries(bob), [name]);
  });

  test('someone who is not a contact is not kept', () async {
    final (_, bob) = await established();
    final stranger = await Person().start();
    expect(
      await bob.olm.keepContactProfile(stranger.key, serial: 1, profile: 'x'),
      isFalse,
    );
    expect(entries(bob), isEmpty);
    expect(knownProfiles(bob), isEmpty);
  });

  test('a crash after the name is reserved: the profile is kept the next '
      'time, in the reserved entry', () async {
    final (alice, bob) = await established();
    // The state is written first and the entry second: the second fails.
    bob.vault.failWriteAt = 1;
    await expectLater(
      bob.olm.keepContactProfile(alice.key, serial: 3, profile: 'tre'),
      throwsA(isA<CryptoException>()),
    );
    final reserved = knownProfiles(bob).values.single! as String;
    expect(entries(bob), isEmpty);
    expect(await bob.olm.contactProfiles(), isEmpty);

    bob.restart();
    expect(
      await bob.olm.keepContactProfile(alice.key, serial: 3, profile: 'tre'),
      isTrue,
    );
    expect(entries(bob), [reserved]);
    expect(await kept(bob), [(3, 'tre')]);
  });

  test('an entry the vault cannot decrypt is left out, and the next '
      'profile is written over it', () async {
    final (alice, bob) = await established();
    await bob.olm.keepContactProfile(alice.key, serial: 9, profile: 'nio');
    final name = entries(bob).single;
    bob.vault.unreadable.add(name);
    expect(await bob.olm.contactProfiles(), isEmpty);
    expect(
      await bob.olm.keepContactProfile(alice.key, serial: 1, profile: 'ett'),
      isTrue,
    );
    bob.vault.unreadable.clear();
    expect(await kept(bob), [(1, 'ett')]);
  });

  test('a locked phone is an error, not a missing profile', () async {
    final (alice, bob) = await established();
    await bob.olm.keepContactProfile(alice.key, serial: 2, profile: 'två');
    bob.vault.locked.add(entries(bob).single);
    await expectLater(
      bob.olm.contactProfiles(),
      throwsA(isA<CryptoException>()),
    );
    await expectLater(
      bob.olm.keepContactProfile(alice.key, serial: 3, profile: 'tre'),
      throwsA(isA<CryptoException>()),
    );
    bob.vault.locked.clear();
    expect(await kept(bob), [(2, 'två')]);
  });

  test('a profile and the history never share an entry', () async {
    final (alice, bob) = await established();
    final out = await alice.olm.encrypt(bob.key, 'hej');
    await alice.olm.markSent(out.id);
    await deliver(bob, alice, out);
    for (final m in await bob.olm.inbox()) {
      await bob.olm.markShown(m.id, keep: true);
    }
    await bob.olm.keepContactProfile(alice.key, serial: 1, profile: 'Sara');
    expect(entries(bob).toSet(), hasLength(2));
    await bob.olm.clearHistory();
    expect(await kept(bob), [(1, 'Sara')]);
    expect(await bob.olm.history(), isEmpty);
  });

  test('resetIdentity deletes the profiles', () async {
    final (alice, bob) = await established();
    await bob.olm.keepContactProfile(alice.key, serial: 1, profile: 'Sara');
    await bob.service.resetIdentity();
    expect(entries(bob), isEmpty);
  });
}
