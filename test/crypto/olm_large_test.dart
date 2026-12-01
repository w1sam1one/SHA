// F26a part 2 in docs/ROADMAP.md, 0017 "Avsändaren" 4 and "Mottagaren" 2:
// the pieces of a file are kept in vault entries of their own, written
// before the state, and a crash at any write loses nothing and sends no
// message key twice. OGRANSKAT (0017). Needs the native library
// (tool/build_native_host.sh).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/sha_olm_service.dart';

import 'olm_service_cases.dart';

final RegExp entryName = RegExp(r'^h\.[0-9a-f]{16}$');

List<String> entries(Person p) =>
    p.vault.values.keys.where(entryName.hasMatch).toList()..sort();

List<String> spare(Person p) =>
    ((p.savedState['spare'] as List<Object?>?) ?? const []).cast<String>();

/// The names the saved state gives its outbox and inbox.
List<String> listed(Person p) => [
  for (final key in ['outbox', 'inbox'])
    for (final item in p.savedState[key]! as List<Object?>)
      if ((item! as Map<String, Object?>)['entry'] case final String name) name,
]..sort();

int stateSize(Person p) => p.vault.values[stateName]!.length;

/// A text as large as a piece of a file: the largest packet size.
String large(int n) => '{"n":$n,"d":"${'x' * 60000}"}';

List<String> texts(int count) => [for (var i = 0; i < count; i++) large(i)];

/// Alice and Bob with a session each way and nothing waiting: what
/// [established] sent is marked sent and shown.
Future<(Person, Person)> fresh() async {
  final (alice, bob) = await established();
  for (final p in [alice, bob]) {
    for (final o in await p.olm.outbox()) {
      await p.olm.markSent(o.id);
    }
    for (final m in await p.olm.inbox()) {
      await p.olm.markShown(m.id);
    }
  }
  return (alice, bob);
}

void main() {
  group('encryptAll', () {
    test('20 packets go into 20 entries with random names and one write of '
        'the state, which stays small', () async {
      final (alice, bob) = await fresh();
      final before = stateSize(alice);
      final writes = alice.vault.writes;
      final sent = await alice.olm.encryptAll(bob.key, texts(20));
      expect(sent, hasLength(20));
      expect(alice.vault.writes, writes + 21);
      expect(entries(alice), hasLength(20));
      expect(listed(alice), entries(alice));
      expect(stateSize(alice), lessThan(before + 20 * 600));
      expect(spare(alice), hasLength(ShaOlmService.spareEntries));
      expect(spare(alice).toSet().intersection(listed(alice).toSet()), isEmpty);
      for (final out in sent) {
        expect(out.packet[0], 1);
        expect(out.packet.length, 65586);
        expect(out.text, isEmpty);
        expect(out.peer, bob.key);
      }
      expect(sent.map((o) => o.id).toSet(), hasLength(20));
    });

    test('the outbox gives the same packets in order, also after a '
        'restart, and the contact reads them', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(20));
      alice.restart();
      final outbox = await alice.olm.outbox();
      expect(outbox.map((o) => o.id), sent.map((o) => o.id));
      for (final (i, out) in outbox.indexed) {
        expect(out.packet, sent[i].packet);
        expect(await deliver(bob, alice, out), large(i));
      }
    });

    test('an ordinary message after them goes after them', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(2));
      final after = await alice.olm.encrypt(bob.key, 'efter');
      expect((await alice.olm.outbox()).map((o) => o.id), [
        ...sent.map((o) => o.id),
        after.id,
      ]);
      expect(await deliver(bob, alice, after), 'efter');
      expect(await deliver(bob, alice, sent[1]), large(1));
      expect(await deliver(bob, alice, sent[0]), large(0));
    });

    test('nothing gives nothing, and more than 20 at once is refused '
        'before anything is written', () async {
      final (alice, bob) = await fresh();
      final writes = alice.vault.writes;
      expect(await alice.olm.encryptAll(bob.key, const []), isEmpty);
      await expectLater(
        alice.olm.encryptAll(bob.key, texts(21)),
        throwsA(isA<CryptoException>()),
      );
      expect(alice.vault.writes, writes);
      expect(entries(alice), isEmpty);
    });

    test('without a session nothing is written', () async {
      final alice = await Person().start();
      final bob = await Person().start();
      final writes = alice.vault.writes;
      await expectLater(
        alice.olm.encryptAll(bob.key, texts(1)),
        throwsA(isA<CryptoException>()),
      );
      expect(alice.vault.writes, writes);
    });

    test('a crash at any of the 21 writes leaves the session and the '
        'outbox as they were, and what is sent next can be read', () async {
      for (var at = 0; at <= 20; at++) {
        final (alice, bob) = await fresh();
        final pickles = alice.savedPickles;
        alice.vault.failWriteAt = at;
        await expectLater(
          alice.olm.encryptAll(bob.key, texts(20)),
          throwsA(isA<CryptoException>()),
          reason: 'write $at',
        );
        alice.restart();
        expect(alice.savedPickles, pickles, reason: 'write $at');
        expect(await alice.olm.outbox(), isEmpty, reason: 'write $at');
        expect(listed(alice), isEmpty);
        // What is left is only under spare names, and goes at the next
        // use.
        expect(spare(alice), containsAll(entries(alice)));
        final again = await alice.olm.encryptAll(bob.key, [large(99)]);
        expect(entries(alice), listed(alice), reason: 'write $at');
        expect(entries(alice), hasLength(1));
        expect(await deliver(bob, alice, again.single), large(99));
      }
    });

    test('a write of the state that is reported as failed but was done: '
        'the packets are in the outbox, and nothing removes them', () async {
      final (alice, bob) = await fresh();
      alice.vault.throwAfterWriteOf = stateName;
      await expectLater(
        alice.olm.encryptAll(bob.key, texts(20)),
        throwsA(isA<CryptoException>()),
      );
      // No restart: the same service reads the state again.
      final outbox = await alice.olm.outbox();
      expect(outbox, hasLength(20));
      final more = await alice.olm.encryptAll(bob.key, [large(20)]);
      expect(entries(alice), hasLength(21));
      expect(entries(alice), listed(alice));
      for (final (i, out) in [...outbox, ...more].indexed) {
        expect(await deliver(bob, alice, out), large(i));
      }
    });

    test('a failed write of an entry, without a restart: what was written '
        'before it goes at the next use', () async {
      final (alice, bob) = await fresh();
      alice.vault.failWriteAt = 5;
      await expectLater(
        alice.olm.encryptAll(bob.key, texts(20)),
        throwsA(isA<CryptoException>()),
      );
      expect(entries(alice), hasLength(5));
      final sent = await alice.olm.encryptAll(bob.key, [large(7)]);
      expect(entries(alice), hasLength(1));
      expect(entries(alice), listed(alice));
      expect(await deliver(bob, alice, sent.single), large(7));
    });

    test('a state from before has no spare names: they are reserved in a '
        'write of their own first', () async {
      final (alice, bob) = await fresh();
      final old = alice.savedState..remove('spare');
      alice.vault.values[stateName] = Uint8List.fromList(
        utf8.encode(jsonEncode(old)),
      );
      alice.restart();
      final writes = alice.vault.writes;
      final sent = await alice.olm.encryptAll(bob.key, texts(3));
      expect(alice.vault.writes, writes + 1 + 3 + 1);
      expect(entries(alice), listed(alice));
      expect(await deliver(bob, alice, sent.first), large(0));
    });
  });

  group('markSent and clearOutbox', () {
    test('a sent packet leaves the outbox, its entry is removed and its '
        'name is spare again', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(3));
      final names = listed(alice);
      await alice.olm.markSent(sent[0].id, keep: true);
      expect((await alice.olm.outbox()).map((o) => o.id), [
        sent[1].id,
        sent[2].id,
      ]);
      expect(entries(alice), hasLength(2));
      expect(entries(alice), listed(alice));
      expect(
        spare(alice),
        contains(names.toSet().difference(listed(alice).toSet()).single),
      );
      expect(await alice.olm.history(), isEmpty, reason: 'no text to keep');
    });

    test('a crash while it is marked sent leaves it in the outbox with '
        'its packet', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(2));
      alice.vault.failNextWrite = true;
      await expectLater(
        alice.olm.markSent(sent[0].id),
        throwsA(isA<CryptoException>()),
      );
      alice.restart();
      final outbox = await alice.olm.outbox();
      expect(outbox.map((o) => o.id), sent.map((o) => o.id));
      expect(outbox.first.packet, sent.first.packet);
    });

    test(
      'an entry that cannot be removed is no error, and goes later',
      () async {
        final vault = CrashingVault();
        final alice = await Person(vault).start();
        final bob = await Person().start();
        await scan(alice, bob);
        final sent = await alice.olm.encryptAll(bob.key, texts(2));
        vault.failDeletes = true;
        await alice.olm.markSent(sent[0].id);
        expect((await alice.olm.outbox()).single.id, sent[1].id);
        expect(entries(alice), hasLength(2), reason: 'still on disk');
        vault.failDeletes = false;
        await alice.olm.encryptAll(bob.key, texts(1));
        expect(entries(alice), listed(alice));
        expect(entries(alice), hasLength(2));
      },
    );

    test('marked sent with a write that is reported as failed but was '
        'done: it is out of the outbox, and its entry goes later', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(2));
      alice.vault.throwAfterWriteOf = stateName;
      await expectLater(
        alice.olm.markSent(sent[0].id),
        throwsA(isA<CryptoException>()),
      );
      expect((await alice.olm.outbox()).single.id, sent[1].id);
      expect(entries(alice), hasLength(2), reason: 'still on disk');
      await alice.olm.encryptAll(bob.key, texts(1));
      expect(entries(alice), hasLength(2));
      expect(entries(alice), listed(alice));
    });

    test('a packet from the outbox is a copy', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(1));
      final first = Uint8List.fromList(sent.single.packet);
      sent.single.packet[5] ^= 0xff;
      final read = (await alice.olm.outbox()).single.packet;
      expect(read, first);
      read[5] ^= 0xff;
      expect((await alice.olm.outbox()).single.packet, first);
    });

    test('emptying the outbox removes the entries', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(3));
      final small = await alice.olm.encrypt(bob.key, 'hej');
      expect(await alice.olm.clearOutbox(), [
        ...sent.map((o) => o.id),
        small.id,
      ]);
      expect(await alice.olm.outbox(), isEmpty);
      expect(entries(alice), isEmpty);
      expect(spare(alice).length, greaterThanOrEqualTo(20));
    });
  });

  group('a large text that is read', () {
    test('goes into an entry of its own before the state, which stays '
        'small, and the inbox gives it back after a restart', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(20));
      final before = stateSize(bob);
      final writes = bob.vault.writes;
      for (final (i, out) in sent.indexed) {
        expect(await deliver(bob, alice, out), large(i));
      }
      expect(bob.vault.writes, writes + 40);
      expect(entries(bob), hasLength(20));
      expect(entries(bob), listed(bob));
      expect(stateSize(bob), lessThan(before + 20 * 600));
      expect(
        utf8.decode(bob.vault.values[stateName]!),
        isNot(contains('xxxxxxxx')),
      );
      bob.restart();
      final inbox = await bob.olm.inbox();
      expect(inbox.map((m) => m.text), texts(20));
      expect(inbox.every((m) => m.receivedAt.isUtc), isTrue);
    });

    test('an ordinary text stays in the state, with the time it was '
        'read', () async {
      final now = DateTime.utc(2026, 12, 1, 12);
      final alice = await Person(null, () => now).start();
      final bob = await Person(null, () => now).start();
      await scan(alice, bob);
      final writes = bob.vault.writes;
      final out = await alice.olm.encrypt(bob.key, 'hej');
      expect(await deliver(bob, alice, out), 'hej');
      expect(bob.vault.writes, writes + 1);
      expect(entries(bob), isEmpty);
      expect((await bob.olm.inbox()).single.receivedAt, now);
    });

    test('the limit is 16 384 characters', () async {
      final (alice, bob) = await fresh();
      final under = await alice.olm.encrypt(bob.key, 'a' * 16383);
      await deliver(bob, alice, under);
      expect(entries(bob), isEmpty);
      final at = await alice.olm.encrypt(bob.key, 'a' * 16384);
      expect(await deliver(bob, alice, at), 'a' * 16384);
      expect(entries(bob), hasLength(1));
    });

    test('a crash at the entry or at the state: the packet is read again '
        'from the relay, once', () async {
      for (final at in [0, 1]) {
        final (alice, bob) = await fresh();
        final out = (await alice.olm.encryptAll(bob.key, texts(1))).single;
        final pickles = bob.savedPickles;
        bob.vault.failWriteAt = at;
        await expectLater(
          bob.olm.receive(alice.key, out.packet),
          throwsA(isA<CryptoException>()),
          reason: 'write $at',
        );
        bob.restart();
        expect(bob.savedPickles, pickles, reason: 'write $at');
        expect(await bob.olm.inbox(), isEmpty);
        expect(await deliver(bob, alice, out), large(0), reason: 'write $at');
        expect((await bob.olm.inbox()).single.text, large(0));
        expect(entries(bob), listed(bob));
        expect(entries(bob), hasLength(1));
        final twice = await bob.olm.receive(alice.key, out.packet);
        expect(twice.failure, OlmReceiveFailure.duplicate);
      }
    });

    test('shown: it leaves the inbox, the entry is removed and the name '
        'is spare again', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(2));
      for (final out in sent) {
        await deliver(bob, alice, out);
      }
      final inbox = await bob.olm.inbox();
      final name = listed(bob);
      await bob.olm.markShown(inbox[0].id);
      expect((await bob.olm.inbox()).single.text, large(1));
      expect(entries(bob), listed(bob));
      expect(entries(bob), hasLength(1));
      expect(
        spare(bob),
        contains(name.toSet().difference(listed(bob).toSet()).single),
      );
    });

    test('shown and kept: the text is in the history', () async {
      final (alice, bob) = await fresh();
      final out = (await alice.olm.encryptAll(bob.key, texts(1))).single;
      await deliver(bob, alice, out);
      await bob.olm.markShown((await bob.olm.inbox()).single.id, keep: true);
      expect((await bob.olm.history()).single.text, large(0));
      expect(await bob.olm.inbox(), isEmpty);
    });

    test(
      'a damaged entry is left out, and a locked phone is an error',
      () async {
        final (alice, bob) = await fresh();
        final sent = await alice.olm.encryptAll(bob.key, texts(2));
        for (final out in sent) {
          await deliver(bob, alice, out);
        }
        final names = [
          for (final m in bob.savedState['inbox']! as List<Object?>)
            (m! as Map<String, Object?>)['entry']! as String,
        ];
        bob.restart();
        bob.vault.unreadable.add(names[0]);
        expect((await bob.olm.inbox()).single.text, large(1));
        // It does not stay in the state: the name is spare again and the
        // entry is removed.
        expect(listed(bob), [names[1]]);
        expect(entries(bob), [names[1]]);
        expect(spare(bob), contains(names[0]));
        bob.vault.unreadable.clear();
        bob.restart();
        bob.vault.locked.add(names[1]);
        await expectLater(bob.olm.inbox(), throwsA(isA<CryptoException>()));
      },
    );

    test('an entry is never taken for another message: two that have '
        'changed places are both left out', () async {
      final (alice, bob) = await fresh();
      final sent = await alice.olm.encryptAll(bob.key, texts(2));
      await deliver(bob, alice, sent[0]);
      // Bob's read text under the name of one of Alice's packets, and the
      // other way round, as if the files had been moved.
      final aliceName = listed(alice).first;
      final bobName = listed(bob).single;
      final packet = alice.vault.values[aliceName]!;
      alice.vault.values[aliceName] = bob.vault.values[bobName]!;
      bob.vault.values[bobName] = packet;
      alice.restart();
      bob.restart();
      expect(await alice.olm.outbox(), hasLength(1));
      expect(await bob.olm.inbox(), isEmpty);
    });
  });

  test('a packet whose entry is gone leaves the outbox', () async {
    final (alice, bob) = await fresh();
    await alice.olm.encryptAll(bob.key, texts(2));
    final gone = listed(alice).first;
    alice.vault.values.remove(gone);
    alice.restart();
    expect(await alice.olm.outbox(), hasLength(1));
    expect(listed(alice), hasLength(1));
    expect(listed(alice), isNot(contains(gone)));
    expect(spare(alice), contains(gone));
  });

  test('two entries of the same sort that have changed places are both '
      'left out', () async {
    final (alice, bob) = await fresh();
    final sent = await alice.olm.encryptAll(bob.key, texts(3));
    for (final out in sent) {
      await deliver(bob, alice, out);
    }
    for (final p in [alice, bob]) {
      final [a, b, _] = listed(p);
      final held = p.vault.values[a]!;
      p.vault.values[a] = p.vault.values[b]!;
      p.vault.values[b] = held;
      p.restart();
    }
    expect(await alice.olm.outbox(), hasLength(1));
    expect(await bob.olm.inbox(), hasLength(1));
  });

  test('removing a contact removes its entries, and leaves the other '
      "contact's", () async {
    final (alice, bob) = await fresh();
    final carol = await Person().start();
    await scan(alice, carol);
    await alice.olm.encryptAll(bob.key, texts(2));
    final kept = await alice.olm.encryptAll(carol.key, texts(1));
    final fromBob = await bob.olm.encryptAll(alice.key, texts(1));
    await deliver(alice, bob, fromBob.single);
    expect(entries(alice), hasLength(4));
    await alice.olm.removeContact(bob.key);
    expect(entries(alice), hasLength(1));
    expect(entries(alice), listed(alice));
    expect((await alice.olm.outbox()).single.id, kept.single.id);
    expect(await alice.olm.inbox(), isEmpty);
  });
}
