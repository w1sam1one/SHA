import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/app.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/app_texts.dart';
import 'package:sha/l10n/texts_en.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';
import '../support/no_screen_lock.dart';
import '../support/phone_language.dart';

/// Android 12 to 14 without a screen lock: no key can be made.
final class _NoLockVault extends InMemoryVault {
  bool secure = false;

  @override
  Future<void> write(String name, Uint8List value) async {
    if (!secure) {
      throw const CryptoException('no key', CryptoErrorKind.unavailable);
    }
    return super.write(name, value);
  }

  @override
  Future<KeyProtection> protection() async => KeyProtection(
    level: KeyProtectionLevel.trustedEnvironment,
    deviceSecure: secure,
    unlockedDeviceRequired: true,
  );
}

void main() {
  testWidgets('first launch creates an identity and shows it', (tester) async {
    final storage = InMemoryVault();
    swedishPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(storage),
          appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
        ],
        child: const ShaApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Din identitet är skapad'), findsOneWidget);
    expect(storage.values, hasLength(2));

    await tester.tap(find.text('Fortsätt'));
    await tester.pumpAndSettle();
    expect(find.text('Inga kontakter än'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('no key and no screen lock: the app says that a lock is '
      'needed, and tries again', (tester) async {
    final vault = _NoLockVault();
    swedishPhone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(vault),
          appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
        ],
        retry: (_, _) => null,
        child: const ShaApp(),
      ),
    );
    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
    }

    await settle();
    expect(
      find.textContaining('kan SHA inte skapa eller öppna sin nyckel'),
      findsOneWidget,
    );
    vault.secure = true;
    await tester.tap(find.text('Försök igen'));
    await settle();
    expect(find.text('Din identitet är skapad'), findsOneWidget);
  });

  // 0022 (A) and (B2): the app's own texts and Flutter's own are in the
  // same language. "Som telefonen" follows the phone, with English on a
  // phone in a third language, and "Svenska" and "English" hold whatever
  // the phone has.
  for (final (phone, choice, swedish) in const [
    ([Locale('sv', 'SE')], AppLanguage.system, true),
    ([Locale('en', 'US')], AppLanguage.system, false),
    ([Locale('fi', 'FI')], AppLanguage.system, false),
    ([Locale('ar'), Locale('sv', 'SE')], AppLanguage.system, true),
    // Flutter's own rule would take English here (review of #116).
    (
      [Locale('fi', 'FI'), Locale('sv', 'SE'), Locale('en')],
      AppLanguage.system,
      true,
    ),
    (
      [Locale('fi'), Locale('en', 'US'), Locale('sv')],
      AppLanguage.system,
      false,
    ),
    ([Locale('en', 'US')], AppLanguage.sv, true),
    ([Locale('fi', 'FI')], AppLanguage.sv, true),
    ([Locale('sv', 'SE')], AppLanguage.en, false),
  ]) {
    testWidgets('a phone in $phone with ${choice.name} chosen is in '
        '${swedish ? 'Swedish' : 'English'}', (tester) async {
      phoneLanguages(tester, phone);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            keyVaultProvider.overrideWithValue(InMemoryVault()),
            appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
            transportSettingsProvider.overrideWith(
              () => _Settings(TransportSettings(language: choice)),
            ),
          ],
          child: const ShaApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      final AppTexts expected = swedish ? const SvTexts() : const EnTexts();
      final context = tester.element(find.text(expected.welcomeTitle));
      expect(
        Localizations.localeOf(context),
        swedish ? const Locale('sv') : const Locale('en'),
      );
      expect(AppTexts.of(context).runtimeType, expected.runtimeType);
      final texts = MaterialLocalizations.of(context);
      expect(texts.licensesPageTitle, swedish ? 'Licenser' : 'Licenses');
      expect(texts.backButtonTooltip, swedish ? 'Tillbaka' : 'Back');
      expect(texts.copyButtonLabel, swedish ? 'Kopiera' : 'Copy');
      // What is shown without a page is in the same language.
      expect(AppTexts.current.runtimeType, expected.runtimeType);
    });
  }

  testWidgets('before the settings are read the app follows the phone', (
    tester,
  ) async {
    phoneLanguages(tester, const [Locale('en', 'GB')]);
    final settings = Completer<TransportSettings>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(InMemoryVault()),
          appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
          transportSettingsProvider.overrideWith(
            () => _Settings.later(settings.future),
          ),
        ],
        child: const ShaApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text(const EnTexts().welcomeTitle), findsOneWidget);
    settings.complete(const TransportSettings(language: AppLanguage.sv));
    await tester.pumpAndSettle();
    expect(find.text(const SvTexts().welcomeTitle), findsOneWidget);
    expect(find.text(const EnTexts().welcomeTitle), findsNothing);
  });
}

final class _Settings extends TransportSettingsStore {
  _Settings(TransportSettings initial) : _initial = Future.value(initial);
  _Settings.later(this._initial);

  final Future<TransportSettings> _initial;

  @override
  Future<TransportSettings> build() => _initial;
}
