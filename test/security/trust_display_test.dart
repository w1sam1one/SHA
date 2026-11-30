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

  // The words are in the text tables (0022 (B2)), in four named members,
  // and only $trustFile reads them.
  const tables = {'lib/l10n/texts_sv.dart', 'lib/l10n/texts_en.dart'};
  final words = RegExp(r'Verifierad|\bVerified\b');
  final members = RegExp(
    r'\b(verifiedInPerson|verifiedSpoken|metOn|verifiedSectionTitle)\b',
  );

  /// The lines of a table that may hold the words or name the members:
  /// the four declarations, and the one line where the spoken form is put
  /// together.
  final declared = RegExp(
    r'^\s*String (get )?'
    r'(verifiedInPerson|verifiedSpoken|metOn|verifiedSectionTitle)\b',
  );
  final spoken = RegExp(
    r"^\s*'\$verifiedInPerson, (möttes|met) \$\{day\(verifiedAt\)\}';$",
  );

  List<String> tableOffenders(Map<String, String> sources) => [
    for (final MapEntry(key: path, value: source) in sources.entries)
      for (final (i, line) in source.split('\n').indexed)
        if ((words.hasMatch(line) || members.hasMatch(line)) &&
            !declared.hasMatch(line) &&
            !spoken.hasMatch(line))
          '$path:${i + 1}: ${line.trim()}',
  ];

  test("'Verifierad' and 'Verified' appear only in the text tables", () {
    expect(offenders(words, allowed: tables), isEmpty);
  });

  test('in the tables the words stand only in the four named members', () {
    expect(
      tableOffenders({for (final t in tables) t: File(t).readAsStringSync()}),
      isEmpty,
    );
    // Mutations: a new text with the words, and one that borrows them.
    expect(
      tableOffenders({'a': "  String get x => 'Verifierad kontakt';"}),
      hasLength(1),
    );
    expect(
      tableOffenders({'a': "  String get x => 'Verified contact';"}),
      hasLength(1),
    );
    expect(
      tableOffenders({'a': r"  String get x => '$verifiedInPerson!';"}),
      hasLength(1),
    );
  });

  test('the words for "verified in person" are read only in $trustFile', () {
    expect(
      offenders(
        members,
        allowed: {trustFile, 'lib/l10n/app_texts.dart', ...tables},
      ),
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
