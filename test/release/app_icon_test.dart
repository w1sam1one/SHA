// F21: the app icon "Länkade ringar" (the owner's choice 2026-11-30) as an
// adaptive vector icon, made from docs/brand/sha-ikon.svg and nothing
// else: the same three paths in the foreground, the monochrome layer and
// the notification icon, everything inside the 66 dp safe zone, and no PNG
// icons left from Flutter's template.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

const res = 'android/app/src/main/res';

/// The `d` (SVG) or `android:pathData` (vector) attributes, in order.
List<String> paths(String xml) => [
  for (final m in RegExp(r'(?:\bd|android:pathData)="([^"]+)"').allMatches(xml))
    m.group(1)!,
];

List<String> attr(String xml, String name) => [
  for (final m in RegExp('android:$name="([^"]+)"').allMatches(xml))
    m.group(1)!,
];

void main() {
  final svg = File('docs/brand/sha-ikon.svg').readAsStringSync();
  final foreground = File('$res/drawable/ic_launcher_foreground.xml')
      .readAsStringSync();
  final monochrome = File('$res/drawable/ic_launcher_monochrome.xml')
      .readAsStringSync();
  final notification = File('$res/drawable/ic_stat_sha.xml').readAsStringSync();

  test('the source is the owner\'s logo: a rounded square and three paths', () {
    expect(svg, contains('viewBox="0 0 100 100"'));
    expect(
      svg,
      contains('<rect width="100" height="100" rx="22" fill="#0B1A26"/>'),
    );
    expect(paths(svg), [
      'M50 16l27 10v19c0 18-11.5 31-27 38-15.5-7-27-20-27-38V26z',
      'M52.23 44.16A10 10 0 1 1 46.65 38.69',
      'M47.77 51.84A10 10 0 1 1 53.35 57.31',
    ]);
  });

  test('the foreground, the monochrome layer and the notification icon draw '
      'the same paths with the same strokes', () {
    for (final (name, xml) in [
      ('foreground', foreground),
      ('monochrome', monochrome),
      ('notification', notification),
    ]) {
      expect(paths(xml), paths(svg), reason: name);
      expect(attr(xml, 'strokeWidth'), ['6', '5', '5'], reason: name);
      expect(attr(xml, 'strokeLineJoin'), ['round'], reason: name);
      expect(xml, isNot(contains('fillColor')), reason: name);
    }
    expect(attr(foreground, 'strokeColor'), ['#85C7FA', '#85C7FA', '#5EE29A']);
    expect(attr(monochrome, 'strokeColor').toSet(), {'#FFFFFFFF'});
    expect(attr(notification, 'strokeColor').toSet(), {'#FFFFFFFF'});
  });

  test('everything is inside the 66 dp safe zone of the 108 dp icon', () {
    for (final xml in [foreground, monochrome]) {
      // All three paths inside the one group, so that all are scaled and
      // moved (review of #92).
      final group = RegExp(r'<group[\s\S]*?</group>').firstMatch(xml);
      expect(group, isNotNull);
      expect(paths(group![0]!), paths(svg));
      expect(RegExp('<group').allMatches(xml), hasLength(1));
      expect(attr(xml, 'viewportWidth'), ['108']);
      expect(attr(xml, 'viewportHeight'), ['108']);
      expect(attr(xml, 'scaleX'), ['0.84']);
      expect(attr(xml, 'scaleY'), ['0.84']);
      expect(attr(xml, 'translateX'), ['12']);
      expect(attr(xml, 'translateY'), ['12.42']);
    }
    // Android scales, then moves. A point (x, y) of the logo is at
    // (0.84 x + 12, 0.84 y + 12.42) in the icon; the safe zone is a circle
    // of radius 33 around (54, 54).
    double distance(double x, double y) =>
        sqrt(pow(0.84 * x + 12 - 54, 2) + pow(0.84 * y + 12.42 - 54, 2));
    // The shield's corners and ends (its curves stay inside them), plus
    // half the stroke (3) on the outside.
    for (final (x, y) in [
      (50.0, 16.0),
      (77.0, 26.0),
      (77.0, 45.0),
      (50.0, 83.0),
      (23.0, 45.0),
      (23.0, 26.0),
    ]) {
      expect(distance(x, y) + 0.84 * 3, lessThanOrEqualTo(33), reason: '$x,$y');
    }
    // Each ring: radius 10 and half the stroke (2.5) around either centre
    // that a radius-10 arc between its two ends can have.
    for (final ((x1, y1), (x2, y2)) in [
      ((52.23, 44.16), (46.65, 38.69)),
      ((47.77, 51.84), (53.35, 57.31)),
    ]) {
      final (mx, my) = ((x1 + x2) / 2, (y1 + y2) / 2);
      final (dx, dy) = (x2 - x1, y2 - y1);
      final d = sqrt(dx * dx + dy * dy);
      final h = sqrt(100 - d * d / 4);
      for (final s in [1, -1]) {
        final cx = mx - s * dy / d * h;
        final cy = my + s * dx / d * h;
        expect(distance(cx, cy) + 0.84 * 12.5, lessThanOrEqualTo(33));
      }
    }
  });

  test('the adaptive icon has the background, the foreground and the '
      'monochrome layer, for both the normal and the round icon', () {
    for (final name in ['ic_launcher', 'ic_launcher_round']) {
      final xml = File('$res/mipmap-anydpi-v26/$name.xml').readAsStringSync();
      expect(xml, contains('android:drawable="@color/ic_launcher_background"'));
      expect(
        xml,
        contains('android:drawable="@drawable/ic_launcher_foreground"'),
      );
      expect(
        xml,
        contains('android:drawable="@drawable/ic_launcher_monochrome"'),
      );
    }
    expect(
      File('$res/values/ic_launcher_background.xml').readAsStringSync(),
      contains('<color name="ic_launcher_background">#0B1A26</color>'),
    );
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:icon="@mipmap/ic_launcher"'));
    expect(manifest, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
  });

  test("Flutter's PNG icons are gone: minSdk 28 needs none", () {
    final pngs = Directory(res)
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) => f.path.contains('ic_launcher') && f.path.endsWith('.png'),
        );
    expect(pngs, isEmpty);
    expect(
      File('android/app/build.gradle.kts').readAsStringSync(),
      contains('minSdk = maxOf(flutter.minSdkVersion, 28)'),
    );
  });
}
