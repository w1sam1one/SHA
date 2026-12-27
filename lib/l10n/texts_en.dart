import '../features/background/background_service.dart';
import '../crypto/crypto.dart';
import '../features/qr/contact_code.dart';
import '../features/transport/transport_settings.dart';
import 'app_texts.dart';
import 'technical_en.dart';
import 'technical_info.dart';

/// The app's texts in English (0022 (B2)). Not shown until the owner has
/// approved them and English is turned on (`lib/app/app.dart`). The same
/// wording rules as in Swedish (0002, "Formuleringar i appen";
/// `test/security/wording_test.dart`).
final class EnTexts extends AppTexts {
  const EnTexts();

  @override
  String cryptoError(CryptoErrorKind kind) => switch (kind) {
    CryptoErrorKind.deviceLocked =>
      'The phone is locked. Unlock it and try again.',
    CryptoErrorKind.keyInvalidated =>
      'The key in the phone\'s secure storage is no longer valid.',
    CryptoErrorKind.corrupt => 'Encrypted data could not be verified.',
    CryptoErrorKind.entropy =>
      'The phone\'s random source gave an invalid result. Try again.',
    CryptoErrorKind.invalidInput => 'Invalid key or data.',
    CryptoErrorKind.unavailable =>
      'The phone\'s secure storage is not responding. Unlock the phone and '
          'try again.',
  };
  @override
  String get errorGeneric => 'Something went wrong.';

  @override
  String get cancel => 'Cancel';
  @override
  String get save => 'Save';
  @override
  String get close => 'Close';

  @override
  String get tryAgain => 'Try again';

  @override
  String get welcomeTitle => 'Your identity has been created';
  @override
  String get welcomeText =>
      'SHA has created a unique key for you, right on the phone. The secret '
      'part never leaves the device – only you own it.';
  @override
  String keyProtection(KeyProtection protection) {
    final where = switch (protection.level) {
      KeyProtectionLevel.strongBox =>
        'The key is stored encrypted with a key in a separate security chip',
      KeyProtectionLevel.trustedEnvironment =>
        'The key is stored encrypted with a key in the phone\'s isolated '
            'security environment',
      KeyProtectionLevel.secureHardware =>
        'The key is stored encrypted with a key in the phone\'s security '
            'hardware',
      KeyProtectionLevel.software || KeyProtectionLevel.unknown =>
        'Warning: the phone has no security hardware for the key',
    };
    return protection.deviceSecure
        ? where
        : '$where – but there is no screen lock';
  }

  @override
  String get keyProtectionChecking => 'Checking the phone\'s secure storage …';
  @override
  String get welcomeNoNumber => 'No phone number or email needed';
  @override
  String get welcomeContacts =>
      'Contacts are only added when you scan each other\'s QR codes. Do it '
      'when you meet in person.';
  @override
  String get continueButton => 'Continue';
  @override
  String get whatIsIdentity => 'What is my identity?';
  @override
  String get identityExplained =>
      'Your identity is a fingerprint of one of your keys. It is not '
      'secret. When you meet, you compare the verification code (20 '
      'digits), so that you know the key that encrypts the messages belongs '
      'to the right person.';
  @override
  String get identityHeading => 'YOUR IDENTITY';

  @override
  String get recoveryTitle => 'Your identity cannot be opened';
  @override
  String get recoveryText =>
      'Either the key that protects your identity is no longer on the '
      'phone, or what was saved with it is damaged. It cannot be brought '
      'back. You can try again, or create a new identity.';
  @override
  String get recoveryWorking => 'Deleting and creating a new identity';
  @override
  String get recoveryStartOver => 'Create a new identity…';
  @override
  String get recoveryConfirmTitle => 'Delete and create a new identity?';
  @override
  String get recoveryConfirmText =>
      'Your identity, your contacts and your messages are deleted from '
      'this phone. You will have to meet again and scan each other\'s QR '
      'codes. This cannot be undone.';
  @override
  String get recoveryUnderstood =>
      'I understand that my contacts will have to meet me again';
  @override
  String get recoveryConfirm => 'Delete and create new';

  @override
  String get lockedTitle => 'SHA is locked';
  @override
  String get lockedText =>
      'Unlock with the phone\'s own lock, for example fingerprint or PIN.';
  @override
  String get unlock => 'Unlock';

  @override
  String get homeNoScreenLock =>
      'The phone has no screen lock. Without one, whoever holds the phone '
      'can read your messages. Set a PIN, a pattern or a password.';
  @override
  String get keyNeedsScreenLock =>
      'The phone has no screen lock. On some phones SHA cannot make or open '
      'its key without one. Set a PIN, a pattern or a password in the '
      'phone\'s settings and try again.';
  @override
  String get homeNoSecureHardware =>
      'The phone has no security hardware for keys. Your key is protected '
      'by software only.';

  @override
  String get chatsTitle => 'Chats';
  @override
  String get chatsEmpty =>
      'No chats yet. Open a contact to write your first message.';
  @override
  String messageCount(int count) =>
      count == 1 ? '1 message' : '$count messages';

  @override
  String unreadCount(int count) =>
      count == 1 ? '1 new message' : '$count new messages';
  @override
  String newMessageFrom(String name) => 'New message from $name';
  @override
  String newMessagesFrom(int chats) => 'New messages in $chats chats';
  @override
  String get newMessageShow => 'Show';
  @override
  String get newMessage => 'New message';

  @override
  String get noticeTitle => 'Notices in the app';
  @override
  String get noticeText =>
      'When a message comes while SHA is open, the app shows a notice near '
      'the top of the screen. It does not come when the chat or the list '
      'of chats is already in front, or while you show My QR, scan or meet '
      'over NFC. The list of chats shows which chats have new messages. '
      'The app fetches only while it is open. If you want a notification '
      'when it is closed, turn it on under Settings › Fetching.';
  @override
  String get noticeShow => 'Show a notice for new messages';
  @override
  String get noticeNames => 'Show who wrote';
  @override
  String get noticeNamesText =>
      'Off: the notice only says "New message". The text of the message '
      'is never shown in the notice.';
  @override
  String get noticeVibrate => 'Vibrate briefly';
  @override
  String get noticeVibrateText =>
      'When the notice is shown. The phone\'s own settings decide whether '
      'it is felt.';

  @override
  String get backgroundTitle => 'Fetching';
  @override
  String get backgroundHint =>
      'Only while SHA is open, or in the background too';
  @override
  String get backgroundText =>
      'In the background SHA only asks whether something has come, and '
      'shows the notification "New message". It never shows a name or '
      'text.';
  @override
  String get backgroundOnlyOpen => 'Only while SHA is open';
  @override
  String get backgroundAlso => 'In the background too';
  @override
  String get backgroundEvery => 'Check every';
  @override
  String backgroundMinutes(int minutes) => switch (minutes) {
    60 => '1 hour',
    _ when minutes % 60 == 0 => '${minutes ~/ 60} hours',
    _ => '$minutes minutes',
  };
  @override
  String get backgroundCustom => 'Your own value';
  @override
  String get backgroundCustomHint => 'Minutes, at least 15';
  @override
  String get backgroundCustomError =>
      'Enter a number of minutes, at least 15 and at most 1440 (one day).';
  @override
  String get backgroundConfirmTitle => 'Fetching in the background';
  @override
  String get backgroundConfirmText =>
      'SHA then asks the server every so often whether something has '
      'come, also when the app is closed, and shows the notification "New '
      'message". The message is fetched only when you open SHA. The server '
      'sees the phone\'s IP address at every question, around the clock, '
      'and can work out which mailboxes are yours and recognise your phone '
      'from day to day. With Tor through Orbot it sees less. It still '
      'cannot read anything. Android may delay the notifications to save '
      'battery.';
  @override
  String get backgroundTurnOn => 'Turn on';
  @override
  String get backgroundOnNote =>
      'If you do not open SHA for 3 days the notifications stop until you '
      'open the app again.';
  @override
  String backgroundProblem(BackgroundProblem problem) => switch (problem) {
    BackgroundProblem.noServer => 'Set a server under Settings › Server first.',
    BackgroundProblem.noPermission =>
      'The phone does not let SHA show notifications. Allow notifications '
          'for SHA in the phone\'s settings and try again.',
    BackgroundProblem.unavailable => 'It could not be turned on. Try again.',
  };

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  String day(DateTime t) => '${t.day} ${_months[t.month - 1]}';

  @override
  String get verifiedInPerson => 'Verified in person';
  @override
  String get meetingKeyMissing =>
      'No meeting key. Scan each other\'s QR codes the next time you meet.';
  @override
  String get meetingPeerMustScan =>
      'The meeting is not finished. The new key is used only when you have '
      'both scanned each other\'s QR codes.';
  @override
  String get meetingPeerMustScanNew =>
      'The meeting is not finished. If the other person has not scanned '
      'your QR code, what you write does not arrive.';
  @override
  String get meetingAwaitsConfirmation =>
      'Waiting for the meeting to be confirmed. That happens when you have '
      'both had the app open for a while.';
  @override
  String metOn(DateTime verifiedAt) => 'Met ${day(verifiedAt)}';
  @override
  String verifiedSpoken(DateTime verifiedAt) =>
      '$verifiedInPerson, met ${day(verifiedAt)}';
  @override
  String verifiedSectionTitle(int count) => 'Verified in person · $count';
  @override
  String get identiconLabel => 'Picture worked out from the identity';

  @override
  String get contactMissing => 'The contact does not exist.';

  @override
  String get contactViewTitle => 'Contact';
  @override
  String get contactViewOpen => 'Show the contact';
  @override
  String get nameYouGave => 'The name you gave';
  @override
  String get ownNameHeading => 'Goes by';
  @override
  String ownNameNotChecked(String name) =>
      '$name chose this. It has not been checked.';
  @override
  String get ownImageOnlyHeading => 'Own picture';
  @override
  String contactImageLabel(String name) => 'Picture chosen by $name';
  @override
  String get chatThemeTooltip => 'Theme of the chat';
  @override
  String chatTheme(ChatTheme theme) => switch (theme) {
    ChatTheme.standard => 'Standard',
    ChatTheme.monochrome => 'Black and white',
  };
  @override
  String get messageHint => 'Write a message';
  @override
  String get send => 'Send';
  @override
  String get messageTooLong => 'The message is too long.';
  @override
  String blockedNotice(String name) =>
      'You have blocked $name. The app fetches no messages from $name and '
      'sends none. You unblock under Settings › Chats.';
  @override
  String get chatNoServer =>
      'No server is set yet. Messages are saved and sent once you have '
      'entered the server\'s address under Settings.';
  @override
  String get serverFull =>
      'The message is waiting. The server has no room for it right now. The '
      'app will try again.';
  @override
  String get serverBusy =>
      'The server is busy. The app will try again in a while.';
  @override
  String get torNoOrbot =>
      'The app cannot reach Orbot. Start Orbot, or turn off Tor under '
      'Settings.';

  static const String _meetAgain =
      'If it happens again, meet and scan each other\'s QR codes anew.';

  @override
  List<String> failureNotices(String name, OlmFailureCounts counts) => [
    if (counts.unreadable == 1)
      'A message from $name could not be read. $_meetAgain',
    if (counts.unreadable > 1)
      '${counts.unreadable} messages from $name could not be read. '
          '$_meetAgain',
    if (counts.tooLate > 0)
      'An older message from $name arrived too late and cannot be read.',
    if (counts.gapTooBig > 0)
      'Some messages from $name are missing. Ask $name to write again.',
  ];
  @override
  String chatEncrypted(String name) =>
      'Messages are encrypted. Only you and $name can read them.';
  @override
  String get messageUnreadable => 'The message could not be read.';
  @override
  String notSentYet(String time) => 'Not sent yet · $time';
  @override
  String notTaken(String time) => 'The server did not accept it · $time';
  @override
  String get notTakenRemove => 'Remove';
  @override
  String get notTakenRemoveTitle => 'Remove the message?';
  @override
  String get notTakenRemoveText =>
      'The server has answered that it does not accept it. If you remove it, '
      'it leaves the chat and is not sent.';
  @override
  String maybeNotReceived(String time) => 'May not have arrived · $time';
  @override
  String maybeNotReceivedText(String name) =>
      'The server deletes a message that has not been fetched within 48 '
      'hours. The app does not know whether $name fetched what you sent in '
      'time. If you both have read receipts on, you see when a message has '
      'been read.';

  @override
  String get receiptSent => 'Sent';
  @override
  String get receiptRead => 'Read';
  @override
  String get readReceiptsHeading => 'Read receipts';
  @override
  String get readReceipts => 'Send and show read receipts';
  @override
  String get readReceiptsText =>
      'Off from the start. On: your contacts see that you have read their '
      'messages, and you see that they have read yours. Only with '
      'contacts who have turned it on too. The receipt is sent encrypted, '
      'like an ordinary message.';
  @override
  String waitsForMeeting(String time) => 'Waiting for the meeting · $time';

  @override
  String get sendImage => 'Send picture';
  @override
  String get sendImageText =>
      'The app remakes the picture before it is sent. It gets smaller, and '
      'location and other information in the picture file do not come '
      'along.';
  @override
  String get imageLabel => 'Picture';
  @override
  String get imageGone => 'The picture cannot be shown.';
  @override
  String imageReceiving(int count) => count == 1
      ? 'The picture is being received …'
      : '$count pictures are being received …';
  @override
  String imageIncomplete(String name) =>
      'A picture from $name did not arrive in full.';
  @override
  String imageUnreadable(String name) =>
      'A picture from $name could not be shown.';

  @override
  String get recordVoice => 'Record voice message';
  @override
  String get recordVoiceHint => 'Hold the button to record a voice message.';
  @override
  String get voiceExplain =>
      'SHA needs the microphone to record voice messages. It is used only '
      'while you hold the button. The sound is sent and kept only '
      'encrypted.';
  @override
  String get voiceDenied =>
      'The microphone is turned off for SHA. You can give permission in '
      'the phone\'s settings.';
  @override
  String voiceRecording(String time) => 'Recording … $time';
  @override
  String get voiceLeft => 'Room left';
  @override
  String get voiceFull =>
      'A voice message cannot be longer than this. Let go of the button.';
  @override
  String get voiceDiscarded => 'The recording was stopped and thrown away.';
  @override
  String get voiceFailed => 'Could not record.';
  @override
  String get voiceLabel => 'Voice message';
  @override
  String get voicePlay => 'Play';
  @override
  String get voiceStop => 'Stop';
  @override
  String get voiceGone => 'The voice message cannot be played.';
  @override
  String voiceReceiving(int count) => count == 1
      ? 'The voice message is being received …'
      : '$count voice messages are being received …';
  @override
  String voiceIncomplete(String name) =>
      'A voice message from $name did not arrive in full.';
  @override
  String voiceUnreadable(String name) =>
      'A voice message from $name could not be played.';

  @override
  String get contactsTitle => 'Contacts';
  @override
  String get scan => 'Scan';
  @override
  String get contactsSearch => 'Search contacts';
  @override
  String get contactsEmptyTitle => 'No contacts yet';
  @override
  String get contactsEmptyText =>
      'Meet the person, scan each other\'s QR codes and compare the '
      'verification code.';

  @override
  String get myQr => 'My QR';
  @override
  String get myQrLetScan => 'Let the person you meet scan the code';
  @override
  String get myQrSemantics => 'QR code with your identity';
  @override
  String get myQrIdentity => 'Your identity';
  @override
  String get myQrKeepPrivate =>
      'The code is secret and is only for this meeting. Show it only to '
      'the person you meet, and let no one else see or photograph the '
      'screen.';
  @override
  String get myQrReply =>
      'This is your reply to the person you just scanned. Let that person '
      'scan the code, and compare the verification code.';
  @override
  String get myQrNewCode => 'New code';
  @override
  String get myQrScanOther => 'Scan a contact\'s code';
  @override
  String get myQrHidden => 'The code is hidden';
  @override
  String get myQrUnlockToShow => 'Unlock to show';
  @override
  String get myQrHoldToShow => 'Hold to show';
  @override
  String get myQrShowForAWhile => 'show the code for 10 seconds';
  @override
  String get myQrPromptTitle => 'Show your QR code';

  @override
  String get nfcHoldTogether => 'Hold the phones together';
  @override
  String get nfcOnlyFaceToFace =>
      'Only hold your phone to the phone of the person in front of you. '
      'The camera is safest: NFC can be overheard at close range.';
  @override
  String get nfcPromptTitle => 'Turn on NFC for the meeting';
  @override
  String get nfcBackToBack => 'Hold the phones back to back.';
  @override
  String nfcSecondsLeft(int seconds) => 'Turns off in $seconds s';
  @override
  String get nfcNotFound =>
      'No phone was found. Try again or show the QR code.';
  @override
  String get nfcOff =>
      "NFC is off. Turn it on in the phone's settings, "
      'or show the QR code.';
  @override
  String get nfcSettings => 'Settings';
  @override
  String get nfcBroken =>
      'The exchange did not finish. Hold the phones together again.';
  @override
  String get nfcDone => 'Done. Compare the code.';

  @override
  String get scanTitle => 'Scan contact';
  @override
  String get torch => 'Flashlight';
  @override
  String get scanChecking => 'Checking the code …';
  @override
  String get scanAim =>
      'Point the camera at your contact\'s QR code in the SHA app.';
  @override
  String get scanOwnCode => 'That is your own code.';
  @override
  String scanMismatch(String name) =>
      'The code does not match the one you have saved as $name. '
      'Scan again when you meet.';
  @override
  String scanAlreadyContact(String name) =>
      '$name is already one of your contacts.';
  @override
  String scanAddressTaken(String name) =>
      'The code has the same address as $name and cannot be added. '
      'Scan your contact\'s own code when you meet.';
  @override
  String get scanInvalidKey => 'The code holds an invalid key.';
  @override
  String scanAdded(String name) => '$name has been added.';
  @override
  String scanMetAgain(String name) => 'The meeting with $name is saved.';
  @override
  String get scanNotThisMeeting =>
      'The code does not belong to this meeting. Show your codes again and '
      'scan each other once more.';
  @override
  String get scanShowMyQr => 'Show my QR';
  @override
  String contactCodeProblem(ContactCodeProblem problem) => switch (problem) {
    ContactCodeProblem.notSha => 'This is not an SHA code.',
    ContactCodeProblem.olderVersion =>
      'The code comes from an older version of SHA. Ask the other person '
          'to update the app.',
    ContactCodeProblem.unsupportedVersion =>
      'The code comes from a version of SHA that is not supported. Update '
          'the app, or ask the other person to update theirs.',
    ContactCodeProblem.damaged => 'The code seems to be damaged. Scan again.',
  };
  @override
  String get cameraDenied =>
      'SHA needs access to the camera to scan QR codes. You can give '
      'permission in the phone\'s settings.';
  @override
  String get cameraNone => 'The phone has no camera that the app can use.';
  @override
  String get cameraFailed => 'The camera could not be started.';

  @override
  String get newContactTitle => 'New contact found';
  @override
  String get newContactName => 'Name of the contact';
  @override
  String get sharedCodeHeading => 'SHARED VERIFICATION CODE';
  @override
  String sharedCodeCheck(String name) =>
      'Check that ${name.isEmpty ? 'the other person\'s' : _possessive(name)} '
      'phone shows exactly the same 20 digits.';
  @override
  String askToScanYou(String name) =>
      'Ask ${name.isEmpty ? 'the other person' : name} to scan your QR code '
      'too, otherwise you cannot write to each other.';
  @override
  String askToScanYouAgain(String name) =>
      'Ask $name to scan your QR code too. The new key is used only when '
      'both have scanned.';
  @override
  String meetAgainTitle(String name) => 'New meeting with $name';
  @override
  String get saveMeetingButton => 'Yes, save';
  @override
  String get codeMismatchButton => 'Does not match';
  @override
  String get addContactButton => 'Yes, add';

  @override
  String get settingsTitle => 'Settings';
  @override
  String get settingsNoServer => 'No server is set';
  @override
  String settingsServerSummary(String host, Duration every) =>
      every < FetchInterval.shortest
      ? '$host · instantly'
      : '$host · ${describeInterval(every).toLowerCase()}';
  @override
  String get settingsAppearanceHint => 'Theme, text size and language';
  @override
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size) =>
      '$languageName · theme ${themeChoice(theme).toLowerCase()} · '
      'text ${textSize(size).toLowerCase()}';
  @override
  String get settingsPrivacyHint => 'The keyboard and the app lock';
  @override
  String get settingsNoticeHint => 'The notice that says something new came';
  @override
  String get settingsChatsHint => 'Delete chats and contacts, block';
  @override
  String get settingsAboutHint => 'Version, fingerprint and licenses';

  @override
  String get aboutYouTitle => 'About you';
  @override
  String get settingsNoOwnName => 'No name';
  @override
  String get aboutYouText =>
      'Your name and your picture are sent encrypted to your contacts. '
      'The server cannot read them. Both are optional.';
  @override
  String get aboutYouWhen =>
      'A new name or picture is sent to your contacts within about an '
      'hour while the app is open, otherwise the next time you open it. '
      'They get it when they open their app. If you remove the name or '
      'the picture, that is sent too.';
  @override
  String get ownNameLabel => 'Your name';
  @override
  String get ownNameSaved => 'The name is saved.';
  @override
  String get ownImageHeading => 'Your picture';
  @override
  String get ownImageNone => 'No picture';
  @override
  String get ownImageChoose => 'Choose a picture';
  @override
  String get ownImageChange => 'Change picture';
  @override
  String get ownImageRemove => 'Remove the picture';
  @override
  String get ownImageText =>
      'The app remakes the picture before it is saved. It gets smaller, '
      'and location and other information in the picture file do not come '
      'along.';
  @override
  String get ownImageRemoveTitle => 'Remove the picture?';
  @override
  String get ownImageRemoveText =>
      'Your contacts will learn that you have removed the picture. Anyone '
      'who already has it may have saved it, for example by photographing '
      'the screen.';
  @override
  String get ownImageFailed =>
      'The picture could not be used. Choose another one.';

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
      'program does not store your IP address on disk or in logs, but '
      'whoever runs the server can still see and save the traffic. We '
      'recommend a VPN if you do not want the server to see your IP '
      'address.';
  @override
  String get torHeading => 'Tor';
  @override
  String get torUse => 'Use Tor (requires Orbot)';
  @override
  String get torText =>
      'When this is on, the app\'s traffic to the server goes through '
      'Orbot and the Tor network. The server then sees an address in the '
      'Tor network instead of your IP address. It still sees when you send '
      'and fetch, and how large the packets are. If Orbot is not running, '
      'the app sends and fetches nothing.';
  @override
  String torPort(int port) => 'Orbot\'s port: $port';
  @override
  String get torPortChange => 'Change port';
  @override
  String get torPortTitle => 'Orbot\'s port';
  @override
  String get torPortHint => 'A number from 1 to 65535';
  @override
  String get torPortError => 'Enter a number from 1 to 65535.';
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
  String get serverSame =>
      'You and the person you write with must have the same server address. '
      'If they differ, nothing arrives, and neither of you is told why.';
  @override
  String get serverChangeTitle => 'Change server?';
  @override
  String get serverChangeText =>
      'Your contacts can only reach you if they change to the same address. '
      'Tell them before you change. What waits on the old server is not '
      'fetched.';
  @override
  String get serverChange => 'Change server';
  @override
  String get serverRemoveTitle => 'Remove the server address?';
  @override
  String get serverRemoveText =>
      'Without a server you can neither send nor fetch messages. What you '
      'already have in the app stays.';
  @override
  String get serverRemove => 'Remove';
  @override
  String get serverRemoved => 'The address is removed.';
  @override
  String get serverTry => 'Test the connection';
  @override
  String get serverTrying => 'Testing …';
  @override
  String get serverAnswers => 'The server answers.';
  @override
  String get serverNoAnswer =>
      'No SHA server answers at the address. Check the address and that the '
      'phone has internet.';
  @override
  String get serverTryLater =>
      'The server is too busy right now. Try again in a while.';
  @override
  String meetSameServer(String? host) => host == null
      ? 'You have no server set. You both need the same address under '
            'Settings › Server to write to each other.'
      : 'Your server is $host. The other person needs the same one, or '
            'nothing arrives.';
  @override
  String get fetchHeading => 'Fetch new messages';
  @override
  String get fetchText =>
      'The app only fetches while it is open: once when you open it, and '
      'then as often as you choose here. If you want a notification when '
      'the app is closed, turn it on under Settings › Fetching.';
  @override
  String fetchInterval(FetchInterval interval) => switch (interval) {
    FetchInterval.direct => 'Instantly (while the app is open)',
    FetchInterval.one => 'Every minute',
    FetchInterval.five => 'Every 5 minutes',
    FetchInterval.fifteen => 'Every 15 minutes',
    FetchInterval.sixty => 'Every hour',
    FetchInterval.custom => 'Custom value',
  };
  @override
  String get fetchDirectText =>
      'The app keeps one request open at the server and fetches all your '
      'mailboxes in that request. New messages are fetched as soon as the '
      'server has them, while the app is open. The server then sees that '
      'the mailboxes belong together, even if your IP address changes, and '
      'that goes for your contacts\' mailboxes to you too.';
  @override
  String get fetchSeparateText =>
      'With every choice except "Instantly" each mailbox is fetched by '
      'itself, at a random time.';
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
  String get customIntervalChange => 'Change custom value';
  @override
  String get customIntervalTitle => 'Custom value';
  @override
  String get customIntervalHint => 'Number of seconds, at least 60';
  @override
  String get customIntervalError =>
      'Enter a number of seconds, from 60 to 86,400 (one day).';
  @override
  String fetchTooOften(int mailboxes, Duration real) =>
      'The app fetches $mailboxes mailboxes for your contacts and '
      'stays under the server\'s limit of 120 requests a minute from the '
      'same IP address, which you may share with others on the same network '
      'or VPN. So the app fetches less often than you have chosen: about '
      '${describeInterval(AppTexts.wholeSeconds(real)).toLowerCase()}.';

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
  String get languageName => 'English';
  @override
  String get languageHeading => 'Language';
  @override
  String languageChoice(AppLanguage language) => switch (language) {
    AppLanguage.system => 'Same as the phone',
    AppLanguage.sv => 'Svenska',
    AppLanguage.en => 'English',
  };

  @override
  String get lockPromptTitle => 'Unlock SHA';
  @override
  String get lockPromptText => "Use the phone's screen lock.";
  @override
  String get appError => 'Something went wrong in the app.';
  @override
  String licenseFont(String font) => '$font (font)';
  @override
  String get licenseRust => 'Rust packages in the encryption library';
  @override
  String get licenseAndroid => 'Android libraries';
  @override
  String get licenseZxing => 'ZXing (the QR decoding)';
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
  String get deleteAllChats => 'Delete all chats';
  @override
  String get deleteAllText =>
      'Removes all messages in all chats from the app. The contacts stay.';
  @override
  String get deleteAllConfirmTitle => 'Delete all chats?';
  @override
  String get deleteAllConfirmText =>
      'All messages in all chats are removed from the app, also those you '
      'have not read. The contacts stay. This cannot be undone.\n\n'
      'What you have written but not sent yet is also removed and is not '
      'sent.';
  @override
  String get deleteContactHeading => 'Delete a contact';
  @override
  String get deleteContactText =>
      'Removes the contact, the chat and the keys from when you met. To '
      "write to each other again you need to meet and scan each other's "
      'codes again.';
  @override
  String deleteContact(String name) => 'Delete $name';
  @override
  String deleteContactTitle(String name) => 'Delete $name?';
  @override
  String deleteContactConfirm(String name) =>
      'The contact, all messages in the chat and the keys from when you met '
      'are removed from the app, also what you have written but not sent '
      'yet. This cannot be undone.\n\n'
      'SHA tells $name nothing. $name still has you as a contact, but the '
      'app no longer fetches what $name sends. To write to each other again '
      "you need to meet and scan each other's codes again.";
  @override
  String deleteContactDone(String name) => '$name is deleted.';
  @override
  String get deleteAllDone => 'All chats are deleted.';
  @override
  String get delete => 'Delete';
  @override
  String get block => 'Block';
  @override
  String get blockText =>
      'You get no messages from a blocked contact, and the app sends none '
      'to it. The contact stays.';
  @override
  String blockContact(String name) => 'Block $name';
  @override
  String blockTitle(String name) => 'Block $name?';
  @override
  String blockConfirm(String name) =>
      'The app fetches no messages from $name while the contact is blocked. '
      'What $name sends meanwhile stays on the server for at most 48 hours. '
      'When you have unblocked, the next fetch shows what is still there, '
      'and what is older is gone. What you have written but not sent yet is '
      'sent only when you unblock. SHA says nothing to $name, but the server '
      'can see that the app does not fetch what $name sends.';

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
  TechnicalInfo get technical => technicalEn;
  @override
  String get technicalInfoHint => 'How the app encrypts, stores and sends';
  @override
  String get licenses => 'Licenses';
  @override
  String get licensesHint => 'Software and fonts that SHA is built on';
}

/// "Erik's", and "Jonas's".
String _possessive(String name) => "$name's";
