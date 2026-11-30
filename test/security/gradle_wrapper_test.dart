// F16 f-5 (docs/granskning/helhetsgranskning-2026-11.md): the Gradle
// wrapper checks the SHA-256 of the Gradle it downloads, so a changed zip on
// the way stops the build. The sum for gradle-9.3.1-all.zip was checked by
// the owner against gradle.org/release-checksums on 2026-11-30.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const wrappers = [
  'android/gradle/wrapper/gradle-wrapper.properties',
  'spike/vodozemac/android/gradle/wrapper/gradle-wrapper.properties',
];

/// Checked by the owner. A new Gradle version needs its own line here,
/// with the sum from gradle.org.
const knownSums = {
  'gradle-9.3.1-all.zip':
      '17f277867f6914d61b1aa02efab1ba7bb439ad652ca485cd8ca6842fccec6e43',
};

/// The problems in one gradle-wrapper.properties, empty when it is fine.
List<String> wrapperProblems(String text) {
  final values = <String, String>{};
  for (final line in text.split('\n')) {
    final i = line.indexOf('=');
    if (i > 0 && !line.trimLeft().startsWith('#')) {
      values[line.substring(0, i).trim()] = line.substring(i + 1).trim();
    }
  }
  final url = values['distributionUrl'] ?? '';
  final zip = url.split('/').last;
  final sum = values['distributionSha256Sum'];
  final want = knownSums[zip];
  return [
    if (!url.startsWith(r'https\://services.gradle.org/distributions/'))
      'distributionUrl is not https://services.gradle.org: $url',
    if (want == null) 'no checked sum for $zip in this test',
    if (sum == null) 'distributionSha256Sum is missing',
    if (sum != null && want != null && sum != want)
      'distributionSha256Sum for $zip is not the checked one',
  ];
}

void main() {
  for (final path in wrappers) {
    test('$path has the checked SHA-256 of Gradle', () {
      expect(wrapperProblems(File(path).readAsStringSync()), isEmpty);
    });
  }

  test('the check finds a missing, wrong or unknown sum', () {
    const url =
        r'distributionUrl=https\://services.gradle.org/distributions/gradle-9.3.1-all.zip';
    final good = '$url\ndistributionSha256Sum=${knownSums.values.single}\n';
    expect(wrapperProblems(good), isEmpty);
    expect(wrapperProblems('$url\n'), isNotEmpty);
    expect(
      wrapperProblems('$url\ndistributionSha256Sum=${'0' * 64}\n'),
      isNotEmpty,
    );
    expect(wrapperProblems(good.replaceAll('9.3.1', '9.4.0')), isNotEmpty);
    expect(
      wrapperProblems(good.replaceAll('services.gradle.org', 'example.com')),
      isNotEmpty,
    );
  });
}
