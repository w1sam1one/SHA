# Färdplan: arkiv

Färdiga paket, gjorda delpunkter i paket som pågår och grindar som är
klara, flyttade hit ordagrant ur [`ROADMAP.md`](ROADMAP.md) 2026-11-30.
Det som pågår och är kvar står i `ROADMAP.md`, och loggen i
[`logg.md`](logg.md). Länkarna nedan gäller från `docs/`.

## Fas 1 – Intern prototyp

### Paket

- [x] **P0 – Styrning.** `CLAUDE.md` och den här filen.
- [x] **P1 – 0004 godkänd.** Merga PR #8. Skriv in ägarens beslut i 0004:
  status, merge-reglerna i §12 enligt `CLAUDE.md`, och listan över
  OGRANSKAT-punkter under "Före första utdelning" nedan.
- [x] **P2 – Olm i bygget.** `flutter_vodozemac` med exakt samma version som
  spiken i appens `pubspec.yaml`. Rust i CI. Ett Android-emulatorjobb för
  appen, som `spike-android.yml`. Ingen funktion i appen ändras.
- [x] **P3 – Olm bakom `CryptoService`.** Konto, sessioner och pickles, med
  pickle-nyckeln i `KeyVault` (0003 R6, 0004 §6). Ordningen vid krascher
  enligt §6, OGRANSKAT. `resetIdentity()` raderar allt. Spikens R1–R7 som
  tester mot appens klasser. Enligt 0005 (A) och (i):
  - Först görs valvet säkert: skrivningen ger fel om fsync eller namnbytet
    misslyckas, mappen fsyncas, och `reset()` raderar nyckeln först.
  - Valvet får ett emulatortest: skriva, läsa, återställa och en stor post.
    En misslyckad skrivning ger fel, och poster som blev kvar efter en
    avbruten återställning går inte att läsa.
  - Hela tillståndet sparas som en enda valvpost, och meddelanden bara
    tills de har visats (ändrat i F3: historik enligt 0010 (B)).
  - Tester: krasch efter varje steg i §6, och att `resetIdentity()` lämnar
    inget kvar.
  - Skrivning och läsning mäts på emulatorn. Tar en skrivning mer än
    300 ms stannar Claude och frågar ägaren.
- [x] **P4 – Mötet och kontakten.** QR-koden `shaid:2` och kontrollkoden
  (§1, OGRANSKAT). Adresseringsnyckel och brevlåde-ID enligt §3 (A), OGRANSKAT.
  Sessionsregeln enligt 0006 (b) och (iii): den senast aktiva sessionen,
  ordnad med en räknare, och inga sessioner raderas. En engångsnyckel som
  redan har gett en session med kontakten ger aldrig en till. Testerna och
  de två mutationerna i 0006, plus en mutation som låter samma
  engångsnyckel ge en andra session. P4 mäter också en skrivning med många
  sessioner för en kontakt; tar den mer än 300 ms stannar Claude och frågar
  ägaren. Texterna i §10 är godkända (2026-11-16).
  Engångsnycklar (§8), med 30 dagar för oanvända nycklar tills ägaren
  väljer antal dagar. Kontakterna sparas i tillståndets valvpost (0005 (A)).
- [x] **P5 – Paketformat version 3.** Format och utfyllnad (§4, §5). Relayns
  största paketstorlek i `relay/limits.go` och dess tester.
- [x] **P6 – Transport.** En relay-klient utan nytt beroende (`dart:io`).
  Hämtning enligt §9 (b). Intervallet 1, 5, 15 eller 60 minuter i
  inställningarna. Felfall och texter enligt §10 (godkända 2026-11-16) och
  0002. I allt användaren ser heter relayn "servern", även i
  `lib/ui/technical_info_sheet.dart` ("reläer", "Ett relä"). `INTERNET` i
  release-manifestet, med motivering i README. Serverns adress går att
  ställa in.
- [x] **P7 – Hela kedjan i CI.** Två klienter mot en riktig relay: svaren
  204, 507 och 429, dubbletter, krascher och mutationer (§11).
- [x] **P8 – Leverans till ägaren.** `docs/prototyp.md`, med hur ägaren
  bygger debug-APK:n själv (0007 (b)) och sätter upp relayn. Stegen för
  bygget är **ej provade**: appen har aldrig byggts för en riktig telefon.

### Grindar som är klara

- **G-P8 – Hur APK:n når ägaren. Klar 2026-11-18.** Ägaren valde (b) i
  [0007](decisions/0007-debug-apk-som-ci-artefakt.md): ägaren bygger APK:n
  själv, och CI laddar inte upp någon.
- **G4 – Lagring (före P3). Klar 2026-11-14.** Ägaren valde (A) och (i) i
  [0005](decisions/0005-lagring-i-prototypen.md): hela tillståndet i en enda
  valvpost, meddelanden sparas bara tills de har visats (ändrat i F3, 0010),
  och gränsen 300 ms för en skrivning.
- **G5 – Sessionsregeln (före P4). Klar 2026-11-16.** Ägaren valde (b) och
  (iii) i [0006](decisions/0006-sessionsregeln.md): appen skickar på den
  senast aktiva sessionen, ordnad med en räknare, och inga sessioner raderas
  i prototypen.

## Fas 2 – Klar för första utdelning (bara till testare)

### Paket

- [x] **F1 – Granskningspaket.** `docs/granskning/` med:
  - en hotmodell;
  - alla OGRANSKAT-punkter, med fil och rad;
  - vad som är testat och hur;
  - öppna frågor till kryptoexperten.

  Ett motsvarande paket för granskningen av Flutter/Dart-lagret och bygget.
- [x] **F2 – Radering av gamla sessioner** enligt (iv) i
  [0009](decisions/0009-radering-av-gamla-sessioner.md), med 24 h marginal
  för klockor, märkt `OGRANSKAT (0009)`. Granskas av kryptoexperten (G6).
- [x] **F3 – Historik i version 1** enligt (B) i
  [0010](decisions/0010-historik-i-version-1.md): egna valvposter, 30 dagar
  som standard. Texten i appen godkänns av ägaren.
- [x] **F4 – App-lås med PIN eller biometri**, steg 1 enligt (B) i
  [0011](decisions/0011-app-las.md): telefonens eget lås när appen öppnas
  och efter 5 minuter i bakgrunden. Steg 2, att valvets nyckel kräver
  upplåsning, kommer efter G6 med ett eget beslutsunderlag.
- [x] **F5 – Ärliga texter för en fungerande app:**
  - förhandsvarningen (`lib/features/chat/chat_screen.dart`, "Förhandsversion")
    tas bort när transporten fungerar, liksom de andra texterna som då
    inte stämmer: "Finns inte än" i `lib/ui/technical_info_sheet.dart`
    (§7 i `docs/release.md` är klar i F10);
  - en enkel förklaring i appen av vad servern ser, och rekommendationen om
    VPN (0002, "Formuleringar i appen");
  - en licenssida med alla tredjepartslicenser: typsnitten, AGPL- och
    Apache-paketen, och Android-biblioteken i release-bygget;
  - QR-skannern utan ML Kit (0012 (C1)): `zxing2` med `camera`. Klar i en
    egen PR, se loggen.
- [x] **F6 – Testprotokoll för två riktiga telefoner** (`docs/testprotokoll.md`):
  steg, förväntat resultat och en ruta för ägarens resultat. Med en mätning
  av farten i StrongBox och ett test med TalkBack.
- [x] **F7 – Relayn i drift:**
  - härdning och driftinstruktioner för en riktig VPS: förnyelse av TLS,
    uppdateringar och övervakning utan IP-adresser;
  - svar eller beslutsunderlag för de öppna frågorna i 0002 som påverkar
    version 1.

### F16, gjorda delpunkter

  - ~~a-4: återställningsskärmen också för ett skadat Olm-tillstånd~~
    (gjort 2026-11-29: `OlmService.checkSaved()` när identiteten läses);
  - ~~a-5: `restoreSaved` igen efter ett fel vid sparandet, och
    dubblettvägen i `_addIncoming`~~ (gjort 2026-11-29:
    `Transport.reloadSaved()` efter ett fel från `receive` och `encrypt`;
    dubblett bara när det befintliga har ett annat `savedId`);
  - ~~a-1 (resten): fasta testvektorer för brevlåde-ID (0004 §11.4) och för
    kopian av kontrollkoden i `sha_crypto_service.dart`~~ (gjort 2026-11-29);
  - ~~d-6: ordtestet läser också integritetspolicyn, README, SECURITY.md
    och `data-safety.md`~~ (gjort 2026-11-29);
  - ~~CI: arm64-jobbet ska inte fråga Maven Central efter Flutters motor~~
    (gjort 2026-11-29, `android/build.gradle.kts`);
  - ~~b-små: `byId` i skannern väntar på `ready`; c-små: relayns tester
    använder storlekar från format 3; f-små: `check-manifest.py`
    kontrollerar `allowBackup`, `usesCleartextTraffic` och `exported`~~
    (gjort 2026-11-29);
  - ~~a-2 (ägarens ok 2026-11-29; rör Olm-lagret): städning av oanvända
    engångsnycklar i `removeOldSessions()`~~ (gjort 2026-11-29);
  - ~~f-4: `cryptography` låst exakt med egen Dependabot-grupp~~ (gjort
    2026-11-29); ~~f-5: `distributionSha256Sum` för Gradle~~ (gjort
    2026-11-30: summan kontrollerad av ägaren mot gradle.org, i appens och
    spikens wrapper, och `test/security/gradle_wrapper_test.dart`);
  - ~~e-12: angriparna från utdelningen enligt 0014 i `hotmodell.md`~~
    (gjort 2026-11-29); ~~e-12 (resten, granskningen av #83): ett steg i
    `docs/release.md` att läsa diffen sedan förra releasen innan bygget,
    eftersom den som ändrar koden i repot annars får ägarens signatur~~
    (gjort 2026-11-30: steg 2 under "Bygg");
  - ~~a-5 (resten, granskningen av #78): `markSent` och `addContact` som
    sparade men kastade: meddelandet visas som väntande, respektive
    kontakten syns, först vid nästa start~~ (gjort 2026-11-30: utkorgen
    respektive kontakterna läses om efter felet);

### Grindar som är klara

- **Besluten i F2, F3 och F4. Klara 2026-11-18.**
  - F2: (iv) i [0009](decisions/0009-radering-av-gamla-sessioner.md), med
    24 h marginal för klockor.
  - F3: (B) i [0010](decisions/0010-historik-i-version-1.md), 30 dagar som
    standard, med valen Spara inte, 7 dagar, 30 dagar och 1 år.
  - F4: (B) i [0011](decisions/0011-app-las.md). Steg 1 i version 1, med 5
    minuter i bakgrunden. Steg 2 först efter telefontester och G6.
- **Besluten i F7. Klara 2026-11-18.** Ägaren valde i
  [0008](decisions/0008-oppna-fragor-i-0002.md) att VPN-texten används (den
  behövs för F5) och att paket som försvinner vid en omstart godtas för
  version 1.
- **QR-skannern och AGPL (F5). Klar 2026-11-18.** Ägaren valde (C1) i
  [0012](decisions/0012-qr-skannern-och-agpl.md): `zxing2` med `camera`
  ersätter `mobile_scanner` och ML Kit. Bygget görs i en egen PR inom F5,
  och licenserna för Android-biblioteken på licenssidan tas fram efter
  det.

## Fas 2b – Ägarens beställning 2026-11-30

### Paket

- [x] **F18 – Tema per chatt:** standard eller svartvitt (mörkare). Efter
  Utseende i F17. (Gjort 2026-11-30.)
- [x] **F19 – Hämtintervall:** 5 s, 10 s, 30 s, 1, 5, 15 och 60 minuter och
  ett eget värde (minst 5 s), med en varning när intervallet är för tätt
  för antalet kontakter (3 brevlådor per kontakt och 120 anrop i minuten
  per IP: ungefär 3 kontakter vid 5 s, 6 vid 10 s, 20 vid 30 s och 40 vid
  1 minut; appen håller sig till 100 i minuten, så den varnar vid fler än
  2, 5, 16 och 33). Gjort 2026-11-30, efter G16.
- [x] **F21 – Appikonen "Länkade ringar":** källan i
  `docs/brand/sha-ikon.svg`, adaptiv ikon som VectorDrawable med
  monokromt lager, notisikon, Flutters standardikoner borttagna, inga nya
  beroenden. (Gjort 2026-11-30.)
- [x] **F22 – Lasttest av relayn** med Go:s egna verktyg: anrop per sekund
  och processorkärna, och byte per tom hämtning över HTTPS, i
  `relay/DRIFT.md` med vad som är mätt och vad som är uppskattat. (Gjort 2026-11-30.)
- [x] **F23 – Beslutsunderlag för DEL 2** (0015–0021): eget namn och bild,
  long polling och samlad hämtning, bilder, röstmeddelanden, Tor via
  Orbot, introduktion via en vän och flytt till ny telefon. Varje
  underlag med nya beroenden och vad kryptoexperten behöver granska.
  (Gjort 2026-11-30.)
- [x] **F25a – Markören** i relayn och appen (0016), först av DEL 2:
  `?after=` lämnar bara ut nyare paket, och appen sparar markörerna.
  (Gjort 2026-11-30.)
- [x] **F17 – Inställningar, gjorda delar** (resten står i `ROADMAP.md`):
  - Chattar: radera en kontakt, och "Radera alla chattar" tar också
    bort det som väntar i utkorgen. **Byggt 2026-11-30** med två nya
    anrop i Olm-lagret, märkta `OGRANSKAT (G15)`, mergat 2026-12-01;
  - Språk enligt 0022: (A), Flutters egna texter på svenska, och (B2),
    valet Språk med svenska och engelska i egna Dart-tabeller
    (`lib/l10n`), engelska när telefonen har ett annat språk, och "Som
    telefonen" som standard. Engelskan påslagen 2026-12-01.
- [x] **F24a – Eget namn och kontaktvyn**, utan bild (0015), i tre PR:er:
  - profilmeddelandet, att ta emot det och lagringen hos mottagaren,
    **byggt 2026-12-01**. Att radera en kontakt (F17, G15) tar också
    bort kontaktens profilpost (i samma PR som raderingen);
  - det egna namnet och när det skickas (0015 (C2)), **byggt
    2026-12-01**: varje kontakt får det vid en egen slumpad tid inom en
    timme från ändringen, eller från mötet för en ny kontakt, bara medan
    appen är öppen. Det som skulle ha gått medan appen var stängd skickas
    utspritt över den första minuten när den öppnas;
  - "Om dig" under Inställningar och kontaktvyn, **byggt 2026-12-01**.
- [x] **F24b – Egen bild** (0015 (A1), (D1)), i tre PR:er:
  - bildväljaren och omgörningen i Kotlin, utan nytt beroende, med appens
    egen kontroll av den nya filen och test på emulatorn, **byggt
    2026-12-01**;
  - bilden i profilmeddelandet och lagringen hos avsändaren och mottagaren,
    **byggt 2026-12-01**;
  - bilden under "Om dig" och i kontaktvyn, **byggt 2026-12-01**.
- [x] **F25b – Samlad hämtning med väntan** i relayn (0016 (B4)), med
  nginx och `relay/DRIFT.md`, **byggt 2026-12-01**. Ägaren bekräftade
  taken (fråga 7) 2026-12-01. nginx-blocket är inte provat.
- [x] **F25c – Snabbläget och de nya intervallen** i appen (0016).
  **Del 1 byggd 2026-12-01:** intervall under en minut hämtar med ett
  samlat anrop som väntar hos servern, och de längre hämtar varje kontakts
  brevlådor äldst först (fråga 10). **Del 2 byggd 2026-12-01:** "Direkt
  (medan appen är öppen)" ersätter 5 s, 10 s och 30 s, egna värden från 1
  minut, texterna och integritetspolicyn. Intervallen i `CLAUDE.md`,
  "Målet", och 0002 ändras i #126, som bara ägaren mergar.
- [x] **F26a – Bitar och lagring** (0017), gemensamt för bilder och röst,
  märkt `OGRANSKAT (0017)`, **byggt 2026-12-01** i tre delar:
  - del 1: dela, sätta ihop och kontrollera bitar
    (`lib/features/chat/pieces.dart`);
  - del 2: bitarna i egna valvposter, när de skickas och tas emot, med
    kraschtester (`OlmService.encryptAll` och stora texter i `receive`);
  - del 3: appen tar emot bitar utan att visa dem som meddelanden, sätter
    ihop filen, tar bort ofullständiga filer efter 72 timmar, och slänger
    en fil om en bit bryter mot reglerna
    (`lib/features/transport/incoming_pieces.dart`).
  Inget i appen skickar bitar än; det kommer med F26b. Ej verifierat:
  hur snabbt valvet skriver på en riktig telefon med StrongBox.
- [x] **F26b – Bilder** (0017 (M1)), märkt `OGRANSKAT (0017)`, **byggt
  2026-12-01** i fyra PR:er:
  - del 1: telefonen gör om bilden, och appen kontrollerar filen
    (`ChatImage`, `CleanJpeg`, `ProfileImageChannel.kt`);
  - del 2a: Olm-lagret sparar hela filen (`encryptAll` med fil,
    `keepFile`, `markFileShown`);
  - del 2b: appen skickar och tar emot (`MessagingService.sendImage`,
    `Transport._fileEnded`, `ChatFiles`);
  - del 3: skärmen och texterna (`chat_picture.dart`,
    `chat_image_draft.dart`), integritetspolicyn, `docs/data-safety.md`
    och ändringsloggen.
  Ej verifierat: allt på en riktig telefon (väljaren, hur bilderna ser ut,
  minnet med många bilder, hur snabbt valvet läser 1 MB). Kända gränser
  står i `docs/granskning/ogranskat.md`, "Skärmen för bilder".
- [x] **F27 – Röstmeddelanden** (0018), med `RECORD_AUDIO`, märkt
  `OGRANSKAT (0017)`, **byggt 2026-12-01** i tre PR:er:
  - del 1: behörigheten i manifestet och CI, inspelningen i minnet
    (`VoiceChannel.kt`) och appens kontroll av ljudfilen (`VoiceClip`,
    `CleanAdts`);
  - del 2: uppspelning från minnet, och skicka och ta emot som bitar med
    `"k":"röst"` (`MessagingService.sendVoice`, `Transport._fileEnded`);
  - del 3: skärmen och texterna (`voice_draft.dart`, `chat_voice.dart`):
    knappen att hålla in, förklaringen före Androids fråga, tiden och
    stapeln, spelaren i chatten och beskeden om röstmeddelanden.
  Ej verifierat: allt på en riktig telefon (mikrofonen, Androids fråga,
  att ljudet hörs, knappen med TalkBack). Kända gränser står i
  `docs/granskning/ogranskat.md`, "Röstmeddelanden".
- [x] **F28 – Tor via Orbot** (0019 (T2)), **byggt 2026-12-01** i två
  PR:er:
  - del 1: anslutningen genom Orbot (`TorProxy` i `HttpRelayClient`),
    aldrig direkt, med isolering (I1)/(I2), längre tidsgräns och sparade
    inställningar;
  - del 2: valet och porten under Inställningar › Server och hämtning,
    texterna, beskedet i chatten när appen inte når Orbot
    (`ServerStatus.noTor`), integritetspolicyn, `data-safety.md`,
    hemsidans text och testprotokollet (5d).
  Ej verifierat: allt med riktig Orbot och Tor (testprotokollet 5d,
  G3). Frågorna 29–31 i `docs/granskning/fragor.md` går till
  kryptoexperten (G6). .onion-servern får ett eget underlag efter G2.
- [x] **F36 – Nya meddelanden syns i appen** (ägarens beställning
  2026-12-08), **byggt 2026-12-09**. Ett meddelande som chatten inte har
  visat än räknas som nytt (`unreadProvider`). Chattlistan visar en prick
  och "N nya meddelanden", och fliken Chattar ett antal. Är en annan vy
  framme kommer rutan "Nytt meddelande från [namn]" med knappen "Visa"
  upptill på skärmen, under raden med tillbaka-knappen
  (`NewMessageBanner`), eller "Nya meddelanden i N chattar" om fler
  chattar får meddelanden medan rutan syns. Rutan:
  - visar aldrig text ur meddelandet;
  - går bort av sig själv efter 4 sekunder, 15 med TalkBack, eller sveps
    bort uppåt;
  - kommer inte för det som var sparat när appen startade, inte för en
    blockerad kontakt och inte när chattlistan är framme;
  - kommer inte, och tas bort om den syns, på sidor som visas för någon
    annan: Min QR, skannern och NFC-mötet (`NoticeQuiet`);
  - syns bara medan appen är öppen och upplåst, eftersom appen bara
    hämtar då (0002).
  Under Inställningar › Notiser i appen (ägarens beställning 2026-12-09)
  går rutan att stänga av, visas utan namn ("Nytt meddelande") eller
  komma med en kort vibration (av från början, `HapticFeedback`).
  Pricken och antalet finns alltid.
  Det är inte notiserna i 0024 (F35): ingen behörighet, inget ljud, inget
  nytt beroende och ingen ny kryptografi. Kvar att veta: ett meddelande
  till en chatt som ligger öppen under en annan sida räknas som visat,
  som förut, och ger ingen ruta; "Visa" lägger chatten ovanpå det som är
  öppet, också en dialog. Ej verifierat: allt på en riktig telefon.
- [x] **F34 – Min QR göms bakom upplåsning** (ägarens beställning
  2026-12-03, punkt 2), **byggt 2026-12-03**. Koden syns inte förrän
  telefonens lås är givet (samma fråga som app-låset, 0011: fingeravtryck
  eller ansikte, telefonens PIN som reserv). Sedan bara medan "Håll in för
  att visa" hålls in. Den göms när appen lämnar förgrunden och låses igen i
  bakgrunden. Med TalkBack visar ett dubbeltryck koden i 10 sekunder.
  `AppLock.confirm` är den upplåsning som NFC vid mötet också ska använda.
  Inget nytt beroende och ingen ny kryptografi. Ej verifierat: allt på en
  riktig telefon (fingeravtryck, PIN-skärmen på Android 9–10, TalkBack).
- [x] **F31 – NFC vid mötet** ([0026](decisions/0026-nfc-vid-motet.md),
  ägarens ja 2026-12-03, G24), **byggt 2026-12-03** i två PR:er, märkt
  `OGRANSKAT (0026)`:
  - del 1: ramen och mötet i Dart, med en ny kod för varje försök,
    HCE-tjänsten och läsarläget i Kotlin, behörigheten `NFC` och den
    skyddade tjänsten i manifestet och manifestkontrollen;
  - del 2: knappen "Håll ihop telefonerna" med ägarens text under, samma
    upplåsning som QR-koden (`AppLock.confirm`), sidan med nedräkning,
    samma ark och kontrollkod som vid QR (`addMetContact`), texterna och
    testprotokollet (3.5d–3.5i).
  Ej verifierat: bytet mellan två riktiga telefoner, och hur snabbt de
  hittar varandra med (A); (D) är inte provat. Frågorna 50–53 går till
  kryptoexperten (G6).

### F17, gjorda delpunkter

  - ~~en sida per område; Integritet med inkognitotangentbordet (på från
    början) och låset direkt, efter 1, 5 eller 15 minuter (0011);
    Historik med "För alltid" sist (0010); Chattar med "Radera alla
    chattar"; Om SHA med versionen, fingeravtrycket och licenserna~~ (gjort
    2026-11-30);
  - ~~Utseende: tema (system, ljust, mörkt) och textstorlek~~ (gjort
    2026-11-30);
  - ~~Chattar: blockera en kontakt~~ (gjort 2026-11-30);

### Grindar som är klara

- **G16 – Hämtintervallen i `CLAUDE.md`. Klar 2026-11-30:** ägaren mergade
  #89.
- **G13 – Språk. Klar 2026-11-30:** (A) nu och (B2) sedan, se 0022. Beslutsunderlaget
  [0022](decisions/0022-sprak-i-appen.md) (tillsammans med d-7 i F16):
  vilka beroenden (`flutter_localizations` ur SDK:n), och de engelska
  texterna, som ägaren godkänner.
- **G14 – Notiser. Klar 2026-11-30:** (D) vänta, se 0023. Beslutsunderlaget
  [0023](decisions/0023-notiser.md): en ny behörighet
  (`POST_NOTIFICATIONS`), och om appen ska hämta medan den är i
  bakgrunden. I dag hämtar den bara när den är öppen ("Målet" i
  `CLAUDE.md` och 0002), så notiser kan bara komma medan appen är framme
  om inte det ändras.
- **G15 – Radering i Olm-lagret. Klar 2026-11-30:** ägaren sa ja. Att radera en kontakt med dess
  sessioner, och att tömma utkorgen, kräver nya anrop i
  `lib/crypto/src/sha_olm_service.dart` (ingen ny kryptografi, bara att
  ta bort sparat). Ägarens ok behövs, som för a-2.
- **G17 – DEL 2. Klar 2026-11-30:** 0015–0021 godkända, se besluten i varje underlag. Ägaren godkänner underlagen, ett i taget eller alla,
  och de byggs i ordningen a–g:
  [0015](decisions/0015-eget-namn-och-bild.md) eget namn och bild,
  [0016](decisions/0016-long-polling-och-samlad-hamtning.md) long polling
  och samlad hämtning (påverkar F19 och G16),
  [0017](decisions/0017-bilder.md) bilder,
  [0018](decisions/0018-rostmeddelanden.md) röstmeddelanden,
  [0019](decisions/0019-tor-via-orbot.md) Tor via Orbot,
  [0020](decisions/0020-introduktion-via-en-van.md) introduktion via en vän
  (kräver kryptoexperten före bygget) och
  [0021](decisions/0021-flytt-till-ny-telefon.md) flytt till ny telefon
  (bara underlag). Varje underlag slutar med "Ägaren beslutar"; paketen
  (förslag F24–F30, G18–G20) förs in här när underlaget är beslutat.

## Fas 3 – Version 1.0 som APK

### Paket

- [x] **F10 – Integritetspolicy och Data safety.** Ett utkast till
  integritetspolicy på svenska och engelska, och svaren till Data safety.
  Bara det koden faktiskt gör, med fil som källa. Efter 0014 behövs Data
  safety inte för Play, men underlaget beskriver datan. Integritetspolicyn
  får ett stycke om uppdateringskontrollen i F15.
- [x] **F11 – Butikstexter och skärmbilder.** Butikstexter som inte lovar mer
  än appen gör. Ett sätt att ta skärmbilder som bara finns i debug och aldrig
  i release, där `FLAG_SECURE` alltid gäller. Texterna i
  [`docs/butikstexter.md`](butikstexter.md) godkänns av ägaren. Efter 0014
  blir de hemsidans och releasens texter, och Plays längder gäller inte
  (F13).
- [x] **F12 – Version och ändringslogg.** Versionsnummer, ändringslogg och
  `docs/release.md` uppdaterade. Ändringsloggen blir releasens text, och
  versionCode ska öka för varje version (0014). Resten av `docs/release.md`
  skrivs om i F13.
- [x] **F13 – Utdelning utan Play** (0014 (1a), (2b)):
  - `docs/release.md` skrivs om: bygga, signera, kontrollera och publicera
    på hemsidan och i GitHub Releases;
  - plats för certifikatets fingeravtryck i README, SECURITY.md och på
    hemsidan (värdet skrivs in i G9, när nyckeln finns), en länk till
    releasen för APK:ns SHA-256, och ett test som jämför fingeravtrycken;
  - ett test som stoppar nyckelfiler och `key.properties` i repot;
  - hemsidans och releasens texter, från butikstexterna;
  - `applicationId` byts till `io.github.w1sam1one.sha`, och `minSdk` höjs
    till 28.
- [x] **F14 – Appens fingeravtryck i "Teknisk information"** (0014 (2c)),
  med texten om vad det inte bevisar.
- [x] **F39 – Felen från granskningarna 2026-12-27** (ägarens ja samma
  dag). Tre PR:er:
  1. **Meddelanden som försvann eller fastnade.** En kontakts äldre
     brevlåda läses alltid före en nyare, också med intervall (0016, svar
     10). Ett paket som servern nekar (413) stoppar bara det
     meddelandet. Det skickas inte igen, och det går att ta bort. En klocka som hoppar framåt
     medan telefonen är på raderar inte historiken (`HistoryClock`). En borttagen kontakt kommer
     inte tillbaka. Ett skickat meddelande som är äldre än 48 timmar, utan
     tecken på att kontakten har öppnat appen, visas som "Kom kanske inte
     fram". Säkrare än så går det inte att säga utan kvitton för
     "mottaget", som ägaren valde bort i 0031.
  2. **Chatten under en annan sida, bakgrundskontrollen, nyckellagret och
     småfelen.** Ett meddelande räknas som visat, och ger läskvitto, bara
     när chatten ligger överst och appen är framme. Bakgrundskontrollen
     stänger anslutningen när första paketet börjar komma. Ett tillfälligt
     fel i telefonens nyckellager visas inte som en förlorad identitet.
     Appen säger att båda måste ha samma server, frågar innan den byts och
     kan prova anslutningen. En halvskriven text ligger kvar i minnet när
     chatten stängs. Ägarens val kvar: på Android 12 till 14 försvinner
     nyckeln om skärmlåset tas bort (kört på emulator), eftersom den kräver
     en upplåst telefon.
  3. **Texterna** i README, integritetspolicyn och dokumenten: mötets
     nyckel, behörigheterna, 48-timmarsgränsen och skärmlåset. Texten
     "Kameran är säkrast" vid NFC (0026), som glömdes i F33, finns nu.

### Grindar som är klara

- **G12 – Hur appen delas ut. Klar 2026-11-25.** Ägaren valde i
  [0014](decisions/0014-utdelning-av-appen.md): (1a) hemsidan och GitHub
  Releases, F-Droid efter G8, Google Play uppskjutet; (2b) och (2c) för
  fingeravtrycken; (3b) med versionsfilen på GitHub Pages; ADB eller (V2)
  under testfasen; `applicationId` `io.github.w1sam1one.sha` och `minSdk`
  28. Öppen fråga: hemsidans adress, som blir den fasta länken i F15.
