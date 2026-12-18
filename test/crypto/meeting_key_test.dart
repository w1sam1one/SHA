// The key from the meeting (0029, F33). OGRANSKAT (0029).
//
// Every expected value was computed on the side with Python: `hashlib` and
// `hmac`, an HKDF written from RFC 5869 and checked against its test case
// A.3, and the same HKDF in the `cryptography` package. The formulas are
// the ones in docs/decisions/0029-motets-nyckel-som-den-byggs.md:
//
//     R        = SHA-256("SHA/v4/reply" || C)[0..8)
//     block(X) = I || O || SHA-256("SHA/v4/secret-check" || S)
//     digits   = 20 digits of SHA-256("SHA/v4/verification-code" ||
//                low block || high block)
//     T        = SHA-256("SHA/v4/meeting" || C_low || C_high)
//     key      = HKDF-SHA256(S_low || S_high, salt = empty,
//                "SHA/v4/" || purpose || "/" || direction || T, 32)
//     mailbox  = HMAC-SHA256(mailbox key, "SHA/v4/mailbox" ||
//                day as 8 bytes big-endian)[0..16)
//
// A change to a label, an order, a length or the truncation is caught here.
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/meeting_key.dart';

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

List<int> _run(int from) => [for (var i = 0; i < 32; i++) from + i];

// Code A: I = 00..1f, O = 20..3f, S = 40..5f. Code B: I = a0..bf,
// O = c0..df, S = 80..9f. A has the low block.
MeetingCode _a() => MeetingCode(
  identityKey: _run(0x00),
  oneTimeKey: _run(0x20),
  secret: _run(0x40),
);
MeetingCode _b() => MeetingCode(
  identityKey: _run(0xa0),
  oneTimeKey: _run(0xc0),
  secret: _run(0x80),
);

const _day = 20440;

Future<String> _key(SecretKey key) async => _toHex(await key.extractBytes());

void main() {
  final meeting = MeetingKey();

  test('HKDF-SHA256 with an empty salt is RFC 5869 test case A.3', () async {
    final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 42).deriveKey(
      secretKey: SecretKey(List.filled(22, 0x0b)),
      nonce: const <int>[],
      info: const <int>[],
    );
    expect(
      _toHex(await key.extractBytes()),
      '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d'
      '9d201395faa4b61a96c8',
    );
  });

  test('a code is I, O and S, 96 bytes', () {
    final code = MeetingCode.fromBytes(_a().bytes);
    expect(code.bytes, hasLength(96));
    expect(code.identityKey, _run(0x00));
    expect(code.oneTimeKey, _run(0x20));
    expect(code.secret, _run(0x40));
    expect(
      () => MeetingCode.fromBytes(Uint8List(95)),
      throwsA(isA<CryptoException>()),
    );
    expect(
      () => MeetingCode(
        identityKey: _run(0),
        oneTimeKey: _run(0),
        secret: List.filled(31, 1),
      ),
      throwsA(isA<CryptoException>()),
    );
  });

  test('the reply mark, fixed vectors', () async {
    expect(_toHex(await meeting.replyMark(_a())), 'a8ee76e66c1a05af');
    expect(_toHex(await meeting.replyMark(_b())), 'a5e3eb3bb3b321a9');
  });

  test('the reply mark covers the secret and the one-time key', () async {
    final mark = _toHex(await meeting.replyMark(_a()));
    final otherSecret = MeetingCode(
      identityKey: _run(0x00),
      oneTimeKey: _run(0x20),
      secret: _run(0x41),
    );
    final otherOneTime = MeetingCode(
      identityKey: _run(0x00),
      oneTimeKey: _run(0x21),
      secret: _run(0x40),
    );
    expect(_toHex(await meeting.replyMark(otherSecret)), isNot(mark));
    expect(_toHex(await meeting.replyMark(otherOneTime)), isNot(mark));
  });

  test('the digits, fixed vector, the same on both phones', () async {
    expect(await meeting.verificationCode(_a(), _b()), '38147197892074498949');
    expect(await meeting.verificationCode(_b(), _a()), '38147197892074498949');
  });

  test('the digits change with any part of either code', () async {
    final digits = await meeting.verificationCode(_a(), _b());
    for (final changed in [
      MeetingCode(
        identityKey: _run(0xa1),
        oneTimeKey: _run(0xc0),
        secret: _run(0x80),
      ),
      MeetingCode(
        identityKey: _run(0xa0),
        oneTimeKey: _run(0xc1),
        secret: _run(0x80),
      ),
      MeetingCode(
        identityKey: _run(0xa0),
        oneTimeKey: _run(0xc0),
        secret: _run(0x81),
      ),
    ]) {
      expect(await meeting.verificationCode(_a(), changed), isNot(digits));
      expect(await meeting.verificationCode(changed, _a()), isNot(digits));
    }
  });

  test('T, ikm and the side, fixed vectors', () async {
    final a = await meeting.combine(_a(), _b());
    final b = await meeting.combine(_b(), _a());
    const t =
        '5215219a2d4560697bd092b8cb610c54c8f21cb50a7be03b65be461e9f7319d1';
    expect(_toHex(a.transcript), t);
    expect(_toHex(b.transcript), t);
    expect(a.ikm, [..._run(0x40), ..._run(0x80)]);
    expect(b.ikm, a.ikm);
    expect(a.ownIsLow, isTrue);
    expect(b.ownIsLow, isFalse);
  });

  test('the four keys, fixed vectors, mirrored on the two phones', () async {
    const outerL2H =
        '80d2c2d2e9e99ff090907ac74c833f366984510081df1b5719c642d28d9e468e';
    const outerH2L =
        'c9a98d414800faab71836a486d1b8030feddd9f17704c8af3f931356249c008f';
    const mailboxL2H =
        '2f8ec1f495c02a0913df6272a4675793b6bbda926dc3bf7da73012c718e7d537';
    const mailboxH2L =
        'a99079af5815b3c2fdb74518bc49e515f491fd9099bee4a29ff95e43bfbc81c8';
    final a = await meeting.keys(await meeting.combine(_a(), _b()));
    final b = await meeting.keys(await meeting.combine(_b(), _a()));
    expect(await _key(a.sendKey), outerL2H);
    expect(await _key(a.receiveKey), outerH2L);
    expect(await _key(a.sendMailboxKey), mailboxL2H);
    expect(await _key(a.receiveMailboxKey), mailboxH2L);
    expect(await _key(b.sendKey), outerH2L);
    expect(await _key(b.receiveKey), outerL2H);
    expect(await _key(b.sendMailboxKey), mailboxH2L);
    expect(await _key(b.receiveMailboxKey), mailboxL2H);
  });

  test('the mailbox ID, fixed vectors', () async {
    final a = await meeting.keys(await meeting.combine(_a(), _b()));
    expect(
      _toHex(await meeting.mailboxId(a.sendMailboxKey, _day)),
      '91dbdbab1bdf426e599cd3cb1b9679f0',
    );
    expect(
      _toHex(await meeting.mailboxId(a.receiveMailboxKey, _day)),
      '864385c0445af8135623b13181044df3',
    );
    expect(
      _toHex(await meeting.mailboxId(a.sendMailboxKey, _day + 1)),
      isNot('91dbdbab1bdf426e599cd3cb1b9679f0'),
    );
    await expectLater(
      meeting.mailboxId(a.sendMailboxKey, -1),
      throwsA(isA<CryptoException>()),
    );
  });

  test('another code on either side gives other keys', () async {
    final keys = await meeting.keys(await meeting.combine(_a(), _b()));
    // The same secrets, another one-time key: T differs, so every key does.
    final otherOneTime = MeetingCode(
      identityKey: _run(0xa0),
      oneTimeKey: _run(0xc1),
      secret: _run(0x80),
    );
    final other = await meeting.keys(await meeting.combine(_a(), otherOneTime));
    expect(await _key(other.sendKey), isNot(await _key(keys.sendKey)));
    expect(
      await _key(other.sendMailboxKey),
      isNot(await _key(keys.sendMailboxKey)),
    );
  });

  test('a code with the own identity key is refused', () async {
    final same = MeetingCode(
      identityKey: _run(0x00),
      oneTimeKey: _run(0x77),
      secret: _run(0x99),
    );
    await expectLater(
      meeting.combine(_a(), same),
      throwsA(isA<CryptoException>()),
    );
    await expectLater(
      meeting.verificationCode(_a(), same),
      throwsA(isA<CryptoException>()),
    );
  });

  test('the packet from the side opens with the receive key', () async {
    // AES-256-GCM from Python's `cryptography`: key outer-key L2H, nonce
    // 00..0b, associated data 04 || mailbox, clear text 01 || "olm message".
    final packet = _hex(
      '0491dbdbab1bdf426e599cd3cb1b9679f0000102030405060708090a0b'
      'cff4479168b9456c4145cf922480ccd7d3d3997bd97b2620fe0f8387',
    );
    final b = await meeting.keys(await meeting.combine(_b(), _a()));
    final mailbox = await meeting.mailboxId(b.receiveMailboxKey, _day);
    final clear = await PacketV4().open(b.receiveKey, mailbox, packet);
    expect(clear, [1, ...'olm message'.codeUnits]);
  });
}
