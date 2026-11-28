// 0004 §11.3 asks for a fixed test vector for the verification code. The
// code is 20 digits from a SHA-256 digest: four groups of five digits, each
// from 5 bytes modulo 100 000 (OGRANSKAT (0004 §1)). The vector below was
// computed from the digest of "abc" with the function as it is, and with
// Python's hashlib on the side (helhetsgranskningen 2026-11, a-1), so a
// change to the function or to the byte order is caught. The same digits
// are also computed in ShaCryptoService.verificationCode, from the X25519
// keys; that copy takes its own keys and has no fixed vector yet
// (docs/granskning/testat.md).
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/src/sha_olm_service.dart';

void main() {
  test('the 20 digits of SHA-256("abc") are fixed', () async {
    final digest = (await Sha256().hash('abc'.codeUnits)).bytes;
    expect(ShaOlmService.verificationDigits(digest), '73807031378832266979');
  });

  test('a digit changes when a byte in the digest does', () async {
    final digest = Uint8List.fromList(
      (await Sha256().hash('abc'.codeUnits)).bytes,
    );
    digest[0] ^= 1;
    expect(
      ShaOlmService.verificationDigits(digest),
      isNot('73807031378832266979'),
    );
  });

  test('sortedConcat puts the smaller key first, whoever scans', () {
    final a = Uint8List.fromList([1, 2, 3]);
    final b = Uint8List.fromList([1, 2, 4]);
    expect(ShaOlmService.sortedConcat(a, b), [1, 2, 3, 1, 2, 4]);
    expect(ShaOlmService.sortedConcat(b, a), [1, 2, 3, 1, 2, 4]);
  });
}
