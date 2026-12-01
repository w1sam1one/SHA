// F24a, 0015 item 1: "Om dig" under Inställningar, with the user's own
// name (at most 40 characters). Saving it gives the profile a new number,
// which is what sends it to the contacts.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/settings/about_you_page.dart';
import 'package:sha/features/settings/settings_screen.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';

final class _Settings extends TransportSettingsStore {
  _Settings(this.initial);

  final TransportSettings initial;
  final List<TransportSettings> saved = [];

  /// The next save fails, as when the vault cannot be written.
  bool failNext = false;

  @override
  Future<TransportSettings> build() async => initial;

  @override
  Future<void> save(TransportSettings settings) async {
    if (failNext) {
      failNext = false;
      throw StateError('trasigt');
    }
    saved.add(settings);
    state = AsyncData(settings);
  }
}

const sv = SvTexts();
final _now = DateTime.utc(2026, 12, 1, 10, 30, 15, 250);

Future<_Settings> _pump(
  WidgetTester tester,
  Widget home, {
  TransportSettings initial = const TransportSettings(),
}) async {
  final settings = _Settings(initial);
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(() => settings),
      transportClockProvider.overrideWithValue(() => _now),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  testWidgets('the page says what happens to the name, in the words of '
      '0015 without the picture', (tester) async {
    await _pump(tester, const AboutYouPage());
    expect(find.text('Om dig'), findsOneWidget);
    expect(
      find.text(
        'Ditt namn skickas krypterat till dina kontakter. Servern kan inte '
        'läsa det. Det är frivilligt.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Ett nytt namn skickas till dina kontakter inom ungefär en timme '
        'medan appen är öppen, annars nästa gång du öppnar den. De får det '
        'när de öppnar sin app. Tar du bort namnet skickas det också.',
      ),
      findsOneWidget,
    );
    expect(find.text('Ditt namn'), findsOneWidget);
  });

  testWidgets('a name is saved cleaned, with number 1 and the time of the '
      'change', (tester) async {
    final settings = await _pump(tester, const AboutYouPage());
    await tester.enterText(find.byType(TextField), '  Sara  ');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    final saved = settings.saved.single;
    expect(saved.profileName, 'Sara');
    expect(saved.profileSerial, 1);
    expect(saved.profileChangedAt, DateTime.utc(2026, 12, 1, 10, 30, 15));
    expect(find.text('Namnet är sparat.'), findsOneWidget);
    // The field shows what was kept.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Sara',
    );
  });

  testWidgets('the same name again saves nothing, and a new one raises the '
      'number', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    expect(find.text('Sara'), findsOneWidget);
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    expect(find.text('Namnet är sparat.'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Sara S');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, 'Sara S');
    expect(settings.saved.single.profileSerial, 2);
  });

  testWidgets('a save that fails keeps what was typed, and the next save '
      'stores it (review of #119)', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    settings.failNext = true;
    await tester.enterText(find.byType(TextField), 'Sara S');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    expect(find.text(sv.errorGeneric), findsOneWidget);
    expect(find.text('Namnet är sparat.'), findsNothing);
    expect(find.text('Sara S'), findsOneWidget);

    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, 'Sara S');
    expect(find.text('Sara S'), findsOneWidget);
    expect(find.text('Namnet är sparat.'), findsOneWidget);
  });

  testWidgets('removing the name is saved too', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, '');
    expect(settings.saved.single.profileSerial, 2);
  });

  testWidgets('the field stops at 40 characters, counted as the name is '
      'kept', (tester) async {
    final settings = await _pump(tester, const AboutYouPage());
    final forty = 'a' * Profile.maxNameLength;
    await tester.enterText(find.byType(TextField), forty);
    await tester.enterText(find.byType(TextField), '${forty}b');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      forty,
    );
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, forty);
  });

  testWidgets('the field follows the keyboard setting (F17)', (tester) async {
    await _pump(tester, const AboutYouPage());
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .enableIMEPersonalizedLearning,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings(incognitoKeyboard: false),
    );
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .enableIMEPersonalizedLearning,
      isTrue,
    );
  });

  testWidgets('Inställningar shows the name, or that there is none, and '
      'opens the page', (tester) async {
    await _pump(tester, const SettingsScreen());
    expect(find.text('Inget namn'), findsOneWidget);
    await tester.tap(find.text('Om dig'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutYouPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      const SettingsScreen(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Inget namn'), findsNothing);
  });
}
