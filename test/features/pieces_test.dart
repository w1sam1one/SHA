// 0017 (M1), (S1), (H2): a file as pieces, each an ordinary Olm message,
// and the checks when they are put together again. OGRANSKAT (0017).
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/profile/profile.dart';

import '../support/in_memory_vault.dart';

final sentAt = DateTime.utc(2026, 12, 1, 12, 30, 1, 2, 3);
final CryptoService crypto = ShaCryptoService(vault: InMemoryVault());

Future<Uint8List> sha256(List<int> data) => crypto.sha256(data);

Uint8List file(int length, [int seed = 1]) {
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
    hash: await sha256(bytes),
    newId: () => '$whole-${n++}',
  );
}

/// As the receiver reads it: encoded, padded, unpadded and decoded.
PiecePayload? sent(PiecePayload piece) =>
    PiecePayload.decode(OlmPadding.unpad(OlmPadding.pad(piece.encode())));

Future<Uint8List?> joined(Iterable<PiecePayload> pieces) async {
  final set = PieceSet();
  for (final p in pieces) {
    set.add(sent(p)!);
  }
  return set.whole(sha256);
}

/// The JSON of [piece] with [change] applied, as text.
String changed(PiecePayload piece, void Function(Map<String, Object?>) change) {
  final map = jsonDecode(piece.encode()) as Map<String, Object?>;
  change(map);
  return jsonEncode(map);
}

void main() {
  group('split', () {
    test('the limits are 48 000 bytes, 20 pieces and 960 000 bytes', () {
      expect(Pieces.pieceBytes, 48000);
      expect(Pieces.maxPieces, 20);
      expect(Pieces.maxBytes, 960000);
    });

    test('a file of 100 000 bytes is three pieces with ids of their own, '
        'and only the first has the size and the hash', () async {
      final bytes = file(100000);
      final pieces = await split(bytes);
      expect(pieces.map((p) => p.data.length), [48000, 48000, 4000]);
      expect(pieces.map((p) => p.index), [0, 1, 2]);
      expect(pieces.map((p) => p.count), [3, 3, 3]);
      expect(pieces.map((p) => p.id).toSet(), hasLength(3));
      expect(pieces.map((p) => p.whole).toSet(), {'w'});
      expect(pieces.map((p) => p.size), [100000, null, null]);
      expect(pieces[0].hash, hasLength(64));
      expect(pieces[1].hash, isNull);
      expect(pieces[2].hash, isNull);
    });

    test('the first piece is the JSON of 0017', () async {
      final bytes = file(50000);
      final first = (await split(bytes)).first;
      final hash = await sha256(bytes);
      expect(jsonDecode(first.encode()), {
        'v': 3,
        'id': 'w-0',
        't': sentAt.microsecondsSinceEpoch,
        'k': 'bild',
        'b': 'w',
        'i': 0,
        'n': 2,
        'd': base64.encode(bytes.sublist(0, 48000)),
        's': 50000,
        'h': [for (final b in hash) b.toRadixString(16).padLeft(2, '0')].join(),
      });
    });

    test('1 byte is one piece, and the largest file is 20', () async {
      expect(await split(file(1)), hasLength(1));
      expect(await split(file(48000)), hasLength(1));
      expect(await split(file(48001)), hasLength(2));
      expect(await split(file(Pieces.maxBytes)), hasLength(20));
    });

    test('an empty file, one byte too many and a short hash are refused', () {
      PiecePayload ignored(Uint8List bytes, List<int> hash) => Pieces.split(
        bytes: bytes,
        kind: PieceKind.image,
        wholeId: 'w',
        sentAt: sentAt,
        hash: hash,
        newId: () => 'x',
      ).first;
      final hash = List.filled(32, 0);
      expect(() => ignored(Uint8List(0), hash), throwsArgumentError);
      expect(
        () => ignored(Uint8List(Pieces.maxBytes + 1), hash),
        throwsArgumentError,
      );
      expect(() => ignored(file(10), List.filled(31, 0)), throwsArgumentError);
    });
  });

  group('encode', () {
    test('every piece, also a last one of 1 byte, fills the largest packet '
        'size (S1)', () async {
      for (final p in await split(file(48001))) {
        final text = p.encode();
        expect(utf8.encode(text).length, OlmPadding.maxBytes);
        expect(OlmPadding.pad(text), text, reason: 'nothing left to fill');
      }
    });

    test('a full piece with the longest ids still fits', () async {
      final bytes = file(Pieces.maxBytes);
      final piece = Pieces.split(
        bytes: bytes,
        kind: PieceKind.image,
        wholeId: 'b' * PiecePayload.maxWholeIdLength,
        sentAt: DateTime.utc(275760, 9, 13),
        hash: await sha256(bytes),
        newId: () => 'a' * 1000,
      ).first;
      expect(utf8.encode(piece.encode()).length, OlmPadding.maxBytes);
    });

    test('round-trips through the padding', () async {
      for (final p in await split(file(100000))) {
        final read = sent(p)!;
        expect(read.id, p.id);
        expect(read.sentAt, sentAt);
        expect(read.sentAt.isUtc, isTrue);
        expect(read.kind, PieceKind.image);
        expect(read.whole, 'w');
        expect(read.index, p.index);
        expect(read.count, 3);
        expect(read.data, p.data);
        expect(read.size, p.size);
        expect(read.hash, p.hash);
      }
    });

    test('a piece is no message and no profile, and a message is no piece', () {
      final piece = PiecePayload(
        id: 'x',
        sentAt: sentAt,
        kind: PieceKind.image,
        whole: 'w',
        index: 1,
        count: 2,
        data: file(10),
      ).encode();
      expect(MessagePayload.decode(piece), isNull);
      expect(ProfilePayload.decode(piece), isNull);
      final message = MessagePayload(id: 'x', sentAt: sentAt, text: 'hej');
      expect(PiecePayload.decode(message.encode()), isNull);
    });
  });

  group('decode refuses', () {
    late PiecePayload first;
    late PiecePayload middle;
    late PiecePayload last;

    setUp(() async {
      [first, middle, last] = await split(file(100000));
    });

    void refused(String name, String Function() json) {
      test(name, () => expect(PiecePayload.decode(json()), isNull));
    }

    test('but reads the three pieces as they are', () {
      expect(PiecePayload.decode(changed(first, (_) {})), isNotNull);
      expect(PiecePayload.decode(changed(middle, (_) {})), isNotNull);
      expect(PiecePayload.decode(changed(last, (_) {})), isNotNull);
    });

    refused('what is not JSON', () => 'hej');
    refused('a list', () => '[]');
    refused('another version', () => changed(first, (m) => m['v'] = 2));
    refused('no id', () => changed(first, (m) => m.remove('id')));
    refused('an empty id', () => changed(first, (m) => m['id'] = ''));
    refused('a version with decimals', () {
      return changed(
        first,
        (m) => m.remove('v'),
      ).replaceFirst('{', '{"v":3.0,');
    });
    refused('a piece that is also a message', () {
      return changed(last, (m) => m['m'] = 'hej');
    });
    refused('a piece that is also a profile', () {
      return changed(last, (m) => m['p'] = {'n': 'Sara', 'r': 1});
    });
    refused('a time as text', () => changed(first, (m) => m['t'] = '1'));
    refused(
      'a time DateTime cannot hold',
      () => changed(first, (m) => m['t'] = 8640000000000000001),
    );
    refused('an unknown kind', () => changed(first, (m) => m['k'] = 'film'));
    refused('no kind', () => changed(first, (m) => m.remove('k')));
    refused('an empty file id', () => changed(first, (m) => m['b'] = ''));
    refused(
      'a file id of 65 characters',
      () => changed(first, (m) => m['b'] = 'b' * 65),
    );
    refused('a number that is text', () => changed(last, (m) => m['i'] = '2'));
    refused('a negative number', () => changed(last, (m) => m['i'] = -1));
    refused(
      'a number outside the count',
      () => changed(last, (m) => m['i'] = 3),
    );
    refused('no pieces at all', () => changed(last, (m) => m['n'] = 0));
    refused('more than 20 pieces', () => changed(middle, (m) => m['n'] = 21));
    refused('no data', () => changed(last, (m) => m.remove('d')));
    refused('empty data', () => changed(last, (m) => m['d'] = ''));
    refused(
      'data that is not base64',
      () => changed(last, (m) => m['d'] = '*'),
    );
    refused(
      'data of more than 48 000 bytes',
      () => changed(last, (m) => m['d'] = base64.encode(file(48001))),
    );
    refused(
      'a piece before the last that is not full',
      () => changed(middle, (m) => m['d'] = base64.encode(file(47999))),
    );
    refused('a first piece without the size', () {
      return changed(first, (m) => m.remove('s'));
    });
    refused('a first piece without the hash', () {
      return changed(first, (m) => m.remove('h'));
    });
    refused(
      'a size above 960 000 bytes',
      () => changed(first, (m) => m['s'] = Pieces.maxBytes + 1),
    );
    refused('a size of zero', () => changed(first, (m) => m['s'] = 0));
    refused(
      'a size that is another number of pieces',
      () => changed(first, (m) => m['s'] = 96000),
    );
    refused(
      'a hash in capitals',
      () => changed(first, (m) => m['h'] = (m['h']! as String).toUpperCase()),
    );
    refused(
      'a hash of 63 digits',
      () => changed(first, (m) => m['h'] = 'a' * 63),
    );
    refused(
      'a size in a later piece',
      () => changed(last, (m) => m['s'] = 100000),
    );
    refused(
      'a hash in a later piece',
      () => changed(last, (m) => m['h'] = 'a' * 64),
    );

    test('a single piece whose data is not the size', () async {
      final only = (await split(file(100))).single;
      expect(PiecePayload.decode(changed(only, (m) => m['s'] = 101)), isNull);
    });
  });

  group('brokenWhole', () {
    late PiecePayload first;
    late PiecePayload last;

    setUp(() async {
      [first, _, last] = await split(file(100000));
    });

    test('names the file of a text that says it is a piece but breaks the '
        'rules', () {
      for (final json in [
        changed(last, (m) => m['n'] = 21),
        changed(last, (m) => m['i'] = 3),
        changed(last, (m) => m['d'] = '*'),
        changed(last, (m) => m['k'] = 'film'),
        changed(first, (m) => m.remove('h')),
        changed(first, (m) => m['s'] = 96000),
      ]) {
        expect(PiecePayload.decode(json), isNull);
        expect(PiecePayload.brokenWhole(json), 'w');
      }
    });

    test('is null for what is not a piece at all', () {
      final message = MessagePayload(id: 'x', sentAt: sentAt, text: 'hej');
      for (final json in [
        'hej',
        '[]',
        message.encode(),
        changed(last, (m) => m['v'] = 2),
        changed(last, (m) => m.remove('k')),
        changed(last, (m) => m.remove('i')),
        changed(last, (m) => m.remove('n')),
        changed(last, (m) => m.remove('b')),
        changed(last, (m) => m['b'] = ''),
        changed(last, (m) => m['b'] = 'b' * 65),
        changed(last, (m) => m['b'] = 7),
        changed(last, (m) => m['m'] = 'hej'),
        changed(last, (m) => m['p'] = {'n': 'Sara', 'r': 1}),
      ]) {
        expect(
          PiecePayload.brokenWhole(json),
          isNull,
          reason: json.length < 80 ? json : null,
        );
      }
    });
  });

  group('PieceSet', () {
    test('puts 20 pieces together in order, in reverse and shuffled', () async {
      final bytes = file(Pieces.maxBytes - 7);
      final pieces = await split(bytes);
      expect(pieces, hasLength(20));
      expect(await joined(pieces), bytes);
      expect(await joined(pieces.reversed), bytes);
      expect(await joined(pieces.toList()..shuffle(Random(3))), bytes);
    });

    test('is not complete while a piece is missing', () async {
      final pieces = await split(file(100000));
      for (final missing in [0, 1, 2]) {
        final set = PieceSet();
        for (final p in pieces) {
          if (p.index != missing) expect(set.add(p), PieceAdded.kept);
        }
        expect(set.length, 2);
        expect(set.complete, isFalse);
        expect(set.spoiled, isFalse);
        expect(await set.whole(sha256), isNull);
        expect(set.spoiled, isFalse, reason: 'missing is not wrong');
        expect(set.add(pieces[missing]), PieceAdded.kept);
        expect(set.complete, isTrue);
      }
    });

    test('the same piece twice changes nothing', () async {
      final bytes = file(100000);
      final pieces = await split(bytes);
      final set = PieceSet();
      expect(set.add(pieces[1]), PieceAdded.kept);
      expect(set.add(sent(pieces[1])!), PieceAdded.duplicate);
      expect(set.length, 1);
      expect(set.add(pieces[0]), PieceAdded.kept);
      expect(set.add(pieces[0]), PieceAdded.duplicate);
      expect(set.add(pieces[2]), PieceAdded.kept);
      expect(await set.whole(sha256), bytes);
    });

    Future<void> spoils(PiecePayload Function(List<PiecePayload>) wrong) async {
      final pieces = await split(file(100000));
      final set = PieceSet();
      expect(set.add(pieces[0]), PieceAdded.kept);
      expect(set.add(pieces[1]), PieceAdded.kept);
      expect(set.add(wrong(pieces)), PieceAdded.mismatch);
      expect(set.spoiled, isTrue);
      expect(set.complete, isFalse);
      expect(set.length, 0);
      expect(set.add(pieces[2]), PieceAdded.mismatch, reason: 'for good');
      expect(await set.whole(sha256), isNull);
    }

    PiecePayload copy(
      PiecePayload p, {
      String? whole,
      int? index,
      int? count,
      Uint8List? data,
      int? size,
      String? hash,
    }) => PiecePayload(
      id: p.id,
      sentAt: p.sentAt,
      kind: p.kind,
      whole: whole ?? p.whole,
      index: index ?? p.index,
      count: count ?? p.count,
      data: data ?? p.data,
      size: size ?? p.size,
      hash: hash ?? p.hash,
    );

    test('another count spoils the set', () {
      return spoils((p) => copy(p[2], count: 4));
    });

    test('another file id spoils the set', () {
      return spoils((p) => copy(p[2], whole: 'other'));
    });

    test('a number outside the count spoils the set', () {
      return spoils((p) => copy(p[2], index: 3));
    });

    test('the same number with other data spoils the set', () {
      return spoils((p) => copy(p[1], data: file(48000, 9)));
    });

    test('the same first piece with another hash spoils the set', () {
      return spoils((p) => copy(p[0], hash: 'a' * 64));
    });

    test('a wrong hash gives no file and spoils the set', () async {
      final pieces = await split(file(100000));
      final set = PieceSet()
        ..add(copy(pieces[0], hash: 'a' * 64))
        ..add(pieces[1])
        ..add(pieces[2]);
      expect(set.complete, isTrue);
      expect(await set.whole(sha256), isNull);
      expect(set.spoiled, isTrue);
    });

    test('a piece that does not fit while the file is checked gives no '
        'file', () async {
      final pieces = await split(file(100000));
      final set = PieceSet()
        ..add(pieces[0])
        ..add(pieces[1])
        ..add(pieces[2]);
      final whole = set.whole(sha256);
      expect(
        set.add(copy(pieces[1], data: file(48000, 9))),
        PieceAdded.mismatch,
      );
      expect(await whole, isNull);
    });

    test('the file is a copy, also of a single piece', () async {
      final only = (await split(file(100))).single;
      final set = PieceSet()..add(only);
      final whole = (await set.whole(sha256))!;
      whole[0] ^= 0xff;
      expect(await set.whole(sha256), isNot(whole));
    });

    test(
      'pieces of two files with the same id and count give no file',
      () async {
        final one = await split(file(100000, 1));
        final two = await split(file(100000, 2));
        final set = PieceSet()
          ..add(one[0])
          ..add(two[1])
          ..add(one[2]);
        expect(await set.whole(sha256), isNull);
        expect(set.spoiled, isTrue);
      },
    );

    test('a last piece that is too short for the size gives no file', () async {
      final pieces = await split(file(100000));
      final set = PieceSet()
        ..add(pieces[0])
        ..add(pieces[1])
        ..add(copy(pieces[2], data: file(3999)));
      expect(set.complete, isTrue);
      expect(await set.whole(sha256), isNull);
      expect(set.spoiled, isTrue);
    });
  });
}
