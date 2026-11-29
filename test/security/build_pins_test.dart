import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// helhetsgranskningen 2026-11, f-4: the packages that do cryptography are
/// pinned to an exact version in pubspec.yaml, like the Olm packages
/// (olm_versions_test.dart), so an update is a deliberate change with its
/// own review, never something `^` lets in.
void main() {
  const exact = ['cryptography'];

  String? pinOf(String pubspec, String name) => RegExp(
    '^  $name:[ \\t]*([^\\s#]+)[ \\t]*(#.*)?\$',
    multiLine: true,
  ).firstMatch(pubspec)?.group(1);

  test('the crypto packages are pinned exactly', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final name in exact) {
      final pin = pinOf(pubspec, name);
      expect(pin, isNotNull, reason: '$name is missing in pubspec.yaml');
      expect(
        pin,
        matches(RegExp(r'^\d+\.\d+\.\d+$')),
        reason: '$name must be an exact version, without ^ or a range',
      );
    }
  });

  test('the crypto packages have their own Dependabot group', () {
    final config = File('.github/dependabot.yml').readAsStringSync();
    for (final name in exact) {
      expect(config, contains('- "$name"'), reason: name);
    }
  });
}
