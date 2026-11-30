import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../features/transport/transport_settings.dart';
import 'texts_en.dart';
import 'texts_sv.dart';

/// The app's own texts in one language (0022 (B2)): one member per text,
/// with a Swedish and an English class. A text missing in one of them does
/// not compile. Flutter's own texts come from `flutter_localizations`
/// (0022 (A)).
///
/// The texts are moved here area by area. Until all of them are here the
/// app is in Swedish only (`supportedLocales` in `lib/app/app.dart`), and
/// the English texts are shown to nobody: the owner approves them before
/// English is turned on.
abstract class AppTexts {
  const AppTexts();

  /// The texts for the language set up above [context]. Swedish when
  /// nothing is, as in a test that pumps one page on its own.
  static AppTexts of(BuildContext context) =>
      Localizations.of<AppTexts>(context, AppTexts) ?? const SvTexts();

  /// English for `en`, Swedish for everything else.
  static AppTexts forLanguage(String languageCode) =>
      languageCode == 'en' ? const EnTexts() : const SvTexts();

  static const LocalizationsDelegate<AppTexts> delegate = _AppTextsDelegate();

  // Inställningar: the list of areas.
  String get settingsTitle;
  String get settingsNoServer;
  String get settingsAppearanceHint;
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size);
  String get settingsPrivacyHint;
  String get settingsAboutHint;

  // Utseende.
  String get appearanceTitle;
  String get themeHeading;
  String themeChoice(ThemeChoice theme);
  String get textSizeHeading;
  String get textSizeText;
  String get textSizeSample;
  String textSize(TextSize size);

  // Integritet.
  String get privacyTitle;
  String get keyboardHeading;
  String get incognitoKeyboard;
  String get keyboardText;
  String get lockHeading;
  String get lockText;
  String lockAfter(LockAfter after);

  // Historik.
  String get historyTitle;
  String get historyIntro;
  String get historyForever;
  String historyLength(HistoryLength length);

  // Om SHA.
  String get aboutTitle;
  String get versionHeading;
  String get versionReading;
  String get versionUnreadable;
  String get technicalInfo;
  String get technicalInfoHint;
  String get licenses;
  String get licensesHint;
}

final class _AppTextsDelegate extends LocalizationsDelegate<AppTexts> {
  const _AppTextsDelegate();

  @override
  bool isSupported(Locale locale) =>
      locale.languageCode == 'sv' || locale.languageCode == 'en';

  /// At once, as Flutter's own texts are, so the first frame is not empty.
  @override
  Future<AppTexts> load(Locale locale) =>
      SynchronousFuture(AppTexts.forLanguage(locale.languageCode));

  @override
  bool shouldReload(_AppTextsDelegate old) => false;
}
