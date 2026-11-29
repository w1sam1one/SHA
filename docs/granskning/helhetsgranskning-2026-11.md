# Helhetsgranskning 2026-11

Ägaren bad 2026-11-27 om en granskning av hela repot innan G2 (relayn på en
riktig server) och G3 (två riktiga telefoner): stämmer allt, hänger det ihop,
och håller det vad det lovar? Inget nytt byggdes (F15 är pausat) och ingen
kryptografi ändrades.

**Granskat:** `main` på commit 7083018 (2026-11-27, efter F14 och #50).

**Så gjordes det.** Sex oberoende granskare, en per område, som inte hade
skrivit koden. De fick bara läsa och köra tester, inte ändra något. Varje
granskare lämnade en rapport med fynd sorterade efter allvar och med
"Kontrollerat och stämmer" och "Metod". Rättelserna gjordes sedan en PR per
ämne, med egna tester, grönt CI och en oberoende granskare per PR
(`CLAUDE.md`, "Merge"); granskarnas fynd på PR:erna rättades innan de
mergades.

| Område | Vad |
| --- | --- |
| (a) | Kryptot och lagringen: `lib/crypto`, valvet, historiken (0010), app-låset (0011), mot 0003–0006 och 0009–0011, och `OGRANSKAT`-märkningarna |
| (b) | Hela flödet: ny identitet → QR och 20 siffror → session → skicka → relay → hämta → läsa → historik → omstart, mot `docs/prototyp.md` och `docs/testprotokoll.md` |
| (c) | Relayn: Go-koden, `relay/README.md`, `relay/DRIFT.md` på Debian 13 med 1 GB, och var IP-adresser kan hamna |
| (d) | Appens texter mot 0002 ("Formuleringar i appen") och mot koden |
| (e) | Dokumenten: README, SECURITY.md, CLAUDE.md, ROADMAP, besluten, policyn, Data safety, release.md, prototyp.md, och det som blev gammalt efter 0014 |
| (f) | Bygget och CI: versioner, låsfiler, manifestet, applicationId och minSdk, nyckelfiler, `changed-jobs.sh` |

**Ärlighet.** "Kört" betyder att ett kommando kördes och resultatet
lästes. "Läst" betyder att någon läste koden eller dokumentet. "Ej
verifierat" står där inget av det gäller. Granskarnas egna metodavsnitt är
sammanfattade sist i den här filen.

## Sammanfattning

- **Allvarligt: 7 fynd.** Sex är rättade i egna PR:er; ett (identitetstexten)
  kräver ägarens beslut. Två av de sex rör meddelanden som kunde försvinna
  eller visas fel, ett rör relayn (den kunde dödas av kärnan), ett rör CI
  (ett fel fingeravtryck hade passerat), och två rör dokument (F15 stod som
  nästa paket fast det är pausat; README lovade mer om nätet än koden).
- **Bör rättas: 36 fynd** (a 6, b 3, c 3, d 10, e 10, f 4). 17 är rättade
  i samma PR:er, två av dem delvis (a-1, e-8); 11 väntar på ägaren (texter
  till användaren och ett val om hämtningen); 8 ligger kvar som paketet
  **F16** i färdplanen (de rör Olm-lagret eller kräver mer än en liten
  rättelse), tillsammans med resten av a-1 och e-8.
- **Småsaker:** rättade där de bara rör dokument eller kommentarer; de som
  rör appens texter ligger hos ägaren; tre är varken bedömda eller rättade
  (listade sist under "Småsaker").
- **Dessutom** (ägarens begäran under granskningen): ett CI-jobb bygger nu
  debug-APK:n för arm64 (#57), och Dependabot slutar öppna trasiga PR:er
  för Dart-paketen (#58, #51 stängd).
- **Inget hindrar G2 eller G3**, förutsatt att rättelserna mergas först:
  för G2 relayns minnesräkning (#59) och `DRIFT.md` (#63); för G3
  hämtfönstret (#60), chatten (#61), historiken (#62) och testprotokollet
  (#66). Identitetstexten (ägaren) påverkar inte provet.

## Rättelserna

| PR | Ämne | Fynd |
| --- | --- | --- |
| #57 | CI bygger debug-APK:n för arm64, utan att ladda upp den | ägarens begäran |
| #58 | Dependabot: appens Dart-paket avstängda, `flutter: 3.47.7` låst i pubspec | ägarens begäran, f-små |
| #59 | Relayn: varje paket sparas som en kopia av exakt sin längd | c-A1, c-små |
| #60 | Appen hämtar också förrgårdagens brevlåda | b-A1 |
| #61 | Chatten: ett meddelande som skickas när chatten stängs visas ändå | b-B1 |
| #62 | Historiken: det tiden tar bort lämnar också chatten | d-A1 |
| #63 | `DRIFT.md`: inga IP-adresser på disk, gränser som ryms i 1 GB | c-B1–B3, c-små |
| #64 | CI kör testerna för filerna de läser; JDK 17; fler nyckelformat | f-1, f-3, f-små |
| #65 | Dokumenten efter 0014, 0010 och F3 | e-1, e-2, e-4, e-5, e-6, e-7, e-8, e-10, e-11, f-2, små |
| #66 | Testprotokollet och `prototyp.md` | b-B2, b-B3 (provet), e-3, b-små |
| #67 | Tester: fast vektor för kontrollkoden, svenska ord även i appen | a-1 (delvis), d-5 |
| #68 | Rapporten, F16 i färdplanen | – |

## Allvarligt

Numreringen är granskarens (område-fynd).

### c-A1. Relayns minnestak räknade fel för små paket. Rättat i #59.

`relay/store.go` räknade `len(paket) + 64` byte mot taket men sparade
slicen från `io.ReadAll`, vars buffert börjar på 512 byte. Ett paket på
1 byte tog omkring 570 byte men räknades som 65. Relayn avvisar bara tomma
paket, och en angripare behöver inget brevlåde-ID. **Kört av granskaren:**
1,5 miljoner `POST` på 1 byte med inställningarna i `DRIFT.md` gav 916 MB
RSS (över `MemoryMax=900M`) när räknaren visade 37 % av taket och
`rejected_full=0`. Kärnan dödar då relayn, och alla väntande paket
försvinner, i stället för det `507` som README lovar. Rättelsen kopierar
varje paket till exakt sin längd, med ett test som faller utan kopian.

### b-A1. Ett meddelande kunde försvinna tyst efter drygt ett dygn. Rättat i #60.

Relayn sparar ett paket i 48 timmar från det att det lämnades, men appen
hämtade bara dagens och gårdagens brevlåda. Ett paket som lämnades sent på
dag D (UTC) fanns kvar hos relayn långt in på dag D + 2, men hämtades inte
om mottagaren inte öppnade appen under dag D + 1. Avsändaren såg det som
skickat (relayn svarade `204`), och mottagaren fick ingen notis.
**Kört av granskaren och i #60:** skickat 23:00 UTC, hämtat 25,5 timmar
senare: inget kom. Appen hämtar nu också förrgårdagens brevlåda. Det ger tre
brevlådor per kontakt i stället för två, så spamgränsen räcker för cirka 40
kontakter med intervallet 1 minut (0004 §9 och 0002 (a) är uppdaterade).
**Ägaren kan säga nej** (fler anrop per runda, 0002 (a)); då måste
`docs/prototyp.md` säga "öppna appen minst en gång per dygn".

### d-A1. Historiken "tas bort ur appen", men syntes kvar i chatten. Rättat i #62.

Inställningen säger "… tas bort ur appen när tiden har gått", och "Teknisk
information" säger "Sedan tas den bort ur appen". Men bara valvposterna togs
bort; `MessageStore` i minnet rensades aldrig, så chatten visade
meddelandena tills appen startades om. Koden rättades så att texten stämmer
(texterna är ägarens): samma rensning tar bort färdiga meddelanden ur chatten
i varje runda och när valet sparas. Det som väntar i inkorgen eller
utkorgen stannar. Med "Spara inte" finns det som visats kvar i minnet tills
appen stängs, som "Teknisk information" säger. Granskaren av #62 fann att
chatten först rensades efter meddelandets egen tid medan disken rensas efter
tiden då det sparades i historiken, så ett gammalt meddelande som visades i
dag kunde flimra; nu räknar båda från samma tid (`keptAt`). Fyra tester.

### f-1. En ändring av README, SECURITY.md eller hemsidan körde inga tester. Rättat i #64.

`changed-jobs.sh` räknade de tre som dokument, men
`test/release/fingerprint_test.dart` läser just dem. G9 säger åt ägaren att
skriva in certifikatets fingeravtryck där och lovar att testet stoppar ett
fel. **Kört av granskaren:** ett fel fingeravtryck bara i README fick testet
att falla, men CI blev grönt. Nu körs Flutter-jobbet för de tre, och
`test-ci-scripts.sh` kontrollerar att varje fil som ett test namnger gör det.

### e-1. F15 stod som nästa paket att bygga, fast ägaren pausade det. Rättat i #65.

Pausen (2026-11-27) fanns inte i repot, så en schemalagd körning hade börjat
på F15, som får appen att prata med GitHub. ROADMAP och 0014 säger nu att
F15 är pausat tills hemsidans adress är bekräftad och GitHub Pages påslaget.

### e-2. README lovade mer om nätet än vad som är kontrollerat. Rättat i #65.

"Ingen annan kod i appen använder nätet." `docs/data-safety.md` säger att
det är läst, inte testat, och att CameraX och media3 inte är kontrollerade.
README säger nu samma sak. **Ägaren godkänner texten** (det är en text till
användaren).

### d-A2. Identitetstexten lovar mer än kontrollkoden omfattar. Väntar på ägaren.

`identity_screen.dart`: "Din identitet är ett unikt fingeravtryck av din
nyckel … När ni ses jämför ni koderna, så att ni vet att nyckeln tillhör
rätt person." Identiteten som visas är SHA-256 av X25519-adresseringsnyckeln,
men kontrollkoden (20 siffror) räknas bara på Olm-nycklarna (`OGRANSKAT
(0004 §3)`). En utbytt adresseringsnyckel märks alltså inte av koden; följden
enligt 0004 §3 är att en angripare kan se och flytta trafiken, men inte läsa
den. **Förslag till ägaren:** "Din identitet är ett fingeravtryck av en av
dina nycklar. Det är inte hemligt. När ni ses jämför ni kontrollkoden (20
siffror), så att ni vet att nyckeln som krypterar meddelandena tillhör rätt
person." Och i "Teknisk information": "Kontrollkoden omfattar inte
X25519-nyckeln för brevlådorna." Om nyckeln ska ingå i koden är
kryptoexpertens fråga (G6, `fragor.md` 1).

## Bör rättas

**Rättade:**

- **b-B1** (#61): stängdes chatten medan ett meddelande krypterades kastade
  `send` ett fel efter `await` (auto-disposed provider). Meddelandet låg i
  utkorgen, skickades i nästa runda utan att chatten visade det, och
  användaren kunde skicka igen. Allt läses nu före `await`; testet föll före
  rättelsen.
- **b-B2** (#66): testprotokollet stämde inte med appen: låset efter
  **Fortsätt**, Kontakter efter upplåsning, och 4.6 provade inte det den sa.
- **c-B1** (#63): swap nämndes inte, så IP-adresser kunde hamna på disk.
  Nytt steg, `MemorySwapMax=0`, `LimitCORE=0`.
- **c-B2** (#63): `MemoryMax=900M` var för högt på 1 GB. Nu 600M, `GOMEMLIMIT`
  400 MiB, `-max-total-mib 192`; ej mätt.
- **c-B3** (#63): port 80 öppnades innan nginx var inställt, så standardsidan
  kunde logga adresser. Portarna öppnas nu efter steg 3.2.
- **d-5** (#67): `wording_test.dart` använde inte de svenska förbjudna orden
  för appens texter; nu gör det det.
- **e-3** (#66): testprotokollets avsnitt 8 sa att visade meddelanden är
  borta efter en omstart, mot 0010 (B).
- **e-4** (#65): README pekade på den historiska `SECURITY_REVIEW.md` som
  säkerhetsgranskning; den är märkt historisk och README pekar på
  `docs/granskning/`.
- **e-5** (#65): `lib/crypto/README.md` beskrev format 2 som aktuellt och
  rekommenderade libsignal; omskrivet för Olm.
- **e-6, e-7** (#65): "Före första utdelning" saknade ägarens godkännande av
  texterna (F3, F11, hemsidan, ändringsloggen, servertexten, policyn) och
  upphovsrättskontrollen från 0012. Tillagda; själva godkännandet är ägarens.
- **e-8** (#65, delvis): integritetspolicyn pekade på F9 för GDPR-delarna;
  nu G10. Innehållet och kontaktuppgiften är ägarens (nedan).
- **e-10, e-11** (#65): `data-safety.md` och `play-krav.md` räknade med Play
  i F9; nu står det att Play är uppskjutet.
- **f-2** (#65): cargokits byggverktyg (Dart) hämtar sina paket olåsta vid
  varje Android-bygge. **Kört av granskaren:** `meta` 1.19.0, `petitparser`
  7.1.0 och `web` 1.1.2 mot verktygets egen låsfil. Inskrivet i
  `flutter-och-bygget.md` för 0004 §13 punkt 10; ägaren godtar det med Rust
  eller så låses det i pluginet.
- **f-3** (#64): JDK var varken låst eller utskrivet i CI. Nu `JAVA_HOME_17_X64`
  och `java -version`.
- **a-1** (#67, delvis): 0004 §11.3 kräver en fast testvektor för
  kontrollkoden. Nu finns en för de 20 siffrorna. Kvar: brevlåde-ID (§11.4)
  och kopian av kontrollkoden i `sha_crypto_service.dart` (F16).

**Väntar på ägaren** (se "Ägarens beslut" nedan): a-3, b-B3, d-1, d-2, d-3,
d-4, d-7, d-8, d-9, d-10 och e-9 (och innehållet i e-8).

- **d-3.** "Teknisk information": "Nyckelparet skapas från två slumpkällor,
  Dart och Android, som blandas med HKDF-SHA256." Det gäller bara
  X25519-nyckelparet (och pickle-nyckeln); Olm-kontots nycklar skapas av
  vodozemac. Texten är fel om Olm-nycklarna.
- **d-8.** `docs/hemsida.md` länkade till `docs/butikstexter.md`, ett internt
  utkast (länken är borttagen i #65); vad som ska stå på hemsidan i stället
  ("Så fungerar det", "Vad servern ser", "Bra att veta") är ägarens text.
- **d-9.** "Teknisk information": "Hur du gör står på hemsidan." Hemsidan
  nämner bara `apksigner verify --print-certs`, inte hur man får `apksigner`
  eller vilket verifieringsverktyg som menas.

**Kvar som paketet F16** (rör Olm-lagret, eller kräver mer än en liten
rättelse; se ROADMAP). Åtta fynd: a-2, a-4, a-5, a-6, d-6, e-12, f-4 och
f-5, plus resten av a-1 och e-8 ovan.

- **a-2.** Oanvända engångsnycklar städas bara när QR-koden visas igen
  (`publishBundle`), fast `lib/crypto/README.md` säger "tas bort efter 30
  dagar" och 0004 §8 säger att de ska städas. Den som aldrig visar sin kod
  igen behåller nyckeln, och ett första meddelande godtas efter flera år.
  Rättelse: samma städning i `removeOldSessions()` varje runda. Rör
  Olm-lagret, så den görs efter ägarens ok.
- **a-4.** Ett skadat Olm-tillstånd har ingen väg ut: återställningsskärmen
  visas bara när X25519-identiteten inte går att läsa. Är bara
  `olm.state.v1` skadad blir kontaktlistan tom utan fel och rundorna
  misslyckas tyst. Rättelse: visa återställningsskärmen även för `corrupt`
  och `keyInvalidated` från Olm.
- **a-5.** Efter ett fel vid sparandet läser transporten inte om inkorgen
  och utkorgen, trots avtalet i `olm_service.dart`. Landade skrivningen men
  gav fel (fsync av mappen) visas meddelandet först vid nästa kallstart.
  Rättelse: `restoreSaved` igen efter ett fel, och ett test där skrivningen
  sparas och sedan kastar. **Hör ihop med dubblettvägen i `_addIncoming`**
  (granskningen av #62): ett meddelande som redan ligger i lagret räknas som
  dubblett och tas ur inkorgen utan att sparas i historiken. Det händer i
  dag bara om `restoreSaved` misslyckas halvvägs och körs om, men varje
  omkörning enligt a-5 skulle utlösa det. Rättelse: räkna bara som dubblett
  när det befintliga meddelandet har ett annat `savedId` än inkorgspostens.
- **a-6.** `no_logging_test.dart` täcker inte `lib/crypto` för felobjekt i
  texter, det finns ingen global felhanterare (`PlatformDispatcher.onError`),
  Kotlin-regeln fångar inte `System.out`, och var Rusts stderr hamnar på
  Android är inte verifierat. Rättelse: en felhanterare som slänger texten,
  och bredare testregler.
- **d-6.** Texterna utåt i `docs/integritetspolicy.md`, README, SECURITY.md
  och `docs/data-safety.md` läses inte av något ordtest (grep fann inga
  förbjudna ord). Rättelse: låt `store_texts_test.dart` läsa dem också.
- **e-12.** Hotmodellen saknar angriparna från utdelningen enligt 0014: en
  falsk APK på en falsk sida, en läckt eller förlorad signeringsnyckel, ett
  kapat GitHub-konto.
- **f-4, f-5.** `cryptography ^2.9.0` och tre andra paket har `^` i
  `pubspec.yaml` (från före `CLAUDE.md`); kryptopaketet bör låsas exakt och
  få en egen Dependabot-grupp. Gradle-distributionen kontrolleras inte med
  `distributionSha256Sum`.
- **b-små som kräver kod:** `byId` i skannern läser kontaktlistan utan att
  vänta på `ready` (en befintlig kontakt kan behandlas som ny och ett nytt
  namn försvinna tyst); `keepHashes` 72 timmar kan ge ett falskt "kom fram
  för sent" om relayns svar försvann och nästa sändning dröjer; mottagaren
  får inget besked när servern inte nås (0004 §10 valde det).
- **c-små i koden:** relayns tester använder storlekar från format 2.
- **f-små i koden:** `check-manifest.py` kontrollerar inte `allowBackup`,
  `usesCleartextTraffic` och `exported`; `check-docs.py` ser inte trasiga
  länkar när en fil tas bort.
- **Sett under granskningen (CI):** det nya arm64-jobbet (#57) föll två
  gånger på `429 Too Many Requests` från Maven Central, en gång trots tre
  försök med en minuts väntan, när sju körningar gick samtidigt. Gradle
  frågar Maven Central efter Flutters motor (`io.flutter:arm64_v8a_debug`),
  som inte finns där, innan den frågar Flutters eget förråd. Rättat
  2026-11-29: repository content filtering för gruppen `io.flutter` i
  `android/build.gradle.kts`, så att den bara söks i Flutters förråd (inget
  nytt beroende). Kvar: gärna en egen Gradle-cache för arm64-jobbet.

## Småsaker

Rättade i #63, #64, #65, #66 och #67 om inget annat sägs.

- **(a)** Kommentaren i `app_lock.dart` sa att valvets nyckel inte kräver
  upplåst telefon än (fel sedan F2); `crypto_service.dart` beskrev AES-GCM
  som meddelandeformatet; `lib/crypto/README.md` (ovan). Platser i
  `ogranskat.md` utan `OGRANSKAT`-kommentar i koden (`key_agreement.dart`,
  `sha_crypto_service.dart`, `KeystoreVault.kt`, `relay/limits.go`): varje
  punkt har minst en markering, så det är kvar som det är. Inget test
  vaktar "bara via `CryptoService`" (regeln håller i dag). `_require`
  sparar en pickle-nyckel med fel längd innan felet kastas (ofarligt).
- **(b)** Testprotokollets 3.5, 3.6, 5.5, ordningen 5b.8/5b.9 och
  "hemskärmen"; `prototyp.md` om knappen "(debug)". Kvar: tipstexten
  `shaid:1:…` i skannern (bara debug) och `pending`-texten i chatten när
  servern inte nås (ägarens val i 0004 §10).
- **(c)** `DRIFT.md`: Go-versionen (Debians räcker inte), `scp` och
  `install`, DNS-steget, filnamnet för 443-blocket, klockan, `auth.log`,
  `unattended-upgrades`. I koden (#59): läsfel räknas som `read_errors`, och
  ett test håller 90-sekunderslöftet. Kvar: "högst 48 timmar" i README och
  policyn (ett utgånget paket ligger i RAM upp till 30 sekunder till, men
  lämnas aldrig ut).
- **(d)** Ägarens (nedan): identicon-etiketten "unik", "Be din kontakt
  uppdatera appen", återställningstexten, rubriken "Spara meddelanden",
  "Ställ in PIN-kod eller lösenord", tider utan datum, "debug-bygge",
  licenssidans blandade språk, raden i CHANGELOG om G6 och G8 som måste
  skrivas om före släppet.
- **(e)** 0014 (applicationId var `se.sha.sha`; Android 9–14), 0011
  (Android 9–10; minSdk 30), 0005, 0002 och ROADMAP (hänvisningar till 0010
  och `olm_wire_format.dart`), `flutter-och-bygget.md`, `ogranskat.md`
  (funktionsnamn i stället för radnummer), `testat.md`,
  `schemalagd-korning.md` (G12, APK), `hemsida.md` (ingen länk till det
  interna utkastet), README (fas, typsnitten), `prototyp.md` (skälet för
  Android 9). Kvar: `CLAUDE.md:17` ("intern prototyp") och `:50`
  ("Play-kraven") är gamla, men bara ägaren ändrar de avsnitten.
- **(f)** `.gitignore` tar alla nyckelformat och `key.properties` överallt;
  `API_LEVEL` i `spike-android.yml` användes inte; `DRIFT.md` skriver Go
  1.27.4. Kvar: README "Kom igång" nämner inte Rust 1.97.0 för värdbygget
  (spikens README gör det).
- **Känd begränsning (b):** en mottagare som inte har skannat avsändaren
  hämtar aldrig; avsändarens meddelande ser skickat ut och går ut efter 48
  timmar. Kontaktbladet varnar för det (`add_contact_sheet.dart`).
- **Varken bedömda eller rättade** (osäkra fynd, kvar till F16 eller G3):
  `app.dart` ger inget lås när identiteten ger fel vid kallstart, så
  "Skapa ny identitet" nås utan lås men inget innehåll visas (a); en
  hämtning som pågår när skärmen släcks räknar meddelandet som visat om
  chatten är öppen (b, `chat_controller.dart`); inställningarnas servertext
  nämner inte brevlåde-id, som "Teknisk information" gör (d).

## Ägarens beslut

Allt här är texter till användaren eller val som ändrar vad servern ser.
Rekommendationen står efter varje punkt.

**Beslutat av ägaren 2026-11-29:**

- 1 (identitetstexten): godkänd; frågan om adresseringsnyckeln i
  kontrollkoden är märkt viktig i `fragor.md` (G6).
- 2 (hämtfönstret): tre brevlådor behålls.
- 3 (README om nätet): godkänd.
- 4, 5, 6, 13 (texterna "Spara inte", "säkerhetschip", brevlåde-id,
  slumpkällorna): godkända som föreslagna. 8 ("ses på riktigt") blir:
  "Kontakter läggs bara till genom att ni skannar varandras QR-koder. Gör
  det när ni ses på riktigt."
- 7 (servertexten): godkänd av ägaren senare samma dag (2026-11-29), efter
  att det stod som obeslutat här; inskrivet under "Före första utdelning" i
  `docs/ROADMAP.md`.
- 9 (engelska systemtexter): efter G3.
- 10 (hämtningen vid korta besök): ja, en runda när appen öppnas efter en
  slumpad fördröjning på några sekunder, sedan slumpade tider som nu. 0004
  §9 uppdateras.
- 11 (integritetspolicyn): GDPR-delarna i G10; kontaktadressen är
  sha@wsam.se (inskriven).
- 12 (småsakerna i appens texter): godkända i klump.
- 14 och 15 (hemsidans instruktion och innehåll): inte beslutade än; hör
  till F15 och G10.
- 16 (cargokits Dart-paket och Rust): godtaget för prototypen, inskrivet i
  0004 §13 punkt 10 och under "Före första utdelning".
- 17 (engångsnycklarna): ja, i F16.
- Dessutom: ett förslag till de gamla raderna i `CLAUDE.md` (rad 17 och 50)
  i en PR som ägaren mergar.

1. **Identitetstexten (d-A2, allvarligt).** Förslaget ovan. *Rekommendation:
   ändra texten nu; frågan om adresseringsnyckeln ska ingå i koden går till
   kryptoexperten (G6).*
2. **Hämtfönstret (b-A1, rättat i #60).** Tre brevlådor per kontakt ger 50 %
   fler `GET` och cirka 40 kontakter vid 1 minut i stället för 60.
   *Rekommendation: behåll rättelsen. Ett tyst förlorat meddelande bryter
   mot "Klart när".*
3. **README om nätet (e-2, rättat i #65).** "Ingen annan av appens egen
   kod använder nätet (läst, inte testat). Vad Googles bibliotek CameraX och
   media3 gör är inte kontrollerat." *Rekommendation: godkänn.*
4. **"Spara inte"-texten (a-3).** "Väljer du "Spara inte" finns ett
   meddelande bara i appens arbetsminne tills appen stängs." Men ett mottaget
   meddelande ligger krypterat i inkorgen tills chatten öppnas, ett oskickat
   i utkorgen tills servern svarat `204`, och äldre kopior av posten kan
   ligga kvar på flashminnet (som `ogranskat.md` säger om sessioner).
   *Rekommendation:* "Väljer du "Spara inte" sparas inget visat meddelande.
   Ett meddelande som inte har visats eller skickats än ligger krypterat i
   appens lager tills det har det, och det som visats finns i arbetsminnet
   tills appen stängs."
5. **"Säkerhetschip"-texten (d-1).** `identity_screen.dart`: "Nyckeln skyddas
   av ett separat säkerhetschip". Identitetsnyckeln ligger i appens minne
   medan appen kör; det är nyckeln som krypterar den som finns i StrongBox
   eller TEE. *Rekommendation:* "Nyckeln sparas krypterad med en nyckel i ett
   separat säkerhetschip" (och motsvarande för TEE).
6. **Brevlåde-id i butikstexterna och policyn (d-2, e-9).** "ett för varje
   kontakt" och "ett brevlåde-ID som byts varje dygn": det är ett per kontakt
   och riktning, och appen hämtar tre dygn. *Rekommendation:* "brevlåde-id
   (olika för varje kontakt och riktning, och nya varje dygn)" respektive
   "ett brevlåde-ID per kontakt och riktning, som byts varje dygn".
7. **Servertexten (d-4).** "Servern kan inte läsa dina meddelanden." stämmer
   med koden, men 0002 har den bara som förslag. *Rekommendation: bekräfta
   den, och historiktexten från F3, i ROADMAP:s punkt under "Före första
   utdelning".*
8. **"Kontakter läggs bara till när ni ses på riktigt" (d-10).** Koden kan
   inte veta det; en QR-kod i ett videosamtal går att skanna.
   *Rekommendation:* "Kontakter läggs bara till genom att ni skannar
   varandras QR-koder." Det är ditt grundbegrepp (0001 D1), så det är ditt
   val.
9. **Engelska systemtexter (d-7).** Licenssidan visar "Licenses" och "Powered
   by Flutter", och "Back", "Copy" med flera för TalkBack. Att rätta kräver
   `flutter_localizations` (ett SDK-paket) och `supportedLocales`.
   *Rekommendation: ta det som ett litet beslutsunderlag efter G3; "Powered
   by Flutter" går inte att översätta.*
10. **Hämtningen vid korta besök (b-B3).** Med "Varje timme" och ett besök
    på två minuter hämtas en viss brevlåda med cirka 3 % sannolikhet,
    eftersom rundan börjar om vid varje återkomst. *Rekommendation: en runda
    direkt när appen öppnas, sedan slumpade tider som nu. Det ändrar 0004
    §9 (b), som är ditt val, och servern ser då ett anrop per brevlåda vid
    varje öppning.*
11. **Integritetspolicyn (e-8).** Kontaktuppgiften (`Kontakt: ______`), vem
    som är personuppgiftsansvarig, rättslig grund, hur länge IP-adressen
    finns, rättigheter och IMY. *Rekommendation: skriv in dem i G10; Claude
    kan skriva ett utkast när du ger kontaktuppgiften.*
12. **Småsakerna i appens texter (d).** Listan under "Småsaker (d)".
    *Rekommendation: godkänn förslagen i granskarens rapport i klump, så
    görs de i en PR.*
13. **Slumpkällorna i "Teknisk information" (d-3).** *Rekommendation:*
    "X25519-nyckelparet skapas från två slumpkällor, Dart och Android, som
    blandas med HKDF-SHA256. Olm-kontots nycklar skapas av Olm-biblioteket
    (vodozemac)."
14. **"Hur du gör står på hemsidan" (d-9).** *Rekommendation: en kort
    instruktion på hemsidan om `apksigner` (ingår i Android SDK:s
    build-tools) och ett verifieringsverktyg, skriven i F15 eller G11; tills
    dess "Hur du gör kommer att stå på hemsidan".*
15. **Hemsidans innehåll (d-8).** *Rekommendation: lägg in "Så fungerar
    det", "Vad servern ser" och "Bra att veta" från butikstexterna när du
    har godkänt dem (G10). Länken till integritetspolicyn finns sedan #65.*
16. **Cargokits olåsta Dart-paket (f-2) och Rust (0004 §13 punkt 10).**
    *Rekommendation: godta det för prototypen och skriv in det i 0004; före
    första utdelningen byts till ett plugin som bygger låst, eller så
    accepteras risken skriftligt.*
17. **Engångsnycklarna (a-2).** Städningen i `removeOldSessions()` rör
    Olm-lagret. *Rekommendation: ja, i F16, med samma mönster som sessionerna
    (nytt konto ur pickeln per försök).*

## Kontrollerat och stämmer

Det granskarna kontrollerade utan anmärkning, i korthet.

- **(a)** 0004 §6 (hashen först, sessionerna högst nummer först ur egen
  pickel, typ 0 sist, allt i en skrivning; `encrypt` sparar före retur,
  utkorgen skickar samma byte, engångsnyckeln sparas före QR visas); 0006 (b);
  0009 (iv) villkor 1–5; 0010 (B) (namn, ordning, standard 30 dagar, "Spara
  inte"); 0005 och valvet (en post, temporär fil + fsync + rename,
  `WRITE_FAILED`, `reset()` raderar nyckeln först, `noBackupFilesDir`, ingen
  SharedPreferences); 0011 (`KeyguardManager` 28–29, `BiometricPrompt` 30+,
  `elapsedRealtime`, fel håller låst); Olms feltexter bara i `_classify`;
  `maxPacketSize` = `limits.go` = 65 712. **OGRANSKAT:** varje byggd punkt
  som 0004 märker "Kräver granskning av kryptoexpert" (§1, §3, §4, §5, §6,
  §7) och 0009 (iv) har markering i koden och står i ROADMAP, `ogranskat.md`
  och `fragor.md`; ingen markering saknar motsvarighet. Tabellen står i
  granskarens rapport.
- **(b)** Knappar och texter i `prototyp.md` steg 4 och protokollet; 20
  siffror, samma på båda, bara hos skannaren; egen kod avvisas; samma QR två
  gånger ger ingen ny session; sändningen (utkorg före, lämnar vid 204, samma
  byte, 507 bara kontakten, 429 allt, dubbletter via hash, krasch tappar
  inget); intervallen 1, 5, 15, 60 och bara i förgrunden; omstart återställer
  allt med historiken filtrerad.
- **(c)** 65 713 ger 413; 48 timmar på monoton klocka; spamgränsen före ID
  och kropp, IPv6 per /64, `Retry-After`; okänd = tom brevlåda; `no-store`;
  inga filskrivningar; loggarna bara fasta texter (även net/http:s fellogg
  och panik); `-race` rent; nginx-exemplet; `ufw logging off` före `enable`;
  inga klient-IP i relayns, certbots eller `unattended-upgrades` loggar
  (läst). 90 sekunder stämmer (`rateWindow` + `janitorInterval`).
- **(d)** Inga förbjudna ord i `lib/`, butikstexterna, hemsidan eller
  ändringsloggen; VPN-meningen exakt som 0008; alltid "servern"; hämtningen,
  historikens val, låset (5 minuter, täckt skärm, utan skärmlås), `FLAG_SECURE`,
  kameran bara för QR och utan ML Kit, ingen backup, valvet, utfyllnaden,
  signaturen; Kotlin och manifestet har inga synliga texter.
- **(e)** Alla 39 Markdown-filer har hela länkar; hänvisningar i text
  stämmer; `se.sha.sha` finns bara där bytet beskrivs; ML Kit bara som
  borttaget; besluten 0001–0014 har status och datum; loggen har en rad per
  PR #9–#56; stickprov mot koden (API 28, manifestet, bara `https`,
  standardvärdena, låset, relayns gränser).
- **(f)** Flutter 3.47.7 med samma SHA-256 i alla steg; båda låsfilerna i
  takt; NDK, Rust, Go och systemavbilden lika överallt; Actions på fulla
  SHA:er; `permissions: contents: read`, `persist-credentials: false`, inga
  hemligheter, ingen uppladdning; bara `main` sparar cachar; 0013-tabellen
  stämmer; manifestet (CAMERA, INTERNET, USE_BIOMETRIC; `allowBackup`,
  `usesCleartextTraffic`, bara MainActivity exported); applicationId och
  minSdk 28 överallt; signeringen läser aldrig nycklar i CI; inget hindrar
  arm64.

## Metod

**Kört.**
- (a) `flutter test test/crypto test/security/no_logging_test.dart
  test/widget/app_lock_test.dart`: 158 gröna.
- (b) `flutter test test/chain test/features/transport_test.dart` och fem
  widgettester: 57 gröna, varav 5 kedjetester mot relayns binär; två egna
  tester i en privat kopia som bekräftade b-A1 och b-B1.
- (c) `go vet` och `go test -race` med Go 1.26 och 1.27.4: 17 gröna; två
  mutationer av loggtestet; mätning av verkligt minne mot räknat; ett
  lasttest med 1,5 miljoner `POST`.
- (d) de fem texttesterna: 11 gröna; grep efter förbjudna ord.
- (e) `check-docs.py` på alla 39 Markdown-filer; grep efter gamla uppgifter;
  `sed` på varje radhänvisning i `ogranskat.md`.
- (f) `flutter analyze` (inga fel), `flutter test` (288 gröna),
  `test-ci-scripts.sh`, `flutter pub get --enforce-lockfile` för appen och
  spiken, demonstrationen av f-1, simuleringen av cargokits byggverktyg.
- Rättelserna: varje PR:s "Kört", och CI på GitHub.

**Läst.** Besluten 0001–0014 (0007, 0008 och 0013 bara delvis av område e),
all kod i `lib/`, `relay/` och `android/`, testerna som nämns, alla dokument
i `docs/`, cargokits källkod i pluginet, dependabot-core (helpers.rb,
infer_sdk_versions.dart), Flutters `gradle_utils.dart` och
`FlutterExtension.kt`, och för (c) Debians release notes, paketsidor för
nginx, certbot och Go i trixie och nginx dokumentation om loggning
(packages.debian.org och nginx.org gick inte att nå direkt).

**Ej verifierat.**
- Allt som bara syns på en riktig telefon: kameran, `BiometricPrompt` och
  `KeyguardManager`, `FLAG_SECURE`, TalkBack, StrongBox, hur stort fönstret
  i b-B1 är, om Android dödar appen i bakgrunden, vad som når logcat i ett
  release-bygge.
- Allt på en riktig Debian 13 och en VPS med 1 GB: nginx, ufw, certbot,
  systemd-enheten, minnesgränserna, swap-steget.
- Inget Android-bygge gjordes i molnsessionen; CI byggde arm64 (#57).
- Att Dependabot använder Flutter 3.47.7 med låsningen i `pubspec.yaml`.
- Om ägaren har godkänt texterna i F3 och F11 någon annanstans än i repot.
- GitHub-inställningarna (Dependabot alerts, G7).
- Googles krav för 2027 i `hemsida.md`, och Plays längdgränser.
