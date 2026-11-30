import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/app.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/l10n/app_texts.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';
import '../support/no_screen_lock.dart';

void main() {
  testWidgets('first launch creates an identity and shows it', (tester) async {
    final storage = InMemoryVault();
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

  // 0022 (A), d-7 in F16: Flutter's own texts are Swedish, also on a phone
  // set to another language.
  testWidgets("Flutter's own texts are in Swedish on an English phone", (
    tester,
  ) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          keyVaultProvider.overrideWithValue(InMemoryVault()),
          appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
        ],
        child: const ShaApp(),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.text('Din identitet är skapad'));
    expect(Localizations.localeOf(context), const Locale('sv'));
    final texts = MaterialLocalizations.of(context);
    expect(texts.licensesPageTitle, 'Licenser');
    expect(texts.backButtonTooltip, 'Tillbaka');
    expect(texts.copyButtonLabel, 'Kopiera');
    // The app's own texts too: English is not turned on yet (0022 (B2)).
    expect(AppTexts.of(context), isA<SvTexts>());
  });
}
