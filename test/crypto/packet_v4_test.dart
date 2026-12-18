// Packet version 4, the outer lock (0029, F33). OGRANSKAT (0029).
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/aes_gcm.dart';

final _key = SecretKey(List.generate(32, (i) => i));
final _otherKey = SecretKey(List.generate(32, (i) => i + 1));
final _mailbox = Uint8List.fromList(List.generate(16, (i) => 0xa0 + i));
final _otherMailbox = Uint8List.fromList(List.generate(16, (i) => 0xb0 + i));
final _olm = Uint8List.fromList([0, 9, 8, 7, 6, 5]);

Matcher get _corrupt => throwsA(
  isA<CryptoException>().having((e) => e.kind, 'kind', CryptoErrorKind.corrupt),
);

void main() {
  final v4 = PacketV4();

  test('the layout: version, mailbox ID, nonce, ciphertext, tag', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    expect(packet[0], 4);
    expect(packet.sublist(1, 17), _mailbox);
    expect(packet.length, 17 + 12 + _olm.length + 16);
    expect(PacketV4.mailboxIdOf(packet), _mailbox);
    expect(await v4.open(_key, _mailbox, packet), _olm);
  });

  test('the Olm packet is not readable in the packet', () async {
    final olm = Uint8List.fromList([1, ...List.filled(64, 0x5a)]);
    final packet = await v4.seal(_key, _mailbox, olm);
    final body = packet.sublist(17);
    var run = 0;
    var longest = 0;
    for (final b in body) {
      run = b == 0x5a ? run + 1 : 0;
      if (run > longest) longest = run;
    }
    expect(longest, lessThan(8));
  });

  test('every sending has a new nonce around the same Olm packet', () async {
    final first = await v4.seal(_key, _mailbox, _olm);
    final second = await v4.seal(_key, _otherMailbox, _olm);
    expect(first.sublist(17, 29), isNot(second.sublist(17, 29)));
    expect(await v4.open(_key, _mailbox, first), _olm);
    expect(await v4.open(_key, _otherMailbox, second), _olm);
  });

  test('another key does not open it', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    await expectLater(v4.open(_otherKey, _mailbox, packet), _corrupt);
  });

  test('a packet fetched from another mailbox is refused', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    await expectLater(v4.open(_key, _otherMailbox, packet), _corrupt);
  });

  test('the mailbox ID is bound by the lock', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    final moved = Uint8List.fromList(packet)..setRange(1, 17, _otherMailbox);
    await expectLater(v4.open(_key, _otherMailbox, moved), _corrupt);
  });

  test('any changed byte is refused', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    for (var i = 17; i < packet.length; i++) {
      final changed = Uint8List.fromList(packet)..[i] ^= 1;
      await expectLater(v4.open(_key, _mailbox, changed), _corrupt);
    }
  });

  test('version 3 and other versions are refused', () async {
    final packet = await v4.seal(_key, _mailbox, _olm);
    for (final version in [0, 2, 3, 5]) {
      final changed = Uint8List.fromList(packet)..[0] = version;
      await expectLater(v4.open(_key, _mailbox, changed), _corrupt);
      expect(() => PacketV4.mailboxIdOf(changed), _corrupt);
    }
  });

  test('an unknown Olm type is refused, also inside the lock', () async {
    expect(
      () => v4.seal(_key, _mailbox, Uint8List.fromList([2, 1, 2])),
      throwsA(isA<CryptoException>()),
    );
    // Locked by hand with the right key, since seal refuses it.
    final header = Uint8List.fromList([4, ..._mailbox]);
    final locked = await Aes256Gcm().encrypt(_key, [
      2,
      1,
      2,
    ], associatedData: header);
    await expectLater(
      v4.open(_key, _mailbox, Uint8List.fromList([...header, ...locked])),
      _corrupt,
    );
  });

  test('sizes: too short, and the largest packet', () async {
    await expectLater(v4.open(_key, _mailbox, Uint8List(46)), _corrupt);
    expect(PacketV4.maxPacketSize, PacketV3.maxPacketSize + 28);
    // The largest Olm packet version 3 carries: 65 712 minus 17.
    final largest = Uint8List(PacketV3.maxPacketSize - 17);
    final packet = await v4.seal(_key, _mailbox, largest);
    expect(packet.length, PacketV4.maxPacketSize);
    expect(await v4.open(_key, _mailbox, packet), largest);
    expect(
      () => v4.seal(_key, _mailbox, Uint8List(largest.length + 1)),
      throwsA(isA<CryptoException>()),
    );
    await expectLater(
      v4.open(_key, _mailbox, Uint8List(PacketV4.maxPacketSize + 1)..[0] = 4),
      _corrupt,
    );
  });

  test('a bad mailbox ID is refused', () async {
    expect(
      () => v4.seal(_key, Uint8List(15), _olm),
      throwsA(isA<CryptoException>()),
    );
    final packet = await v4.seal(_key, _mailbox, _olm);
    for (final length in [15, 17]) {
      await expectLater(
        v4.open(_key, Uint8List(length), packet),
        throwsA(
          isA<CryptoException>().having(
            (e) => e.kind,
            'kind',
            CryptoErrorKind.invalidInput,
          ),
        ),
      );
    }
  });

  test('the size limits, without the lock behind them', () async {
    // mailboxIdOf has only the size and version checks.
    final smallest = Uint8List(17 + 28 + 2)..[0] = 4;
    expect(PacketV4.mailboxIdOf(smallest), Uint8List(16));
    expect(
      () => PacketV4.mailboxIdOf(Uint8List(17 + 28 + 1)..[0] = 4),
      _corrupt,
    );
    final largest = Uint8List(PacketV4.maxPacketSize)..[0] = 4;
    expect(PacketV4.mailboxIdOf(largest), Uint8List(16));
    expect(
      () =>
          PacketV4.mailboxIdOf(Uint8List(PacketV4.maxPacketSize + 1)..[0] = 4),
      _corrupt,
    );
  });

  test('an Olm packet of one byte is refused, also inside the lock', () async {
    expect(
      () => v4.seal(_key, _mailbox, Uint8List.fromList([1])),
      throwsA(isA<CryptoException>()),
    );
    // Two bytes are the least: locked by hand, one byte is too short to be
    // a packet at all.
    final header = Uint8List.fromList([4, ..._mailbox]);
    final locked = await Aes256Gcm().encrypt(_key, [1], associatedData: header);
    await expectLater(
      v4.open(_key, _mailbox, Uint8List.fromList([...header, ...locked])),
      _corrupt,
    );
    expect(
      await v4.open(
        _key,
        _mailbox,
        await v4.seal(_key, _mailbox, Uint8List.fromList([1, 7])),
      ),
      [1, 7],
    );
  });
}
