import '../features/transport/transport_settings.dart';
import 'app_texts.dart';

/// The app's texts in English (0022 (B2)). Not shown until the owner has
/// approved them and English is turned on (`lib/app/app.dart`). The same
/// wording rules as in Swedish (0002, "Formuleringar i appen";
/// `test/security/wording_test.dart`).
final class EnTexts extends AppTexts {
  const EnTexts();

  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsNoServer => 'No server is set';
  @override
  String get settingsAppearanceHint => 'Theme and text size';
  @override
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size) =>
      '${themeChoice(theme)} · text ${textSize(size).toLowerCase()}';
  @override
  String get settingsPrivacyHint => 'The keyboard and the app lock';
  @override
  String get settingsAboutHint => 'Version, fingerprint and licenses';

  @override
  String get appearanceTitle => 'Appearance';
  @override
  String get themeHeading => 'Theme';
  @override
  String themeChoice(ThemeChoice theme) => switch (theme) {
    ThemeChoice.system => 'Same as the phone',
    ThemeChoice.light => 'Light',
    ThemeChoice.dark => 'Dark',
  };
  @override
  String get textSizeHeading => 'Text size';
  @override
  String get textSizeText => "Applies on top of the phone's own text size.";
  @override
  String get textSizeSample => 'This is how large the text in the app is.';
  @override
  String textSize(TextSize size) => switch (size) {
    TextSize.smaller => 'Smaller',
    TextSize.normal => 'Normal',
    TextSize.larger => 'Larger',
    TextSize.largest => 'Largest',
  };

  @override
  String get privacyTitle => 'Privacy';
  @override
  String get keyboardHeading => 'The keyboard';
  @override
  String get incognitoKeyboard => 'Incognito keyboard';
  @override
  String get keyboardText =>
      'The app asks the keyboard not to learn from what you type, such as '
      'new words and names. Most keyboards follow this, but the app cannot '
      'check it.';
  @override
  String get lockHeading => 'Lock the app';
  @override
  String get lockText =>
      'The app locks when it is opened, and again when it has been in the '
      'background for as long as you choose here. You unlock with the '
      "phone's own lock. If the phone has no screen lock, the app is not "
      'locked.';
  @override
  String lockAfter(LockAfter after) => switch (after) {
    LockAfter.now => 'At once',
    LockAfter.one => 'After 1 minute',
    LockAfter.five => 'After 5 minutes',
    LockAfter.fifteen => 'After 15 minutes',
  };

  @override
  String get historyTitle => 'History';
  @override
  String get historyIntro =>
      'How long the app keeps messages that have been sent or shown. They '
      'are kept encrypted on the phone and removed from the app when the '
      'time has passed, unless you choose Forever.';
  @override
  String get historyForever =>
      'The messages are kept encrypted on the phone until you delete them '
      'yourself, under Chats.';
  @override
  String historyLength(HistoryLength length) => switch (length) {
    HistoryLength.none => 'Do not keep',
    HistoryLength.week => '7 days',
    HistoryLength.month => '30 days',
    HistoryLength.year => '1 year',
    HistoryLength.forever => 'Forever',
  };

  @override
  String get aboutTitle => 'About SHA';
  @override
  String get versionHeading => 'Version';
  @override
  String get versionReading => 'Reading the version …';
  @override
  String get versionUnreadable => 'The version could not be read.';
  @override
  String get technicalInfo => 'Technical information';
  @override
  String get technicalInfoHint => 'How the app encrypts, stores and sends';
  @override
  String get licenses => 'Licenses';
  @override
  String get licensesHint => 'Software and fonts that SHA is built on';
}
