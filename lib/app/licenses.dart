import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/app_texts.dart';

/// Adds the licenses Flutter does not collect by itself to the license page
/// (F5): the two fonts (SIL OFL), the Rust crates of the Olm library
/// (`assets/licenses/rust.txt`, from `tool/rust_licenses.py`), the Android
/// libraries (`assets/licenses/android.txt`) and ZXing. The
/// Dart packages' licenses, among them AGPL-3.0 for flutter_vodozemac and
/// vodozemac, come from Flutter. The names are in the app's language when
/// the page is opened (0022 (B2)).
void registerExtraLicenses([AssetBundle? bundle]) {
  final assets = bundle ?? rootBundle;
  LicenseRegistry.addLicense(() async* {
    final t = AppTexts.current;
    for (final (name, file) in [
      (t.licenseFont('Manrope'), 'assets/fonts/Manrope-OFL.txt'),
      (t.licenseFont('JetBrains Mono'), 'assets/fonts/JetBrainsMono-OFL.txt'),
      (t.licenseRust, 'assets/licenses/rust.txt'),
      // 0012 (C1): the Android libraries in the APK, checked in CI against
      // Gradle's own list, and ZXing's license for the QR decoder.
      (t.licenseAndroid, 'assets/licenses/android.txt'),
      (t.licenseZxing, 'assets/licenses/zxing.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([name], await assets.loadString(file));
    }
  });
}
