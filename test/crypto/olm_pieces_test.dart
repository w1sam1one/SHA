// 0017 (M1) and (S1), with real Olm messages: the size of a piece on the
// wire, and how far out of order pieces may come. Needs the native library
// (tool/build_native_host.sh). OGRANSKAT (0017).
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/pieces.dart';

import 'olm_service_cases.dart';

final Uint8List mailbox = Uint8List.fromList(List.generate(16, (i) => i));

Uint8List file(int length) {
  final random = Random(7);
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

Future<List<PiecePayload>> split(Person from, Uint8List bytes) async {
  var n = 0;
  return Pieces.split(
    bytes: bytes,
    kind: PieceKind.image,
    wholeId: 'whole',
    sentAt: DateTime.utc(2026, 12, 1),
    hash: await from.service.sha256(bytes),
    newId: () => 'piece-${n++}',
  );
}

void main() {
  test('every piece of the largest file, and a last piece of 1 byte, is a '
      'packet of 65 603 bytes that the relay takes', () async {
    final (alice, bob) = await established();
    for (final bytes in [file(Pieces.maxBytes), file(Pieces.pieceBytes + 1)]) {
      for (final piece in await split(alice, bytes)) {
        final out = await alice.olm.encrypt(bob.key, piece.encode());
        expect(out.packet[0], 1);
        final packet = PacketV3.wrap(mailbox, out.packet);
        expect(packet.length, 65603, reason: 'piece ${piece.index}');
        expect(packet.length, lessThanOrEqualTo(PacketV3.maxPacketSize));
      }
    }
  });

  test('before the first answer (type 0) a piece is still within the '
      'largest packet', () async {
    final alice = await Person().start();
    final bob = await Person().start();
    await scan(alice, bob);
    final piece = (await split(alice, file(Pieces.maxBytes))).first;
    final out = await alice.olm.encrypt(bob.key, piece.encode());
    expect(out.packet[0], 0);
    final packet = PacketV3.wrap(mailbox, out.packet);
    expect(packet.length, 65710);
    expect(packet.length, lessThanOrEqualTo(PacketV3.maxPacketSize));
  });

  test('20 pieces read in reverse order give the whole file', () async {
    final (alice, bob) = await established();
    final bytes = file(Pieces.maxBytes);
    final sent = [
      for (final piece in await split(alice, bytes))
        await alice.olm.encrypt(bob.key, piece.encode()),
    ];
    expect(sent, hasLength(Pieces.maxPieces));
    final set = PieceSet();
    for (final out in sent.reversed) {
      final text = await deliver(bob, alice, out);
      expect(text, isNotNull);
      expect(set.add(PiecePayload.decode(text!)!), PieceAdded.kept);
    }
    expect(await set.whole(bob.service.sha256), bytes);
  });

  // The limit behind (M1) and against (M3): Olm keeps 40 skipped keys.
  test('41 messages in reverse order can all be read', () async {
    final (alice, bob) = await established();
    final sent = [
      for (var i = 0; i < 41; i++) await alice.olm.encrypt(bob.key, 'm$i'),
    ];
    for (final (i, out) in sent.indexed.toList().reversed) {
      expect(await deliver(bob, alice, out), 'm$i');
    }
  });

  test('of 42 messages in reverse order the first is lost', () async {
    final (alice, bob) = await established();
    final sent = [
      for (var i = 0; i < 42; i++) await alice.olm.encrypt(bob.key, 'm$i'),
    ];
    for (final (i, out) in sent.indexed.toList().reversed) {
      if (i == 0) {
        final late = await bob.olm.receive(alice.key, out.packet);
        expect(late.failure, OlmReceiveFailure.tooLate);
      } else {
        expect(await deliver(bob, alice, out), 'm$i');
      }
    }
  });
}
