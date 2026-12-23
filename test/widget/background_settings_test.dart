// F37 (0030): Inställningar › Hämtning, with 0030's words. The service
// behind it is a fake here (background_service_test.dart tests the real
// one).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/background/background_platform.dart';
import 'package:sha/features/background/background_service.dart';
import 'package:sha/features/settings/background_settings_page.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';

class _Fake extends BackgroundService {
  _Fake(super.ref);

  bool on = false;
  int minutes = 15;
  BackgroundProblem? problem;
  final List<String> calls = [];

  @override
  Future<BackgroundStatus> status() async =>
      BackgroundStatus(on: on, minutes: minutes);

  @override
  Future<BackgroundProblem?> enable(int minutes, String language) async {
    calls.add('enable $minutes $language');
    if (problem == null) {
      on = true;
      this.minutes = minutes;
    }
    return problem;
  }

  @override
  Future<void> disable() async {
    calls.add('disable');
    on = false;
  }
}

void main() {
  const sv = SvTexts();
  late _Fake fake;

  Future<void> pump(
    WidgetTester tester, {
    bool on = false,
    int minutes = 15,
  }) async {
    final container = ProviderContainer(
      overrides: [
        keyVaultProvider.overrideWithValue(InMemoryVault()),
        backgroundServiceProvider.overrideWith(
          (ref) => fake = _Fake(ref)
            ..on = on
            ..minutes = minutes,
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(backgroundServiceProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: BackgroundSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool? chosen(WidgetTester tester) =>
      tester.widget<RadioGroup<bool>>(find.byType(RadioGroup<bool>)).groupValue;

  testWidgets('two ways, "Bara när SHA är öppen" from the start; the other '
      'tells what the server learns first, and "Avbryt" changes nothing', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Hämtning'), findsOneWidget);
    expect(find.text('Bara när SHA är öppen'), findsOneWidget);
    expect(find.text('Också i bakgrunden'), findsOneWidget);
    expect(chosen(tester), isFalse);
    expect(find.text('Kolla var'), findsNothing);

    await tester.tap(find.text('Också i bakgrunden'));
    await tester.pumpAndSettle();
    expect(find.text(sv.backgroundConfirmText), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(fake.calls, isEmpty);
    expect(chosen(tester), isFalse);

    await tester.tap(find.text('Också i bakgrunden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slå på'));
    await tester.pumpAndSettle();
    expect(fake.calls, ['enable 15 sv']);
    expect(chosen(tester), isTrue);
    expect(find.text('Kolla var'), findsOneWidget);
    expect(find.text('15 minuter'), findsOneWidget);
    expect(find.text('30 minuter'), findsOneWidget);
    expect(find.text('1 timme'), findsOneWidget);
    expect(find.text('Eget värde'), findsOneWidget);
    expect(find.text(sv.backgroundOnNote), findsOneWidget);

    // Back to only while open: asks nothing.
    await tester.tap(find.text('Bara när SHA är öppen'));
    await tester.pumpAndSettle();
    expect(fake.calls.last, 'disable');
    expect(chosen(tester), isFalse);
  });

  testWidgets('another time is set at once; a value of one\'s own must be '
      '15 minutes or more', (tester) async {
    await pump(tester, on: true);
    await tester.tap(find.text('1 timme'));
    await tester.pumpAndSettle();
    expect(fake.calls, ['enable 60 sv']);

    await tester.ensureVisible(find.text('Eget värde'));
    await tester.tap(find.text('Eget värde'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '14');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(
      find.text('Skriv ett antal minuter, minst 15 och högst 1440 (ett dygn).'),
      findsOneWidget,
    );
    expect(fake.calls, hasLength(1));
    await tester.enterText(find.byType(TextField), '45');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(fake.calls.last, 'enable 45 sv');
    expect(find.text('45 minuter'), findsOneWidget);
  });

  testWidgets('a problem is told in plain words, and the choice stays', (
    tester,
  ) async {
    await pump(tester);
    fake.problem = BackgroundProblem.noPermission;
    await tester.tap(find.text('Också i bakgrunden'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slå på'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Telefonen låter inte SHA visa notiser. Tillåt notiser för SHA i '
        'telefonens inställningar och försök igen.',
      ),
      findsOneWidget,
    );
    expect(chosen(tester), isFalse);
  });

  test('the words of 0030', () {
    expect(
      sv.backgroundConfirmText,
      'SHA frågar då servern med jämna mellanrum om det har kommit något, '
      'också när appen är stängd, och visar notisen "Nytt meddelande". '
      'Meddelandet hämtas först när du öppnar SHA. Servern ser telefonens '
      'IP-adress vid varje fråga, dygnet runt, och kan räkna ut vilka '
      'brevlådor som är dina och känna igen din telefon från dag till dag. '
      'Med Tor via Orbot ser den mindre. Den kan fortfarande inte läsa '
      'något. Android kan fördröja notiserna för att spara batteri.',
    );
    expect(sv.backgroundMinutes(120), '2 timmar');
    expect(sv.backgroundMinutes(90), '90 minuter');
  });
}
