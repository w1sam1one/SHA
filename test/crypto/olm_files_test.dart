// F26b part 2 in docs/ROADMAP.md, 0017 "Mottagaren" 5: a whole file (a
// picture) is kept in a vault entry of its own, listed by the state, and
// follows the outbox, the inbox and the history: it waits while its
// pieces wait to be sent or until it is shown, and is then kept or
// removed as the history is. OGRANSKAT (0017). Needs the native library
// (tool/build_native_host.sh).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_large_test.dart' show entries, fresh, large, listed, spare, texts;
import 'olm_service_cases.dart';

Uint8List picture(int seed, [int length = 5000]) => Uint8List.fromList([
  for (var i = 0; i < length; i++) (i * 7 + seed) & 0xFF,
]);

final DateTime sentAt = DateTime.utc(2026, 12, 1, 12);

OlmNewFile newFile(String id, int seed) =>
    OlmNewFile(id: id, kind: 'bild', sentAt: sentAt, bytes: picture(seed));

/// The names the saved state gives its files.
List<String> fileEntries(Person p) => [
  for (final f in (p.savedState['files'] as List<Object?>?) ?? const [])
    (f! as Map<String, Object?>)['entry']! as String,
]..sort();

Future<bool> keep(Person me, Person from, String id, int seed) =>
    me.olm.keepFile(
      from.key,
      id: id,
      kind: 'bild',
      sentAt: sentAt,
      bytes: picture(seed),
    );

void main() {
  group('a file sent in pieces', () {
    test('is kept in an entry of its own in the same write of the state as '
        'its pieces, and waits', () async {
      final (alice, bob) = await fresh();
      final writes = alice.vault.writes;
      final sent = await alice.olm.encryptAll(
        bob.key,
        texts(3),
        file: newFile('fil-1', 1),
      );
      // Three packets, the file, the state.
      expect(alice.vault.writes, writes + 5);
      expect(sent.map((o) => o.file), ['fil-1', 'fil-1', 'fil-1']);
      expect(entries(alice), hasLength(4));
      expect(fileEntries(alice), hasLength(1));
      expect([...listed(alice), ...fileEntries(alice)]..sort(), entries(alice));
      expect(
        spare(alice).toSet().intersection(entries(alice).toSet()),
        isEmpty,
      );

      alice.restart();
      final file = (await alice.olm.files()).single;
      expect(file.id, 'fil-1');
      expect(file.peer, bob.key);
      expect(file.outgoing, isTrue);
      expect(file.kind, 'bild');
      expect(file.sentAt, sentAt);
      expect(file.keptAt, isNull);
      expect(
        await alice.olm.fileBytes(bob.key, 'fil-1', outgoing: true),
        picture(1),
      );
      expect((await alice.olm.outbox()).map((o) => o.file), [
        'fil-1',
        'fil-1',
        'fil-1',
      ]);
      // The pieces are read as before.
      expect(await deliver(bob, alice, sent[2]), large(2));
    });

    test(
      'without a file nothing is kept, and the messages name none',
      () async {
        final (alice, bob) = await fresh();
        final sent = await alice.olm.encryptAll(bob.key, texts(2));
        expect(sent.map((o) => o.file), [null, null]);
        expect(await alice.olm.files(), isEmpty);
        expect(alice.savedState['files'], isEmpty);
      },
    );

    test(
      '20 pieces and the file fit, also with a state from before that '
      'has 20 spare names and no files: one more is reserved first',
      () async {
        final (alice, bob) = await fresh();
        final old = alice.savedState..remove('files');
        old['spare'] = (old['spare']! as List<Object?>).sublist(0, 20);
        alice.vault.values[stateName] = Uint8List.fromList(
          utf8.encode(jsonEncode(old)),
        );
        alice.restart();
        final writes = alice.vault.writes;
        await alice.olm.encryptAll(bob.key, texts(20), file: newFile('f', 1));
        // The state with the name, 20 packets, the file, the state.
        expect(alice.vault.writes, writes + 1 + 20 + 1 + 1);
        expect(entries(alice), hasLength(21));
        expect(await alice.olm.outbox(), hasLength(20));
        expect(
          await alice.olm.fileBytes(bob.key, 'f', outgoing: true),
          picture(1),
        );
      },
    );

    test('a file with no pieces is refused', () async {
      final (alice, bob) = await fresh();
      final writes = alice.vault.writes;
      await expectLater(
        alice.olm.encryptAll(bob.key, const [], file: newFile('f', 1)),
        throwsA(isA<CryptoException>()),
      );
      expect(alice.vault.writes, writes);
    });

    test('a write of the file that is reported as failed but was done, '
        'without a restart: what was written goes at the next use', () async {
      final (alice, bob) = await fresh();
      alice.vault.throwAfterWriteOf = spare(alice)[2];
      await expectLater(
        alice.olm.encryptAll(bob.key, texts(2), file: newFile('f', 1)),
        throwsA(isA<CryptoException>()),
      );
      expect(entries(alice), hasLength(3));
      expect(await alice.olm.files(), isEmpty);
      expect(await keep(alice, bob, 'g', 2), isTrue);
      expect(entries(alice), fileEntries(alice));
      expect(entries(alice), hasLength(1));
    });

    test(
      'is history from when its last piece is marked sent and kept',
      () async {
        var now = DateTime.utc(2026, 12, 1, 13);
        final alice = await Person(null, () => now).start();
        final bob = await Person(null, () => now).start();
        await scan(alice, bob);
        final sent = await alice.olm.encryptAll(
          bob.key,
          texts(3),
          file: newFile('f', 1),
        );
        // Not in order: the last to leave the outbox decides.
        await alice.olm.markSent(sent[2].id, keep: true);
        await alice.olm.markSent(sent[0].id, keep: true);
        expect((await alice.olm.files()).single.keptAt, isNull);
        now = now.add(const Duration(minutes: 5));
        await alice.olm.markSent(sent[1].id, keep: true);
        alice.restart();
        expect((await alice.olm.files()).single.keptAt, now);
        expect(
          await alice.olm.fileBytes(bob.key, 'f', outgoing: true),
          picture(1),
        );
        expect(entries(alice), fileEntries(alice));
        // The pieces themselves are never history.
        expect(await alice.olm.history(), isEmpty);
      },
    );

    test(
      'is removed when its last piece is marked sent and not kept',
      () async {
        final (alice, bob) = await fresh();
        final sent = await alice.olm.encryptAll(
          bob.key,
          texts(2),
          file: newFile('f', 1),
        );
        final name = fileEntries(alice).single;
        await alice.olm.markSent(sent[0].id);
        expect(await alice.olm.files(), hasLength(1));
        await alice.olm.markSent(sent[1].id);
        expect(await alice.olm.files(), isEmpty);
        expect(await alice.olm.fileBytes(bob.key, 'f', outgoing: true), isNull);
        expect(entries(alice), isEmpty);
        expect(spare(alice), contains(name));
      },
    );

    test('a file of another contact with the same ID is not touched', () async {
      final (alice, bob) = await fresh();
      final carol = await Person().start();
      await scan(alice, carol);
      final toBob = await alice.olm.encryptAll(
        bob.key,
        texts(1),
        file: newFile('f', 1),
      );
      await alice.olm.encryptAll(carol.key, texts(1), file: newFile('f', 2));
      await alice.olm.markSent(toBob.single.id);
      final left = (await alice.olm.files()).single;
      expect(left.peer, carol.key);
      expect(left.keptAt, isNull);
      expect(
        await alice.olm.fileBytes(carol.key, 'f', outgoing: true),
        picture(2),
      );
    });

    test('a crash at any write leaves no file, no pieces and the session '
        'as it was', () async {
      for (var at = 0; at <= 4; at++) {
        final (alice, bob) = await fresh();
        final pickles = alice.savedPickles;
        alice.vault.failWriteAt = at;
        await expectLater(
          alice.olm.encryptAll(bob.key, texts(3), file: newFile('f', 1)),
          throwsA(isA<CryptoException>()),
          reason: 'write $at',
        );
        alice.restart();
        expect(alice.savedPickles, pickles, reason: 'write $at');
        expect(await alice.olm.outbox(), isEmpty, reason: 'write $at');
        expect(await alice.olm.files(), isEmpty, reason: 'write $at');
        expect(spare(alice), containsAll(entries(alice)));
        // The same file can be sent again, and what was left is gone.
        final again = await alice.olm.encryptAll(bob.key, [
          large(9),
        ], file: newFile('f', 1));
        expect(entries(alice), hasLength(2), reason: 'write $at');
        expect(
          await deliver(bob, alice, again.single),
          large(9),
          reason: 'write $at',
        );
      }
    });

    test(
      'a file with the same ID to the same contact is refused before '
      'anything is written, and so is one that is empty or too large',
      () async {
        final (alice, bob) = await fresh();
        await alice.olm.encryptAll(bob.key, texts(1), file: newFile('f', 1));
        final writes = alice.vault.writes;
        final pickles = alice.savedPickles;
        for (final file in [
          newFile('f', 2),
          newFile('', 2),
          newFile('x' * 65, 2),
          OlmNewFile(id: 'g', kind: '', sentAt: sentAt, bytes: picture(1)),
          OlmNewFile(
            id: 'g',
            kind: 'x' * 17,
            sentAt: sentAt,
            bytes: picture(1),
          ),
          OlmNewFile(
            id: 'g',
            kind: 'bild',
            sentAt: sentAt,
            bytes: Uint8List(0),
          ),
          OlmNewFile(
            id: 'g',
            kind: 'bild',
            sentAt: sentAt,
            bytes: Uint8List(OlmService.maxFileBytes + 1),
          ),
        ]) {
          await expectLater(
            alice.olm.encryptAll(bob.key, texts(1), file: file),
            throwsA(isA<CryptoException>()),
          );
        }
        expect(alice.vault.writes, writes);
        expect(alice.savedPickles, pickles);
        expect(
          await alice.olm.fileBytes(bob.key, 'f', outgoing: true),
          picture(1),
        );
      },
    );

    test('the largest file is kept and read back', () async {
      final (alice, bob) = await fresh();
      final bytes = picture(3, OlmService.maxFileBytes);
      await alice.olm.encryptAll(
        bob.key,
        texts(1),
        file: OlmNewFile(id: 'f', kind: 'bild', sentAt: sentAt, bytes: bytes),
      );
      alice.restart();
      expect(await alice.olm.fileBytes(bob.key, 'f', outgoing: true), bytes);
    });

    test('emptying the outbox removes the files that waited to be sent, '
        'and no others', () async {
      final (alice, bob) = await fresh();
      final first = await alice.olm.encryptAll(
        bob.key,
        texts(1),
        file: newFile('skickad', 1),
      );
      await alice.olm.markSent(first.single.id, keep: true);
      await alice.olm.encryptAll(bob.key, texts(2), file: newFile('väntar', 2));
      expect(await keep(alice, bob, 'mottagen', 3), isTrue);
      await alice.olm.clearOutbox();
      expect((await alice.olm.files()).map((f) => f.id), [
        'skickad',
        'mottagen',
      ]);
      expect(entries(alice), fileEntries(alice));
      expect(entries(alice), hasLength(2));
    });

    test('a piece whose entry is gone takes the file and its other pieces '
        'with it, and nothing else', () async {
      final (alice, bob) = await fresh();
      await alice.olm.encryptAll(bob.key, texts(3), file: newFile('trasig', 1));
      // A received file with the same ID is another file.
      expect(await keep(alice, bob, 'trasig', 9), isTrue);
      final other = await alice.olm.encryptAll(
        bob.key,
        texts(2),
        file: newFile('hel', 2),
      );
      final plain = await alice.olm.encrypt(bob.key, 'vanligt');
      final pieces = listed(alice);
      // One piece of the first file: the names say nothing, so find it.
      final outbox = alice.savedState['outbox']! as List<Object?>;
      final gone = (outbox[1]! as Map<String, Object?>)['entry']! as String;
      expect(pieces, contains(gone));
      alice.vault.values.remove(gone);
      alice.restart();
      expect((await alice.olm.outbox()).map((o) => o.id), [
        ...other.map((o) => o.id),
        plain.id,
      ]);
      expect(
        [for (final f in await alice.olm.files()) (f.id, f.outgoing)],
        [('trasig', false), ('hel', true)],
      );
      expect(entries(alice), [...listed(alice), ...fileEntries(alice)]..sort());
      expect(entries(alice), hasLength(4));
    });
  });

  group('a received file', () {
    test('is kept once, in an entry written before the state, and waits to '
        'be shown', () async {
      final (alice, bob) = await fresh();
      final writes = alice.vault.writes;
      expect(await keep(alice, bob, 'f', 1), isTrue);
      expect(alice.vault.writes, writes + 2);
      expect(await keep(alice, bob, 'f', 2), isFalse);
      expect(alice.vault.writes, writes + 2);
      alice.restart();
      final file = (await alice.olm.files()).single;
      expect(file.outgoing, isFalse);
      expect(file.peer, bob.key);
      expect(file.sentAt, sentAt);
      expect(file.keptAt, isNull);
      expect(
        await alice.olm.fileBytes(bob.key, 'f', outgoing: false),
        picture(1),
      );
      expect(await alice.olm.fileBytes(bob.key, 'f', outgoing: true), isNull);
      expect(await alice.olm.fileBytes(bob.key, 'g', outgoing: false), isNull);
    });

    test('from someone who is no contact is not kept, and one that is '
        'empty or too large is refused', () async {
      final (alice, bob) = await fresh();
      final carol = await Person().start();
      final writes = alice.vault.writes;
      expect(await keep(alice, carol, 'f', 1), isFalse);
      for (final (id, kind, bytes) in [
        ('', 'bild', picture(1)),
        ('x' * 65, 'bild', picture(1)),
        ('f', '', picture(1)),
        ('f', 'x' * 17, picture(1)),
        ('f', 'bild', Uint8List(0)),
        ('f', 'bild', Uint8List(OlmService.maxFileBytes + 1)),
      ]) {
        await expectLater(
          alice.olm.keepFile(
            bob.key,
            id: id,
            kind: kind,
            sentAt: sentAt,
            bytes: bytes,
          ),
          throwsA(isA<CryptoException>()),
        );
      }
      expect(alice.vault.writes, writes);
      expect(await alice.olm.files(), isEmpty);
    });

    test('a sent and a received file may have the same ID', () async {
      final (alice, bob) = await fresh();
      await alice.olm.encryptAll(bob.key, texts(1), file: newFile('f', 1));
      expect(await keep(alice, bob, 'f', 2), isTrue);
      expect(
        await alice.olm.fileBytes(bob.key, 'f', outgoing: true),
        picture(1),
      );
      expect(
        await alice.olm.fileBytes(bob.key, 'f', outgoing: false),
        picture(2),
      );
    });

    test('a crash at the entry or at the state: nothing is listed, and it '
        'is kept the next time', () async {
      for (var at = 0; at <= 1; at++) {
        final (alice, bob) = await fresh();
        alice.vault.failWriteAt = at;
        await expectLater(
          keep(alice, bob, 'f', 1),
          throwsA(isA<CryptoException>()),
        );
        alice.restart();
        expect(await alice.olm.files(), isEmpty, reason: 'write $at');
        expect(spare(alice), containsAll(entries(alice)));
        expect(await keep(alice, bob, 'f', 2), isTrue);
        expect(entries(alice), fileEntries(alice), reason: 'write $at');
        expect(
          await alice.olm.fileBytes(bob.key, 'f', outgoing: false),
          picture(2),
        );
      }
    });

    test('shown and kept: it is history from then. Shown and not kept: it '
        'is removed', () async {
      var now = DateTime.utc(2026, 12, 1, 13);
      final alice = await Person(null, () => now).start();
      final bob = await Person(null, () => now).start();
      await scan(alice, bob);
      await keep(alice, bob, 'sparas', 1);
      await keep(alice, bob, 'sparas inte', 2);
      now = now.add(const Duration(minutes: 5));
      await alice.olm.markFileShown(bob.key, 'sparas', keep: true);
      await alice.olm.markFileShown(bob.key, 'sparas inte');
      final file = (await alice.olm.files()).single;
      expect(file.id, 'sparas');
      expect(file.keptAt, now);
      expect(entries(alice), fileEntries(alice));
      expect(entries(alice), hasLength(1));
      // Again changes nothing: not the time, and a kept file is not
      // removed by a second call without keep.
      now = now.add(const Duration(minutes: 5));
      final writes = alice.vault.writes;
      await alice.olm.markFileShown(bob.key, 'sparas', keep: true);
      await alice.olm.markFileShown(bob.key, 'sparas');
      await alice.olm.markFileShown(bob.key, 'finns inte');
      expect(alice.vault.writes, writes);
      expect((await alice.olm.files()).single.keptAt, isNot(now));
    });

    test('a sent file is not marked shown', () async {
      final (alice, bob) = await fresh();
      await alice.olm.encryptAll(bob.key, texts(1), file: newFile('f', 1));
      await alice.olm.markFileShown(bob.key, 'f');
      expect(await alice.olm.files(), hasLength(1));
    });
  });

  group('kept files follow the history', () {
    test('pruning removes the files kept before the time, clearing removes '
        'every kept file, and one that waits stays', () async {
      var now = DateTime.utc(2026, 12, 1, 13);
      final alice = await Person(null, () => now).start();
      final bob = await Person(null, () => now).start();
      await scan(alice, bob);
      await keep(alice, bob, 'gammal', 1);
      await alice.olm.markFileShown(bob.key, 'gammal', keep: true);
      final cutoff = now = now.add(const Duration(hours: 1));
      await keep(alice, bob, 'ny', 2);
      await alice.olm.markFileShown(bob.key, 'ny', keep: true);
      await keep(alice, bob, 'visas inte än', 3);
      await alice.olm.encryptAll(
        bob.key,
        texts(1),
        file: newFile('skickas', 4),
      );

      await alice.olm.pruneHistory(cutoff);
      expect((await alice.olm.files()).map((f) => f.id), [
        'ny',
        'visas inte än',
        'skickas',
      ]);
      expect(
        await alice.olm.fileBytes(bob.key, 'gammal', outgoing: false),
        isNull,
      );
      expect(entries(alice), hasLength(4));

      await alice.olm.clearHistory();
      alice.restart();
      expect((await alice.olm.files()).map((f) => f.id), [
        'visas inte än',
        'skickas',
      ]);
      expect(entries(alice), [...listed(alice), ...fileEntries(alice)]..sort());
      expect(await alice.olm.outbox(), hasLength(1));
    });

    test('pruning when no file is old enough writes nothing', () async {
      final (alice, bob) = await fresh();
      await keep(alice, bob, 'f', 1);
      await alice.olm.markFileShown(bob.key, 'f', keep: true);
      final writes = alice.vault.writes;
      await alice.olm.pruneHistory(DateTime.utc(2000));
      expect(alice.vault.writes, writes);
      expect(await alice.olm.files(), hasLength(1));
    });

    test('an entry that cannot be removed is under a spare name, and goes '
        'later', () async {
      final (alice, bob) = await fresh();
      await keep(alice, bob, 'f', 1);
      await alice.olm.markFileShown(bob.key, 'f', keep: true);
      alice.vault.failDeletes = true;
      await alice.olm.clearHistory();
      alice.vault.failDeletes = false;
      expect(await alice.olm.files(), isEmpty);
      expect(entries(alice), hasLength(1));
      expect(spare(alice), containsAll(entries(alice)));
      await keep(alice, bob, 'g', 2);
      expect(entries(alice), fileEntries(alice));
    });

    test("removing a contact removes its files, waiting or kept, and leaves "
        "the other contact's", () async {
      final (alice, bob) = await fresh();
      final carol = await Person().start();
      await scan(alice, carol);
      await keep(alice, bob, 'a', 1);
      await keep(alice, bob, 'b', 2);
      await alice.olm.markFileShown(bob.key, 'b', keep: true);
      await alice.olm.encryptAll(bob.key, texts(1), file: newFile('c', 3));
      await alice.olm.encryptAll(carol.key, texts(1), file: newFile('c', 4));
      await alice.olm.removeContact(bob.key);
      alice.restart();
      final left = (await alice.olm.files()).single;
      expect(left.peer, carol.key);
      expect(entries(alice), [...listed(alice), ...fileEntries(alice)]..sort());
      expect(entries(alice), hasLength(2));
    });
  });

  group('the entry of a file', () {
    test('is never taken for another file: two that have changed places '
        'are both unreadable', () async {
      final (alice, bob) = await fresh();
      await keep(alice, bob, 'a', 1);
      await keep(alice, bob, 'b', 2);
      final [x, y] = fileEntries(alice);
      final held = alice.vault.values[x]!;
      alice.vault.values[x] = alice.vault.values[y]!;
      alice.vault.values[y] = held;
      alice.restart();
      expect(await alice.olm.fileBytes(bob.key, 'a', outgoing: false), isNull);
      expect(await alice.olm.fileBytes(bob.key, 'b', outgoing: false), isNull);
    });

    test('of a sent file is not taken for a received one with the same '
        'ID', () async {
      final (alice, bob) = await fresh();
      await alice.olm.encryptAll(bob.key, texts(1), file: newFile('f', 1));
      final sent = fileEntries(alice).single;
      await keep(alice, bob, 'f', 2);
      final received = fileEntries(alice).firstWhere((n) => n != sent);
      alice.vault.values[received] = alice.vault.values[sent]!;
      alice.restart();
      expect(await alice.olm.fileBytes(bob.key, 'f', outgoing: false), isNull);
      expect(
        await alice.olm.fileBytes(bob.key, 'f', outgoing: true),
        picture(1),
      );
    });

    test('that is gone, damaged or something else gives no bytes; a locked '
        'phone is an error', () async {
      final (alice, bob) = await fresh();
      await keep(alice, bob, 'f', 1);
      final name = fileEntries(alice).single;
      final whole = alice.vault.values[name]!;
      Future<Uint8List?> read() =>
          alice.olm.fileBytes(bob.key, 'f', outgoing: false);

      alice.vault.unreadable.add(name);
      expect(await read(), isNull);
      alice.vault.unreadable.clear();

      alice.vault.locked.add(name);
      await expectLater(read(), throwsA(isA<CryptoException>()));
      alice.vault.locked.clear();

      for (final other in [
        Uint8List(0),
        Uint8List.fromList([1, 2, 3]),
        Uint8List.sublistView(whole, 0, 8),
        Uint8List.fromList(whole)..[4] = 2,
      ]) {
        alice.vault.values[name] = other;
        expect(await read(), isNull);
      }
      alice.vault.values[name] = whole;
      expect(await read(), picture(1));
      alice.vault.values.remove(name);
      expect(await read(), isNull);
    });

    test('the bytes given are a copy', () async {
      final (alice, bob) = await fresh();
      await keep(alice, bob, 'f', 1);
      final first = (await alice.olm.fileBytes(bob.key, 'f', outgoing: false))!;
      first[0] ^= 0xFF;
      expect(
        await alice.olm.fileBytes(bob.key, 'f', outgoing: false),
        picture(1),
      );
    });
  });

  test('markRead (0031): a sent file is read only once its pieces have '
      'gone, only for the contact it was sent to, and a received file '
      'never; what a received file asked is kept with it', () async {
    final alice = await Person().start();
    final bob = await Person().start();
    final carol = await Person().start();
    await scan(alice, bob);
    await scan(alice, carol);
    final sent = await alice.olm.encryptAll(
      bob.key,
      texts(2),
      file: newFile('f', 1),
    );
    Future<bool> read() async =>
        (await alice.olm.files()).singleWhere((f) => f.id == 'f').read;

    // Its pieces still wait in the outbox: it cannot have been read.
    await alice.olm.markRead(bob.key, files: ['f']);
    expect(await read(), isFalse);
    for (final piece in sent) {
      await alice.olm.markSent(piece.id, keep: true);
    }
    // Another contact, and another ID.
    await alice.olm.markRead(carol.key, files: ['f']);
    await alice.olm.markRead(bob.key, files: ['g']);
    expect(await read(), isFalse);

    await alice.olm.markRead(bob.key, files: ['f']);
    expect(await read(), isTrue);
    alice.restart();
    expect(await read(), isTrue);

    // A received file with the same ID is another file: never "read".
    await deliver(bob, alice, sent.first);
    expect(
      await bob.olm.keepFile(
        alice.key,
        id: 'f',
        kind: 'bild',
        sentAt: sentAt,
        bytes: picture(1),
        asksReceipt: true,
      ),
      isTrue,
    );
    await bob.olm.markFileShown(alice.key, 'f', keep: true);
    await bob.olm.markRead(alice.key, files: ['f']);
    bob.restart();
    final kept = (await bob.olm.files()).single;
    expect((kept.outgoing, kept.read, kept.asksReceipt), (false, false, true));
    expect(await keep(bob, alice, 'utan', 2), isTrue);
    expect(
      (await bob.olm.files()).singleWhere((f) => f.id == 'utan').asksReceipt,
      isFalse,
    );
  });
}
