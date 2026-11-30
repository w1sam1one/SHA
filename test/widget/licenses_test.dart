// F5: the license page lists what Flutter does not collect by itself: the
// fonts, the Rust crates, the Android libraries and ZXing.
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/licenses.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(registerExtraLicenses);

  // The names are in the app's language (0022 (B2)): here as the phone.
  test('the names of the extra licenses are in English on an English '
      'phone', () async {
    binding.platformDispatcher.localesTestValue = const [Locale('en', 'GB')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
    final names = <String>{};
    await for (final entry in LicenseRegistry.licenses) {
      names.addAll(entry.packages);
    }
    expect(
      names,
      containsAll([
        'Manrope (font)',
        'JetBrains Mono (font)',
        'Rust packages in the encryption library',
        'Android libraries',
        'ZXing (the QR decoding)',
      ]),
    );
  });

  test('the fonts and the Rust crates are on the license page', () async {
    binding.platformDispatcher.localesTestValue = const [Locale('sv', 'SE')];
    addTearDown(binding.platformDispatcher.clearLocalesTestValue);
    final entries = await LicenseRegistry.licenses.toList();
    String textOf(String package) => entries
        .where((e) => e.packages.contains(package))
        .expand((e) => e.paragraphs)
        .map((p) => p.text)
        .join('\n');

    expect(textOf('Manrope (typsnitt)'), contains('SIL OPEN FONT LICENSE'));
    expect(
      textOf('JetBrains Mono (typsnitt)'),
      contains('SIL OPEN FONT LICENSE'),
    );
    final rust = textOf('Rust-paket i krypteringsbiblioteket');
    expect(rust, contains('vodozemac 0.11.2: Apache-2.0'));
    expect(rust, contains('Apache License'));
    // Crates without a license file are still named with their license.
    expect(rust, contains('matrix-pickle 0.2.3: Apache-2.0'));

    // 0012 (C1): the Android libraries, checked in CI against Gradle's own
    // list, and ZXing's license for the QR decoder.
    final android = textOf('Android-bibliotek');
    expect(android, contains('Gradles lista'));
    expect(android, contains('Apache License'));
    expect(android, contains('androidx.camera:camera-core '));
    // camera-core has libyuv in it, under BSD-3-Clause: its copyright line
    // goes with the app.
    expect(android, contains('The LibYuv Project Authors'));
    final zxing = textOf('ZXing (QR-avkodningen)');
    expect(zxing, contains('https://github.com/zxing/zxing'));
    expect(zxing, contains('Apache License'));
  });
}
