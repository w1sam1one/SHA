// F17, Utseende: the theme (as the phone, light or dark) and the text size,
// and every screen reads its colours from the current theme.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/app.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:sha/features/settings/appearance_settings_page.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';
import '../support/no_screen_lock.dart';
import '../support/phone_language.dart';
import '../support/show_my_qr.dart';

final class _Settings extends TransportSettingsStore {
  _Settings(this.initial);

  final TransportSettings initial;
  final List<TransportSettings> saved = [];

  @override
  Future<TransportSettings> build() async => initial;

  @override
  Future<void> save(TransportSettings settings) async {
    saved.add(settings);
    state = AsyncData(settings);
  }

  @override
  Future<void> change(TransportSettings Function(TransportSettings) to) async =>
      save(to(await future));
}

Future<void> pumpApp(WidgetTester tester, TransportSettings settings) async {
  swedishPhone(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        keyVaultProvider.overrideWithValue(InMemoryVault()),
        appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
        transportSettingsProvider.overrideWith(() => _Settings(settings)),
      ],
      child: const ShaApp(),
    ),
  );
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pumpAndSettle();
}

BuildContext screen(WidgetTester tester) =>
    tester.element(find.text('Din identitet är skapad'));

void main() {
  testWidgets('"Ljust" and "Mörkt" choose the palette, whatever the phone '
      'says', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await pumpApp(tester, const TransportSettings(theme: ThemeChoice.light));
    expect(screen(tester).sha, ShaColors.light);
    expect(Theme.of(screen(tester)).brightness, Brightness.light);

    await tester.pumpWidget(const SizedBox());
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await pumpApp(tester, const TransportSettings(theme: ThemeChoice.dark));
    expect(screen(tester).sha, ShaColors.dark);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold).first).backgroundColor ??
          Theme.of(screen(tester)).scaffoldBackgroundColor,
      ShaColors.dark.background,
    );
  });

  testWidgets('"Som telefonen", the default, follows the phone', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await pumpApp(tester, const TransportSettings());
    expect(screen(tester).sha, ShaColors.light);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(screen(tester).sha, ShaColors.dark);
  });

  testWidgets('the text size is on top of the phone\'s own', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, const TransportSettings(textSize: TextSize.larger));
    expect(
      MediaQuery.textScalerOf(screen(tester)).scale(10),
      closeTo(10 * 1.2 * 1.15, 0.001),
    );

    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, const TransportSettings());
    expect(
      MediaQuery.textScalerOf(screen(tester)).scale(10),
      closeTo(12, 0.001),
    );
  });

  testWidgets('Utseende: the three themes and four text sizes, saved when '
      'chosen', (tester) async {
    final store = _Settings(const TransportSettings());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(InMemoryVault()),
          transportSettingsProvider.overrideWith(() => store),
        ],
        child: const MaterialApp(home: AppearanceSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Som telefonen'), findsOneWidget);
    for (final label in [
      'Ljust',
      'Mörkt',
      'Mindre',
      'Normal',
      'Större',
      'Störst',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text(const SvTexts().textSizeText), findsOneWidget);
    await tester.tap(find.text('Ljust'));
    await tester.pumpAndSettle();
    expect(store.saved.last.theme, ThemeChoice.light);
    await tester.tap(find.text('Större'));
    await tester.pumpAndSettle();
    expect(store.saved.last.textSize, TextSize.larger);
    expect(store.saved.last.theme, ThemeChoice.light);
    expect(store.saved.last.language, AppLanguage.system);
    // The language is last on the page, below what fits on the screen.
    await tester.scrollUntilVisible(find.text('English'), 100);
    await tester.pumpAndSettle();
    expect(find.text('Språk'), findsOneWidget);
    expect(find.text('Svenska'), findsOneWidget);
    expect(find.text('Som telefonen'), findsWidgets);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(store.saved.last.language, AppLanguage.en);
    expect(store.saved.last.textSize, TextSize.larger);
  });

  // 0022 (B2): the choice changes the whole app at once, and each
  // language is written in its own language, so the way back is found.
  testWidgets('choosing "English" and then "Svenska" changes the texts at '
      'once', (tester) async {
    final store = _Settings(const TransportSettings());
    swedishPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(InMemoryVault()),
          appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
          transportSettingsProvider.overrideWith(() => store),
        ],
        child: const ShaApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const AppearanceSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Utseende'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('English'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Utseende'), findsNothing);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Same as the phone'), findsWidgets);
    await tester.tap(find.text('Svenska'));
    await tester.pumpAndSettle();
    expect(find.text('Utseende'), findsOneWidget);
    expect(store.saved.map((s) => s.language), [
      AppLanguage.en,
      AppLanguage.sv,
    ]);
  });

  testWidgets('in the light theme the QR code is dark on light (review of '
      '#91)', (tester) async {
    await pumpApp(tester, const TransportSettings(theme: ThemeChoice.light));
    await tester.tap(find.text('Fortsätt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Min QR').last);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    final finger = await holdMyQr(tester);
    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    expect(qr.backgroundColor, ShaColors.light.qrBackground);
    expect(qr.eyeStyle.color, ShaColors.light.qrForeground);
    expect(qr.dataModuleStyle.color, ShaColors.light.qrForeground);
    await finger.up();
  });

  test('the scanner is always dark: its text lies on the camera (review of '
      '#91)', () {
    expect(buildCameraTheme().extension<ShaColors>(), ShaColors.dark);
    expect(
      File('lib/features/qr/scan_screen.dart').readAsStringSync(),
      contains('data: buildCameraTheme(),'),
    );
  });

  test('no screen picks a palette itself: lib/ reads the current theme, '
      'except the theme and the app root', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path == 'lib/app/theme.dart' || f.path == 'lib/app/app.dart') {
        continue;
      }
      final source = f.readAsStringSync();
      if (RegExp(r'ShaColors\.(dark|light)\b').hasMatch(source)) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
