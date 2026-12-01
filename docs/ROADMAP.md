# Färdplan: från prototyp till version 1.0

Den här filen styr vad Claude bygger härnäst, enligt [`CLAUDE.md`](../CLAUDE.md).
Paketen görs i ordning, fas för fas, utom enligt sista punkten nedan. En
grind betyder att ägaren måste göra något innan arbetet med det som beror på
grinden fortsätter. `CLAUDE.md` ("Målet") hänvisar hit: "Klart när" står
under varje fas.

Färdiga paket, gjorda delpunkter och klara grindar står i
[`roadmap-arkiv.md`](roadmap-arkiv.md), och loggen i [`logg.md`](logg.md).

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

Alla klara, se [`roadmap-arkiv.md`](roadmap-arkiv.md).

### Grindar (bara ägaren)

- **G1 – Aktivera.** Merga PR:en med `CLAUDE.md`. Innan dess gör den
  schemalagda körningen ingenting.
- **G2 – Relayn på riktigt.** Efter P8: hyr en VPS i EU och sätt upp relayn
  enligt `relay/README.md`. Claude kan hjälpa till steg för steg.
- **G3 – Två riktiga telefoner.** Prova prototypen. Kör även spiken på en
  arm64-telefon (villkor 1 i 0003).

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

- [ ] **F8 – Rätta alla fynd** från granskningarna (G6) och telefontesterna
  (G3).
- [ ] **F16 – Rättningar efter helhetsgranskningen 2026-11** som inte
  gjordes i granskningens egna PR:er
  ([`docs/granskning/helhetsgranskning-2026-11.md`](granskning/helhetsgranskning-2026-11.md),
  "Kvar som paketet F16"). Varje punkt i en egen PR, tester först:
  - ~~a-6: en global felhanterare som slänger texten, och bredare regler i
    `no_logging_test.dart` (`lib/crypto`, `System.out` i Kotlin)~~ (gjort
    2026-11-29; kvar: var Rusts stderr hamnar på Android är inte
    verifierat);
  - ~~engelska systemtexter (d-7)~~ (gjort 2026-11-30 enligt 0022 (A),
    se F17 Språk);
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

## Fas 2b – Ägarens beställning 2026-11-30

Efter G3, provat lokalt med två telefoner, beställde ägaren mer i appen.
DEL 1 byggs nu, ett paket i taget och utan att röra kryptot. DEL 2 blir
först beslutsunderlag ("Proposed – owner decides"), och byggs i ordning
när ägaren har godkänt dem. Video tas senare.

Ägaren beslutade G13–G17 2026-11-30 (0015–0023). Ordningen: F25a först,
sedan F17 (radera, språk) och paketen nedan i tur. Texterna i appen
godkänner ägaren i varje PR, som listar dem.

### Paket

- [ ] **F17 – Inställningar**, i flera PR:er:
  - Chattar: radera en kontakt. Att radera en kontakt, och
    att "Radera alla chattar" också tar bort det som väntar i utkorgen,
    kräver nya anrop i Olm-lagret (G15, ägarens ja 2026-11-30). Anropen
    märks `OGRANSKAT (G15)` och står under "Före första utdelning";
  - Språk enligt 0022: (A), Flutters egna texter på svenska (d-7 i
    F16), **byggt 2026-11-30**; sedan (B2), valet Språk med svenska och
    engelska i egna Dart-tabeller (`lib/l10n`), engelska när telefonen
    har ett annat språk, och "Som telefonen" som standard. (B2) **pågår**,
    ett område per PR; engelskan slås på i den sista, när ägaren har
    godkänt de engelska texterna;
  - Notiser: väntar (0023 (D)). När relayn är i drift (G2) skriver Claude
    ett eget underlag om notiser utan Google, till exempel UnifiedPush;
  - med flit inte: läskvitton, "skriver…", "senast online" och
    länkförhandsvisningar.
- [ ] **F20 – Inbyggd serveradress i release-bygget**, som går att ändra
  under Inställningar. Efter G2.
- [ ] **F24a – Eget namn och kontaktvyn**, utan bild (0015), i tre PR:er:
  - profilmeddelandet, att ta emot det och lagringen hos mottagaren,
    **byggt 2026-12-01**. Att radera en kontakt (F17, G15) ska också ta
    bort kontaktens profilpost: det läggs till i den av de två PR:erna som
    mergas sist;
  - det egna namnet och när det skickas (0015 (C2)), **byggt
    2026-12-01**: varje kontakt får det vid en egen slumpad tid inom en
    timme från ändringen, eller från mötet för en ny kontakt, bara medan
    appen är öppen. Det som skulle ha gått medan appen var stängd skickas
    utspritt över den första minuten när den öppnas;
  - "Om dig" under Inställningar och kontaktvyn, med texterna för ägarens
    godkännande.
- [ ] **F24b – Egen bild** (0015 (A1), (D1)), i tre PR:er:
  - bildväljaren och omgörningen i Kotlin, utan nytt beroende, med appens
    egen kontroll av den nya filen och test på emulatorn, **byggt
    2026-12-01**;
  - bilden i profilmeddelandet och lagringen hos avsändaren och mottagaren,
    **byggt 2026-12-01**;
  - bilden under "Om dig" och i kontaktvyn, med texterna för ägarens
    godkännande.
- [ ] **F25b – Samlad hämtning med väntan** i relayn (0016 (B4)), med
  nginx och `relay/DRIFT.md`, **byggt 2026-12-01**. Taken (fråga 7)
  bekräftar ägaren i PR:en. nginx-blocket är inte provat.
- [ ] **F25c – Snabbläget och de nya intervallen** i appen (0016).
  **Del 1 byggd 2026-12-01:** intervall under en minut hämtar med ett
  samlat anrop som väntar hos servern, och de längre hämtar varje kontakts
  brevlådor äldst först (fråga 10). Mergas ihop med del 2. **Del 2 byggd
  2026-12-01:** "Direkt (medan appen är öppen)" ersätter 5 s, 10 s och 30
  s, egna värden från 1 minut, texterna och integritetspolicyn; ägaren
  godkänner texterna i PR:en. Intervallen i `CLAUDE.md`, "Målet", och 0002
  ändras i en PR som bara ägaren mergar.
- [ ] **F26a – Bitar och lagring** (0017), gemensamt för bilder och röst,
  märkt `OGRANSKAT (0017)`. Efter F25a.
- [ ] **F26b – Bilder** (0017 (M1)): välja, göra om, skicka och visa.
- [ ] **F27 – Röstmeddelanden** (0018), med `RECORD_AUDIO`. Efter F26a.
- [ ] **F28 – Tor via Orbot** (0019 (T2)). .onion-servern efter G2.
- [ ] **F29 – Introduktion via en vän** (0020 (F2)), efter G18, G19 och
  fynden från granskningen. Ägaren mergar PR:en först när kryptoexperten
  har godkänt 0020.
- [ ] **F30 – Flytt till ny telefon** (0021), efter G20. Bara underlag nu.

### Grindar (bara ägaren)

- **G18 – Kryptoexperten granskar 0020.** Inget av F29 byggs före den.
- **G19 – "Verifierad i person".** Claude förbereder en PR som ändrar
  `CLAUDE.md` ("En kontakt betyder verifierad i person") och 0001 D1 för
  introduktion via en vän (0020, fråga 6). Bara ägaren mergar den.
- **G20 – Kryptoexperten granskar 0021**, när ägaren vill gå vidare med
  flytt till ny telefon (mål (G2)).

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
    en nyckel per konversation, och märks `OGRANSKAT (0004 §7)`. Kontaktens
    egen profil (F24a, 0015 punkt 6) sparas på samma sätt och har samma
    märkning.
  - Byggs inte i prototypen men står också i listan sist i 0004: §4
    alternativ C och ett yttre lager.
  - **G15** – de nya anropen i Olm-lagret för att radera en kontakt med
    dess sessioner och tömma utkorgen (F17), märkta `OGRANSKAT (G15)`
    och listade i `docs/granskning/ogranskat.md` i samma PR.
  - **0017** – bitarna för bilder och röst (F26a), märkta
    `OGRANSKAT (0017)` och listade i `ogranskat.md` och `fragor.md`, och
    frågan om utfyllnad av antalet bitar.
- Snabbläget i 0016 (F25c) släpper krav 4 i 0004 §3 mot servern: servern
  ser vilka brevlådor som hör ihop. Kryptoexperten tar ställning (0016,
  fråga 9), också till ordningen äldst först (fråga 10).
- Om F29 är byggd: introduktion via en vän (0020) är granskad (G18).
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
  och 5 respektive 30 sekunder i öppningsrundan (0004 §9). Godkända
  2026-11-30: raderna om hämtning, historik och lås i butikstexterna, och
  meningarna om den offentliga nyckeln i QR-koden och om "För alltid" i
  butikstexterna och integritetspolicyn. Kvar:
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
- [ ] **F15 – Frivillig uppdateringskontroll** (0014 (3b)). **Pausat av
  ägaren 2026-11-27**: byggs inte förrän ägaren har bekräftat hemsidans
  adress (0014, öppen fråga) och slagit på GitHub Pages, och sagt till.
  Avstängd från början, versionsfilen på GitHub Pages, högst en gång om dagen när appen
  är öppen, samma anrop för alla, och bara "ny version finns" med en fast
  länk. Texterna i 0014 är godkända. Data safety-underlaget och
  integritetspolicyn uppdateras.

### Grindar (bara ägaren)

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
- Tor via en .onion-server (0019 (O0), eget underlag efter G2), och flera
  relays. Tor via Orbot byggs i F28.
- Gruppchattar.
- Ett kvantsäkert lager (frågan till kryptoexperten i 0003).
