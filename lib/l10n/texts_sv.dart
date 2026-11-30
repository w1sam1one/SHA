import '../features/transport/transport_settings.dart';
import 'app_texts.dart';

/// The app's texts in Swedish: everyday Swedish, and by 0002,
/// "Formuleringar i appen".
final class SvTexts extends AppTexts {
  const SvTexts();

  @override
  String get settingsTitle => 'Inställningar';
  @override
  String get settingsNoServer => 'Ingen server är inställd';
  @override
  String settingsServerSummary(String host, Duration every) =>
      '$host · ${describeInterval(every).toLowerCase()}';
  @override
  String get settingsAppearanceHint => 'Tema och textstorlek';
  @override
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size) =>
      '${themeChoice(theme)} · text ${textSize(size).toLowerCase()}';
  @override
  String get settingsPrivacyHint => 'Tangentbordet och app-låset';
  @override
  String get settingsAboutHint => 'Version, fingeravtryck och licenser';

  @override
  String get serverTitle => 'Server och hämtning';
  @override
  String get serverHeading => 'Server';
  @override
  String get serverIntro => 'Meddelanden går via servern på den här adressen.';
  @override
  String get serverSees =>
      'Servern kan inte läsa dina meddelanden. Den ser din IP-adress, när '
      'du skickar och hämtar, och hur stora paketen är. SHA:s '
      'serverprogram sparar inte din IP-adress på disk eller i loggar, men '
      'den som driver servern kan ändå se och spara trafiken. Vi '
      'rekommenderar VPN om du inte vill att servern ska se din '
      'IP-adress.';
  @override
  String get serverAddressLabel => 'Serverns adress';
  @override
  String get serverAddressError =>
      'Skriv serverns adress, till exempel https://server.example.se. '
      'Adressen måste börja med https://.';
  @override
  String get serverSave => 'Spara adressen';
  @override
  String get serverSaved => 'Adressen är sparad.';
  @override
  String get fetchHeading => 'Hämta nya meddelanden';
  @override
  String get fetchText =>
      'Appen hämtar bara när den är öppen: en gång när du öppnar den, '
      'och sedan så ofta du väljer här. Inga notiser.';
  @override
  String fetchInterval(FetchInterval interval) => switch (interval) {
    FetchInterval.s5 => 'Var 5:e sekund',
    FetchInterval.s10 => 'Var 10:e sekund',
    FetchInterval.s30 => 'Var 30:e sekund',
    FetchInterval.one => 'Varje minut',
    FetchInterval.five => 'Var 5:e minut',
    FetchInterval.fifteen => 'Var 15:e minut',
    FetchInterval.sixty => 'Varje timme',
    FetchInterval.custom => 'Eget värde',
  };
  @override
  String describeInterval(Duration every) {
    final seconds = every.inSeconds;
    final (n, unit) = seconds % 3600 == 0
        ? (seconds ~/ 3600, 'timme')
        : seconds % 60 == 0
        ? (seconds ~/ 60, 'minut')
        : (seconds, 'sekund');
    if (n == 1) return 'Varje $unit';
    final suffix =
        (n % 10 == 1 || n % 10 == 2) && n % 100 != 11 && n % 100 != 12
        ? 'a'
        : 'e';
    return 'Var $n:$suffix $unit';
  }

  @override
  String get customIntervalChange => 'Ändra eget värde';
  @override
  String get customIntervalTitle => 'Eget värde';
  @override
  String get customIntervalHint => 'Antal sekunder, minst 5';
  @override
  String get customIntervalError =>
      'Skriv ett antal sekunder, från 5 till 86 400 (ett dygn).';
  @override
  String fetchTooOften(int contacts, Duration real) =>
      'Du har $contacts ${contacts == 1 ? 'kontakt' : 'kontakter'}. '
      'Appen hämtar ${AppTexts.mailboxes} brevlådor per kontakt och håller '
      'sig under serverns gräns på 120 anrop i minuten från samma '
      'IP-adress, som du kan dela med andra på samma nät eller VPN. Därför '
      'hämtar appen mer sällan än du har valt: ungefär '
      '${describeInterval(AppTexts.wholeSeconds(real)).toLowerCase()}.';
  @override
  String get cancel => 'Avbryt';
  @override
  String get save => 'Spara';

  @override
  String get appearanceTitle => 'Utseende';
  @override
  String get themeHeading => 'Tema';
  @override
  String themeChoice(ThemeChoice theme) => switch (theme) {
    ThemeChoice.system => 'Som telefonen',
    ThemeChoice.light => 'Ljust',
    ThemeChoice.dark => 'Mörkt',
  };
  @override
  String get textSizeHeading => 'Textstorlek';
  @override
  String get textSizeText => 'Gäller utöver telefonens egen textstorlek.';
  @override
  String get textSizeSample => 'Så här stor blir texten i appen.';
  @override
  String textSize(TextSize size) => switch (size) {
    TextSize.smaller => 'Mindre',
    TextSize.normal => 'Normal',
    TextSize.larger => 'Större',
    TextSize.largest => 'Störst',
  };

  @override
  String get privacyTitle => 'Integritet';
  @override
  String get keyboardHeading => 'Tangentbordet';
  @override
  String get incognitoKeyboard => 'Inkognitotangentbord';
  @override
  String get keyboardText =>
      'Appen ber tangentbordet att inte lära sig av det du skriver, till '
      'exempel nya ord och namn. De flesta tangentbord följer det, men appen '
      'kan inte kontrollera det.';
  @override
  String get lockHeading => 'Lås appen';
  @override
  String get lockText =>
      'Appen låses när den öppnas, och igen när den har varit i bakgrunden '
      'så länge som du väljer här. Du låser upp med telefonens eget lås. Har '
      'telefonen inget skärmlås låses appen inte.';
  @override
  String lockAfter(LockAfter after) => switch (after) {
    LockAfter.now => 'Direkt',
    LockAfter.one => 'Efter 1 minut',
    LockAfter.five => 'Efter 5 minuter',
    LockAfter.fifteen => 'Efter 15 minuter',
  };

  @override
  String get historyTitle => 'Historik';
  @override
  String get historyIntro =>
      'Hur länge appen sparar meddelanden som har skickats eller visats. '
      'De sparas krypterade på telefonen och tas bort ur appen när tiden '
      'har gått, om du inte väljer För alltid.';

  /// The owner's text for "För alltid" (2026-11-30).
  @override
  String get historyForever =>
      'Meddelandena sparas krypterade på telefonen tills du raderar dem '
      'själv, under Chattar.';
  @override
  String historyLength(HistoryLength length) => switch (length) {
    HistoryLength.none => 'Spara inte',
    HistoryLength.week => '7 dagar',
    HistoryLength.month => '30 dagar',
    HistoryLength.year => '1 år',
    HistoryLength.forever => 'För alltid',
  };

  @override
  String get aboutTitle => 'Om SHA';
  @override
  String get versionHeading => 'Version';
  @override
  String get versionReading => 'Läser versionen …';
  @override
  String get versionUnreadable => 'Versionen gick inte att läsa.';
  @override
  String get technicalInfo => 'Teknisk information';
  @override
  String get technicalInfoHint => 'Hur appen krypterar, sparar och skickar';
  @override
  String get licenses => 'Licenser';
  @override
  String get licensesHint => 'Programvara och typsnitt som SHA bygger på';
}
