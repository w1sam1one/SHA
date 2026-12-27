import '../features/background/background_service.dart';
import '../crypto/crypto.dart';
import '../features/qr/contact_code.dart';
import '../features/transport/transport_settings.dart';
import 'app_texts.dart';
import 'technical_sv.dart';
import 'technical_info.dart';

/// The app's texts in Swedish: everyday Swedish, and by 0002,
/// "Formuleringar i appen".
final class SvTexts extends AppTexts {
  const SvTexts();

  @override
  String cryptoError(CryptoErrorKind kind) => switch (kind) {
    CryptoErrorKind.deviceLocked =>
      'Telefonen är låst. Lås upp den och försök igen.',
    CryptoErrorKind.keyInvalidated =>
      'Nyckeln i telefonens säkra lagring är inte längre giltig.',
    CryptoErrorKind.corrupt => 'Krypterad data kunde inte verifieras.',
    CryptoErrorKind.entropy =>
      'Telefonens slumpkälla gav ett ogiltigt resultat. Försök igen.',
    CryptoErrorKind.invalidInput => 'Ogiltig nyckel eller data.',
    CryptoErrorKind.unavailable =>
      'Telefonens säkra lagring svarar inte. Lås upp telefonen och försök '
          'igen.',
  };
  @override
  String get errorGeneric => 'Något gick fel.';

  @override
  String get cancel => 'Avbryt';
  @override
  String get save => 'Spara';
  @override
  String get close => 'Stäng';

  @override
  String get tryAgain => 'Försök igen';

  @override
  String get welcomeTitle => 'Din identitet är skapad';
  @override
  String get welcomeText =>
      'SHA har skapat en unik nyckel åt dig, direkt i telefonen. '
      'Den hemliga delen lämnar aldrig enheten – det är bara du '
      'som äger den.';
  @override
  String keyProtection(KeyProtection protection) {
    final where = switch (protection.level) {
      KeyProtectionLevel.strongBox =>
        'Nyckeln sparas krypterad med en nyckel i ett separat säkerhetschip',
      KeyProtectionLevel.trustedEnvironment =>
        'Nyckeln sparas krypterad med en nyckel i telefonens isolerade '
            'säkerhetsmiljö',
      KeyProtectionLevel.secureHardware =>
        'Nyckeln sparas krypterad med en nyckel i telefonens '
            'säkerhetshårdvara',
      KeyProtectionLevel.software || KeyProtectionLevel.unknown =>
        'Varning: telefonen saknar säkerhetshårdvara för nyckeln',
    };
    return protection.deviceSecure ? where : '$where – men skärmlås saknas';
  }

  @override
  String get keyProtectionChecking => 'Kontrollerar telefonens säkra lagring …';
  @override
  String get welcomeNoNumber => 'Inget telefonnummer eller e-post behövs';
  @override
  String get welcomeContacts =>
      'Kontakter läggs bara till genom att ni skannar varandras '
      'QR-koder. Gör det när ni ses på riktigt.';
  @override
  String get continueButton => 'Fortsätt';
  @override
  String get whatIsIdentity => 'Vad är min identitet?';
  @override
  String get identityExplained =>
      'Din identitet är ett fingeravtryck av en av dina nycklar. Det är '
      'inte hemligt. När ni ses jämför ni kontrollkoden (20 siffror), så '
      'att ni vet att nyckeln som krypterar meddelandena tillhör rätt '
      'person.';
  @override
  String get identityHeading => 'DIN IDENTITET';

  @override
  String get recoveryTitle => 'Din identitet kan inte öppnas';
  @override
  String get recoveryText =>
      'Antingen finns nyckeln som skyddar din identitet i '
      'telefonen inte längre, eller så är det som sparats med den '
      'skadat. Det går inte att få tillbaka. Du kan försöka igen, '
      'eller skapa en ny identitet.';
  @override
  String get recoveryWorking => 'Raderar och skapar ny identitet';
  @override
  String get recoveryStartOver => 'Skapa ny identitet…';
  @override
  String get recoveryConfirmTitle => 'Radera och skapa ny identitet?';
  @override
  String get recoveryConfirmText =>
      'Din identitet, dina kontakter och dina meddelanden raderas från '
      'den här telefonen. Ni måste träffas igen och skanna varandras '
      'QR-koder. Det går inte att ångra.';
  @override
  String get recoveryUnderstood =>
      'Jag förstår att mina kontakter måste träffa mig igen';
  @override
  String get recoveryConfirm => 'Radera och skapa ny';

  @override
  String get lockedTitle => 'SHA är låst';
  @override
  String get lockedText =>
      'Lås upp med telefonens eget lås, till exempel '
      'fingeravtryck eller PIN-kod.';
  @override
  String get unlock => 'Lås upp';

  @override
  String get homeNoScreenLock =>
      'Telefonen har inget skärmlås. Utan skärmlås kan den som har '
      'telefonen i handen läsa dina meddelanden. Ställ in en PIN-kod, '
      'ett mönster eller ett lösenord.';
  @override
  String get keyNeedsScreenLock =>
      'Telefonen har inget skärmlås. På en del telefoner kan SHA inte skapa '
      'eller öppna sin nyckel utan ett. Ställ in en PIN-kod, ett mönster '
      'eller ett lösenord i telefonens inställningar och försök igen.';
  @override
  String get homeNoSecureHardware =>
      'Telefonen saknar säkerhetshårdvara för nycklar. Din nyckel '
      'skyddas bara av mjukvara.';

  @override
  String get chatsTitle => 'Chattar';
  @override
  String get chatsEmpty =>
      'Inga chattar än. Öppna en kontakt för att skriva ditt första '
      'meddelande.';
  @override
  String messageCount(int count) =>
      count == 1 ? '1 meddelande' : '$count meddelanden';

  @override
  String unreadCount(int count) =>
      count == 1 ? '1 nytt meddelande' : '$count nya meddelanden';
  @override
  String newMessageFrom(String name) => 'Nytt meddelande från $name';
  @override
  String newMessagesFrom(int chats) => 'Nya meddelanden i $chats chattar';
  @override
  String get newMessageShow => 'Visa';
  @override
  String get newMessage => 'Nytt meddelande';

  @override
  String get noticeTitle => 'Notiser i appen';
  @override
  String get noticeText =>
      'När det kommer ett meddelande medan SHA är öppen visar appen en ruta '
      'upptill på skärmen. Den kommer inte när chatten eller chattlistan '
      'redan är framme, och inte när du visar Min QR, skannar eller möts '
      'med NFC. Chattlistan visar vilka chattar som har nya meddelanden. '
      'Appen hämtar bara när den är öppen. Vill du ha en notis när den är '
      'stängd slår du på det under Inställningar › Hämtning.';
  @override
  String get noticeShow => 'Visa en ruta för nya meddelanden';
  @override
  String get noticeNames => 'Visa vem som skrev';
  @override
  String get noticeNamesText =>
      'Av: rutan säger bara "Nytt meddelande". Texten i meddelandet visas '
      'aldrig i rutan.';
  @override
  String get noticeVibrate => 'Vibrera kort';
  @override
  String get noticeVibrateText =>
      'När rutan visas. Telefonens egna inställningar avgör om det känns.';

  @override
  String get backgroundTitle => 'Hämtning';
  @override
  String get backgroundHint =>
      'Bara när SHA är öppen, eller också i bakgrunden';
  @override
  String get backgroundText =>
      'I bakgrunden frågar SHA bara om det har kommit något, och visar '
      'notisen "Nytt meddelande". Den visar aldrig namn eller text.';
  @override
  String get backgroundOnlyOpen => 'Bara när SHA är öppen';
  @override
  String get backgroundAlso => 'Också i bakgrunden';
  @override
  String get backgroundEvery => 'Kolla var';
  @override
  String backgroundMinutes(int minutes) => switch (minutes) {
    60 => '1 timme',
    _ when minutes % 60 == 0 => '${minutes ~/ 60} timmar',
    _ => '$minutes minuter',
  };
  @override
  String get backgroundCustom => 'Eget värde';
  @override
  String get backgroundCustomHint => 'Minuter, minst 15';
  @override
  String get backgroundCustomError =>
      'Skriv ett antal minuter, minst 15 och högst 1440 (ett dygn).';
  @override
  String get backgroundConfirmTitle => 'Hämtning i bakgrunden';
  @override
  String get backgroundConfirmText =>
      'SHA frågar då servern med jämna mellanrum om det har kommit något, '
      'också när appen är stängd, och visar notisen "Nytt meddelande". '
      'Meddelandet hämtas först när du öppnar SHA. Servern ser telefonens '
      'IP-adress vid varje fråga, dygnet runt, och kan räkna ut vilka '
      'brevlådor som är dina och känna igen din telefon från dag till dag. '
      'Med Tor via Orbot ser den mindre. Den kan fortfarande inte läsa '
      'något. Android kan fördröja notiserna för att spara batteri.';
  @override
  String get backgroundTurnOn => 'Slå på';
  @override
  String get backgroundOnNote =>
      'Öppnar du inte SHA på 3 dygn slutar notiserna tills du öppnar appen '
      'igen.';
  @override
  String backgroundProblem(BackgroundProblem problem) => switch (problem) {
    BackgroundProblem.noServer =>
      'Ställ in en server under Inställningar › Server först.',
    BackgroundProblem.noPermission =>
      'Telefonen låter inte SHA visa notiser. Tillåt notiser för SHA i '
          'telefonens inställningar och försök igen.',
    BackgroundProblem.unavailable => 'Det gick inte att slå på. Försök igen.',
  };

  static const _months = [
    'jan',
    'feb',
    'mars',
    'apr',
    'maj',
    'juni',
    'juli',
    'aug',
    'sep',
    'okt',
    'nov',
    'dec',
  ];

  @override
  String day(DateTime t) => '${t.day} ${_months[t.month - 1]}';

  @override
  String get verifiedInPerson => 'Verifierad i person';
  @override
  String get meetingKeyMissing =>
      'Saknar mötesnyckel. Skanna varandras QR-koder nästa gång ni ses.';
  @override
  String get meetingPeerMustScan =>
      'Mötet är inte klart. Den nya nyckeln gäller först när ni båda har '
      'skannat varandras QR-koder.';
  @override
  String get meetingPeerMustScanNew =>
      'Mötet är inte klart. Har den andra inte skannat din QR-kod kommer '
      'det du skriver inte fram.';
  @override
  String get meetingAwaitsConfirmation =>
      'Väntar på att mötet bekräftas. Det sker när ni båda har haft appen '
      'öppen en stund.';
  @override
  String metOn(DateTime verifiedAt) => 'Möttes ${day(verifiedAt)}';
  @override
  String verifiedSpoken(DateTime verifiedAt) =>
      '$verifiedInPerson, möttes ${day(verifiedAt)}';
  @override
  String verifiedSectionTitle(int count) => 'Verifierade i person · $count';
  @override
  String get identiconLabel => 'Bild som räknas fram ur identiteten';

  @override
  String get contactMissing => 'Kontakten finns inte.';

  @override
  String get contactViewTitle => 'Kontakt';
  @override
  String get contactViewOpen => 'Visa kontakten';
  @override
  String get nameYouGave => 'Namnet du gav';
  @override
  String get ownNameHeading => 'Kallar sig';
  @override
  String ownNameNotChecked(String name) =>
      'Det här har $name valt själv. Det är inte kontrollerat.';
  @override
  String get ownImageOnlyHeading => 'Egen bild';
  @override
  String contactImageLabel(String name) => 'Bild som $name har valt';
  @override
  String get chatThemeTooltip => 'Chattens tema';
  @override
  String chatTheme(ChatTheme theme) => switch (theme) {
    ChatTheme.standard => 'Standard',
    ChatTheme.monochrome => 'Svartvitt',
  };
  @override
  String get messageHint => 'Skriv ett meddelande';
  @override
  String get send => 'Skicka';
  @override
  String get messageTooLong => 'Meddelandet är för långt.';
  @override
  String blockedNotice(String name) =>
      'Du har blockerat $name. Appen hämtar inga meddelanden från $name och '
      'skickar inga. Du avblockerar under Inställningar › Chattar.';
  @override
  String get chatNoServer =>
      'Ingen server är inställd än. Meddelanden sparas och skickas när '
      'du har skrivit in serverns adress under Inställningar.';
  @override
  String get serverFull =>
      'Meddelandet väntar. Servern har inte plats för det just nu. Appen '
      'försöker igen.';
  @override
  String get serverBusy =>
      'Servern är upptagen. Appen försöker igen om en stund.';
  @override
  String get torNoOrbot =>
      'Appen når inte Orbot. Starta Orbot, eller stäng av Tor under '
      'Inställningar.';

  static const String _meetAgain =
      'Händer det igen, träffas och skanna varandras QR-koder på nytt.';

  @override
  List<String> failureNotices(String name, OlmFailureCounts counts) => [
    if (counts.unreadable == 1)
      'Ett meddelande från $name kunde inte läsas. $_meetAgain',
    if (counts.unreadable > 1)
      '${counts.unreadable} meddelanden från $name kunde inte läsas. '
          '$_meetAgain',
    if (counts.tooLate > 0)
      'Ett äldre meddelande från $name kom fram för sent och kan inte läsas.',
    if (counts.gapTooBig > 0)
      'Några meddelanden från $name saknas. Be $name skriva igen.',
  ];
  @override
  String chatEncrypted(String name) =>
      'Meddelanden är krypterade. Bara du och $name kan läsa dem.';
  @override
  String get messageUnreadable => 'Meddelandet kunde inte läsas.';
  @override
  String notSentYet(String time) => 'Inte skickat än · $time';
  @override
  String notTaken(String time) => 'Servern tog inte emot det · $time';
  @override
  String get notTakenRemove => 'Ta bort';
  @override
  String get notTakenRemoveTitle => 'Ta bort meddelandet?';
  @override
  String get notTakenRemoveText =>
      'Servern har svarat att den inte tar emot det. Tar du bort det '
      'försvinner det från chatten och skickas inte.';
  @override
  String maybeNotReceived(String time) => 'Kom kanske inte fram · $time';
  @override
  String maybeNotReceivedText(String name) =>
      'Servern raderar ett meddelande som inte har hämtats inom 48 timmar. '
      'Appen vet inte om $name hann hämta det du skickade. Har ni båda '
      'läskvitton på ser du när ett meddelande är läst.';

  @override
  String get receiptSent => 'Skickat';
  @override
  String get receiptRead => 'Läst';
  @override
  String get readReceiptsHeading => 'Läskvitton';
  @override
  String get readReceipts => 'Skicka och visa läskvitton';
  @override
  String get readReceiptsText =>
      'Av från början. På: dina kontakter ser att du har läst deras '
      'meddelanden, och du ser att de har läst dina. Det gäller bara '
      'kontakter som också har slagit på det. Kvittot skickas krypterat, '
      'som ett vanligt meddelande.';
  @override
  String waitsForMeeting(String time) => 'Väntar på mötet · $time';

  @override
  String get sendImage => 'Skicka bild';
  @override
  String get sendImageText =>
      'Appen gör om bilden innan den skickas. Den blir mindre, och '
      'platsuppgifter och annan information i bildfilen följer inte med.';
  @override
  String get imageLabel => 'Bild';
  @override
  String get imageGone => 'Bilden kan inte visas.';
  @override
  String imageReceiving(int count) =>
      count == 1 ? 'Bilden tas emot …' : '$count bilder tas emot …';
  @override
  String imageIncomplete(String name) =>
      'En bild från $name kom inte fram helt.';
  @override
  String imageUnreadable(String name) => 'En bild från $name kunde inte visas.';

  @override
  String get recordVoice => 'Spela in röstmeddelande';
  @override
  String get recordVoiceHint =>
      'Håll in knappen för att spela in ett röstmeddelande.';
  @override
  String get voiceExplain =>
      'SHA behöver mikrofonen för att spela in röstmeddelanden. Den används '
      'bara medan du håller in knappen. Ljudet skickas och sparas bara '
      'krypterat.';
  @override
  String get voiceDenied =>
      'Mikrofonen är avstängd för SHA. Du kan ge behörighet i telefonens '
      'inställningar.';
  @override
  String voiceRecording(String time) => 'Spelar in … $time';
  @override
  String get voiceLeft => 'Utrymme kvar';
  @override
  String get voiceFull =>
      'Längre än så kan ett röstmeddelande inte bli. Släpp knappen.';
  @override
  String get voiceDiscarded => 'Inspelningen avbröts och slängdes.';
  @override
  String get voiceFailed => 'Det gick inte att spela in.';
  @override
  String get voiceLabel => 'Röstmeddelande';
  @override
  String get voicePlay => 'Spela upp';
  @override
  String get voiceStop => 'Stoppa';
  @override
  String get voiceGone => 'Röstmeddelandet kan inte spelas upp.';
  @override
  String voiceReceiving(int count) => count == 1
      ? 'Röstmeddelandet tas emot …'
      : '$count röstmeddelanden tas emot …';
  @override
  String voiceIncomplete(String name) =>
      'Ett röstmeddelande från $name kom inte fram helt.';
  @override
  String voiceUnreadable(String name) =>
      'Ett röstmeddelande från $name kunde inte spelas upp.';

  @override
  String get contactsTitle => 'Kontakter';
  @override
  String get scan => 'Skanna';
  @override
  String get contactsSearch => 'Sök bland kontakter';
  @override
  String get contactsEmptyTitle => 'Inga kontakter än';
  @override
  String get contactsEmptyText =>
      'Träffa personen, skanna varandras QR-koder och jämför '
      'kontrollkoden.';

  @override
  String get myQr => 'Min QR';
  @override
  String get myQrLetScan => 'Låt den du möter skanna koden';
  @override
  String get myQrSemantics => 'QR-kod med din identitet';
  @override
  String get myQrIdentity => 'Din identitet';
  @override
  String get myQrKeepPrivate =>
      'Koden är hemlig och gäller bara det här mötet. Visa den bara för '
      'den du träffar, och låt ingen annan se eller fota skärmen.';
  @override
  String get myQrReply =>
      'Det här är ditt svar till den du nyss skannade. Låt den personen '
      'skanna koden, och jämför kontrollkoden.';
  @override
  String get myQrNewCode => 'Ny kod';
  @override
  String get myQrScanOther => 'Skanna en kontakts kod';
  @override
  String get myQrHidden => 'Koden är dold';
  @override
  String get myQrUnlockToShow => 'Lås upp för att visa';
  @override
  String get myQrHoldToShow => 'Håll in för att visa';
  @override
  String get myQrShowForAWhile => 'visa koden i 10 sekunder';
  @override
  String get myQrPromptTitle => 'Visa din QR-kod';

  @override
  String get nfcHoldTogether => 'Håll ihop telefonerna';
  @override
  String get nfcOnlyFaceToFace =>
      'Håll bara ihop telefonen med den du ser framför dig. Kameran är '
      'säkrast: NFC kan avlyssnas på nära håll.';
  @override
  String get nfcPromptTitle => 'Slå på NFC för mötet';
  @override
  String get nfcBackToBack => 'Håll telefonerna rygg mot rygg.';
  @override
  String nfcSecondsLeft(int seconds) => 'Stängs av om $seconds s';
  @override
  String get nfcNotFound =>
      'Ingen telefon hittades. Försök igen eller visa QR-koden.';
  @override
  String get nfcOff =>
      'NFC är avstängt. Slå på det i telefonens inställningar, '
      'eller visa QR-koden.';
  @override
  String get nfcSettings => 'Inställningar';
  @override
  String get nfcBroken => 'Bytet blev inte klart. Håll ihop telefonerna igen.';
  @override
  String get nfcDone => 'Klart. Jämför koden.';

  @override
  String get scanTitle => 'Skanna kontakt';
  @override
  String get torch => 'Ficklampa';
  @override
  String get scanChecking => 'Kontrollerar koden …';
  @override
  String get scanAim => 'Rikta kameran mot din kontakts QR-kod i appen SHA.';
  @override
  String get scanOwnCode => 'Det där är din egen kod.';
  @override
  String scanMismatch(String name) =>
      'Koden stämmer inte med den du har sparat som $name. '
      'Skanna igen när ni ses.';
  @override
  String scanAlreadyContact(String name) =>
      '$name finns redan bland dina kontakter.';
  @override
  String scanAddressTaken(String name) =>
      'Koden har samma adress som $name och kan inte läggas till. '
      'Skanna din kontakts egen kod när ni ses.';
  @override
  String get scanInvalidKey => 'Koden innehåller en ogiltig nyckel.';
  @override
  String scanAdded(String name) => '$name är tillagd.';
  @override
  String scanMetAgain(String name) => 'Mötet med $name är sparat.';
  @override
  String get scanNotThisMeeting =>
      'Koden hör inte till det här mötet. Visa era koder igen och skanna '
      'varandra på nytt.';
  @override
  String get scanShowMyQr => 'Visa min QR';
  @override
  String contactCodeProblem(ContactCodeProblem problem) => switch (problem) {
    ContactCodeProblem.notSha => 'Det här är inte en SHA-kod.',
    ContactCodeProblem.olderVersion =>
      'Koden kommer från en äldre version av SHA. Be den andra uppdatera '
          'appen.',
    ContactCodeProblem.unsupportedVersion =>
      'Koden kommer från en version av SHA som inte stöds. Uppdatera '
          'appen, eller be den andra uppdatera sin.',
    ContactCodeProblem.damaged => 'Koden verkar vara skadad. Skanna igen.',
  };
  @override
  String get cameraDenied =>
      'SHA behöver tillgång till kameran för att skanna QR-koder. '
      'Du kan ge behörighet i telefonens inställningar.';
  @override
  String get cameraNone => 'Telefonen har ingen kamera som appen kan använda.';
  @override
  String get cameraFailed => 'Kameran kunde inte startas.';

  @override
  String get newContactTitle => 'Ny kontakt hittad';
  @override
  String get newContactName => 'Namn på kontakten';
  @override
  String get sharedCodeHeading => 'GEMENSAM KONTROLLKOD';
  @override
  String sharedCodeCheck(String name) =>
      'Kontrollera att ${name.isEmpty ? 'den andras' : _genitive(name)} '
      'telefon visar exakt samma 20 siffror.';
  @override
  String askToScanYou(String name) =>
      'Be ${name.isEmpty ? 'den andra' : name} också skanna din QR-kod, '
      'annars kan ni inte skriva till varandra.';
  @override
  String askToScanYouAgain(String name) =>
      'Be $name också skanna din QR-kod. Den nya nyckeln gäller först när '
      'båda har skannat.';
  @override
  String meetAgainTitle(String name) => 'Nytt möte med $name';
  @override
  String get saveMeetingButton => 'Ja, spara';
  @override
  String get codeMismatchButton => 'Stämmer inte';
  @override
  String get addContactButton => 'Ja, lägg till';

  @override
  String get settingsTitle => 'Inställningar';
  @override
  String get settingsNoServer => 'Ingen server är inställd';
  @override
  String settingsServerSummary(String host, Duration every) =>
      every < FetchInterval.shortest
      ? '$host · direkt'
      : '$host · ${describeInterval(every).toLowerCase()}';
  @override
  String get settingsAppearanceHint => 'Tema, textstorlek och språk';
  @override
  String settingsAppearanceSummary(ThemeChoice theme, TextSize size) =>
      '$languageName · tema ${themeChoice(theme).toLowerCase()} · '
      'text ${textSize(size).toLowerCase()}';
  @override
  String get settingsPrivacyHint => 'Tangentbordet och app-låset';
  @override
  String get settingsNoticeHint => 'Rutan som säger att något nytt har kommit';
  @override
  String get settingsChatsHint => 'Radera chattar och kontakter, blockera';
  @override
  String get settingsAboutHint => 'Version, fingeravtryck och licenser';

  @override
  String get aboutYouTitle => 'Om dig';
  @override
  String get settingsNoOwnName => 'Inget namn';
  @override
  String get aboutYouText =>
      'Ditt namn och din bild skickas krypterade till dina kontakter. '
      'Servern kan inte läsa dem. Båda är frivilliga.';
  @override
  String get aboutYouWhen =>
      'Ett nytt namn eller en ny bild skickas till dina kontakter inom '
      'ungefär en timme medan appen är öppen, annars nästa gång du öppnar '
      'den. De får det när de öppnar sin app. Tar du bort namnet eller '
      'bilden skickas det också.';
  @override
  String get ownNameLabel => 'Ditt namn';
  @override
  String get ownNameSaved => 'Namnet är sparat.';
  @override
  String get ownImageHeading => 'Din bild';
  @override
  String get ownImageNone => 'Ingen bild';
  @override
  String get ownImageChoose => 'Välj bild';
  @override
  String get ownImageChange => 'Byt bild';
  @override
  String get ownImageRemove => 'Ta bort bilden';
  @override
  String get ownImageText =>
      'Appen gör om bilden innan den sparas. Den blir mindre, och '
      'platsuppgifter och annan information i bildfilen följer inte med.';
  @override
  String get ownImageRemoveTitle => 'Ta bort bilden?';
  @override
  String get ownImageRemoveText =>
      'Dina kontakter får veta att du har tagit bort bilden. Den som '
      'redan har fått den kan ha sparat den, till exempel genom att '
      'fotografera skärmen.';
  @override
  String get ownImageFailed =>
      'Det gick inte att använda bilden. Välj en annan.';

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
  String get torHeading => 'Tor';
  @override
  String get torUse => 'Använd Tor (kräver Orbot)';
  @override
  String get torText =>
      'När det här är på går appens trafik till servern genom Orbot och '
      'Tor-nätet. Servern ser då en adress i Tor-nätet i stället för din '
      'IP-adress. Den ser fortfarande när du skickar och hämtar, och hur '
      'stora paketen är. Är Orbot inte igång skickar och hämtar appen '
      'ingenting.';
  @override
  String torPort(int port) => 'Orbots port: $port';
  @override
  String get torPortChange => 'Ändra port';
  @override
  String get torPortTitle => 'Orbots port';
  @override
  String get torPortHint => 'Ett tal från 1 till 65535';
  @override
  String get torPortError => 'Skriv ett tal från 1 till 65535.';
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
  String get serverSame =>
      'Du och den du skriver med måste ha samma serveradress. Har ni '
      'olika adresser kommer inget fram, och ingen av er får veta varför.';
  @override
  String get serverChangeTitle => 'Byta server?';
  @override
  String get serverChangeText =>
      'Dina kontakter når dig bara om de byter till samma adress. Säg till '
      'dem innan du byter. Det som väntar på den gamla servern hämtas inte.';
  @override
  String get serverChange => 'Byt server';
  @override
  String get serverRemoveTitle => 'Ta bort serveradressen?';
  @override
  String get serverRemoveText =>
      'Utan server kan du varken skicka eller hämta meddelanden. Det du '
      'redan har i appen finns kvar.';
  @override
  String get serverRemove => 'Ta bort';
  @override
  String get serverRemoved => 'Adressen är borttagen.';
  @override
  String get serverTry => 'Prova anslutningen';
  @override
  String get serverTrying => 'Provar …';
  @override
  String get serverAnswers => 'Servern svarar.';
  @override
  String get serverNoAnswer =>
      'Ingen SHA-server svarar på adressen. Kontrollera adressen och att '
      'telefonen har internet.';
  @override
  String get serverTryLater =>
      'Servern har för mycket att göra just nu. Försök igen om en stund.';
  @override
  String meetSameServer(String? host) => host == null
      ? 'Du har ingen server inställd. Ni behöver samma adress under '
            'Inställningar › Server för att kunna skriva till varandra.'
      : 'Din server är $host. Den andra behöver ha samma, annars kommer '
            'inget fram.';
  @override
  String get fetchHeading => 'Hämta nya meddelanden';
  @override
  String get fetchText =>
      'Appen hämtar bara när den är öppen: en gång när du öppnar den, '
      'och sedan så ofta du väljer här. Vill du ha en notis när appen är '
      'stängd slår du på det under Inställningar › Hämtning.';
  @override
  String fetchInterval(FetchInterval interval) => switch (interval) {
    FetchInterval.direct => 'Direkt (medan appen är öppen)',
    FetchInterval.one => 'Varje minut',
    FetchInterval.five => 'Var 5:e minut',
    FetchInterval.fifteen => 'Var 15:e minut',
    FetchInterval.sixty => 'Varje timme',
    FetchInterval.custom => 'Eget värde',
  };
  @override
  String get fetchDirectText =>
      'Appen håller en fråga öppen hos servern och hämtar alla dina '
      'brevlådor i samma fråga. Nya meddelanden hämtas så fort servern har '
      'dem, medan appen är öppen. Servern ser då att brevlådorna hör ihop, '
      'även om din IP-adress ändras, och det gäller också dina kontakters '
      'brevlådor till dig.';
  @override
  String get fetchSeparateText =>
      'Med alla val utom "Direkt" hämtas varje brevlåda för sig, vid en '
      'slumpad tid.';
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
  String get customIntervalHint => 'Antal sekunder, minst 60';
  @override
  String get customIntervalError =>
      'Skriv ett antal sekunder, från 60 till 86 400 (ett dygn).';
  @override
  String fetchTooOften(int mailboxes, Duration real) =>
      'Appen hämtar $mailboxes brevlådor åt dina kontakter och håller '
      'sig under serverns gräns på 120 anrop i minuten från samma '
      'IP-adress, som du kan dela med andra på samma nät eller VPN. Därför '
      'hämtar appen mer sällan än du har valt: ungefär '
      '${describeInterval(AppTexts.wholeSeconds(real)).toLowerCase()}.';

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
  String get languageName => 'Svenska';
  @override
  String get languageHeading => 'Språk';
  @override
  String languageChoice(AppLanguage language) => switch (language) {
    AppLanguage.system => 'Som telefonen',
    AppLanguage.sv => 'Svenska',
    AppLanguage.en => 'English',
  };

  @override
  String get lockPromptTitle => 'Lås upp SHA';
  @override
  String get lockPromptText => 'Använd telefonens skärmlås.';
  @override
  String get appError => 'Något gick fel i appen.';
  @override
  String licenseFont(String font) => '$font (typsnitt)';
  @override
  String get licenseRust => 'Rust-paket i krypteringsbiblioteket';
  @override
  String get licenseAndroid => 'Android-bibliotek';
  @override
  String get licenseZxing => 'ZXing (QR-avkodningen)';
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
  String get deleteAllChats => 'Radera alla chattar';
  @override
  String get deleteAllText =>
      'Tar bort alla meddelanden i alla chattar ur appen. Kontakterna finns '
      'kvar.';
  @override
  String get deleteAllConfirmTitle => 'Radera alla chattar?';
  @override
  String get deleteAllConfirmText =>
      'Alla meddelanden i alla chattar tas bort ur appen, också de du inte '
      'har läst. Kontakterna finns kvar. Det går inte att ångra.\n\n'
      'Det du har skrivit men inte skickat än tas också bort och skickas '
      'inte.';
  @override
  String get deleteContactHeading => 'Radera en kontakt';
  @override
  String get deleteContactText =>
      'Tar bort kontakten, chatten och nycklarna från när ni möttes. För att '
      'skriva till varandra igen behöver ni mötas och skanna varandras koder '
      'på nytt.';
  @override
  String deleteContact(String name) => 'Radera $name';
  @override
  String deleteContactTitle(String name) => 'Radera $name?';
  @override
  String deleteContactConfirm(String name) =>
      'Kontakten, alla meddelanden i chatten och nycklarna från när ni '
      'möttes tas bort ur appen, också det du har skrivit men inte skickat '
      'än. Det går inte att ångra.\n\n'
      'SHA säger inget till $name. Du finns kvar som kontakt hos $name, men '
      'appen hämtar inte längre det $name skickar. För att skriva till '
      'varandra igen behöver ni mötas och skanna varandras koder på nytt.';
  @override
  String deleteContactDone(String name) => '$name är raderad.';
  @override
  String get deleteAllDone => 'Alla chattar är raderade.';
  @override
  String get delete => 'Radera';
  @override
  String get block => 'Blockera';
  @override
  String get blockText =>
      'En blockerad kontakt får du inga meddelanden från, och appen skickar '
      'inga till den. Kontakten finns kvar.';
  @override
  String blockContact(String name) => 'Blockera $name';
  @override
  String blockTitle(String name) => 'Blockera $name?';
  @override
  String blockConfirm(String name) =>
      'Appen hämtar inga meddelanden från $name medan kontakten är '
      'blockerad. Det $name skickar under tiden ligger kvar på servern i högst '
      '48 timmar. När du har avblockerat visas vid nästa hämtning det som '
      'fortfarande ligger kvar, och det som är äldre har försvunnit. Det du '
      'har skrivit men inte skickat än skickas först när du avblockerar. SHA '
      'säger inget till $name, men servern kan se att appen inte hämtar det '
      '$name skickar.';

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
  TechnicalInfo get technical => technicalSv;
  @override
  String get technicalInfoHint => 'Hur appen krypterar, sparar och skickar';
  @override
  String get licenses => 'Licenser';
  @override
  String get licensesHint => 'Programvara och typsnitt som SHA bygger på';
}

/// Swedish genitive: "Eriks", but "Jonas" stays "Jonas".
String _genitive(String name) =>
    RegExp(r'[sxzSXZ]$').hasMatch(name) ? name : '${name}s';
