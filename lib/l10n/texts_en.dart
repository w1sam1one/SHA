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
  String settingsServerSummary(String host, Duration every) =>
      '$host · ${describeInterval(every).toLowerCase()}';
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
  String get serverTitle => 'Server and fetching';
  @override
  String get serverHeading => 'Server';
  @override
  String get serverIntro => 'Messages go through the server at this address.';
  @override
  String get serverSees =>
      'The server cannot read your messages. It sees your IP address, when '
      'you send and fetch, and how large the packets are. SHA\'s server '
      'program does not save your IP address on disk or in logs, but '
      'whoever runs the server can still see and save the traffic. We '
      'recommend a VPN if you do not want the server to see your IP '
      'address.';
  @override
  String get serverAddressLabel => 'Server address';
  @override
  String get serverAddressError =>
      'Enter the server\'s address, for example https://server.example.se. '
      'The address must start with https://.';
  @override
  String get serverSave => 'Save the address';
  @override
  String get serverSaved => 'The address is saved.';
  @override
  String get fetchHeading => 'Fetch new messages';
  @override
  String get fetchText =>
      'The app only fetches while it is open: once when you open it, and '
      'then as often as you choose here. No notifications.';
  @override
  String fetchInterval(FetchInterval interval) => switch (interval) {
    FetchInterval.s5 => 'Every 5 seconds',
    FetchInterval.s10 => 'Every 10 seconds',
    FetchInterval.s30 => 'Every 30 seconds',
    FetchInterval.one => 'Every minute',
    FetchInterval.five => 'Every 5 minutes',
    FetchInterval.fifteen => 'Every 15 minutes',
    FetchInterval.sixty => 'Every hour',
    FetchInterval.custom => 'Your own value',
  };
  @override
  String describeInterval(Duration every) {
    final seconds = every.inSeconds;
    final (n, unit) = seconds % 3600 == 0
        ? (seconds ~/ 3600, 'hour')
        : seconds % 60 == 0
        ? (seconds ~/ 60, 'minute')
        : (seconds, 'second');
    return n == 1 ? 'Every $unit' : 'Every $n ${unit}s';
  }

  @override
  String get customIntervalChange => 'Change your own value';
  @override
  String get customIntervalTitle => 'Your own value';
  @override
  String get customIntervalHint => 'Number of seconds, at least 5';
  @override
  String get customIntervalError =>
      'Enter a number of seconds, from 5 to 86,400 (one day).';
  @override
  String fetchTooOften(int contacts, Duration real) =>
      'You have $contacts ${contacts == 1 ? 'contact' : 'contacts'}. '
      'The app fetches ${AppTexts.mailboxes} mailboxes per contact and '
      'stays under the server\'s limit of 120 requests a minute from the '
      'same IP address, which you may share with others on the same network '
      'or VPN. So the app fetches less often than you have chosen: about '
      '${describeInterval(AppTexts.wholeSeconds(real)).toLowerCase()}.';
  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';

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
