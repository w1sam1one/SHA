// F26a part 3 in docs/ROADMAP.md, 0017 "Mottagaren" 3, 6 and 7: pieces
// wait in the inbox until their file is whole, spoiled or 72 hours old.
// OGRANSKAT (0017).
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/transport/incoming_pieces.dart';

import '../support/in_memory_vault.dart';

final CryptoService crypto = ShaCryptoService(vault: InMemoryVault());
final sentAt = DateTime.utc(2026, 12, 1, 12);

Uint8List fileOf(int length, [int seed = 1]) {
  final random = Random(seed);
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

Future<List<PiecePayload>> split(Uint8List bytes, {String whole = 'w'}) async {
  var n = 0;
  return Pieces.split(
    bytes: bytes,
    kind: PieceKind.image,
    wholeId: whole,
    sentAt: sentAt,
    hash: await crypto.sha256(bytes),
    newId: () => '$whole-${n++}',
  );
}

/// What happened, in order: `shown <inbox id>` and `file <outcome> <id>`.
final class Bench {
  final List<String> events = [];
  final List<ReceivedFile> files = [];
  DateTime now = DateTime.utc(2026, 12, 1, 12);
  bool failShown = false;
  bool failFile = false;

  late final IncomingPieces pieces = IncomingPieces(
    sha256: crypto.sha256,
    markShown: (id) async {
      if (failShown) throw const CryptoException('no');
      events.add('shown $id');
    },
    onFile: (file) async {
      if (failFile) throw const CryptoException('no');
      files.add(file);
      events.add('file ${file.outcome.name} ${file.wholeId}');
    },
    now: () => now,
    onChange: () {
      changes.add(Map.of(pieces.waitingByContact));
      if (failChange) throw StateError('gone');
    },
  );

  /// [IncomingPieces.waitingByContact] after each piece of work.
  final List<Map<String, int>> changes = [];
  bool failChange = false;

  Future<bool> take(String inboxId, String text, {String from = 'c'}) =>
      pieces.add(
        from,
        OlmIncoming(
          id: inboxId,
          peer: Uint8List(32),
          text: text,
          receivedAt: now,
        ),
      );
}

String changed(PiecePayload piece, void Function(Map<String, Object?>) change) {
  final map = jsonDecode(piece.encode()) as Map<String, Object?>;
  change(map);
  return jsonEncode(map);
}

void main() {
  test('how many files are on their way in, per contact, is told after '
      'each change (F26b part 3)', () async {
    final bench = Bench();
    final [a, b, _] = await split(fileOf(100000));
    final [c, _] = await split(fileOf(60000, 2), whole: 'v');
    final [d, e] = await split(fileOf(60000, 3), whole: 'u');
    expect(bench.pieces.waitingByContact, isEmpty);
    await bench.take('1', a.encode());
    expect(bench.changes.last, {'c': 1});
    await bench.take('2', c.encode());
    await bench.take('3', d.encode(), from: 'd');
    expect(bench.changes.last, {'c': 2, 'd': 1});
    await bench.take('4', b.encode());
    expect(bench.changes.last, {'c': 2, 'd': 1});
    // Whole: it no longer waits.
    await bench.take('5', e.encode(), from: 'd');
    expect(bench.changes.last, {'c': 2});
    // A listener that is gone stops nothing.
    bench.failChange = true;
    bench.now = bench.now.add(IncomingPieces.keep);
    await bench.pieces.expire();
    expect(bench.pieces.waitingByContact, isEmpty);
    expect(bench.changes.last, isEmpty);
    await bench.pieces.forget('c');
  });

  test('a message is not taken', () async {
    final bench = Bench();
    final message = MessagePayload(id: 'x', sentAt: sentAt, text: 'hej');
    expect(await bench.take('a', message.encode()), isFalse);
    expect(await bench.take('b', 'hej'), isFalse);
    expect(bench.events, isEmpty);
    expect(bench.pieces.waiting, 0);
  });

  test('the pieces wait, in any order, and the whole file is handed over '
      'before they leave the inbox', () async {
    final bench = Bench();
    final bytes = fileOf(100000);
    final [a, b, c] = await split(bytes);
    expect(await bench.take('3', c.encode()), isTrue);
    expect(await bench.take('1', a.encode()), isTrue);
    expect(bench.events, isEmpty);
    expect(bench.pieces.waiting, 1);
    expect(await bench.take('2', b.encode()), isTrue);
    expect(bench.events, ['file whole w', 'shown 3', 'shown 1', 'shown 2']);
    final file = bench.files.single;
    expect(file.bytes, bytes);
    expect(file.contactId, 'c');
    expect(file.kind, PieceKind.image);
    expect(file.sentAt, sentAt);
    expect(bench.pieces.waiting, 0);
  });

  test('the same inbox entry given again changes nothing', () async {
    final bench = Bench();
    final [a, b, c] = await split(fileOf(100000));
    await bench.take('1', a.encode());
    await bench.take('1', a.encode());
    await bench.take('2', b.encode());
    await bench.take('2', b.encode());
    expect(bench.events, isEmpty);
    await bench.take('3', c.encode());
    expect(bench.files.single.outcome, FileOutcome.whole);
  });

  test('the same piece in another inbox entry is taken off at once', () async {
    final bench = Bench();
    final [a, _, _] = await split(fileOf(100000));
    await bench.take('1', a.encode());
    await bench.take('1b', a.encode());
    expect(bench.events, ['shown 1b']);
    expect(bench.pieces.waiting, 1);
  });

  test('a piece that does not fit spoils the file: every piece goes, and '
      'those that come later too', () async {
    final bench = Bench();
    final [a, b, c] = await split(fileOf(100000, 1));
    final other = await split(fileOf(100000, 2));
    await bench.take('1', a.encode());
    await bench.take('2', b.encode());
    await bench.take('x', other[1].encode());
    expect(bench.events, ['file spoiled w', 'shown 1', 'shown 2', 'shown x']);
    expect(bench.files.single.bytes, isNull);
    await bench.take('3', c.encode());
    expect(bench.events.last, 'shown 3');
    expect(bench.files, hasLength(1));
    expect(bench.pieces.waiting, 0);
  });

  test('a piece that breaks the rules spoils its file (0017, "Mottagaren" '
      '7)', () async {
    final bench = Bench();
    final [a, _, c] = await split(fileOf(100000));
    await bench.take('1', a.encode());
    expect(await bench.take('3', changed(c, (m) => m['i'] = 3)), isTrue);
    expect(bench.events, ['file spoiled w', 'shown 1', 'shown 3']);
  });

  test('a piece that breaks the rules with no other piece here: the file '
      'is spoiled with nothing known about it', () async {
    final bench = Bench();
    final [_, _, c] = await split(fileOf(100000));
    expect(await bench.take('3', changed(c, (m) => m['n'] = 21)), isTrue);
    expect(bench.events, ['file spoiled w', 'shown 3']);
    expect(bench.files.single.kind, isNull);
    expect(bench.files.single.sentAt, isNull);
  });

  test('a file whose sum is wrong is spoiled', () async {
    final bench = Bench();
    final [a, b, c] = await split(fileOf(100000));
    await bench.take('1', changed(a, (m) => m['h'] = 'a' * 64));
    await bench.take('2', b.encode());
    await bench.take('3', c.encode());
    expect(bench.events, ['file spoiled w', 'shown 1', 'shown 2', 'shown 3']);
  });

  test('the same file id from two contacts is two files', () async {
    final bench = Bench();
    final one = await split(fileOf(60000, 1));
    final two = await split(fileOf(60000, 2));
    await bench.take('1', one[0].encode(), from: 'c');
    await bench.take('2', two[1].encode(), from: 'd');
    expect(bench.events, isEmpty);
    expect(bench.pieces.waiting, 2);
    await bench.take('3', one[1].encode(), from: 'c');
    expect(bench.files.single.contactId, 'c');
    expect(bench.files.single.outcome, FileOutcome.whole);
  });

  test('72 hours from the first piece: not a minute before, and then '
      'what came goes', () async {
    final bench = Bench();
    final [a, b, _] = await split(fileOf(100000));
    await bench.take('1', a.encode());
    bench.now = bench.now.add(const Duration(hours: 48));
    await bench.take('2', b.encode());
    bench.now = bench.now.add(const Duration(hours: 23, minutes: 59));
    await bench.pieces.expire();
    expect(bench.events, isEmpty);
    bench.now = bench.now.add(const Duration(minutes: 1));
    await bench.pieces.expire();
    expect(bench.events, ['file expired w', 'shown 1', 'shown 2']);
    expect(bench.files.single.kind, PieceKind.image);
    expect(bench.pieces.waiting, 0);
    await bench.pieces.expire();
    expect(bench.files, hasLength(1));
  });

  test(
    'the time counts from the oldest piece, whichever is given first',
    () async {
      final bench = Bench();
      final [a, b, _] = await split(fileOf(100000));
      final start = bench.now;
      bench.now = start.add(const Duration(hours: 10));
      await bench.take('2', b.encode());
      bench.now = start;
      await bench.take('1', a.encode());
      bench.now = start.add(const Duration(hours: 72));
      await bench.pieces.expire();
      expect(bench.files.single.outcome, FileOutcome.expired);
    },
  );

  test('a piece that cannot be taken off the inbox: the error is passed '
      'on, and the piece goes when it is given again', () async {
    final bench = Bench();
    final [a, b, c] = await split(fileOf(100000));
    await bench.take('1', a.encode());
    await bench.take('2', b.encode());
    bench.failShown = true;
    await expectLater(
      bench.take('3', c.encode()),
      throwsA(isA<CryptoException>()),
    );
    expect(bench.events, ['file whole w']);
    bench.failShown = false;
    for (final (id, piece) in [('1', a), ('2', b), ('3', c)]) {
      await bench.take(id, piece.encode());
    }
    expect(bench.events, ['file whole w', 'shown 1', 'shown 2', 'shown 3']);
    expect(bench.files, hasLength(1), reason: 'not handed over twice');
  });

  test('a whole file that cannot be handed over is not lost: its pieces '
      'stay, and it is handed over when the inbox is read again', () async {
    final bench = Bench();
    final bytes = fileOf(100000);
    final [a, b, c] = await split(bytes);
    await bench.take('1', a.encode());
    await bench.take('2', b.encode());
    bench.failFile = true;
    expect(await bench.take('3', c.encode()), isTrue);
    expect(bench.events, isEmpty, reason: 'no piece left the inbox');
    // Still failing when the inbox is read again: still nothing lost.
    for (final (id, piece) in [('1', a), ('2', b), ('3', c)]) {
      await bench.take(id, piece.encode());
    }
    expect(bench.events, isEmpty);
    bench.failFile = false;
    for (final (id, piece) in [('1', a), ('2', b), ('3', c)]) {
      await bench.take(id, piece.encode());
    }
    expect(bench.events, ['file whole w', 'shown 1', 'shown 2', 'shown 3']);
    expect(bench.files.single.bytes, bytes);
  });

  test(
    'a file that is thrown away goes even if nobody could be told',
    () async {
      final bench = Bench();
      final [a, _, c] = await split(fileOf(100000));
      await bench.take('1', a.encode());
      bench.failFile = true;
      await bench.take('3', changed(c, (m) => m['i'] = 3));
      expect(bench.events, ['shown 1', 'shown 3']);
    },
  );

  test('forget drops what waits from a contact, and forgetEntries the '
      'files with a piece that was taken off the inbox', () async {
    final bench = Bench();
    final one = await split(fileOf(60000, 1));
    final other = await split(fileOf(60000, 2), whole: 'v');
    await bench.take('1', one[0].encode(), from: 'c');
    await bench.take('2', one[0].encode(), from: 'd');
    await bench.take('3', other[0].encode(), from: 'd');
    await bench.pieces.forget('c');
    expect(bench.pieces.waiting, 2);
    await bench.pieces.forgetEntries({'2', 'unknown'});
    expect(bench.pieces.waiting, 1);
    expect(bench.events, isEmpty);
    // The file that was forgotten does not become whole from memory.
    await bench.take('4', one[1].encode(), from: 'd');
    expect(bench.files, isEmpty);
    expect(bench.pieces.waiting, 2);
  });
}
