import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_service_cases.dart';

/// F16 a-4 (helhetsgranskningen 2026-11): `checkSaved` tells a damaged or
/// unusable saved Olm state apart from a healthy one, with the fixed error
/// kinds the recovery screen is shown for.
void main() {
  Matcher failsAs(CryptoErrorKind kind, String message) => throwsA(
    isA<CryptoException>()
        .having((e) => e.kind, 'kind', kind)
        .having((e) => e.message, 'message', message),
  );

  test('no account yet: nothing to check', () async {
    await Person().olm.checkSaved();
  });

  test('a saved account passes, also after a restart', () async {
    final p = await Person().start();
    await p.olm.checkSaved();
    p.restart();
    await p.olm.checkSaved();
    expect(await p.olm.identityKey(), p.key);
  });

  test('a damaged state: corrupt, with the fixed text', () async {
    final p = await Person().start();
    p.vault.values[stateName] = Uint8List.fromList(utf8.encode('{"v":1}'));
    p.restart();
    await expectLater(
      p.olm.checkSaved(),
      failsAs(CryptoErrorKind.corrupt, 'Saved Olm state is damaged'),
    );
  });

  test('a lost pickle key: keyInvalidated', () async {
    final p = await Person().start();
    p.vault.values.remove(pickleKeyName);
    p.restart();
    await expectLater(
      p.olm.checkSaved(),
      failsAs(CryptoErrorKind.keyInvalidated, 'Olm pickle key missing'),
    );
  });

  test('a wrong pickle key: corrupt, not the library text', () async {
    final p = await Person().start();
    p.vault.values[pickleKeyName] = Uint8List(32)..fillRange(0, 32, 7);
    p.restart();
    await expectLater(
      p.olm.checkSaved(),
      failsAs(CryptoErrorKind.corrupt, 'Saved Olm account cannot be read'),
    );
  });

  test('a locked phone is passed on as it is, not as damage', () async {
    final p = await Person().start();
    p.vault.unreadable.add(stateName);
    p.restart();
    // CrashingVault reports an unreadable entry as corrupt, like Android;
    // any other kind is passed through unchanged.
    await expectLater(
      p.olm.checkSaved(),
      failsAs(CryptoErrorKind.corrupt, 'damaged'),
    );
  });
}
