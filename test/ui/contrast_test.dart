import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';

/// WCAG 2.x contrast ratio, from [Color.computeLuminance] (relative
/// luminance of sRGB).
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

/// Every palette the app can show (F17: the dark and the light theme; F18:
/// "Svartvitt" for a chat).
const palettes = {
  'dark': ShaColors.dark,
  'light': ShaColors.light,
  'monochrome': ShaColors.monochrome,
};

void main() {
  void expectAtLeast(String name, Color fg, Color bg, double minimum) {
    final ratio = contrast(fg, bg);
    expect(
      ratio,
      greaterThanOrEqualTo(minimum),
      reason: '$name is ${ratio.toStringAsFixed(2)}:1, needs $minimum:1',
    );
  }

  for (final MapEntry(key: theme, value: c) in palettes.entries) {
    group('$theme theme', () {
      test('body text is readable on every surface (4.5:1)', () {
        final text = {
          'text': c.text,
          'textSecondary': c.textSecondary,
          'textMuted': c.textMuted,
        };
        final surfaces = {
          'background': c.background,
          'surface': c.surface,
          'surfaceHigh': c.surfaceHigh,
          'navBar': c.navBar,
        };
        for (final t in text.entries) {
          for (final s in surfaces.entries) {
            expectAtLeast('${t.key} on ${s.key}', t.value, s.value, 4.5);
          }
        }
      });

      test('status colours are readable where they are used (4.5:1)', () {
        expectAtLeast('success on background', c.success, c.background, 4.5);
        expectAtLeast('success on surface', c.success, c.surface, 4.5);
        expectAtLeast(
          'warning on warningContainer',
          c.warning,
          c.warningContainer,
          4.5,
        );
        expectAtLeast('danger on background', c.danger, c.background, 4.5);
        expectAtLeast(
          'danger on dangerContainer',
          c.danger,
          c.dangerContainer,
          4.5,
        );
        // Label of the destructive dialog button.
        expectAtLeast(
          'dangerContainer on danger',
          c.dangerContainer,
          c.danger,
          4.5,
        );
      });

      test('buttons, links and the chat bubbles (4.5:1)', () {
        expectAtLeast('primary on background', c.primary, c.background, 4.5);
        expectAtLeast('primary on surface', c.primary, c.surface, 4.5);
        expectAtLeast('onPrimary on primary', c.onPrimary, c.primary, 4.5);
        expectAtLeast(
          'onPrimaryContainer on primaryContainer',
          c.onPrimaryContainer,
          c.primaryContainer,
          4.5,
        );
        expectAtLeast(
          'bubbleOutgoingText on primaryContainer',
          c.bubbleOutgoingText,
          c.primaryContainer,
          4.5,
        );
        expectAtLeast(
          'bubbleOutgoingMeta on primaryContainer',
          c.bubbleOutgoingMeta,
          c.primaryContainer,
          4.5,
        );
        expectAtLeast(
          'bubbleIncomingMeta on surfaceHigh',
          c.bubbleIncomingMeta,
          c.surfaceHigh,
          4.5,
        );
        expectAtLeast('onSuccess on success', c.onSuccess, c.success, 4.5);
      });

      test('the QR code is dark on light, strongly (7:1), so it can be '
          'scanned (review of #91)', () {
        expectAtLeast(
          'qrForeground on qrBackground',
          c.qrForeground,
          c.qrBackground,
          7,
        );
        expect(
          c.qrForeground.computeLuminance(),
          lessThan(c.qrBackground.computeLuminance()),
          reason: 'dark modules on a light card',
        );
      });

      test('field borders are visible (3:1, WCAG 1.4.11)', () {
        for (final (name, bg) in [
          ('navBar', c.navBar),
          ('background', c.background),
          ('surface', c.surface),
          ('surfaceHigh', c.surfaceHigh),
        ]) {
          expectAtLeast('fieldBorder on $name', c.fieldBorder, bg, 3);
        }
      });
    });
  }

  test('the helper agrees with known WCAG values', () {
    expect(
      contrast(
        const Color.fromARGB(255, 0, 0, 0),
        const Color.fromARGB(255, 255, 255, 255),
      ),
      closeTo(21, 0.01),
    );
    expect(
      contrast(ShaColors.dark.textMuted, ShaColors.dark.surfaceHigh),
      closeTo(5.54, 0.01),
    );
  });

  test('"Svartvitt" keeps the colours that mean something: green for '
      '"verified in person", warning and danger (F18)', () {
    const mono = ShaColors.monochrome;
    const dark = ShaColors.dark;
    expect(mono.success, dark.success);
    expect(mono.onSuccess, dark.onSuccess);
    expect(mono.warning, dark.warning);
    expect(mono.warningContainer, dark.warningContainer);
    expect(mono.danger, dark.danger);
    expect(mono.dangerContainer, dark.dangerContainer);
    // Everything else is grey: red, green and blue the same.
    for (final c in [
      mono.background,
      mono.surface,
      mono.primary,
      mono.primaryContainer,
      mono.text,
      mono.textSecondary,
    ]) {
      expect(c.r, c.g, reason: '$c');
      expect(c.g, c.b, reason: '$c');
    }
  });

  test('the light and the dark palette have the right brightness', () {
    expect(ShaColors.dark.brightness, Brightness.dark);
    expect(ShaColors.light.brightness, Brightness.light);
    expect(ShaColors.light.background.computeLuminance(), greaterThan(0.8));
    expect(ShaColors.dark.background.computeLuminance(), lessThan(0.02));
  });
}
