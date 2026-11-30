import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guardrails for lib/ui/trust_display.dart being the single place that
/// decides how "verified in person" looks. Every contact is verified in
/// person by definition, so no screen may pass a "verified" flag around.
void main() {
  const trustFile = 'lib/ui/trust_display.dart';

  List<String> offenders(RegExp pattern, {Set<String> allowed = const {}}) => [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart') && !allowed.contains(f.path))
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (pattern.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
  ];

  test('no verified: true/false flags in lib/', () {
    expect(offenders(RegExp(r'verified:\s*(true|false)')), isEmpty);
  });

  // The words are in the text tables (0022 (B2)), and only $trustFile
  // reads them.
  test("'Verifierad' and 'Verified' appear only in the text tables", () {
    expect(
      offenders(RegExp('Verifierad'), allowed: {'lib/l10n/texts_sv.dart'}),
      isEmpty,
    );
    expect(
      offenders(RegExp('Verified'), allowed: {'lib/l10n/texts_en.dart'}),
      isEmpty,
    );
  });

  test('the words for "verified in person" are read only in $trustFile', () {
    expect(
      offenders(
        RegExp(r'\.(verifiedInPerson|verifiedSpoken|metOn)\b'),
        allowed: {trustFile},
      ),
      isEmpty,
    );
    expect(
      offenders(RegExp(r'\.verifiedSectionTitle\b'), allowed: {trustFile}),
      isEmpty,
    );
  });

  test('the verified colour and icon appear only in $trustFile', () {
    expect(
      offenders(
        // Any read of the colour, however it is reached: context.sha.success,
        // ShaColors.of(context).success, a local palette (review of #91).
        RegExp(r'\.(success|onSuccess)\b|Icons\.verified_rounded'),
        // The theme defines the colour; only trust_display shows it.
        allowed: {trustFile, 'lib/app/theme.dart'},
      ),
      isEmpty,
    );
  });
}
