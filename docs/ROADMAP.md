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
- PR:er som skriver in ägarens egna beslut i de skyddade avsnitten i
  `CLAUDE.md` mergar Claude (punkt 4, 2026-12-01).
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
  enligt `relay/README.md`. Claude kan hjälpa till steg för steg. Bestäm
  samtidigt om servern ska ha ett skydd mot den som fyller hela minnet
  (`relay/README.md`, "Hela servern kan fyllas").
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
    se F17 Språk i `roadmap-arkiv.md`);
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
listas i varje PR. Ägaren sa 2026-12-01 att Claude mergar också de
PR:erna och att ägaren läser texterna i efterhand
(`CLAUDE.md`, "Ägarens beslut", punkt 5).

### Paket

- [ ] **F33 – Mötets nyckel, två lås** (0025 del 1 och
  [0027](decisions/0027-tva-las.md)). **Först** av paketen som väntar på
  G6, före notiser och andra funktioner (ägarens beslut 2026-12-07). Ett
  yttre lås med nyckeln från mötet runt Olm, QR-formatet `shaid:3`, samma
  hemlighet över NFC (0026), och raden "Saknar mötesnyckel" för
  kontakter från före lagret (K1) och introducerade kontakter (0020).
  **Byggs nu, före G6** (ägarens beslut 2026-12-18), enligt
  [0029](decisions/0029-motets-nyckel-som-den-byggs.md): en gemensam
  nyckel ur båda hemligheterna, brevlådorna ur mötets hemlighet utan
  adresseringsnyckel, och det yttre låset lagt vid sändningen. Märkt
  `OGRANSKAT (0029)`. Butikstexterna och
  integritetspolicyn lovar inget nytt förrän lagret är byggt och granskat.
  Från granskningen 2026-12-07
  ([0028](decisions/0028-motet-och-kontrollkoden.md)):
  - commitment vid NFC, med kryptoexpertens schema (fynd 2, fråga 57).
    **Efter G6**, inte nu. Tills dess är en mellanhand vid NFC billigare
    än i dag (0029, "NFC utan commitment");
  - brevlådorna räknas ur mötets hemlighet (fynd 5, fråga 59), nu, enligt
    0029;
  - kontrollkoden över hela koden (P2) (fynd 3, G26, fråga 58), nu,
    enligt 0029 och utan kryptoexpertens konstruktion;
  - texten under "Håll ihop telefonerna" säger att kameran är säkrast och
    att NFC kan avlyssnas på nära håll (0026, fynd 4), med ett test att
    "Min QR" alltid erbjuder kameran.

  Stegen (0029):
  - [x] kryptokärnan i `lib/crypto/`: koden, svarsmärket, kontrollkoden,
    de fyra nycklarna, brevlåde-ID:t och paket version 4, med fasta
    vektorer räknade i Python. Används inte av appen än;
  - [x] mötets koder och nycklar i valvet (`OlmService`): lediga och
    bundna koder enligt reglerna, och mötets nyckel sparad hos kontakten
    som obekräftad. Används inte av appen än;
  - [x] paket version 4 i transporten, bekräftelsen, och relayns gräns
    (65 740 byte). Kontakter får version 4 först när båda har skannat en
    `shaid:3`, och det går inte i appen förrän nästa steg;
  - [x] `shaid:3` och mötet i appen (Min QR, skannern, NFC). Från och med
    nu får nya kontakter mötets nyckel. `shaid:2` läses bara i
    debug-bygget;
  - [x] befintliga kontakter, raderna och texterna: raden under kontakten
    (saknar mötesnyckel, den andra behöver skanna, väntar på bekräftelse)
    i kontaktlistan, kontaktvyn och chatten, och "Teknisk information".

  Kvar av F33: commitment vid NFC (efter G6), raden för introducerade
  kontakter (med F29), och prov på två telefoner (första provet
  2026-12-21 fastnade på bekräftelsen, rättat 2026-12-23: väntan räknas
  vidare över pauser, en halv minut i debug-bygget, och ett meddelande som
  väntar visas som "Väntar på mötet"). Öppet: ett meddelande som släpps
  efter 48 timmar utan bekräftelse visas fortfarande som väntande, och som
  skickat om mötet bekräftas senare (behöver en markering per meddelande).
  "Din identitet" på Min QR är adresseringsnyckelns fingeravtryck, som nya
  kontakter inte längre får: rutan vid mötet visar därför inget
  fingeravtryck.
- [ ] **F17 – Inställningar.** Kvar:
  - Notiser: ntfy-idén ([0024](decisions/0024-notiser-utan-google.md))
    är borttagen av ägaren 2026-12-23; hämtning i bakgrunden utreds i
    0030;
  - med flit inte: "skriver…", "senast online", kvitto på att ett
    meddelande har tagits emot, och länkförhandsvisningar. Läskvitton
    finns sedan 2026-12-23 (F38,
    [0031](decisions/0031-ringar-for-skickat-och-last.md)), av från
    början.
- [ ] **F20 – Inbyggd serveradress i release-bygget**, som går att ändra
  under Inställningar. Efter G2.
- [ ] **F29 – Introduktion via en vän** (0020 (F2)), efter G18, G19 och
  fynden från granskningen. Ägaren mergar PR:en först när kryptoexperten
  har godkänt 0020.
- [ ] **F30 – Flytt till ny telefon** (0021), efter G20. Bara underlag nu.
- [ ] **F32 – Hybrid-TLS mellan appen och relayn** (0025, del 2).
  Serverns del är inskriven i `relay/DRIFT.md` och `relay/README.md`
  (Debian 13, `ssl_ecdh_curve X25519MLKEM768:secp384r1` sedan 2026-12-18)
  och provas vid G2. Appens del är T0 (ägarens beslut 2026-12-03), och den
  är uppfylld sedan 2026-12-18: Dart 3.13.7 i Flutter 3.47.9 erbjuder
  X25519MLKEM768 först, och `test/chain/tls_resumption_test.dart` låser
  vilka grupper appen erbjuder (kört på Linux, inte på en telefon).
  Kvar: provet på servern vid G2, med nginx. Sedan flyttas F32 till arkivet.
- **F35 – Notiser utan Google: borttaget 2026-12-23.** Ägaren: "Vi tar
  bort ntfy iden nu." Byggt i PR #169 och borttaget igen (0024, "Ändring
  2026-12-23").
- [ ] **F39 – Felen från granskningarna 2026-12-27** (ägarens ja samma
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
  3. **Texterna** i README, integritetspolicyn och dokumenten.
- [ ] **F38 – Ringar för skickat och läst**
  ([0031](decisions/0031-ringar-for-skickat-och-last.md), ägarens beslut
  2026-12-23), **byggt 2026-12-23**. En ring när servern har tagit emot
  meddelandet, två när kontakten har läst det. Läskvitton är av från
  början och gäller bara mellan två som båda har slagit på dem. Inget
  steg för "mottaget". Märkt `OGRANSKAT (0031)`. Kvar: prov på två
  telefoner (`docs/testprotokoll.md`, 5c.17 till 5c.19).
- [ ] **F37 – Kontroll i bakgrunden med eget intervall**
  ([0030](decisions/0030-hamtning-i-bakgrunden.md), (M1) och (K1)).
  Steg ett byggt 2026-12-23, efter ägarens ja samma dag (G27), bara för
  ägarens egna telefoner och märkt `OGRANSKAT (0030)`. Inställningar ›
  Hämtning har två lägen: bara när SHA är öppen, eller också i
  bakgrunden var 15:e minut, var 30:e, varje timme eller ett eget värde
  från 15 minuter. I bakgrunden frågar appen bara om något nytt finns
  (`lib/features/background/`, Androids egen schemaläggare i
  `android/…/background/`, inga nya beroenden) och visar notisen "Nytt
  meddelande". Nya behörigheter: `POST_NOTIFICATIONS`,
  `RECEIVE_BOOT_COMPLETED` och `ACCESS_NETWORK_STATE`. Kvar: provet i
  `docs/testprotokoll.md` 5e på två telefoner, som också är provet av
  (K1), och sedan steg två, (M2): 1 till 14 minuter med fast notis.

### Grindar (bara ägaren)

- **G18 – Kryptoexperten granskar 0020.** Inget av F29 byggs före den.
- **G19 – "Verifierad i person". Klar 2026-12-01.** `CLAUDE.md` och 0001
  D1 har undantaget för presenterade kontakter (0020).
- **G20 – Kryptoexperten granskar 0021**, när ägaren vill gå vidare med
  flytt till ny telefon (mål (G2)).
- **G21 – Intervallen i `CLAUDE.md` och 0002. Klar 2026-12-01** (#126).
- **G22 – Notiser utan Google. Klar 2026-12-03.** Ägaren sa ja till 0024
  med alla rekommendationer. Borttaget av ägaren 2026-12-23 ("Vi tar bort
  ntfy iden nu."), så frågorna 32–39 i `docs/granskning/fragor.md` gäller
  inte längre.
- **G24 – NFC vid mötet. Klar 2026-12-03:** ja till 0026 med alla
  rekommendationer. Kontrollkoden är obligatorisk vid NFC. Kryptoexperten
  får frågorna 50–53 (G6), också om hemligheten i 0025 över NFC.
- **G23 – Kvantresistens. Klar 2026-12-03:** ägaren sa ja till
  [0025](decisions/0025-kvantresistens.md) med
  alla rekommendationer. Kryptoexperten får frågorna 40–49 i
  `docs/granskning/fragor.md` (G6). Ägaren beslutade 2026-12-18 att F33
  byggs i prototypen före hens svar (0029).
- **G25 – Två lås. Klar 2026-12-07:** ägaren valde (A) i
  [0027](decisions/0027-tva-las.md): sekretessen får aldrig bero på
  asymmetrisk kryptering, och nyckeln från mötet är huvudlåset runt Olm.
  Kryptoexperten börjar med frågorna 54–55 i `docs/granskning/fragor.md`
  (G6). Raden om protokollet i `CLAUDE.md` ("Målet") ändras i en egen PR
  som ägaren mergar.
  2026-12-07 kväll: bara symmetriska nycklar mot kvantdatorer, inget
  tredje lås.
- **G26 – Kontrollkoden över hela koden. Klar 2026-12-07:** ägaren valde
  (P2) i 0028, hela koden från båda telefonerna. Byggs i F33, före G6
  enligt ägarens beslut 2026-12-18 (0029).
- **G27 – Hämtning i bakgrunden. Klar 2026-12-23:** ägaren sa ja till
  [0030](decisions/0030-hamtning-i-bakgrunden.md) med alla
  rekommendationer. "Målet" i `CLAUDE.md`, 0002 och 0004 §9 har den nya
  meningen. Kryptoexperten får frågorna 74–78 i
  `docs/granskning/fragor.md` (G6).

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
  - **G15** – `removeContact` och `clearOutbox` i Olm-lagret (F17),
    märkta `OGRANSKAT (G15)`; frågorna står i
    `docs/granskning/ogranskat.md`, "G15".
  - **0017** – bitarna för bilder och röst (F26a), märkta
    `OGRANSKAT (0017)` och listade i `ogranskat.md` och `fragor.md`, och
    frågan om utfyllnad av antalet bitar.
  - **0026** – NFC vid mötet (F31), märkt `OGRANSKAT (0026)`: att
    kontrollkoden räcker mot en mellanhand över NFC, och en ny kod för
    varje försök (`ogranskat.md`, "0026", frågorna 50–53).
- Snabbläget i 0016 (F25c) släpper krav 4 i 0004 §3 mot servern: servern
  ser vilka brevlådor som hör ihop. Kryptoexperten tar ställning (0016,
  fråga 9), också till ordningen äldst först (fråga 10).
- **NFC:** commitment är byggt (0028 punkt 2), eller NFC vid mötet är
  avstängt i bygget som delas ut (0029, "NFC utan commitment").
- **Två lås** (0027): kryptoexperten har godkänt 0025 del 1, 0027 och
  [0029](decisions/0029-motets-nyckel-som-den-byggs.md)
  (frågorna 54–55, 40–49 och 62–73), och F33 är byggt. Annars beror sekretessen
  på asymmetrisk kryptering, mot ägarens beslut 2026-12-07.
- **Mötet** (0028, granskningen 2026-12-07): commitment vid NFC (eller
  NFC avstängt, se ovan) och
  brevlådorna från mötets hemlighet och kontrollkoden över hela koden
  (G26) är byggda i F33 och granskade av kryptoexperten (frågorna 57–59
  och 71–73).
  Kryptoexperten har svarat på om risken med NFC är godtagbar (fråga 52).
- Om F29 är byggd: introduktion via en vän (0020) är granskad (G18).
- Raderingsregeln för gamla sessioner (0004 §2, F2) är granskad av
  kryptoexperten (G6). Den är byggd enligt (iv) i 0009 och märkt
  `OGRANSKAT (0009)`. Utan den skulle gamla sessioners nycklar ligga kvar i
  telefonen.
- Kontrollen i bakgrunden ([0030](decisions/0030-hamtning-i-bakgrunden.md),
  F37, `OGRANSKAT (0030)`) är granskad av kryptoexperten (frågorna 74–78):
  att servern kan koppla ihop brevlådorna för den som slår på den (krav 4
  i 0004 §3), och att brevlåde-ID för några dygn ligger utanför valvet.
  Ingen annan än ägaren får bygget med den förrän dess.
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
  de engelska texterna (0022, beslut 7) och texterna under "Om dig"
  (F24) och "Direkt" (F25c), som ägaren läser i efterhand (2026-12-01),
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
  - utvecklarverifieringen: ADB under testfasen och ett fullt konto (V1)
    före det öppna släppet (0014, ägarens beslut 2026-12-27). Kontrollera
    om utvecklarens namn visas för användarna, och vilka id-handlingar som
    godtas i Sverige;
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
  fingeravtryck. Under testfasen räcker ADB för utvecklarverifieringen.
- **G10 – Hemsidan och integritetspolicyn.** Slå på GitHub Pages för repot,
  för versionsfilen i F15 och för hemsidan om ägaren bekräftar att den ska
  ligga där (G12), och publicera integritetspolicyn på hemsidan.
- **G11 – Släppet.** Bygg och signera på den egna datorn, kontrollera
  fingeravtrycket, installera först på egna telefoner, dela ut till testare
  efter G6, G8 och allt under "Före första utdelning". Skapa ett fullt
  konto hos Google och registrera appen (V1, 0014), och publicera sedan
  releasen med fingeravtrycken enligt `docs/release.md` (F13).

## Efter version 1

- iOS.
- Tor via en .onion-server (0019 (O0), eget underlag efter G2), och flera
  relays. Tor via Orbot är byggt (F28).
- Gruppchattar.
- Mötets nyckel (F33) står först i fas 2b sedan 2026-12-07 (0027).
  Hybrid-TLS i appen kom med Flutter 3.47.9 (2026-12-18, F32).
- Kvantsäker signering av APK:n (APK Signature Scheme v3.2, hybrid med
  ML-DSA), när Android 17 och `apksigner` stöder det. Planen står i
  `docs/release.md`; ett eget beslutsunderlag först.
