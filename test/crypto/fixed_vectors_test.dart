// 0004 §11.3 and §11.4 ask for fixed test vectors for the verification code
// and the mailbox ID (helhetsgranskningen 2026-11, a-1, the rest). The keys
// are the X25519 test vectors of RFC 7748 §6.1 (Alice and Bob). Every
// expected value below was computed on the side with Python's `cryptography`
// (X25519, HKDF-SHA256) and `hashlib`/`hmac`, from the formulas in
// key_agreement.dart and sha_crypto_service.dart:
//
//     code       = 20 digits of SHA-256("SHA/v2/verification-code" ||
//                  min(pk) || max(pk)), 5 bytes mod 100 000 per group
//     mailbox key = HKDF(X25519(sk, pk), salt = min(pk) || max(pk),
//                  info = "SHA/v2/mailbox-key/" + "L2H" or "H2L")
//     mailbox ID = HMAC-SHA256(mailbox key, "SHA/v2/mailbox" ||
//                  epoch as 8 bytes big-endian)[0..16)
//
// A change to a label, the byte order, the key order or the truncation is
// caught here. OGRANSKAT (0004 §1, §3 (A)).
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/sha_olm_service.dart';

import '../support/in_memory_vault.dart';

Uint8List _hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

String _toHex(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

// RFC 7748 §6.1.
final _aliceSecret = _hex(
  '77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a',
);
final _alicePublic = _hex(
  '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a',
);
final _bobSecret = _hex(
  '5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb',
);
final _bobPublic = _hex(
  'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f',
);

/// A service whose identity is a known key pair.
Future<ShaCryptoService> _person(Uint8List secret, Uint8List public) async {
  final vault = InMemoryVault();
  await vault.write(ShaCryptoService.privateKeyName, secret);
  await vault.write(ShaCryptoService.publicKeyName, public);
  return ShaCryptoService(vault: vault);
}

void main() {
  test(
    'the X25519 public keys of RFC 7748 come out of the private keys',
    () async {
      // Only the private key in the vault: the recovery path in _load
      // computes the public key, so this goes through publicKeyOf.
      for (final (secret, public) in [
        (_aliceSecret, _alicePublic),
        (_bobSecret, _bobPublic),
      ]) {
        final vault = InMemoryVault();
        await vault.write(ShaCryptoService.privateKeyName, secret);
        final service = ShaCryptoService(vault: vault);
        expect((await service.loadIdentity())!.publicKey, public);
      }
    },
  );

  test(
    'the verification code of Alice and Bob is fixed, whoever computes it',
    () async {
      final alice = await _person(_aliceSecret, _alicePublic);
      final bob = await _person(_bobSecret, _bobPublic);
      const code = '64009396714143352364';
      expect(await alice.verificationCode(PublicIdentity(_bobPublic)), code);
      expect(await bob.verificationCode(PublicIdentity(_alicePublic)), code);
      // The Olm service's digit function gives the same digits from the
      // same digest: the two copies agree (docs/granskning/testat.md).
      final digest = (await Sha256().hash([
        ...'SHA/v2/verification-code'.codeUnits,
        ...ShaOlmService.sortedConcat(_alicePublic, _bobPublic),
      ])).bytes;
      expect(ShaOlmService.verificationDigits(digest), code);
    },
  );

  test('the mailbox IDs are fixed, the same on both sides, and differ per '
      'direction and day', () async {
    final alice = await _person(_aliceSecret, _alicePublic);
    final bob = await _person(_bobSecret, _bobPublic);
    final a = await alice.conversationKeys(PublicIdentity(_bobPublic));
    final b = await bob.conversationKeys(PublicIdentity(_alicePublic));
    const toBob = {
      0: 'd6073e91bbbbcb7abe3b33632751941c',
      20785: '7cf95bac2bf383840a6703a455077862',
    };
    const toAlice = {
      0: 'b57bab90648850f46f59973cbf089bfe',
      20785: '3c839749b3d4460c30c530ab912757b8',
    };
    for (final epoch in toBob.keys) {
      final aliceSends = await alice.mailboxId(
        a,
        MessageDirection.outgoing,
        epoch,
      );
      final bobReads = await bob.mailboxId(b, MessageDirection.incoming, epoch);
      expect(_toHex(aliceSends), toBob[epoch], reason: 'Alice -> Bob $epoch');
      expect(bobReads, aliceSends, reason: 'the same ID on both sides');
      final bobSends = await bob.mailboxId(b, MessageDirection.outgoing, epoch);
      final aliceReads = await alice.mailboxId(
        a,
        MessageDirection.incoming,
        epoch,
      );
      expect(_toHex(bobSends), toAlice[epoch], reason: 'Bob -> Alice $epoch');
      expect(aliceReads, bobSends);
      expect(bobSends, isNot(aliceSends), reason: 'per direction');
    }
    expect(toBob[0], isNot(toBob[20785]), reason: 'per day');
    alice.forget(a);
    bob.forget(b);
  });
}
