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
  String get settingsAppearanceHint => 'Tema och textstorlek';
  @override
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size) =>
      '${themeChoice(theme)} · text ${textSize(size).toLowerCase()}';
  @override
  String get settingsPrivacyHint => 'Tangentbordet och app-låset';
  @override
  String get settingsAboutHint => 'Version, fingeravtryck och licenser';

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
