# Färdplan: från prototyp till version 1.0

Den här filen styr vad Claude bygger härnäst, enligt [`CLAUDE.md`](../CLAUDE.md).
Paketen görs i ordning, fas för fas, utom enligt sista punkten nedan. En
grind betyder att ägaren måste göra något innan arbetet med det som beror på
grinden fortsätter. `CLAUDE.md` ("Målet") hänvisar hit: "Klart när" står
under varje fas.

Arbetssätt (ägarens instruktion 2026-11-16, utöver `CLAUDE.md`):
- `CLAUDE.md` gäller i allt. Inget här ändrar "Aldrig", utom PR:en vid G8,
  som Claude förbereder när ägaren ber om det och som bara ägaren mergar.
- PR:er som förbereder utdelningen, till exempel butikstexter och
  versionsnummer i fas 3, mergar Claude (`CLAUDE.md`, "Ägarens beslut",
  punkt 3, 2026-11-19). Själva utdelningen gör bara ägaren ("Aldrig").
- Vid varje grind skriver Claude steg för steg, på enkel svenska, vad ägaren
  ska göra.
- Nya val som ändrar säkerheten blir beslutsunderlag och grindar, som
  hittills.
- Medan Claude väntar på ägaren vid en grind får Claude göra andra paket som
  inte beror på den.

## Fas 1 – Intern prototyp

### Klart när

Prototypen är klar när allt detta gäller:

1. Två appinstanser som har skannat varandras QR-koder kan skicka och ta
   emot krypterade meddelanden via relayn.
2. Identitet, kontakter och Olm-sessioner finns kvar efter att appen har
   startats om.
3. Testplanen i 0004 §11 är grön i CI, även på Android-emulatorn. Körning på
   en riktig telefon ingår inte här, se G3.
4. Ägaren bygger själv en debug-APK enligt `docs/prototyp.md` och
   installerar den (0007 (b)). CI laddar inte upp någon APK. Punkten är
   uppfylld först när ägaren har byggt den.
5. `docs/prototyp.md` beskriver hur ägaren sätter upp relayn och provar med
   två telefoner.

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

### Grindar (bara ägaren)

- **G1 – Aktivera.** Merga PR:en med `CLAUDE.md`. Innan dess gör den
  schemalagda körningen ingenting.
- **G-P8 – Hur APK:n når ägaren. Klar 2026-11-18.** Ägaren valde (b) i
  [0007](decisions/0007-debug-apk-som-ci-artefakt.md): ägaren bygger APK:n
  själv, och CI laddar inte upp någon.
- **G2 – Relayn på riktigt.** Efter P8: hyr en VPS i EU och sätt upp relayn
  enligt `relay/README.md`. Claude kan hjälpa till steg för steg.
- **G3 – Två riktiga telefoner.** Prova prototypen. Kör även spiken på en
  arm64-telefon (villkor 1 i 0003).
- **G4 – Lagring (före P3). Klar 2026-11-14.** Ägaren valde (A) och (i) i
  [0005](decisions/0005-lagring-i-prototypen.md): hela tillståndet i en enda
  valvpost, meddelanden sparas bara tills de har visats (ändrat i F3, 0010),
  och gränsen 300 ms för en skrivning.
- **G5 – Sessionsregeln (före P4). Klar 2026-11-16.** Ägaren valde (b) och
  (iii) i [0006](decisions/0006-sessionsregeln.md): appen skickar på den
  senast aktiva sessionen, ordnad med en räknare, och inga sessioner raderas
  i prototypen.

## Fas 2 – Klar för första utdelning (bara till testare)

### Klart när

Fas 2 är klar när allt detta gäller:

1. Alla OGRANSKAT-punkter är granskade av en kryptoexpert (G6), och fynden är
   rättade (F8).
2. Telefontesterna (G3, med protokollet i F6) är godkända av ägaren.
3. `LICENSE` är AGPL-3.0 (G8).
4. CI är grön.

Allt under "Före första utdelning" nedan ska då också vara gjort.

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
- [ ] **F8 – Rätta alla fynd** från granskningarna (G6) och telefontesterna
  (G3).
- [ ] **F16 – Rättningar efter helhetsgranskningen 2026-11** som inte
  gjordes i granskningens egna PR:er
  ([`docs/granskning/helhetsgranskning-2026-11.md`](granskning/helhetsgranskning-2026-11.md),
  "Kvar som paketet F16"). Varje punkt i en egen PR, tester först:
  - ~~a-4: återställningsskärmen också för ett skadat Olm-tillstånd~~
    (gjort 2026-11-29: `OlmService.checkSaved()` när identiteten läses);
  - ~~a-5: `restoreSaved` igen efter ett fel vid sparandet, och
    dubblettvägen i `_addIncoming`~~ (gjort 2026-11-29:
    `Transport.reloadSaved()` efter ett fel från `receive` och `encrypt`;
    dubblett bara när det befintliga har ett annat `savedId`);
  - a-5 (resten, granskningen av #78): `markSent` och `addContact` som
    sparade men kastade: meddelandet visas som väntande, respektive
    kontakten syns, först vid nästa start;
  - ~~a-6: en global felhanterare som slänger texten, och bredare regler i
    `no_logging_test.dart` (`lib/crypto`, `System.out` i Kotlin)~~ (gjort
    2026-11-29; kvar: var Rusts stderr hamnar på Android är inte
    verifierat);
  - ~~a-1 (resten): fasta testvektorer för brevlåde-ID (0004 §11.4) och för
    kopian av kontrollkoden i `sha_crypto_service.dart`~~ (gjort 2026-11-29);
  - ~~e-12: angriparna från utdelningen enligt 0014 i `hotmodell.md`~~
    (gjort 2026-11-29); e-12 (resten, granskningen av #83): ett steg i
    `docs/release.md` att läsa diffen sedan förra releasen innan bygget,
    eftersom den som ändrar koden i repot annars får ägarens signatur;
  - ~~f-4: `cryptography` låst exakt med egen Dependabot-grupp~~ (gjort
    2026-11-29); f-5: `distributionSha256Sum` för Gradle (väntar på
    kontrollsumman från services.gradle.org, som molnsessionen inte når);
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
  - **efter G3:** engelska systemtexter (d-7, ett SDK-paket, eget litet
    beslutsunderlag);
  - beslutade 2026-11-29 och gjorda i egna PR:er efter granskningen, inte
    här: texterna i appen (d-A2, a-3, d-1, d-2, d-3, d-10, småsakerna; #72)
    och en runda när appen öppnas (b-B3; #73).

### Grindar (bara ägaren)

- **G6 – Kryptoexperten.** Hitta en kryptoexpert och låt hen granska F1.
  Fynden blir F8.
- **G7 – Säkerhetsuppdateringar.** Slå på Dependency graph, Dependabot alerts
  och security updates, och godkänn planen i 0004 §12.
- **G8 – AGPL och öppen källkod.** Repot görs publikt för insyn (ägarens
  beslut 2026-11-18), men koden är "All rights reserved" och får inte
  kopieras eller delas ut. `LICENSE` byts till AGPL-3.0 före första
  utdelningen av appen. När ägaren säger till förbereder Claude en PR som
  byter `LICENSE`, uppdaterar README och 0002, och lägger till CONTRIBUTING
  med ett förslag på CLA. Bara ägaren mergar den.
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

Efter G3, provat lokalt med två telefoner, beställde ägaren mer i appen.
DEL 1 byggs nu, ett paket i taget och utan att röra kryptot. DEL 2 blir
först beslutsunderlag ("Proposed – owner decides"), och byggs i ordning
när ägaren har godkänt dem. Video tas senare.

### Paket

- [ ] **F17 – Inställningar**, i flera PR:er:
  - ~~en sida per område; Integritet med inkognitotangentbordet (på från
    början) och låset direkt, efter 1, 5 eller 15 minuter (0011);
    Historik med "För alltid" sist (0010); Chattar med "Radera alla
    chattar"; Om SHA med versionen, fingeravtrycket och licenserna~~ (gjort
    2026-11-30);
  - ~~Utseende: tema (system, ljust, mörkt) och textstorlek~~ (gjort
    2026-11-30);
  - ~~Chattar: blockera en kontakt~~ (gjort 2026-11-30);
  - Chattar: radera en kontakt. Att radera en kontakt, och
    att "Radera alla chattar" också tar bort det som väntar i utkorgen,
    kräver nya anrop i Olm-lagret (G15);
  - Språk: beslutsunderlag först (G13);
  - Notiser: beslutsunderlag först (G14). Av från början, "Visa inte
    innehåll" som standard när de slås på, och en tydlig text om att de
    bara fungerar medan appen kör;
  - med flit inte: läskvitton, "skriver…", "senast online" och
    länkförhandsvisningar.
- [x] **F18 – Tema per chatt:** standard eller svartvitt (mörkare). Efter
  Utseende i F17. (Gjort 2026-11-30.)
- [x] **F19 – Hämtintervall:** 5 s, 10 s, 30 s, 1, 5, 15 och 60 minuter och
  ett eget värde (minst 5 s), med en varning när intervallet är för tätt
  för antalet kontakter (3 brevlådor per kontakt och 120 anrop i minuten
  per IP: ungefär 3 kontakter vid 5 s, 6 vid 10 s, 20 vid 30 s och 40 vid
  1 minut; appen håller sig till 100 i minuten, så den varnar vid fler än
  2, 5, 16 och 33). Gjort 2026-11-30, efter G16.
- [ ] **F20 – Inbyggd serveradress i release-bygget**, som går att ändra
  under Inställningar. Efter G2.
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

### Grindar (bara ägaren)

- **G13 – Språk.** Beslutsunderlaget
  [0022](decisions/0022-sprak-i-appen.md) (tillsammans med d-7 i F16):
  vilka beroenden (`flutter_localizations` ur SDK:n), och de engelska
  texterna, som ägaren godkänner.
- **G14 – Notiser.** Beslutsunderlaget
  [0023](decisions/0023-notiser.md): en ny behörighet
  (`POST_NOTIFICATIONS`), och om appen ska hämta medan den är i
  bakgrunden. I dag hämtar den bara när den är öppen ("Målet" i
  `CLAUDE.md` och 0002), så notiser kan bara komma medan appen är framme
  om inte det ändras.
- **G15 – Radering i Olm-lagret.** Att radera en kontakt med dess
  sessioner, och att tömma utkorgen, kräver nya anrop i
  `lib/crypto/src/sha_olm_service.dart` (ingen ny kryptografi, bara att
  ta bort sparat). Ägarens ok behövs, som för a-2.
- **G16 – Hämtintervallen i `CLAUDE.md`. Klar 2026-11-30:** ägaren mergade
  #89.
- **G17 – DEL 2.** Ägaren godkänner underlagen, ett i taget eller alla,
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

## Före första utdelning

Inget av detta behövs för prototypen, men allt behövs innan appen ges till
någon annan än ägaren (0003, 0004 §13):

- En kryptoexpert har granskat alla OGRANSKAT-punkter och listan sist i
  0004. OGRANSKAT-punkterna, som byggs i prototypen med det rekommenderade
  alternativet och märks `OGRANSKAT (0004 §N)` i koden:
  - **§1** – kontrollkoden räknas med dagens funktion på
    Olm-identitetsnycklarna (P4).
  - **§3 (A)** – en separat statisk X25519-nyckel för brevlåde-ID:n.
    Kontrollkoden omfattar inte adresseringsnycklarna (P4).
  - **§4** – storleken visar typ 0 (allt före det första svaret) och
    kedjeindex (P5), och Olm lämnar avsändarens identitetsnyckel (typ 0) och
    ratchet-nyckel (typ 1) i klartext (`fragor.md` fråga 4, 2026-11-30).
  - **§5** – paketets huvud är inte bundet till innehållet, och Olm version
    1 med 8 byte MAC används (P5).
  - **§6** – ordningen vid krascher, pickles och pickle-nyckeln, att typ 0
    först provas mot sparade sessioner, och att varje försök börjar från den
    sparade pickeln (P3). Prototypen använder §6 (c) på valvet: hela
    tillståndet i en enda valvpost (0005).
  - **§7** – historiken (F3) delar valvets nyckel enligt (B) i 0010, inte
    en nyckel per konversation, och märks `OGRANSKAT (0004 §7)`.
  - Byggs inte i prototypen men står också i listan sist i 0004: §4
    alternativ C och ett yttre lager.
- Raderingsregeln för gamla sessioner (0004 §2, F2) är granskad av
  kryptoexperten (G6). Den är byggd enligt (iv) i 0009 och märkt
  `OGRANSKAT (0009)`. Utan den skulle gamla sessioners nycklar ligga kvar i
  telefonen.
- Flutter/Dart-lagret och bygget är granskade (F1, G6).
- Planen för säkerhetsuppdateringar (0004 §12) är godkänd, och Dependabot
  alerts och security updates är påslagna (G7).
- `LICENSE` är bytt till AGPL-3.0 (G8).
- Ägaren har godkänt texterna som användaren ser och som lovar något.
  Godkända 2026-11-29 (helhetsgranskningen, "Ägarens beslut"):
  identitetstexten, "Spara inte", "säkerhetschip", brevlåde-id i
  butikstexterna och policyn, slumpkällorna, "ses på riktigt",
  hämtningstexterna, småsakerna, servertexten "Servern kan inte läsa dina
  meddelanden" (0002 hade en liknande mening som förslag; nu beslutad där)
  och 5 respektive 30 sekunder i öppningsrundan (0004 §9). Kvar:
  historikens texter (F3, 0010),
  butikstexterna i helhet och hemsidan (F11, F13, `docs/butikstexter.md`
  har en ruta för det), ändringsloggen (F12) och integritetspolicyn med
  GDPR-delarna (G10; kontaktadressen är inskriven).
- Någon som kan upphovsrätt har kontrollerat licensfrågan (0012, "Att
  göra"), oavsett alternativ.
- Varje bibliotek i APK:n går att dela ut under AGPL-3.0 tillsammans med
  `flutter_vodozemac`, och licenssidan visar dem alla (0012). Sedan F5
  jämför CI listan över Android-bibliotek med Gradles lista, och ett
  bibliotek under BSD eller MIT måste ha sin text på sidan. Ej kontrollerat:
  - om något Apache-bibliotek, eller ZXing, har en NOTICE-fil som också ska
    med (Apache 2.0 §4 d);
  - libyuvs text mot den som `camera-core` faktiskt har med: texten är
    hämtad ur en kopia i paketet `yuv-sys`, eftersom Googles sidor är
    spärrade i molnmiljön;
  - `.so`-filerna i APK:n, som Gradles lista inte visar. De kommer från
    Flutters motor, `flutter_vodozemac` (Rust-paketen står i `rust.txt`) och
    `camera-core` (libyuv). Inget plugin har beroenden som filer
    (`files()`) i dag.
- Spiken och appen är körda på en riktig arm64-telefon (G3, F6).
- Rust i Android-bygget är låst och cargo körs med `--locked`, och
  cargokits byggverktyg hämtar sina Dart-paket låsta, eller så har ägaren
  accepterat risken skriftligt i 0004 §13 punkt 10. För prototypen godtog
  ägaren båda 2026-11-29. I dag bygger cargokit med CI-maskinens `stable`
  och verktygets paket utan låsfil, och att ändra det kräver ett ändrat
  plugin.

## Fas 3 – Version 1.0 som APK

### Klart när

Version 1.0 är publicerad som signerad APK på hemsidan och i GitHub
Releases. Certifikatets fingeravtryck står i README, SECURITY.md, releasen
och på hemsidan, och APK:ns SHA-256 i releasen och på hemsidan (0014,
ägarens beslut 2026-11-25). Google Play är uppskjutet.

### Paket

- [ ] **F9 – Krav för utdelning utanför Play** (ändrat efter 0014).
  Kontrollera mot Googles egna sidor, med datum, strax före släppet:
  - utvecklarverifieringen: ADB eller ett begränsat konto (V2) under
    testfasen; fullt konto (V1) eller ingen registrering (V3) beslutas 2027;
  - Androids installationsflöde för APK:er från en hemsida;
  - målnivån (target SDK), som behålls;
  - F-Droids krav, när det blir aktuellt efter G8.

  `docs/play-krav.md` om Play behålls som underlag om Play blir aktuellt.
  Höj Flutter-versionen i en egen PR om det behövs.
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
- [ ] **F15 – Frivillig uppdateringskontroll** (0014 (3b)). **Pausat av
  ägaren 2026-11-27**: byggs inte förrän ägaren har bekräftat hemsidans
  adress (0014, öppen fråga) och slagit på GitHub Pages, och sagt till.
  Avstängd från början, versionsfilen på GitHub Pages, högst en gång om dagen när appen
  är öppen, samma anrop för alla, och bara "ny version finns" med en fast
  länk. Texterna i 0014 är godkända. Data safety-underlaget och
  integritetspolicyn uppdateras.

### Grindar (bara ägaren)

- **G12 – Hur appen delas ut. Klar 2026-11-25.** Ägaren valde i
  [0014](decisions/0014-utdelning-av-appen.md): (1a) hemsidan och GitHub
  Releases, F-Droid efter G8, Google Play uppskjutet; (2b) och (2c) för
  fingeravtrycken; (3b) med versionsfilen på GitHub Pages; ADB eller (V2)
  under testfasen; `applicationId` `io.github.w1sam1one.sha` och `minSdk`
  28. Öppen fråga: hemsidans adress, som blir den fasta länken i F15.
- **G9 – Signeringsnyckeln.** Skapa nyckeln på den egna datorn, förvara och
  säkerhetskopiera den enligt 0014 (två krypterade kopior offline,
  lösenordet för sig, en provad återställning), och skriv in certifikatets
  fingeravtryck. Under testfasen ADB eller ett begränsat konto (V2) för
  utvecklarverifieringen.
- **G10 – Hemsidan och integritetspolicyn.** Slå på GitHub Pages för repot,
  för versionsfilen i F15 och för hemsidan om ägaren bekräftar att den ska
  ligga där (G12), och publicera integritetspolicyn på hemsidan.
- **G11 – Släppet.** Bygg och signera på den egna datorn, kontrollera
  fingeravtrycket, installera först på egna telefoner, dela ut till testare
  efter G6, G8 och allt under "Före första utdelning", och publicera sedan
  releasen med fingeravtrycken enligt `docs/release.md` (F13).

## Efter version 1

- iOS.
- Tor eller liknande, och flera relays.
- Gruppchattar.
- Ett kvantsäkert lager (frågan till kryptoexperten i 0003).

## Logg

Nyast först. En rad per paket eller körning som ändrar något.

- 2026-11-30 – F17, blockera: under Inställningar › Chattar kan en kontakt
  blockeras (dialogen frågar först och säger vad som händer). Appen hämtar
  då inga av kontaktens brevlådor och skickar inget till den; det som väntar
  i utkorgen skickas när kontakten avblockeras, och chatten visar att den är
  blockerad i stället för skrivfältet. Valet sparas i inställningarna
  (`blocked`, bara kontakt-ID:n). Att radera en kontakt väntar på G15.
  Efter granskningen: blockeringen gäller också en hämtning eller sändning
  som redan pågår, rundtestet prövar nu rundan, och dialogen säger att det
  som ligger kvar på servern (högst 48 timmar) visas vid nästa hämtning
  efter avblockeringen.
- 2026-11-30 – F19: hämtintervallen 5, 10 och 30 sekunder, 1, 5, 15 och 60
  minuter och ett eget värde (5 sekunder till ett dygn), efter G16 (#89).
  Valet sparas som `fetch` och `fetchSeconds`; ett val sparat före F19
  (minuter under `interval`) läses fortfarande. Under Server och hämtning
  varnar appen när intervallet är för tätt för antalet kontakter (3
  brevlådor per kontakt, högst 100 anrop i minuten från appen, under
  serverns 120) och säger hur ofta den hämtar i stället; rundan blir längre
  som förut (`planRound`). 0002, 0004 §9, ändringsloggen och butikstexterna
  (behöver ägarens ok) säger det. 0016 i #93 kan ändra snabbläget senare.
- 2026-11-30 – F21: appens ikon är loggan "Länkade ringar" (ägarens val
  2026-11-30). Källan `docs/brand/sha-ikon.svg`; en adaptiv ikon i
  `mipmap-anydpi-v26` (`ic_launcher` och `ic_launcher_round`) med
  bakgrunden #0B1A26, förgrunden som VectorDrawable (skalad 0,84 och
  flyttad 12/12,42, inom den säkra zonen på 66 dp), ett monokromt lager för
  temaikoner och en vit notisikon (`ic_stat_sha`, används först med
  notiser, G14). Flutters PNG-ikoner är borttagna, inga nya beroenden.
  `test/release/app_icon_test.dart` kontrollerar banorna, strecken, den
  säkra zonen och att inga PNG:er finns kvar.
- 2026-11-30 – Beslutsunderlagen för G13 och G14 (Proposed – owner
  decides): [0022](decisions/0022-sprak-i-appen.md) språk i appen
  (rekommendation: Flutters egna texter på svenska nu med
  `flutter_localizations`, sedan hela appen på engelska med egna tabeller)
  och [0023](decisions/0023-notiser.md) notiser (rekommendation: en frivillig
  förgrundstjänst om ägaren ändrar "Målet", annars vänta). 0023 fann att
  valvets nyckel på Android 12 och senare kräver en upplåst telefon också
  för att spara, så appen kan där troligen inte ta emot något medan
  telefonen är låst (ej provat).
- 2026-11-30 – F22: lasttest av relayn med Go:s egna verktyg
  (`relay/load_test.go`, bara standardbiblioteket, körs bara med `-bench`)
  och resultatet i `relay/DRIFT.md`, avsnitt 8. Mätt i molnmaskinen: en tom
  hämtning med ny TLS-anslutning, som appen gör, kostar relayn 270–390 µs
  CPU-tid (2 500–3 800 per sekund och kärna) och 2 138 byte TLS med testets
  certifikat (cirka 3 000 byte med TCP- och IP-huvud, räknat); ett kort
  paket tar 450–470 byte minne. Uppskattat: en VPS med 1 kärna och 1 GB
  klarar cirka 1 000 tomma hämtningar per sekund, alltså minst 600
  samtidigt öppna appar, och processorn tar slut före minnet. Inte mätt:
  nginx framför, en riktig VPS, appens egen TLS-klient och long polling
  (0016).
- 2026-11-30 – Hotmodellen rättad: ett Olm-meddelande av typ 0 (allt före
  det första svaret) bär avsändarens identitetsnyckel, basnyckeln och
  mottagarens engångsnyckel i klartext (vodozemac 0.11.2,
  `pre_key.rs:111-127`). Servern kan alltså känna igen samma avsändare i
  flera brevlådor tills svaret kommit. Hittat under arbetet med
  beslutsunderlagen för DEL 2.
  Hotmodellen, frågan till kryptoexperten (`fragor.md` 4), `ogranskat.md`,
  "Teknisk information", README, `relay/README.md`, `lib/crypto/README.md`,
  Data safety, integritetspolicyn och butikstexterna (de två sista behöver
  ägarens ok) säger det nu, också att samma ratchet-nyckel i typ 1 kopplar
  ihop en konversations brevlådor mellan dygn tills ett svar har lästs.
  Kommentaren i `olm_wire_format.dart` som sade att servern bara ser
  brevlåde-ID och storlek är rättad. Ingen logik ändras, bara texter.
- 2026-11-30 – F18: tema per chatt, Standard eller Svartvitt, i chattens
  meny (paletten-knappen överst). Svartvitt är en mörkare palett i grått,
  svart och vitt (`ShaColors.monochrome`); grönt för "verifierad i person",
  varning och fara behåller sina färger, eftersom de betyder något. Valet
  sparas per kontakt i inställningarna (`monochromeChats`), bara kontakt-ID:n
  läses. Kontrasttestet gäller också den paletten.
- 2026-11-30 – F17, Utseende: tema som telefonen (från början), ljust
  eller mörkt, och textstorleken Mindre, Normal, Större eller Störst
  utöver telefonens egen. Färgerna är nu ett tema-tillägg (`ShaColors` med
  `dark` och `light` i `lib/app/theme.dart`) som skärmarna läser med
  `context.sha`; ett test stoppar en skärm som väljer palett själv, och
  kontrasttestet gäller båda paletterna (4,5:1 för text, 3:1 för
  fältkanter). De sista fasta färgerna utanför temat (identitetsskärmen,
  skannerns ram) läses nu ur temat. QR-koden har en egen mörk färg i alla
  teman, och skannern är alltid mörk (granskningen av #91).
- 2026-11-30 – F23: beslutsunderlagen 0015–0021 för DEL 2 (Proposed –
  owner decides), med nya beroenden (inga föreslås; alternativen med
  version och licens), vad kryptoexperten behöver granska, och frågor till
  ägaren. Granskade av en separat agent; de allvarliga fynden (radnummer,
  Darts proxy, krocken med F19 och #89, paketnummer, ratchet-nyckeln i typ
  1, ordningen vid hämtning, ljudets storlek och "ingen fil") är rättade.
  0016 föreslår att F19 väntar på beslutet om long polling.
- 2026-11-30 – Olm 0.10.0 i appen och spiken, enligt ägarens besked
  2026-11-29 (0004 §12 punkt 4): Dependabots #86 gällde bara spiken, så
  båda uppdaterades här med Flutter 3.47.7 och #86 stängs. 0.10.0 är 0.9.2
  utgiven på nytt: Rust-koden, cargokit, Android-delen och Dart-koden är
  identiska, och `rust.txt` är oförändrad.
- 2026-11-30 – Ägarens beställning efter G3 i fas 2b (F17–F23, G13–G17).
  F17, första delen: Inställningar har en sida per område. Integritet:
  inkognitotangentbordet (på från början; chatten, kontaktens namn och
  sökningen följer det, och ett test kräver att varje textfält säger
  något om det) och låset direkt, efter 1, 5 eller 15 minuter (0011),
  som låser direkt medan inställningarna inte är lästa. Historik: "För
  alltid" sist (0010), som inte tar bort något efter tid. Chattar:
  "Radera alla chattar" tar bort historiken, det lästa men inte visade och
  chattarna med Olm-lagrets befintliga anrop; det som väntar i utkorgen
  blir kvar, skickas och sparas sedan enligt Historik, och dialogen säger
  det. Om SHA: versionen från
  Android, fingeravtrycket och licenserna. Texterna i "Teknisk
  information", ändringsloggen, butikstexterna (behöver ägarens ok igen),
  integritetspolicyn, Data safety, README, hotmodellen och
  testprotokollet stämmer med det.
- 2026-11-29 – F16 småsakerna i koden: skannern väntar på att de sparade
  kontakterna lästs innan den avgör om en kod är en känd kontakt
  (`ContactsStore.byIdWhenReady`, två tester); relayns minnestest använder
  format 3:s paketstorlekar ur konstanterna; `check-manifest.py` kräver
  `allowBackup="false"`, `usesCleartextTraffic="false"`, `exported` på varje
  komponent och bara startaktiviteten exporterad, med sju nya fall i
  `test-ci-scripts.sh`. Appens manifest tar därför bort androidx:s
  exporterade `ProfileInstallReceiver` (profilinstallation via adb, som
  appen inte använder), och skannern visar ett fel också när en sparad
  kontakt inte går att läsa.
- 2026-11-29 – F16 f-4: `cryptography` är låst exakt (2.9.0) i
  `pubspec.yaml`, som Olm-paketen, med en egen Dependabot-grupp, och ett
  test kräver det (`build_pins_test`). Låsfilen är oförändrad. f-5
  (Gradles `distributionSha256Sum`) väntar på kontrollsumman.
- 2026-11-29 – F16 e-12: hotmodellen har angriparna från utdelningen
  enligt 0014: en falsk APK på en falsk sida, en läckt eller förlorad
  signeringsnyckel och ett kapat GitHub-konto, med vad var och en kan och
  inte kan, och vad som skyddar (certifikatets fingeravtryck, nyckeln bara
  hos ägaren, kontots skydd som ägarens sak).
- 2026-11-29 – F16 d-6: ordtestet (`store_texts_test`) läser också
  integritetspolicyn, README, SECURITY.md och `data-safety.md` mot 0002:s
  förbjudna ord på svenska och engelska (en rad som citerar regeln får
  nämna orden). En ändring i policyn eller `data-safety.md` kör nu
  Flutter-jobbet i CI, som README och SECURITY.md redan gjorde.
- 2026-11-29 – F16 a-6: fel som ingen fångar slängs utan text
  (`dropUncaughtErrors` i `main()`: `FlutterError.onError`,
  `PlatformDispatcher.onError` och `ErrorWidget.builder` med en fast text),
  så ingen bibliotekstext med nycklar hamnar i loggen eller på skärmen;
  appen har ingen fellogg alls. `no_logging_test` täcker nu också
  `lib/crypto` för felobjekt i texter (ett ställe som bara läser texten för
  att sortera felet är märkt och räknat), `FlutterError.presentError` och
  `System.out`/`System.err` i Kotlin. Tre tester, sex mutationer.
- 2026-11-29 – F16 a-1 (resten): fasta testvektorer för brevlåde-ID (0004
  §11.4) och för kopian av kontrollkoden i `sha_crypto_service.dart`, från
  RFC 7748:s X25519-nycklar och räknade på sidan med Pythons `cryptography`
  (`test/crypto/fixed_vectors_test.dart`). Samma ID på båda sidor, olika
  per riktning och dag; de två kopiorna av sifferfunktionen ger samma kod.
- 2026-11-29 – F16 a-2 (ägarens ok): visade engångsnycklar som ingen
  använt på 30 dagar tas bort i varje runda (`removeOldSessions`), inte
  bara när QR-koden visas igen. Samma kod som vid visningen (ett försök per
  nyckel på ett nytt konto ur pickeln); pickle-nyckeln läses bara när någon
  nyckel har gått ut. Tre tester, en mutation.
- 2026-11-29 – F16 a-5: ett anrop som kastar kan ändå ha sparat
  (`olm_service.dart`). Efter ett fel från `receive` i hämtningen och från
  `encrypt` i chatten läser transporten in- och utkorgen igen
  (`Transport.reloadSaved()`), så meddelandet visas direkt och inte först
  vid nästa start; ett utgående skickas också direkt. En omläsning väntar
  på en pågående läsning och gör sedan om den. Samtidigt dubblettvägen i
  `_addIncoming`: en inkorgspost
  som redan ligger i chatten med samma `savedId` är ingen dubblett och
  stannar i inkorgen tills chatten visat den, så att den sparas i historiken;
  förut togs den bort utan `keep`. Testvalvet kan låta en skrivning landa
  och sedan kasta. Tre tester, fyra mutationer.
- 2026-11-29 – F16 a-4: ett skadat Olm-tillstånd har en väg ut. När
  identiteten läses vid start kontrolleras också att det Olm sparat går att
  öppna (`OlmService.checkSaved()`: tillståndet avkodas, pickle-nyckeln
  finns och kontot och sessionerna öppnas med den). Går det inte visas
  återställningsskärmen, som förut bara visades för en oläsbar
  identitetsnyckel; tidigare blev kontaktlistan tom utan fel och rundorna
  misslyckades tyst. En låst telefon ger "Försök igen" som förut. Skärmens
  text nämner att det sparade kan vara skadat. Åtta enhetstester och tre
  widgettester.
- 2026-11-29 – Ägarens besked: 5 och 30 sekunder i öppningsrundan godkända
  (0004 §9), servertexten "Servern kan inte läsa dina meddelanden" godkänd
  ("Före första utdelning"), och 0.10.0 av Olm-paketen tas in i appen när
  Dependabot öppnar PR:en för spiken (0004 §12 punkt 4). F16 påbörjas;
  ägaren kör G3 under tiden.
- 2026-11-29 – `flutter_vodozemac` och `vodozemac` 0.9.1 → 0.9.2 i appen och
  spiken tillsammans (ägarens val A efter Dependabots #69, som bara gällde
  spiken; 0004 §12 punkt 4). Olm-craten är kvar på 0.11.2; inga ändringar i
  Dart-API:t. Låsfilerna räknade om med Flutter 3.47.7, `rust.txt` skapad
  på nytt ur pluginets nya `Cargo.lock`.
- 2026-11-29 – Ägarens beslut efter helhetsgranskningen, inskrivna:
  identitetstexten och de övriga texterna godkända (#72), tre brevlådor
  behålls, en runda när appen öppnas (#73, 0004 §9), frågan om
  adresseringsnyckeln märkt viktig i `fragor.md`, Rust och cargokits
  Dart-paket godtagna för prototypen (0004 §13 punkt 10), kontaktadressen i
  integritetspolicyn, a-2 in i F16, d-7 efter G3. Förslaget till `CLAUDE.md`
  ligger i en PR som ägaren mergar.
- 2026-11-29 – CI: Gradle frågar inte längre Maven Central efter Flutters
  motor (`io.flutter`), som bara finns i Flutters eget förråd; `429 Too
  Many Requests` därifrån fällde arm64-jobbet igen efter granskningen.
  Inget nytt beroende (F16, CI-punkten). Testet av CI-skripten läser hela
  svaret från `changed-jobs.sh` innan det söker i det: `grep -q` stängde
  röret i förtid och `pipefail` gjorde det till ett fel (#70).
- 2026-11-29 – En runda när appen öppnas (ägarens beslut efter
  helhetsgranskningen, b-B3): varje brevlåda hämtas vid en slumpad tid inom
  5 sekunder när appen öppnas, sedan följer rundorna intervallet som förut.
  En paus och återkomst inom 30 sekunder startar ingen ny öppningsrunda.
  0004 §9, "Teknisk information", inställningarnas text och testprotokollets
  4.8 är uppdaterade; två tester.
- 2026-11-29 – Texterna i appen enligt ägarens beslut efter
  helhetsgranskningen: identitetstexten säger att kontrollkoden gäller
  nyckeln som krypterar (d-A2), "Teknisk information" säger att
  kontrollkoden inte omfattar X25519-nyckeln, vad "Spara inte" betyder
  (a-3) och att bara X25519-nyckeln kommer från de två slumpkällorna (d-3);
  "Nyckeln sparas krypterad med en nyckel i …" (d-1); "Kontakter läggs bara
  till genom att ni skannar varandras QR-koder. Gör det när ni ses på
  riktigt." (d-10); brevlåde-id per kontakt och riktning i butikstexterna
  och policyn (d-2, e-9); och småsakerna: rubriken "Historik", "be den
  andra", återställningstexten, PIN-kod/mönster/lösenord, datum på äldre
  meddelanden, "utvecklingsversion", licenssidans rubriker på svenska.
- 2026-11-28 – **Helhetsgranskningen** av hela repot på ägarens begäran,
  före G2 och G3: sex oberoende granskare (kryptot och lagringen, hela
  flödet, relayn, appens texter, dokumenten, bygget och CI), rapport i
  `docs/granskning/helhetsgranskning-2026-11.md`. Sju allvarliga fynd: sex
  rättade i egna PR:er (#59 relayns minnesräkning, #60 hämtfönstret, #62
  historiken i chatten, #64 CI för filerna testerna läser, #65 F15 och
  README), ett väntar på ägaren (identitetstexten). Bör rättas: 36 fynd,
  17 rättade (#61, #63, #65–#67 med flera), 11 väntar på ägaren, 8 är
  paketet F16. Dessutom #57 (arm64-bygget i CI) och #58 (Dependabot) på ägarens
  begäran. Inget hindrar G2 eller G3 när PR:erna är mergade.
- 2026-11-28 – Testprotokollet och `docs/prototyp.md`, helhetsgranskningen
  (område b, e-3): appen låser direkt efter **Fortsätt** (1.2 och
  prototypen), Kontakter visas efter upplåsning (5b.3, 5b.7), 4.6 säger
  vad som går att se, 5.5 nämner utkorgen, en ny punkt 4.8 om "Varje
  timme", 3.5 och 3.6 stämmer med knapparna, ordningen 5b.8/5b.9, och
  raden i avsnitt 8 om visade meddelanden följer 0010.
- 2026-11-28 – Dokumenten, helhetsgranskningen (område e, delar av f och
  a): F15 står som pausat av ägaren; README lovar inte mer om nätet än vad
  som är kontrollerat och pekar på `docs/granskning/`; `SECURITY_REVIEW.md`
  är märkt historisk; `lib/crypto/README.md` beskriver Olm och märker format
  2 som oanvänt; Play-underlagen säger att Play är uppskjutet; gamla
  uppgifter om minSdk 24, "meddelanden sparas bara tills de har visats",
  `se.sha.sha` och radnummer är rättade; "Före första utdelning" har fått
  ägarens godkännande av texterna och upphovsrättskontrollen från 0012;
  cargokits olåsta Dart-paket står i `flutter-och-bygget.md`.
- 2026-11-28 – `relay/DRIFT.md`, helhetsgranskningen (område c): port 80
  och 443 öppnas först när nginx är inställt utan loggar; ett steg om swap
  (IP-adresser får inte hamna på disk) och `MemorySwapMax=0`, `LimitCORE=0`
  och `IPAddressDeny` i tjänsten; minnesgränserna sänkta till vad 1 GB
  rymmer (`-max-total-mib 192`, `GOMEMLIMIT=400MiB`, `MemoryMax=600M`, ej
  mätta); DNS-steget, kopieringen med `scp` och `install`, filnamnet för
  443-blocket, Go-versionen (Debians räcker inte), klockan och
  `unattended-upgrades`. Inget är provat på en riktig Debian 13 (G2).
- 2026-11-28 – Testluckor, helhetsgranskningen (a-1, d-5): en fast
  testvektor för kontrollkodens 20 siffror (0004 §11.3) och för
  `sortedConcat`; och de svenska förbjudna orden från butikstexttestet
  ("spåras", "ingen ser att", …) gäller nu också appens texter. Kvar: en
  vektor för brevlåde-ID (§11.4) och för kopian av kontrollkoden i
  `sha_crypto_service.dart`.
- 2026-11-28 – CI, helhetsgranskningen (allvarligt fynd f-1): README.md,
  SECURITY.md och `docs/hemsida.md` räknades som dokument, så Flutter-jobbet
  kördes inte när de ändrades, fast `fingerprint_test.dart` läser just dem.
  Ett fel fingeravtryck inskrivet i G9 hade passerat CI. De tre körs nu
  Flutter-jobbet för, och `test-ci-scripts.sh` kontrollerar att varje fil
  som ett test namnger gör det. Dessutom: JDK 17 låses på GitHubs runners och skrivs
  ut i Android-jobben, `.gitignore` tar alla nyckelformat och `key.properties`
  överallt, och en oanvänd variabel i `spike-android.yml` är borttagen.
- 2026-11-28 – Historiken i chatten, helhetsgranskningen (allvarligt fynd
  d-A1): inställningen sa "tas bort ur appen när tiden har gått", men bara
  valvposterna togs bort. Chatten visade meddelandena tills appen startades
  om. Nu tas de bort ur chatten i samma rensning, i varje runda och när
  valet sparas, efter tiden då meddelandet sparades i historiken (samma
  tid som på disken, granskningen av #62). Ett meddelande som väntar i
  inkorgen eller utkorgen stannar. Med "Spara inte" finns det som visats
  kvar i minnet tills appen stängs, som "Teknisk information" säger. Fyra
  tester.
- 2026-11-27 – Dependabot, helhetsgranskningen och ägarens begäran:
  versionsuppdateringarna för appens Dart-paket är avstängda i
  `.github/dependabot.yml`, eftersom Dependabot räknade fram låsfilen med en
  annan Flutter än 3.47.7 och varje sådan PR föll i CI (#19, #51). Orsaken
  är att appens `pubspec.yaml` inte låste Flutter-versionen; den låser nu
  `flutter: 3.47.7` som spiken, vars uppdateringar är kvar. #51
  (flutter_riverpod 3.5.0) är stängd utan uppdatering: den drar in fyra nya
  paket som inte står i något beslutsunderlag. Förslaget till hur
  Dart-paketen och deras säkerhetsuppdateringar sköts står i 0004 §12,
  punkt 4, och godkänns i G7.
- 2026-11-28 – Hämtfönstret, helhetsgranskningen (allvarligt fynd b-A1):
  appen hämtade bara dagens och gårdagens brevlåda, men relayn sparar ett
  paket i 48 timmar från det att det lämnades. Ett meddelande som skickades
  sent på dag D och inte hämtades under dag D + 1 hämtades aldrig, fast
  relayn hade det. Appen hämtar nu också förrgårdagens brevlåda, med ett
  test runt dygnsskiftet. Tre brevlådor per kontakt i stället för två, så
  spamgränsen räcker för cirka 40 kontakter med intervallet 1 minut (0004
  §9, 0002 (a) uppdaterade).
- 2026-11-28 – Chatten, helhetsgranskningen (fynd b-B1): stängdes chatten
  medan ett meddelande krypterades, kastade `send` ett fel efter `await`
  (chattens provider är auto-disposed). Meddelandet låg då i utkorgen och
  skickades i nästa runda utan att chatten någonsin visade det, så
  användaren kunde skicka det en gång till. Allt läses nu före `await`,
  med ett test som stänger chatten mitt i krypteringen.
- 2026-11-28 – Relayn, helhetsgranskningen (allvarligt fynd): minnestaket
  räknade `len(paket) + 64` byte, men sparade bufferten från `io.ReadAll`,
  som börjar på 512 byte. Många små paket kunde därför ta nio gånger mer
  minne än det som räknades, och kärnan dödade relayn i stället för att den
  svarade 507. Varje paket sparas nu som en kopia av exakt sin längd, med
  ett test. Läsfel har en egen räknare (`read_errors`), och ett test håller
  löftet om 90 sekunder för IP-adresser.
- 2026-11-27 – CI, helhetsgranskningen: ett nytt jobb, `app-arm64`, bygger
  debug-APK:n för riktiga telefoner (arm64) och kontrollerar att Flutter,
  Olm (`libvodozemac_bindings_dart.so`) och alla andra inbyggda bibliotek
  finns med för arm64 (`.github/scripts/check-apk-abi.py`). Inget laddas
  upp, och appen körs inte på någon telefon (G3). Bygget körs om efter en
  minut om Maven Central svarar 429, högst tre gånger, och jobbet sparar en
  egen Cargo-cache på `main`. Första gröna bygget 2026-11-28.
  `docs/prototyp.md` säger hur ägaren bygger samma APK.
- 2026-11-25 – F14, appens fingeravtryck (0014 (2c)). "Teknisk information"
  har avsnittet "Appens signatur": SHA-256-fingeravtrycket för certifikatet
  som appen är signerad med, i keytools form, med texten att en falsk app
  kan visa vilket värde som helst och att det inte ersätter kontrollen före
  installationen. Ett debug-bygge säger att fingeravtrycket inte är det som
  står på hemsidan, och ett fel säger att det inte gick att läsa. Värdet
  kommer från Android (`PackageManager.signingInfo`, ny kanal
  `AppSignatureChannel.kt`), utan nytt beroende, och kontrolleras i Dart
  innan det visas. Widgettester med en låtsastelefon och ett emulatortest
  som läser det riktiga certifikatet. Ej provat: en release-APK med
  ägarens nyckel (G9).
- 2026-11-25 – F13, utdelning utan Play (0014). `docs/release.md` är
  omskriven för hemsidan och GitHub Releases: signeringsnyckeln med
  säkerhetskopia och fingeravtryck, bygget av en release-APK, kontrollen
  med `apksigner`, provet med ADB, publiceringen och
  utvecklarverifieringen; Play står sist, om det blir aktuellt. README,
  SECURITY.md och den nya `docs/hemsida.md` har raden för certifikatets
  fingeravtryck ("inte skapat än (G9)") och en länk till releaserna, och
  ett test kräver samma värde i alla tre. Ett annat test stoppar
  nyckelfiler och `key.properties` i repot. `applicationId` är nu
  `io.github.w1sam1one.sha` (Kotlin-paketet och `namespace` är kvar), och
  `minSdk` är 28; CI:s manifestkontroll, valvtestet, Data safety-underlaget
  och texterna om Android 7 följer med. En APK efter bytet är en ny app
  bredvid den gamla (`docs/prototyp.md`). Rättat efter den oberoende
  granskningen: fingeravtrycket står i två former, keytools och den som
  `apksigner` visar (gemener utan kolon), och testet kräver att de stämmer;
  `release.md` jämför dem i ett kommando. Hemsidans text kontrolleras mot
  0002. Ej provat: ett release-bygge och `apksigner`, eftersom nyckeln
  skapas i G9.
- 2026-11-25 – F12. `CHANGELOG.md` med version 1.0.0+1, "inte släppt": vad
  som finns med och vad som inte gör det, med samma ord som appen och
  butikstexterna. `test/release/changelog_test.dart` kontrollerar att den
  översta rubriken är versionen i `pubspec.yaml`, att versionCode minskar
  nedåt i filen, att versionsnamnen inte går bakåt, att bara den översta
  är "inte släppt", och att texten följer 0002. CI kör testet också när
  bara ändringsloggen ändras. I `docs/release.md` nämner versionssteget
  ändringsloggen, och varningen överst säger att appen aldrig hämtar i
  bakgrunden. Resten av `release.md` skrivs om i F13.
- 2026-11-25 – Ägarens beslut om 0014 inskrivna: (1a) hemsidan och GitHub
  Releases, F-Droid efter G8 med ägarens nyckel om det går, Google Play
  uppskjutet; (2b) certifikatets fingeravtryck på alla fyra ställen och
  APK:ns SHA-256 i releasen och på hemsidan; (2c) appen visar sitt
  fingeravtryck; `SHA256SUMS` signeras inte nu; (3b) med versionsfilen på
  GitHub Pages och texterna i 0014; ADB eller (V2) under testfasen, (V1)
  eller (V3) beslutas 2027; `applicationId` `io.github.w1sam1one.sha` och
  `minSdk` 28. Fas 3 heter nu "Version 1.0 som APK", F9, F10, F11, G9,
  G10 och G11 är ändrade, och F13–F15 är nya. Öppen fråga: hemsidans
  adress.
- 2026-11-23 – Beslutsunderlaget 0014 om hur appen delas ut, efter
  ägarens önskemål: samma APK på hemsidan och i GitHub Releases, F-Droid
  efter G8, Google Play senare; fingeravtrycken i README, SECURITY.md,
  releaserna och på hemsidan, och i appen; en frivillig
  uppdateringskontroll som bara hämtar en versionsfil. Alternativen jämförs
  för varje punkt, med Googles utvecklarverifiering (2027 globalt; hemsidor
  och andra butiker omfattas inte än), skydd och säkerhetskopia av
  signeringsnyckeln, och vilka paket som ändras. Ny grind G12. Inget är
  byggt.
- 2026-11-23 – Rättningar efter den oberoende granskningen av F11 (#49),
  som ägaren mergade innan granskningen var klar. Allvarligt: dokumentet
  sade att skärmbildstestet aldrig raderar något, men `flutter test` och
  `flutter drive` avinstallerar SHA efteråt, och ibland före. Det raderar
  identiteten, kontakterna och historiken. Nu står det överst: bara på en
  emulator, aldrig på en telefon där SHA används. Övrigt: testet för
  `FLAG_SECURE` fångar nu också en tidig `return`, ett andra `setFlags`,
  `.attributes` och andra aktiviteter i kod och manifest; varje skärmbild
  kontrollerar att den visar rätt skärm och inte låset (det visade att
  bilden "2-chattar" i #49 var fliken Kontakter, som appen öppnar på; nu
  trycks varje flik fram); butikstexterna säger
  att låset kräver ett skärmlås, att rundorna kan ta längre tid, och det om
  brevlåde-id som integritetspolicyn säger; raden om AGPL-3.0 står utanför
  texterna tills G8, och ett test stoppar den; fler förbjudna fraser.
- 2026-11-19 – F11. Butikstexterna på svenska och engelska står som utkast i
  `docs/butikstexter.md`, för ägaren att godkänna: namn, kort och
  fullständig beskrivning, med det appen gör och det servern ser, och utan
  det som `release.md`, punkt 7, förbjuder. Ett test stoppar orden som 0002
  förbjuder och för långa texter, och CI kör det också när bara den filen
  ändras. Skärmbilderna tas med `integration_test/screenshots_test.dart`,
  genom Flutters egen ritning i ett debug-bygge, så `FLAG_SECURE` stängs
  aldrig av. Ett test visar att flaggan sätts utan villkor och att ingen
  källkod stänger av den. Testet stannar om SHA redan har en identitet på
  enheten, så att bilderna aldrig visar någons riktiga kontakter. Inte med
  än: en chatt med meddelanden. Ej kontrollerat: Plays krav på längder och
  bilder (F9).
- 2026-11-19 – F5 klart. Under Inställningar › Server och i "Teknisk
  information" står nu vad servern ser: IP-adressen, när du hämtar och hur
  stora paketen är, men inte meddelandena. Där står också att SHA:s
  serverprogram inte sparar IP-adressen på disk eller i loggar, och
  VPN-meningen från 0008. Ett test stoppar orden som 0002 förbjuder, som
  "anonym" och "inga loggar". Licenssidan har nu alla 66 Android-bibliotek
  i release-bygget och ZXing. Listan jämförs i CI med Gradles egen lista,
  med licensen ur varje biblioteks POM-fil. Alla har Apache 2.0, utom
  Flutters motor (BSD-3, texten finns under "flutter"), och `camera-core`
  har dessutom libyuv (BSD-3). Libyuvs text är
  hämtad ur den kopia som paketet `yuv-sys` på crates.io har med, eftersom
  Googles egna sidor är spärrade i molnmiljön. Ett bibliotek under BSD eller
  MIT måste ha sin text på sidan, annars faller CI. Rättat efter den
  oberoende granskningen: en rad i Gradles träd med ett versionsintervall
  föll bort ur kontrollen utan fel; nu måste varje rad ha en exakt version.
  Licensnamnen jämfördes ord för ord, så att till exempel "Apache 2.0 with
  Commons Clause" gick igenom; nu måste namnet stå på en kort lista. Texten
  om spamgränsen sade "högst 90 sekunder", men servern har adressen så länge
  appen hämtar; nu står det "senast 90 sekunder efter appens senaste kontakt
  med servern", också i relayns README, integritetspolicyn och underlaget
  till Data safety. Fyra moduler utan egen kod är borta ur listan: två
  BOM-filer och två Kotlin-rotmoduler, vars kod finns i `-jvm`-modulerna.
  De står på en uttrycklig lista i skriptet, och varje annan sådan modul
  stoppar CI. Efter den andra granskningen: spamgränsen räknar per
  IP-adress, inte per app, så texten säger nu att adressen finns kvar så
  länge det kommer anrop från den, även från andra på samma nät.
  Förhandsvarningen och "Finns inte än" rättades redan i P6. Ej provat:
  riktiga telefoner (G3).
- 2026-11-19 – F4 steg 1, app-låset enligt (B) i 0011: appen låses när den
  öppnas och efter 5 minuter i bakgrunden, och låses upp med telefonens eget
  lås. Från Android 11 med plattformens `BiometricPrompt` (fingeravtryck,
  ansikte, PIN, mönster eller lösenord), på Android 7–10 med
  `KeyguardManager` (PIN, mönster eller lösenord). Inget nytt beroende, bara
  behörigheten `USE_BIOMETRIC`, som CI:s manifestkontroll nu kräver. Låset
  ligger runt hela navigationen, så att inget som är öppet syns och det
  stängs när appen låses. Tiden i bakgrunden mäts med telefonens tid sedan
  start (`elapsedRealtime`), som inte går att ställa om. Ett fel från
  telefonen håller appen låst. Rättat efter den oberoende granskningen: en
  öppen chatt syntes ovanpå låset, Android 10 kunde låsas för gott, ett fel i
  telefonens fråga låste appen tills den startades om, och klockan kunde
  ställas tillbaka. Efter den andra granskningen: en notis kunde synas på
  låsskärmen; skärmen täcks nu direkt när appen går till bakgrunden, tills
  tiden är kontrollerad. #46 (F3) mergades med texterna i PR:en. Ej provat:
  riktiga telefoner (G3), och Android-delen bara byggd i CI.
- 2026-11-19 – F3, historiken enligt (B) i 0010. Ett meddelande sparas i
  historiken innan det tas bort ur inkorgen eller utkorgen, i egna
  valvposter med slumpade namn (`h.` och 16 hex), högst 100 meddelanden per
  post, listade i Olm-tillståndet. Namnet bokas i tillståndet innan posten
  skrivs, så att ingen post blir kvar som tillståndet inte känner till, och
  ett meddelande som redan finns sparas inte igen. Under Inställningar:
  Spara inte, 7 dagar, 30 dagar (standard) och 1 år. Varje runda tar bort
  det som är äldre, och ett kortare val gäller direkt. Rättat efter den
  oberoende granskningen: en kallstart rensar efter det sparade valet, inte
  standardvalet; en post som valvet inte kan läsa stoppar inte rundorna; en
  dubblett vid gränsen 100 hindras; historiken som visas vid start följer
  valet. Texten i appen läggs fram för ägaren. Ej provat: riktiga telefoner
  (G3).
- 2026-11-19 – Ägarens beslut: Claude mergar också PR:er som förbereder
  utdelningen (`CLAUDE.md`, "Ägarens beslut", punkt 3). Själva utdelningen,
  `LICENSE`, avsnitten Målet, Ägarens beslut och Aldrig, `permissions:` och
  signering är fortfarande ägarens. Ägaren mergar PR:en (#45).
- 2026-11-19 – Rättningar efter granskningen av F2 (#43): tre delar av
  regeln saknade tester, så att ett fel där inte märktes. Nu har de det:
  `markSent` flyttar tiden för vårt senaste paket, villkor 4 räknar med när
  kontakten skrev, och villkor 5 med när vi läste. Raden om F2 nedan sade
  "mutationer för varje villkor"; det stämmer först med #44.
- 2026-11-19 – F2, radering av gamla sessioner enligt (iv) i 0009, med
  24 h marginal (OGRANSKAT (0009)). Varje session har nu tiden för vårt
  senaste paket (`sent`, satt vid `markSent`) och tiden när den blev gammal
  (`qualified`). Varje paket i utkorgen vet sin session. Appen lämnar
  kontaktens tid `t` till `receive`, och regeln körs vid varje skrivning och
  i varje runda. Tillstånd från före F2 räknas försiktigt. Testerna i 0009,
  med mutationer för varje villkor. Ej provat: riktiga telefoner (G3).
- 2026-11-18 – Inför att ägaren gör repot publikt: en varning överst i
  README (ogranskad prototyp, All rights reserved), `SECURITY.md` om att
  rapportera säkerhetsbuggar privat, och samma sak om licensen i
  `CLAUDE.md` ("Målet"), G8 och 0002. Den schemalagda körningen litar bara
  på ägarens egna PR:er och kommentarer, och 0007 säger att CI-artefakter
  inte används. `LICENSE` är oförändrad. Ägaren mergar.
- 2026-11-18 – Ägarens beslut inskrivna: 0007 (b), ägaren bygger APK:n
  själv, så "Klart när" punkt 4 är ändrad och P8 är klar. 0008: VPN-texten
  används (även i 0002), och paket som försvinner vid en omstart godtas.
  0009 (iv) med 24 h marginal, 0010 (B) med 30 dagar som standard, och 0011
  (B) med steg 1 i version 1 (5 minuter) och steg 2 efter telefontester och
  G6. Stegen för att bygga APK:n är ej provade.
- 2026-11-18 – Ägaren valde (C1) i 0012: `zxing2` 0.2.4 med `camera`
  0.12.2 ersätter `mobile_scanner`.
- 2026-11-18 – F5, QR-skannern (0012 (C1)): `mobile_scanner` och ML Kit är
  borta. Kameran tas via `camera` 0.12.2 (CameraX, utan ljud), och koden
  läses av `zxing2` 0.2.4 i ren Dart, i en bakgrundsisolat, en bild i
  taget. `zxing2` hittade inte vissa koder som de var ritade (3 av 120
  med perfekta pixlar), och kastade ibland andra fel än "hittade inget". En
  bild som inte gav något vrids därför ett kvarts och ett halvt varv (0 av
  1000 missade i mätningen). Kameran stängs i bakgrunden och startar igen,
  även efter en nekad behörighet. `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`
  och kravet på kamera tas bort ur manifestet. Det gör också
  `READ_EXTERNAL_STORAGE`, som följer med `WRITE_EXTERNAL_STORAGE`, och
  `ACCESS_NETWORK_STATE` från media3 i CameraX videodel, som skannern inte
  använder. CI bygger appen och kontrollerar release-manifestet.
  Ej provat: en riktig kamera (G3).
- 2026-11-17 – Rättelser efter den oberoende granskningen av PR #39 (0013):
  varje push till `main` har en egen grupp i `concurrency`, så att ingen
  körning där ersätts och lämnar en push oprovad. En flyttad fil räknas med
  båda sökvägarna, och namn med å, ä och ö skrivs som de är
  (`changed-files.sh`). `pipefail` i `changes`. `LICENSE` kör Flutter-jobbet.
  Rätt katalog för cargokits Rust-bygge i cachen. Dependabot följer
  `actions/cache`. Ägaren mergar.
- 2026-11-17 – CI använder färre Actions-minuter
  ([0013](decisions/0013-ci-minuter.md)), efter att budgeten tog slut kl.
  10:04 UTC. Ett nytt jobb, `changes`, väljer jobb efter de ändrade
  filerna: en PR med bara dokument kör bara en snabb kontroll. `concurrency`
  per gren, och cacher för pub, Cargo och Gradle med `actions/cache` 6.1.0
  (ett nytt beroende). Ägaren mergar.
- 2026-11-17 – F9, första delen: `docs/play-krav.md`. Målnivån är läst
  (API 36 från 31 augusti 2026; SHA bygger med 36 enligt källkoden). De fem
  sidorna på support.google.com gick inte att nå från molnmiljön och är ej
  lästa, och tre av adresserna är inte kontrollerade. Rättat 2026-11-19
  efter den oberoende granskningen: sidans datum, antalet sidor och
  citatet.
- 2026-11-17 – F10 klar: utkast till integritetspolicy på svenska och
  engelska (`docs/integritetspolicy.md`) och underlaget till Data safety med
  fil som källa (`docs/data-safety.md`). Punkt 6 och 7 i `docs/release.md`
  pekar dit och stämmer med P6. Mot Googles definitioner kontrolleras
  svaren i F9. Uppdaterat 2026-11-19 efter den nya skannern (#41): QR-koden
  läses i appen, utan ML Kit. Och efter den oberoende granskningen:
  policyn säger att användaren väljer servern och att meningarna om
  servern gäller SHA:s serverprogram, IP-adressen finns i serverns minne i
  högst 90 sekunder, `release.md` säger inte längre att inget skickas, och
  det som saknas för GDPR står som öppet till F9 och G10.
- 2026-11-17 – Rättningar efter den andra oberoende granskningen av fas 2
  (PR #35): villkor 5 i 0009 räknas från det första meddelandet som
  uppfyller villkor 4 (`qualifiedAt`), så att en aktiv chatt inte stoppar
  raderingen, och vår egen klocka står bland luckorna. Steg 3.8 i
  testprotokollet går nu att göra (B väntar med adressen). Skräp i format 3
  kan visa tre olika rader (0008 (i), hotmodellen, fråga 12). nginx-loggen
  högst upp i filen, `sudo -i` och `--run-deploy-hooks` i `relay/DRIFT.md`;
  `docs/prototyp.md` pekar dit. API 28 och `FingerprintManager` i 0011,
  och antagandet om Keystore i 0010.
- 2026-11-17 – Rättningar efter den oberoende granskningen av fas 2:
  TLS och minnet i `relay/DRIFT.md` (port 80 för certbot, `GOMEMLIMIT`),
  rad (i) i 0008, ett femte villkor i 0009 efter ett motexempel, (B2) med
  en nyckel per post i 0010, API-nivåer och minSdk i 0011, och mindre fel i
  F1, F6 och F5.
- 2026-11-17 – F5: beslutsunderlaget
  [0012](decisions/0012-qr-skannern-och-agpl.md) om QR-skannern. ML Kit i
  `mobile_scanner` är inte öppen källkod, och `flutter_vodozemac` har
  AGPL-3.0 utan undantag, så det ser ut som en konflikt redan vid första
  utdelningen. Rekommendation: (C1), `zxing2` med `camera`, en skanner i
  ren Dart, med `RECORD_AUDIO` och `WRITE_EXTERNAL_STORAGE` borttagna ur
  manifestet. En ny grind och en ny punkt under "Före första utdelning".
- 2026-11-17 – F5, första delen: en licenssida under Inställningar ›
  Licenser, med Dart-paketen (bland dem AGPL-3.0 för flutter_vodozemac och
  vodozemac), de två typsnitten (SIL OFL) och de 129 Rust-paketen för
  Olm-biblioteket för Android (`tool/rust_licenses.py`; några används bara
  vid bygget). Förhandsvarningen och "Finns inte än" rättades redan i P6.
  Kvar: VPN-texten (väntar på 0008), §7 i `docs/release.md` (en PR som
  ägaren mergar), och licenserna för Android-biblioteken som
  `mobile_scanner` drar in (ML Kit med Googles villkor, CameraX,
  kotlinx-coroutines, AndroidX), som Flutter inte samlar in.
- 2026-11-17 – F4, första steget: beslutsunderlaget
  [0011](decisions/0011-app-las.md) om app-lås. Rekommendation: (B),
  telefonens eget lås med plattformens `BiometricPrompt`, utan nytt
  beroende. Bygget väntar på ägarens beslut.
- 2026-11-17 – F3, första steget: beslutsunderlaget
  [0010](decisions/0010-historik-i-version-1.md) om historik i version 1.
  Rekommendation efter granskningen: (B2), egna valvposter med en egen
  nyckel per post och en gräns som användaren väljer. Bygget väntar på
  ägarens beslut.
- 2026-11-17 – F2, första steget: beslutsunderlaget
  [0009](decisions/0009-radering-av-gamla-sessioner.md) om när gamla
  sessioner får raderas. Rekommendation: (iv), radera bara när kontakten
  bevisligen har gått vidare. Bygget väntar på ägarens beslut.
- 2026-11-17 – F7 klar: `relay/DRIFT.md` (härdning, systemd, TLS med
  certbot, uppdateringar och övervakning utan IP-adresser; ej provat på en
  riktig server) och beslutsunderlaget 0008 med svar på de öppna frågorna i
  0002. Två beslut väntar på ägaren.
- 2026-11-17 – F6 klar: `docs/testprotokoll.md` med steg, förväntat
  resultat och en ruta för ägarens resultat, inklusive TalkBack och farten i
  valvet på en riktig telefon. Ägaren fyller i det vid G3.
- 2026-11-17 – F1 klar: granskningspaketet i `docs/granskning/`
  (hotmodell, alla OGRANSKAT-punkter med fil och rad, vad som är testat,
  frågor till kryptoexperten, och underlaget för granskningen av
  Flutter/Dart-lagret och bygget). Det används vid G6.
- 2026-11-16 – P8, första delen: `docs/prototyp.md` (servern, APK:n, två
  telefoner) och beslutsunderlaget 0007 om att ladda upp debug-APK:n från
  CI. Ny grind G-P8: P8 väntar på ägarens beslut.
- 2026-11-16 – P7 klar: `test/chain/relay_chain_test.dart` kör två appar
  mot den riktiga relayn i CI (`tool/build_relay.sh`, Go i Flutter-jobbet):
  204, 507 och 429, dubbletter, en krasch efter att relayn tog paketet och
  en misslyckad skrivning hos mottagaren. Mutationer: fel brevlåda och ingen
  kontroll av dubbletter fångas.
- 2026-11-16 – P6 klar: appen skickar och hämtar via servern. En
  relay-klient med `dart:io`, varje brevlåda vid en egen slumpad tid i
  intervallet (§9 (b)), bara när appen är öppen, och `Retry-After` vid 429.
  Chatten använder Olm, paketformat 3 och texterna i §10. Serverns adress
  och intervallet (1, 5, 15 eller 60 minuter) ställs in i appen och sparas i
  Olm-tillståndets valvpost (0005, punkt 9). `INTERNET` i release-manifestet.
- 2026-11-16 – P5 klar: paketformat 3 och utfyllnad innanför Olm
  (OGRANSKAT, 0004 §4 (A) och §5 (a)). Alla rader i storlekstabellen stämmer
  med riktiga Olm-meddelanden, och kedjeindex 16 384 är nu mätt. Relayns
  största paket är 65 712 byte, provat även bakom nginx. Appen kopplas om
  i P6.
- 2026-11-16 – P4 klar: QR-koden `shaid:2` (136 tecken), kontrollkoden på
  Olm-nycklarna och adresseringsnyckeln (OGRANSKAT, §1 och §3 (A)).
  Kontakterna sparas i Olm-tillståndets valvpost. Sessionsregeln enligt
  0006 (b) och (iii), med en engångsnyckel per session, och oanvända
  engångsnycklar tas bort efter 30 dagar. 0006:s tester och fyra mutationer.
  En session väger 3,8 kB efter 30 meddelanden. Mätningen med 50 sessioner
  för en kontakt skrivs ut av emulatortestet.
- 2026-11-16 – P3 klar: Olm bakom `CryptoService.olm` (OGRANSKAT, 0004 §6).
  Hela tillståndet i valvposten `olm.state.v1` och pickle-nyckeln i en egen
  post. Ordningen vid mottagning, sändning och QR-koden följer §6. R1–R7 som
  tester mot appens klasser, krascher och `resetIdentity()`, på datorn och
  på emulatorn. Mätningen i 0005 skrivs ut av emulatortestet.
- 2026-11-16 – P3, första delen: valvet görs säkert enligt 0005. Skrivningen
  fsyncar filen och mappen och ger fel i stället för att bara logga, och
  `reset()` raderar nyckeln först. Nytt emulatortest
  `integration_test/vault_test.dart`. P3 fortsätter med Olm-tillståndet.
- 2026-11-16 – Färdplanen utökad enligt ägarens instruktion: fas 2 (F1–F8,
  G6–G8) och fas 3 (F9–F12, G9–G11) med "Klart när", och "Efter version 1".
  Historiken (F3), raderingen av sessioner (F2) och det interna testet (G11)
  har flyttats från "Efter prototypen". Inget är bockat som inte är gjort.
  Ägaren skrev README "Saknas" för app-låset; avsnittet heter "Nästa steg".
  `docs/schemalagd-korning.md` följer de nya faserna.
- 2026-11-16 – G5 klar: ägaren valde (b) och (iii) i 0006, som har status
  "Accepted by owner". Raderingsregeln för gamla sessioner står under "Före
  första utdelning". Texterna i 0004 §10 är godkända, med antal meddelanden
  i raden "kunde inte läsas" och "servern" i allt användaren ser. 0004
  "Beslut", §2, §6, §8, §10 och §13, 0005 och P4 och P6 här är uppdaterade.
- 2026-11-16 – G5: beslutsunderlag 0006 (sessionsregeln) skrivet och
  rättat efter granskning. Rekommendation: senast aktiva sessionen, som i
  matrix-js-sdk v30, och ingen radering av sessioner i prototypen. P4
  väntar på G5.
- 2026-11-16 – CI: emulatorjobben föll för att runnern fick slut på minne
  (Gradle-daemonen upp till 3,8 GB samtidigt som emulatorn och rustc, 235 MB
  ledigt före avbrottet). APK:n byggs nu innan emulatorn startar, Gradle får
  2 GB och lämnar ingen daemon kvar. Minst 2,7 GB ledigt i mätningen efteråt.
- 2026-11-14 – G4 klar: ägaren valde (A) och (i) i 0005, med gränsen
  300 ms. 0005 har status "Accepted by owner". 0004 §6 och §7 och P3 här
  är uppdaterade.
- 2026-11-14 – G4: beslutsunderlag 0005 (lagring i prototypen) skrivet.
  Ny grind G5 för den öppna frågan i 0004 §2. P3 väntar på G4.
- 2026-11-14 – Rättelser efter granskningarna av P1 och P2 (PR #11, #12):
  0004 "Beslut", §2, §6, §8, §12 och §13. Android-bygget använder
  CI-maskinens stabila Rust, inte 1.97.0 (cargokit kör `rustup run stable`
  utan `--locked`); versionen skrivs nu i loggen. Nytt test att appen och
  spiken har samma Olm-versioner. Ny öppen fråga till ägaren i 0004 §2,
  före P4.
- 2026-11-14 – P2: `flutter_vodozemac` 0.9.1, `vodozemac` 0.9.1 och
  `flutter_rust_bridge` 2.13.0 i appens `pubspec.yaml`, samma versioner och
  SHA-256 som spiken. Nytt CI-jobb `app-android` i `ci.yml`: Rust (se
  rättelsen ovan), appens APK på en Android-emulator och
  `integration_test/olm_build_test.dart`.
  Ingen funktion i appen ändrad. Pluginet lägger inte till några
  Android-behörigheter.
- 2026-11-14 – P1: PR #8 mergad (0899c76). 0004 har status "Accepted by
  owner for an internal prototype" och ett avsnitt "Beslut", §12 följer
  merge-reglerna i `CLAUDE.md`, och OGRANSKAT-punkterna står ovan. 0004 är
  också rättad efter flera oberoende granskningar: typ 0 gäller allt före det
  första svaret, ett misslyckat försök kan ändra en session i minnet, ett
  ändrat typ 0-meddelande får inte leda till "träffas igen", en utträngd
  kedja ger `invalid MAC`, och två märkningar saknades. Ny grind G4
  (lagring) före P3.
- 2026-11-14 – G1: PR #9 mergad av ägaren (edb983d).
- 2026-11-14 – P0: regler och färdplan skrivna. Väntar på G1.
