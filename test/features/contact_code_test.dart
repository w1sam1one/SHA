import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/qr/contact_code.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';

/// The code format of 0004 §1. The Olm keys here are just 32 bytes each:
/// the format does not need the native library.
void main() {
  late PublicIdentity addressing;
  final bundle = OlmContactBundle(
    identityKey: List.generate(32, (i) => i),
    oneTimeKey: List.generate(32, (i) => 100 + i),
  );

  setUp(() async {
    addressing = await ShaCryptoService(vault: InMemoryVault())
        .createIdentity();
  });

  test(
    'shaid:2 round-trips the bundle and the addressing key, 136 characters',
    () {
      final code = ContactCode.encode(bundle, addressing);
      expect(code, startsWith('shaid:2:'));
      expect(code, hasLength(136));
      final parsed = ContactCode.parse(code);
      expect(parsed.bundle.identityKey, bundle.identityKey);
      expect(parsed.bundle.oneTimeKey, bundle.oneTimeKey);
      expect(parsed.addressingKey, addressing);
    },
  );

  test('the addressing key from the code gives the same mailbox IDs on both '
      'sides (0004 §3 (A))', () async {
    final alice = ShaCryptoService(vault: InMemoryVault());
    final bob = ShaCryptoService(vault: InMemoryVault());
    final aliceId = await alice.createIdentity();
    final bobId = await bob.createIdentity();
    // Bob scans Alice's code; Alice scans Bob's.
    final aliceSeen = ContactCode.parse(ContactCode.encode(bundle, aliceId));
    final bobSeen = ContactCode.parse(ContactCode.encode(bundle, bobId));
    final bobKeys = await bob.conversationKeys(aliceSeen.addressingKey);
    final aliceKeys = await alice.conversationKeys(bobSeen.addressingKey);
    const epoch = 20000;
    expect(
      await bob.mailboxId(bobKeys, MessageDirection.outgoing, epoch),
      await alice.mailboxId(aliceKeys, MessageDirection.incoming, epoch),
    );
    expect(
      await bob.mailboxId(bobKeys, MessageDirection.outgoing, epoch),
      isNot(await bob.mailboxId(bobKeys, MessageDirection.incoming, epoch)),
    );
  });

  test('a shaid:1 code asks the contact to update the app', () {
    expect(
      () => ContactCode.parse('shaid:1:${addressing.hash.hex}:AAAA'),
      throwsA(
        isA<ContactCodeException>().having(
          (e) => e.problem,
          'problem',
          ContactCodeProblem.olderVersion,
        ),
      ),
    );
    expect(
      const SvTexts().contactCodeProblem(ContactCodeProblem.olderVersion),
      'Koden kommer från en äldre version av SHA. Be den andra '
      'uppdatera appen.',
    );
  });

  test('rejects foreign, damaged and oversized codes', () {
    final good = ContactCode.encode(bundle, addressing);
    String withBytes(int n) =>
        'shaid:2:${base64Url.encode(Uint8List(n)).replaceAll('=', '')}';
    for (final (raw, problem) in [
      ('https://example.com', ContactCodeProblem.notSha),
      ('shaid:3:AAAA', ContactCodeProblem.unsupportedVersion),
      (withBytes(95), ContactCodeProblem.damaged),
      (withBytes(97), ContactCodeProblem.damaged),
      ('shaid:2:!!!', ContactCodeProblem.damaged),
      ('$good:extra', ContactCodeProblem.damaged),
      ('$good${'A' * 30}', ContactCodeProblem.notSha),
    ]) {
      expect(
        () => ContactCode.parse(raw),
        throwsA(
          isA<ContactCodeException>().having(
            (e) => e.problem,
            'problem',
            problem,
          ),
        ),
        reason: raw,
      );
    }
    const sv = SvTexts();
    expect(
      sv.contactCodeProblem(ContactCodeProblem.notSha),
      'Det här är inte en SHA-kod.',
    );
    expect(
      sv.contactCodeProblem(ContactCodeProblem.unsupportedVersion),
      'Koden kommer från en version av SHA som inte stöds. Uppdatera '
      'appen, eller be den andra uppdatera sin.',
    );
    expect(
      sv.contactCodeProblem(ContactCodeProblem.damaged),
      'Koden verkar vara skadad. Skanna igen.',
    );
  });
}
