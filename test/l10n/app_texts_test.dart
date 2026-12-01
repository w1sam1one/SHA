// 0022 (B2): the app's own texts in a Swedish and an English table. The
// compiler stops a text that is missing in one of them; these tests are
// about which table a widget gets.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/app_texts.dart';
import 'package:sha/l10n/technical_en.dart';
import 'package:sha/l10n/technical_info.dart';
import 'package:sha/l10n/technical_sv.dart';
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

  test('an interval in English: singular for one, plural for the rest, and '
      'the largest unit that fits', () {
    const en = EnTexts();
    expect(en.describeInterval(const Duration(seconds: 1)), 'Every second');
    expect(
      en.describeInterval(const Duration(seconds: 45)),
      'Every 45 seconds',
    );
    expect(en.describeInterval(const Duration(minutes: 1)), 'Every minute');
    expect(
      en.describeInterval(const Duration(seconds: 90)),
      'Every 90 seconds',
    );
    expect(en.describeInterval(const Duration(hours: 2)), 'Every 2 hours');
    // The choices and the free value say the same thing the same way.
    for (final AppTexts t in const [SvTexts(), EnTexts()]) {
      for (final i in FetchInterval.values) {
        if (i.duration case final d? when i != FetchInterval.direct) {
          expect(t.fetchInterval(i), t.describeInterval(d), reason: i.name);
        }
      }
    }
    // Rounded up in both: 5.4 s is never said as 5.
    expect(
      en.fetchTooOften(1, const Duration(milliseconds: 5400)),
      endsWith('about every 6 seconds.'),
    );
    expect(
      const SvTexts().fetchTooOften(1, const Duration(milliseconds: 5400)),
      endsWith('ungefär var 6:e sekund.'),
    );
  });

  test('the sheet for a new contact: "Eriks", "Jonas" and "den andras" in '
      'Swedish, and the name as it is in English', () {
    const sv = SvTexts();
    const en = EnTexts();
    expect(
      sv.sharedCodeCheck('Erik'),
      'Kontrollera att Eriks telefon visar exakt samma 20 siffror.',
    );
    expect(sv.sharedCodeCheck('Jonas'), startsWith('Kontrollera att Jonas t'));
    expect(sv.sharedCodeCheck(''), startsWith('Kontrollera att den andras t'));
    expect(
      sv.askToScanYou(''),
      'Be den andra också skanna din QR-kod, annars kan ni inte skriva till '
      'varandra.',
    );
    expect(sv.askToScanYou('Erik'), startsWith('Be Erik också'));
    expect(en.sharedCodeCheck('Erik'), startsWith("Check that Erik's phone"));
    expect(en.sharedCodeCheck(''), startsWith("Check that the other person's"));
    expect(sv.messageCount(1), '1 meddelande');
    expect(sv.messageCount(2), '2 meddelanden');
    expect(en.messageCount(1), '1 message');
  });

  test('where the key is protected is said honestly, with the missing '
      'screen lock last', () {
    const sv = SvTexts();
    expect(
      sv.keyProtection(
        const KeyProtection(
          level: KeyProtectionLevel.strongBox,
          deviceSecure: true,
          unlockedDeviceRequired: true,
        ),
      ),
      'Nyckeln sparas krypterad med en nyckel i ett separat säkerhetschip',
    );
    expect(
      sv.keyProtection(
        const KeyProtection(
          level: KeyProtectionLevel.secureHardware,
          deviceSecure: false,
          unlockedDeviceRequired: true,
        ),
      ),
      'Nyckeln sparas krypterad med en nyckel i telefonens säkerhetshårdvara '
      '– men skärmlås saknas',
    );
    expect(
      sv.keyProtection(
        const KeyProtection(
          level: KeyProtectionLevel.trustedEnvironment,
          deviceSecure: true,
          unlockedDeviceRequired: true,
        ),
      ),
      'Nyckeln sparas krypterad med en nyckel i telefonens isolerade '
      'säkerhetsmiljö',
    );
    const en = EnTexts();
    expect(
      en.keyProtection(
        const KeyProtection(
          level: KeyProtectionLevel.strongBox,
          deviceSecure: false,
          unlockedDeviceRequired: true,
        ),
      ),
      'The key is stored encrypted with a key in a separate security chip '
      '– but there is no screen lock',
    );
    for (final (AppTexts t, warning) in const [
      (SvTexts(), 'Varning:'),
      (EnTexts(), 'Warning:'),
    ]) {
      final [software, unknown] = [
        for (final level in [
          KeyProtectionLevel.software,
          KeyProtectionLevel.unknown,
        ])
          t.keyProtection(
            KeyProtection(
              level: level,
              deviceSecure: true,
              unlockedDeviceRequired: true,
            ),
          ),
      ];
      expect(software, startsWith(warning));
      expect(unknown, software);
    }
  });

  test('an error is told with a fixed text, by its kind', () {
    const sv = SvTexts();
    expect(
      sv.describeError(
        const CryptoException('x', CryptoErrorKind.deviceLocked),
      ),
      'Telefonen är låst. Lås upp den och försök igen.',
    );
    expect(
      sv.describeError(const CryptoException('x', CryptoErrorKind.unavailable)),
      'Telefonens säkra lagring svarar inte. Lås upp telefonen och försök '
      'igen.',
    );
    expect(sv.describeError(StateError('x')), 'Något gick fel.');
    expect(
      const EnTexts().describeError(StateError('x')),
      isNot(contains('x')),
    );
  });

  // 0022 (B2), "Som telefonen som standard" and the owner's answer to
  // question 4.
  test('as the phone: the first of the phone\'s languages that is Swedish '
      'or English, and English when none is', () {
    AppTexts on(List<Locale> phone) => AppTexts.forPhone(phone);
    expect(on(const [Locale('sv', 'SE')]), isA<SvTexts>());
    expect(on(const [Locale('sv', 'FI')]), isA<SvTexts>());
    expect(on(const [Locale('en', 'GB')]), isA<EnTexts>());
    expect(on(const [Locale('fi', 'FI')]), isA<EnTexts>());
    expect(on(const [Locale('ar')]), isA<EnTexts>());
    expect(on(const []), isA<EnTexts>());
    expect(on(const [Locale('ar'), Locale('sv', 'SE')]), isA<SvTexts>());
    expect(
      on(const [Locale('fi'), Locale('en'), Locale('sv')]),
      isA<EnTexts>(),
    );
    expect(on(const [Locale('sv'), Locale('en')]), isA<SvTexts>());
    // The order decides, not which of them names a country (review of
    // #116).
    expect(
      on(const [Locale('fi', 'FI'), Locale('sv', 'SE'), Locale('en')]),
      isA<SvTexts>(),
    );
    expect(
      on(const [Locale('fi'), Locale('en', 'US'), Locale('sv')]),
      isA<EnTexts>(),
    );
    expect(
      AppTexts.phoneLocale(const [Locale('sv', 'FI')]),
      const Locale('sv'),
    );
    expect(AppTexts.phoneLocale(const [Locale('nb')]), const Locale('en'));
  });

  test('"Svenska" and "English" hold whatever the phone has, and each '
      'language is written in its own language in both tables', () {
    for (final phone in const [
      [Locale('sv')],
      [Locale('en')],
      [Locale('fi')],
    ]) {
      expect(AppTexts.forChoice(AppLanguage.sv, phone), isA<SvTexts>());
      expect(AppTexts.forChoice(AppLanguage.en, phone), isA<EnTexts>());
      expect(
        AppTexts.forChoice(AppLanguage.system, phone).runtimeType,
        AppTexts.forPhone(phone).runtimeType,
      );
    }
    const sv = SvTexts();
    const en = EnTexts();
    expect(AppLanguage.values.map(sv.languageChoice), [
      'Som telefonen',
      'Svenska',
      'English',
    ]);
    expect(AppLanguage.values.map(en.languageChoice), [
      'Same as the phone',
      'Svenska',
      'English',
    ]);
    expect(sv.languageName, sv.languageChoice(AppLanguage.sv));
    expect(en.languageName, en.languageChoice(AppLanguage.en));
    expect(
      sv.settingsAppearanceSummary(ThemeChoice.system, TextSize.normal),
      'Svenska · tema som telefonen · text normal',
    );
    expect(
      en.settingsAppearanceSummary(ThemeChoice.dark, TextSize.larger),
      'English · theme dark · text larger',
    );
  });

  test('"Teknisk information" has the same shape in both languages: the '
      'same sections with as many points each, and no empty text', () {
    List<int> shape(List<TechnicalSection> sections) => [
      for (final s in sections) s.lines.length,
    ];
    expect(shape(technicalEn.before), shape(technicalSv.before));
    expect(shape(technicalEn.after), shape(technicalSv.after));
    expect(shape(technicalSv.before), [3, 3, 4, 7]);
    expect(shape(technicalSv.after), [2, 1]);
    for (final info in [technicalSv, technicalEn]) {
      for (final text in [
        for (final s in [...info.before, ...info.after]) ...[
          s.title,
          ...s.lines,
        ],
        info.signatureTitle,
        info.signatureIntro,
        info.signatureNotProof,
        info.signatureDebug,
        info.signatureUnreadable,
        info.signatureReading,
      ]) {
        expect(text.trim(), isNotEmpty);
      }
    }
    // Translated: no point is the Swedish one left in place.
    for (final (i, s) in technicalEn.before.indexed) {
      expect(s.title, isNot(technicalSv.before[i].title));
      for (final (j, line) in s.lines.indexed) {
        expect(line, isNot(technicalSv.before[i].lines[j]));
      }
    }
    expect(const SvTexts().technical, same(technicalSv));
    expect(const EnTexts().technical, same(technicalEn));
    // Tor through Orbot (0019, "Texter i appen"): the app cannot check
    // that it is Orbot, and Orbot's VPN mode is the other way.
    expect(
      technicalSv.before.last.lines,
      contains(
        'Med valet "Använd Tor (kräver Orbot)" går trafiken till servern '
        'genom Orbot på telefonen och Tor-nätet, och aldrig en annan väg. '
        'Appen kan inte kontrollera att det är Orbot som svarar på '
        'telefonen. Du kan också använda Orbots VPN-läge i stället för det '
        'här valet; då kan du inte samtidigt använda en annan VPN-app.',
      ),
    );
    // The sentences the owner approved (0002, 0008, 0022).
    expect(
      technicalSv.before.last.lines,
      contains(
        'Vi rekommenderar VPN om du inte vill att servern ska se din '
        'IP-adress.',
      ),
    );
    expect(
      technicalEn.before.last.lines,
      contains(
        'We recommend a VPN if you do not want the server to see your IP '
        'address.',
      ),
    );
  });

  test('every choice has a name of its own in both languages', () {
    for (final AppTexts t in const [SvTexts(), EnTexts()]) {
      for (final names in [
        ThemeChoice.values.map(t.themeChoice),
        TextSize.values.map(t.textSize),
        LockAfter.values.map(t.lockAfter),
        HistoryLength.values.map(t.historyLength),
        FetchInterval.values.map(t.fetchInterval),
        ChatTheme.values.map(t.chatTheme),
      ]) {
        expect(names.toSet(), hasLength(names.length), reason: '$names');
        expect(names.every((n) => n.trim().isNotEmpty), isTrue);
      }
    }
  });
}
