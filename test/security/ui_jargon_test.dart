import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// User-visible text stays plain: algorithm names appear only in the texts
/// of "Teknisk information", lib/l10n/technical_sv.dart and
/// technical_en.dart (0022 (B2)). Skips lib/crypto (its messages are never
/// shown; see `cryptoError` in lib/l10n), comments and kDebugMode-only code (the
/// lines indented under a line that mentions kDebugMode).
void main() {
  test('no crypto jargon in user-visible strings', () {
    final jargon = RegExp(r'SHA-256|\bAES\b|StrongBox|\bTEE\b');
    final hash = RegExp('hash', caseSensitive: false);
    // Single and double quotes: the English texts use double quotes
    // around an apostrophe (0022 (B2), review of #109).
    final literal = RegExp(r""""((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)'""");
    final interpolation = RegExp(r'\$\{[^}]*\}|\$\w+');
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.startsWith('lib/crypto/') ||
          f.path == 'lib/l10n/technical_sv.dart' ||
          f.path == 'lib/l10n/technical_en.dart') {
        continue;
      }
      int? debugIndent;
      for (final (i, raw) in f.readAsLinesSync().indexed) {
        final line = raw.trimLeft();
        final indent = raw.length - line.length;
        if (line.startsWith('//') || line.startsWith('import ')) continue;
        if (debugIndent != null && (line.isEmpty || indent > debugIndent)) {
          continue;
        }
        debugIndent = line.contains('kDebugMode') ? indent : null;
        if (debugIndent != null) continue;
        for (final m in literal.allMatches(line)) {
          final text = (m.group(1) ?? m.group(2)!).replaceAll(
            interpolation,
            '',
          );
          if (jargon.hasMatch(text) || hash.hasMatch(text)) {
            offenders.add('${f.path}:${i + 1}: $text');
          }
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
