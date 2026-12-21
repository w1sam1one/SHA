// F35 (0024): Inställningar › Notiser när appen är stängd, with 0024's
// words. The service behind it is a fake here (push_service_test.dart tests
// the real one).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/push/push_platform.dart';
import 'package:sha/features/push/push_service.dart';
import 'package:sha/features/settings/push_settings_page.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';

class _FakePush extends PushService {
  _FakePush(super.ref);

  bool on = false;
  PushProblem? problem;
  final List<String> calls = [];

  @override
  Future<PushStatus> status() async => PushStatus(on: on);

  @override
  Future<PushProblem?> enable(String language) async {
    calls.add('enable $language');
    if (problem == null) on = true;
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
  late _FakePush push;

  Future<void> pump(WidgetTester tester) async {
    final container = ProviderContainer(
      overrides: [
        keyVaultProvider.overrideWithValue(InMemoryVault()),
        pushServiceProvider.overrideWith((ref) => push = _FakePush(ref)),
      ],
    );
    addTearDown(container.dispose);
    container.read(pushServiceProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PushSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool switchOn(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

  testWidgets('off from the start; turning on tells what the server learns '
      'first, and "Avbryt" changes nothing', (tester) async {
    await pump(tester);
    expect(
      find.text('Visa en notis när det kommer något nytt'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Notisen säger bara "Nytt meddelande". Den visar aldrig namn eller '
        'text.',
      ),
      findsOneWidget,
    );
    expect(switchOn(tester), isFalse);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(find.text(sv.pushConfirmText), findsOneWidget);
    expect(find.text('Slå på'), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(push.calls, isEmpty);
    expect(switchOn(tester), isFalse);

    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slå på'));
    await tester.pumpAndSettle();
    expect(push.calls, ['enable sv']);
    expect(switchOn(tester), isTrue);
    expect(find.text(sv.pushOnNote), findsOneWidget);

    // Off asks nothing.
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(push.calls.last, 'disable');
    expect(switchOn(tester), isFalse);
  });

  testWidgets('a problem is told in 0024\'s words, and the switch stays '
      'off', (tester) async {
    await pump(tester);
    push.problem = PushProblem.noDistributor;
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Slå på'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Installera appen ntfy och skriv in serverns push-adress som '
        'standardserver där. Kom sedan tillbaka hit.',
      ),
      findsOneWidget,
    );
    expect(switchOn(tester), isFalse);
  });

  test('the words of 0024', () {
    expect(
      sv.pushConfirmText,
      'För notiser behövs appen ntfy. Den håller en anslutning öppen till '
      'servern hela tiden, också när SHA är stängt. Servern ser då '
      'telefonens IP-adress dygnet runt och när du får meddelanden. Den kan '
      'också se vilka brevlådor som är dina, och känna igen din telefon när '
      'någon skriver till dig. Den kan fortfarande inte läsa något.',
    );
    expect(
      sv.pushProblem(PushProblem.wrongServer),
      'ntfy är inställd på en annan server. SHA skickar bara notiser genom '
      'sin egen server.',
    );
  });
}
