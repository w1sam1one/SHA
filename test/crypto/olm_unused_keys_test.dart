import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_service_cases.dart';

/// F16 a-2 (helhetsgranskningen 2026-11): shown one-time keys nobody used
/// in time are forgotten in every round (`removeOldSessions`), not only
/// when the QR code is shown again (0004 §8 (a)).
void main() {
  int shownKeys(Person p) => (p.savedState['shown']! as Map).length;

  test('a shown key nobody used is removed by the round after 30 days, '
      'without a new QR code', () async {
    var now = DateTime.utc(2026, 11, 1);
    final alice = await Person(null, () => now).start();
    final bob = await Person(null, () => now).start();
    final qr = await bob.olm.publishBundle();
    await alice.olm.startSession(qr);
    expect(shownKeys(bob), 1);

    now = now.add(const Duration(days: 31));
    await bob.olm.removeOldSessions();
    expect(shownKeys(bob), 0, reason: 'forgotten by the round');
    bob.restart(); // saved, not only in memory
    final first = await alice.olm.encrypt(bob.key, 'för sent');
    expect(
      (await bob.olm.receive(alice.key, first.packet)).failure,
      OlmReceiveFailure.unreadable,
    );
  });

  test('a shown key is kept by the round for 29 days, and nothing is '
      'written then', () async {
    var now = DateTime.utc(2026, 11, 1);
    final alice = await Person(null, () => now).start();
    final bob = await Person(null, () => now).start();
    await alice.olm.startSession(await bob.olm.publishBundle());
    now = now.add(const Duration(days: 29));
    final writes = bob.vault.writes;
    expect(await bob.olm.removeOldSessions(), 0);
    expect(bob.vault.writes, writes, reason: 'nothing to save');
    expect(shownKeys(bob), 1);
    final first = await alice.olm.encrypt(bob.key, 'i tid');
    expect(await deliver(bob, alice, first), 'i tid');
  });

  test('a used key that expired does not break the round, and the session '
      'it gave still works', () async {
    var now = DateTime.utc(2026, 11, 1);
    final alice = await Person(null, () => now).start();
    final bob = await Person(null, () => now).start();
    final carol = await Person(null, () => now).start();
    await scan(alice, bob); // Alice uses Bob's first key
    expect(
      await deliver(bob, alice, await alice.olm.encrypt(bob.key, 'hej')),
      'hej',
    );
    await scan(carol, bob); // Carol scans the second but does not write
    expect(shownKeys(bob), 2);

    now = now.add(const Duration(days: 31));
    await bob.olm.removeOldSessions();
    expect(shownKeys(bob), 0);
    final late = await carol.olm.encrypt(bob.key, 'för sent');
    expect(
      (await bob.olm.receive(carol.key, late.packet)).failure,
      OlmReceiveFailure.unreadable,
    );
    final next = await alice.olm.encrypt(bob.key, 'efter');
    expect(await deliver(bob, alice, next), 'efter');
  });
}
