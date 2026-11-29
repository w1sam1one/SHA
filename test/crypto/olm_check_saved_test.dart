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

  test('a damaged session pickle: corrupt, not the library text', () async {
    final alice = await Person().start();
    final bob = await Person().start();
    await scan(alice, bob);
    final state = alice.savedState;
    final contact =
        (state['contacts']! as Map).values.single as Map<String, Object?>;
    ((contact['sessions']! as List).single as Map)['pickle'] = 'skadad';
    alice.vault.values[stateName] = Uint8List.fromList(
      utf8.encode(jsonEncode(state)),
    );
    alice.restart();
    await expectLater(
      alice.olm.checkSaved(),
      failsAs(CryptoErrorKind.corrupt, 'Saved Olm session cannot be read'),
    );
  });

  test(
    "the vault's own error is passed on as it is: a damaged entry",
    () async {
      final p = await Person().start();
      p.vault.unreadable.add(stateName);
      p.restart();
      await expectLater(
        p.olm.checkSaved(),
        failsAs(CryptoErrorKind.corrupt, 'damaged'),
      );
    },
  );

  test('a locked phone is passed on as it is, never as damage', () async {
    for (final name in [stateName, pickleKeyName]) {
      final p = await Person().start();
      p.vault.locked.add(name);
      p.restart();
      await expectLater(
        p.olm.checkSaved(),
        failsAs(CryptoErrorKind.deviceLocked, 'Device is locked'),
        reason: name,
      );
    }
  });
}
