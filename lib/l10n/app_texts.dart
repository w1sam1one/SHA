import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../crypto/crypto.dart';
import '../features/background/background_service.dart';
import '../features/qr/contact_code.dart';
import '../features/transport/transport_settings.dart';
import '../ui/time_format.dart';
import 'technical_info.dart';
import 'texts_en.dart';
import 'texts_sv.dart';

/// The app's own texts in one language (0022 (B2)): one member per text,
/// with a Swedish and an English class. A text missing in one of them does
/// not compile. Flutter's own texts come from `flutter_localizations`
/// (0022 (A)).
///
/// Which language is shown is chosen under Utseende ([AppLanguage]), as the
/// phone from the start: `locale` and `supportedLocales` in
/// `lib/app/app.dart`.
abstract class AppTexts {
  const AppTexts();

  /// The texts for the language set up above [context]. Swedish when
  /// nothing is, as in a test that pumps one page on its own.
  static AppTexts of(BuildContext context) =>
      Localizations.of<AppTexts>(context, AppTexts) ?? const SvTexts();

  /// English for `en`, Swedish for everything else. Only for a language
  /// already settled as one of the two: a phone's own languages go through
  /// [phoneLocale].
  static AppTexts forLanguage(String languageCode) =>
      languageCode == 'en' ? const EnTexts() : const SvTexts();

  static const LocalizationsDelegate<AppTexts> delegate = _AppTextsDelegate();

  /// The app's language for the phone's languages, in the user's order:
  /// the first of them that is Swedish or English, and English when none
  /// is (the owner's decision 2026-11-30). `ShaApp` gives this to Flutter
  /// too (`localeListResolutionCallback`), so the pages and what is shown
  /// without a page always agree.
  static Locale phoneLocale(List<Locale> phone) {
    for (final locale in phone) {
      if (locale.languageCode == 'sv') return const Locale('sv');
      if (locale.languageCode == 'en') return const Locale('en');
    }
    return const Locale('en');
  }

  /// The texts for [phoneLocale].
  static AppTexts forPhone(List<Locale> phone) =>
      forLanguage(phoneLocale(phone).languageCode);

  /// The texts for what is chosen under Utseende, on a phone with the
  /// languages [phone].
  static AppTexts forChoice(AppLanguage language, List<Locale> phone) =>
      switch (language) {
        AppLanguage.sv => const SvTexts(),
        AppLanguage.en => const EnTexts(),
        AppLanguage.system => forPhone(phone),
      };

  /// What is chosen under Utseende, kept here by `ShaApp` for [current].
  static AppLanguage chosen = AppLanguage.system;

  /// The texts for what is shown without a page to ask: the phone's own
  /// unlock prompt, the names on the license page and the text shown when
  /// a build fails. Everything else uses [of].
  static AppTexts get current =>
      forChoice(chosen, WidgetsBinding.instance.platformDispatcher.locales);

  /// [real] in whole seconds, rounded up: what [fetchTooOften] says in every language.
  static Duration wholeSeconds(Duration real) =>
      Duration(seconds: (real.inMilliseconds / 1000).ceil());

  // Errors. Never with details from the error: Olm's own texts hold keys.
  String describeError(Object error) =>
      error is CryptoException ? cryptoError(error.kind) : errorGeneric;
  String cryptoError(CryptoErrorKind kind);
  String get errorGeneric;

  // Shared buttons.
  String get cancel;
  String get save;
  String get close;

  String get tryAgain;

  // The first start.
  String get welcomeTitle;
  String get welcomeText;

  /// An honest description of where the identity key is protected.
  String keyProtection(KeyProtection protection);
  String get keyProtectionChecking;
  String get welcomeNoNumber;
  String get welcomeContacts;
  String get continueButton;
  String get whatIsIdentity;
  String get identityExplained;
  String get identityHeading;

  // When the identity cannot be opened.
  String get recoveryTitle;
  String get recoveryText;
  String get recoveryWorking;
  String get recoveryStartOver;
  String get recoveryConfirmTitle;
  String get recoveryConfirmText;
  String get recoveryUnderstood;
  String get recoveryConfirm;

  // The app lock's own screen.
  String get lockedTitle;
  String get lockedText;
  String get unlock;

  // The start page: the tabs and the warnings above them.
  String get homeNoScreenLock;

  /// The identity could not be read or made, and there is no screen lock.
  String get keyNeedsScreenLock;
  String get homeNoSecureHardware;

  // The list of chats.
  String get chatsTitle;
  String get chatsEmpty;
  String messageCount(int count);

  /// In the list of chats, for messages the chat has not shown yet.
  String unreadCount(int count);

  // Inside the app when a message comes to a chat that is not open
  // (`NewMessageBanner`). A name, never the text.
  String newMessageFrom(String name);
  String newMessagesFrom(int chats);
  String get newMessageShow;

  /// The notice when it does not say who wrote.
  String get newMessage;

  // Inställningar › Notiser i appen (F36).
  String get noticeTitle;
  String get noticeText;
  String get noticeShow;
  String get noticeNames;
  String get noticeNamesText;
  String get noticeVibrate;
  String get noticeVibrateText;

  // Inställningar › Hämtning (F37, the words of 0030).
  String get backgroundTitle;
  String get backgroundHint;
  String get backgroundText;
  String get backgroundOnlyOpen;
  String get backgroundAlso;
  String get backgroundEvery;

  /// `15 minuter`, `1 timme`
  String backgroundMinutes(int minutes);
  String get backgroundCustom;
  String get backgroundCustomHint;
  String get backgroundCustomError;
  String get backgroundConfirmTitle;
  String get backgroundConfirmText;
  String get backgroundTurnOn;
  String get backgroundOnNote;
  String backgroundProblem(BackgroundProblem problem);

  // Days and times. `10:04` is the same in every language.
  /// `12 okt`
  String day(DateTime t);

  /// `10:04` today, otherwise `12 okt 10:04`: the history keeps messages
  /// for up to a year, so a time alone is not enough (helhetsgranskningen
  /// 2026-11, d-små).
  String timeOrDay(DateTime t, DateTime now) =>
      t.year == now.year && t.month == now.month && t.day == now.day
      ? formatTime(t)
      : '${day(t)} ${formatTime(t)}';

  // The words for a contact met in person: read only by
  // `lib/ui/trust_display.dart`
  // (test/security/trust_display_test.dart).
  String get verifiedInPerson;
  String get meetingKeyMissing;
  String get meetingPeerMustScan;
  String get meetingPeerMustScanNew;
  String get meetingAwaitsConfirmation;

  /// `Möttes 12 okt`
  String metOn(DateTime verifiedAt);

  /// What a screen reader says for the two together.
  String verifiedSpoken(DateTime verifiedAt);
  String verifiedSectionTitle(int count);
  String get identiconLabel;

  // An open chat. The texts about failures and the server are those in
  // 0004 §10, approved by the owner 2026-11-16: "servern", never "relayn".
  String get contactMissing;

  // The contact view (0015 item 7), opened from the chat's header.
  String get contactViewTitle;
  String get contactViewOpen;
  String get nameYouGave;
  String get ownNameHeading;

  /// [name] is the name the user gave the contact.
  String ownNameNotChecked(String name);
  String get ownImageOnlyHeading;

  /// [name] is the name the user gave the contact.
  String contactImageLabel(String name);
  String get chatThemeTooltip;
  String chatTheme(ChatTheme theme);
  String get messageHint;
  String get send;
  String get messageTooLong;
  String blockedNotice(String name);
  String get chatNoServer;
  String get serverFull;
  String get serverBusy;

  /// Tor is chosen and the app does not reach Orbot (0019).
  String get torNoOrbot;

  /// One line per kind of failure from [name], collected (0004 §10).
  /// Malformed packets show nothing.
  List<String> failureNotices(String name, OlmFailureCounts counts);
  String chatEncrypted(String name);
  String get messageUnreadable;

  /// Under a message that waits in the outbox. [time] is from [AppTexts.timeOrDay].
  String notSentYet(String time);

  /// Under a message that the server refused. It can be removed.
  String notTaken(String time);
  String get notTakenRemove;
  String get notTakenRemoveTitle;
  String get notTakenRemoveText;

  /// Under a sent message that the server has deleted without the app
  /// knowing that the contact got it (`maybeLost`), and what that means.
  String maybeNotReceived(String time);
  String maybeNotReceivedText(String name);

  /// 0031: what the rings beside a sent message say to a screen reader.
  String get receiptSent;
  String get receiptRead;

  /// 0031: "Läskvitton" under Inställningar › Integritet.
  String get readReceiptsHeading;
  String get readReceipts;
  String get readReceiptsText;

  /// A sent message to a new contact whose meeting is not confirmed yet
  /// (0029): the server has it, but it is not read before that.
  String waitsForMeeting(String time);

  // Bilder i chatten (0017).
  String get sendImage;
  String get sendImageText;

  /// What a picture in the chat is called for a screen reader.
  String get imageLabel;

  /// In place of a picture whose file is gone or cannot be read.
  String get imageGone;

  /// While [count] pictures from the contact wait for their last pieces.
  String imageReceiving(int count);
  String imageIncomplete(String name);
  String imageUnreadable(String name);

  // Röstmeddelanden (0018, "Texter i appen").

  /// What the button that records is called, and what a short press says.
  String get recordVoice;
  String get recordVoiceHint;

  /// Before Android's question about the microphone.
  String get voiceExplain;
  String get voiceDenied;

  /// While the button is held. [time] is "0:12".
  String voiceRecording(String time);

  /// The bar under [voiceRecording], for a screen reader.
  String get voiceLeft;
  String get voiceFull;
  String get voiceDiscarded;
  String get voiceFailed;

  /// What a voice message in the chat is called.
  String get voiceLabel;
  String get voicePlay;
  String get voiceStop;

  /// In place of a voice message whose file is gone or cannot be played.
  String get voiceGone;
  String voiceReceiving(int count);
  String voiceIncomplete(String name);
  String voiceUnreadable(String name);

  // Kontakter.
  String get contactsTitle;
  String get scan;
  String get contactsSearch;
  String get contactsEmptyTitle;
  String get contactsEmptyText;

  // Min QR.
  String get myQr;
  String get myQrLetScan;
  String get myQrSemantics;
  String get myQrIdentity;
  String get myQrKeepPrivate;
  String get myQrReply;
  String get myQrNewCode;
  String get myQrScanOther;
  String get myQrHidden;
  String get myQrUnlockToShow;
  String get myQrHoldToShow;

  /// What a double tap does with TalkBack; TalkBack says "Dubbeltryck för
  /// att" before it.
  String get myQrShowForAWhile;
  String get myQrPromptTitle;

  // NFC at the meeting (F31, 0026).
  String get nfcHoldTogether;
  String get nfcOnlyFaceToFace;
  String get nfcPromptTitle;
  String get nfcBackToBack;
  String nfcSecondsLeft(int seconds);
  String get nfcNotFound;
  String get nfcOff;
  String get nfcSettings;
  String get nfcBroken;
  String get nfcDone;

  // Scanning a contact's code.
  String get scanTitle;
  String get torch;
  String get scanChecking;
  String get scanAim;
  String get scanOwnCode;
  String scanMismatch(String name);
  String scanAlreadyContact(String name);
  String scanAddressTaken(String name);
  String get scanInvalidKey;
  String scanAdded(String name);
  String scanMetAgain(String name);
  String get scanNotThisMeeting;
  String get scanShowMyQr;
  String contactCodeProblem(ContactCodeProblem problem);
  String get cameraDenied;
  String get cameraNone;
  String get cameraFailed;

  // The sheet for a new contact. [name] is empty until one is typed.
  String get newContactTitle;
  String get newContactName;
  String get sharedCodeHeading;
  String sharedCodeCheck(String name);
  String askToScanYou(String name);
  String askToScanYouAgain(String name);
  String meetAgainTitle(String name);
  String get saveMeetingButton;
  String get codeMismatchButton;
  String get addContactButton;

  // Inställningar: the list of areas.
  String get settingsTitle;
  String get settingsNoServer;
  String settingsServerSummary(String host, Duration every);
  String get settingsAppearanceHint;
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size);
  String get settingsPrivacyHint;
  String get settingsNoticeHint;
  String get settingsChatsHint;
  String get settingsAboutHint;

  // Om dig (0015): the user's own name and picture.
  String get aboutYouTitle;
  String get settingsNoOwnName;
  String get aboutYouText;
  String get aboutYouWhen;
  String get ownNameLabel;
  String get ownNameSaved;
  String get ownImageHeading;
  String get ownImageNone;
  String get ownImageChoose;
  String get ownImageChange;
  String get ownImageRemove;
  String get ownImageText;
  String get ownImageRemoveTitle;
  String get ownImageRemoveText;
  String get ownImageFailed;

  // Server och hämtning.
  String get serverTitle;
  String get serverHeading;
  String get serverIntro;

  /// What the server sees, and the VPN sentence the owner approved (0002,
  /// 0008).
  String get serverSees;
  String get serverAddressLabel;
  String get serverAddressError;
  String get serverSave;
  String get serverSaved;

  /// Both must use the same server (F39).
  String get serverSame;
  String get serverChangeTitle;
  String get serverChangeText;
  String get serverChange;
  String get serverRemoveTitle;
  String get serverRemoveText;
  String get serverRemove;
  String get serverRemoved;
  String get serverTry;
  String get serverTrying;
  String get serverAnswers;
  String get serverNoAnswer;
  String get serverTryLater;

  /// In the sheet at a meeting. [host] is null without a server.
  String meetSameServer(String? host);

  // Tor via Orbot (0019, "Texter i appen").
  String get torHeading;
  String get torUse;
  String get torText;
  String torPort(int port);
  String get torPortChange;
  String get torPortTitle;
  String get torPortHint;
  String get torPortError;
  String get fetchHeading;
  String get fetchText;
  String fetchInterval(FetchInterval interval);

  /// Under the choice [FetchInterval.direct], and what goes for the others
  /// (0016, "Texter i appen").
  String get fetchDirectText;
  String get fetchSeparateText;

  /// "Var 45:e sekund", "Var 2:a minut", "Varje minut": how an interval is
  /// said in the app.
  String describeInterval(Duration every);
  String get customIntervalChange;
  String get customIntervalTitle;
  String get customIntervalHint;
  String get customIntervalError;

  /// The warning when the interval is too short for the contacts (F19).
  /// The real interval is rounded up: never shorter than the app keeps to.
  String fetchTooOften(int mailboxes, Duration real);

  // Utseende.
  String get appearanceTitle;
  String get themeHeading;
  String themeChoice(ThemeChoice theme);
  String get textSizeHeading;

  /// The language's own name, the same in both tables' choices, so that
  /// someone who chose the wrong language finds the way back.
  String get languageName;
  String get languageHeading;
  String languageChoice(AppLanguage language);

  // Shown without a page: see [current].
  String get lockPromptTitle;
  String get lockPromptText;
  String get appError;
  String licenseFont(String font);
  String get licenseRust;
  String get licenseAndroid;
  String get licenseZxing;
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

  // Chattar, under Inställningar.
  String get deleteAllChats;
  String get deleteAllText;
  String get deleteAllConfirmTitle;
  String get deleteAllConfirmText;
  String get deleteAllDone;
  String get delete;
  String get block;
  String get blockText;
  String blockContact(String name);
  String blockTitle(String name);
  String blockConfirm(String name);
  String get deleteContactHeading;
  String get deleteContactText;
  String deleteContact(String name);
  String deleteContactTitle(String name);
  String deleteContactConfirm(String name);
  String deleteContactDone(String name);

  // Om SHA.
  String get aboutTitle;
  String get versionHeading;
  String get versionReading;
  String get versionUnreadable;
  String get technicalInfo;

  /// What "Teknisk information" says.
  TechnicalInfo get technical;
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
