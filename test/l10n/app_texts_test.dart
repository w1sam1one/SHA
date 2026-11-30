// 0022 (B2): the app's own texts in a Swedish and an English table. The
// compiler stops a text that is missing in one of them; these tests are
// about which table a widget gets.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/app_texts.dart';
import 'package:sha/l10n/texts_en.dart';
import 'package:sha/l10n/texts_sv.dart';

Future<AppTexts> textsUnder(WidgetTester tester, {Locale? locale}) async {
  late AppTexts texts;
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: locale == null
          ? null
          : const [AppTexts.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: locale == null
          ? const [Locale('en', 'US')]
          : const [Locale('en'), Locale('sv')],
      home: Builder(
        builder: (context) {
          texts = AppTexts.of(context);
          return Text(texts.appearanceTitle);
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return texts;
}

void main() {
  test('English for en, Swedish for everything else', () {
    expect(AppTexts.forLanguage('en'), isA<EnTexts>());
    expect(AppTexts.forLanguage('sv'), isA<SvTexts>());
    expect(AppTexts.forLanguage('fi'), isA<SvTexts>());
  });

  testWidgets('a widget gets the texts of the language above it, and '
      'Swedish when none is set up', (tester) async {
    expect(await textsUnder(tester), isA<SvTexts>());
    expect(find.text('Utseende'), findsOneWidget);
    expect(
      await textsUnder(tester, locale: const Locale('sv')),
      isA<SvTexts>(),
    );
    expect(
      await textsUnder(tester, locale: const Locale('en')),
      isA<EnTexts>(),
    );
    expect(find.text('Appearance'), findsOneWidget);
  });

  test('every choice has a name of its own in both languages', () {
    for (final AppTexts t in const [SvTexts(), EnTexts()]) {
      for (final names in [
        ThemeChoice.values.map(t.themeChoice),
        TextSize.values.map(t.textSize),
        LockAfter.values.map(t.lockAfter),
        HistoryLength.values.map(t.historyLength),
      ]) {
        expect(names.toSet(), hasLength(names.length), reason: '$names');
        expect(names.every((n) => n.trim().isNotEmpty), isTrue);
      }
    }
  });
}
