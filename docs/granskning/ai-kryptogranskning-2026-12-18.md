# AI-granskning av kryptot 2026-12-18

En granskning gjord av Claude i projektet 2026-12-18, på ägarens begäran
("ska agera som en kryptoexpert och ta svara på de frågor som du har
alltid sparat till den mänskliga kryptoexpert"). Det är **inte** G6:
ingen mänsklig kryptoexpert har granskat något, och varje svar nedan är
underlag som en människa ska bekräfta. Ingen kod ändrades.

**Läget på `main` har ändrats sedan granskningen.** Den gjordes på commit
`1a2fb8b`. Efter den mergades #161 (2026-12-18): Flutter 3.47.9, där
appens klient erbjuder X25519MLKEM768, P-384 som reserv i relayns
driftanvisning, och frågorna 62–66 i [`fragor.md`](fragor.md). Det
betyder att "Appen väntar på Dart" i åtgärd 6 och P-384-delen av fynd 9
redan är gjorda. Svaren på 62–66 står sist under "Svar: övriga frågor".

## Kort svar

Två lås är rätt konstruktion och bör byggas först. I dag vilar allt innehåll på Curve25519, och servern ser dessutom de offentliga nycklarna i klartext. I den byggda koden hittade jag inga nya allvarliga fel.

**Det här är en AI-granskning.** Den ersätter inte den mänskliga kryptoexperten (G6). Svaren nedan är underlag som en människa ska bekräfta innan något byggs eller delas ut. Varje svar är märkt *säker*, *ganska säker* eller *osäker*.

Det viktigaste:

1. **Bygg mötets nyckel (F33) före allt annat.** Det yttre låset gömmer också Olms offentliga nycklar för servern. Den som inte ser nycklarna kan inte angripa kurvan, vare sig med en kvantdator eller en ny klassisk attack.
2. **Ändra förslaget 0025 innan det byggs.** Använd en gemensam nyckel av båda hemligheterna. Räkna brevlådorna ur mötets hemlighet och ta bort adresseringsnyckeln. Lägg det yttre låset när paketet skickas, och fyll ut i det yttre lagret.
3. **NFC behöver commitment.** I dag räcker ungefär 2^33 försök för en mellanhand att få samma kontrollkod på båda telefonerna. En tidsgräns hjälper inte.
4. **Frågan om Olms nyckelutbyte utan nollkontroll är stängd.** Biblioteket som SHA använder nekar sådana nycklar. Det är provat med sju kända nycklar av låg ordning.
5. **Samma pickle-nyckel och startvärde har ingen praktisk följd.** Valvet runt omkring är det som skyddar.
6. **Framåt:** blanda in mötets hemlighet i Olms rotnyckel när biblioteket tillåter det. Då får SHA forward secrecy som håller även om kurvan knäcks.

## Vad som granskades och hur

Granskad commit: `1a2fb8b` på `main` i `w1sam1one/sha` (2026-12-09). Ingen kod är ändrad. Tråden som arbetar med rättningar efter NSA-varningen hade inte ändrat `main` när jag läste.

**Så ska märkningen läsas**

- *Säker:* följer av kända, publicerade resultat eller av något jag har kört.
- *Ganska säker:* min bedömning, med goda skäl, men en människa bör bekräfta.
- *Osäker:* en avvägning eller något jag inte har kunnat kontrollera.

**Kört i molnet (inte på en telefon)**

| Kommando | Resultat |
| --- | --- |
| `go vet ./...` i `relay/` | Inga anmärkningar |
| `go test -race -count=1 ./...` i `relay/` | `ok` för `relay` och `relay/tlsprobe`. Go 1.26.0 här, CI använder 1.27.4 |
| `flutter pub get --enforce-lockfile`, `tool/build_native_host.sh`, `tool/build_relay.sh` | Gick igenom. Flutter 3.47.7 med CI:s kontrollsumma |
| `flutter analyze` | `No issues found!` |
| `flutter test` för alla mappar under `test/` utom `support` | `+876: All tests passed!` |
| Eget prov, 16 tester, i en kopia av repot | `+16: All tests passed!` |

Provet ligger i projektets filer (utanför repot) som `kryptoexpert-2026-12-18/prov_kryptoexpert_test.dart`. Det är inte incheckat.

**Läst**

- Hela `lib/crypto/src/` utom kodningen av tillståndet i `sha_olm_service.dart` (rad 1693–2269), som bara är läst ytligt.
- `android/.../keystore/KeystoreVault.kt`, `lib/features/qr/contact_code.dart`, och delar av `met_contact.dart` och `relay_client.dart`.
- `docs/granskning/` (frågorna, hotmodellen, kryptogranskningen 2026-12-07), besluten 0025, 0027 och 0028, kodgranskningen 2026-12-07 och rapporten efter NSA-varningen.
- Källkoden till vodozemac 0.11.2 för nyckelutbytet, ratchet-steget och pickle-krypteringen. `Cargo.lock` i `flutter_vodozemac` 0.10.0 visar att det är version 0.11.2 som byggs.

**Inte granskat**

- Relayns gränser och loggning, transportens hämtrundor, Tor-koden, NFC-koden, chatten, bilder och röst, Android-manifestet och CI. Uppdraget gällde krypteringen. Relayn har ingen egen kryptografi.
- Testerna i `integration_test/` (kräver emulator), `cargo audit` och `govulncheck`: ej kört.
- Inget är provat på en telefon.

## Granskning av krypteringen i appen och relayn

Den byggda koden gör det den säger. De viktigaste punkterna gäller det som ännu inte är byggt: tre av fynden (3, 4 och 5) är ändringar i förslaget 0025 som är billiga att göra nu och dyra att göra efteråt.

| Nr | Allvar | Fynd | Var | Förslag | Märkt |
| --- | --- | --- | --- | --- | --- |
| 1 | Hög, känt | Allt innehåll vilar på Curve25519. Servern, och den som bryter TLS, ser dessutom avsändarens identitetsnyckel, basnyckeln och engångsnyckeln i varje första meddelande, och ratchet-nyckeln i alla andra. Med en attack mot kurvan räcker det för att läsa allt som spelats in. | `lib/crypto/src/olm_wire_format.dart:14-19` | Bygg F33. Det yttre låset gömmer nycklarna. | Läst |
| 2 | Medel, känt | Kontrollkoden vid NFC kan förfalskas av en mellanhand med ungefär 2^33 nyckelpar per sida. Identitetsnycklarna är fasta och syns för servern, så hon kan räkna i förväg. Det är några dygns räknande på en vanlig dator (uppskattat, ej kört). | `lib/crypto/src/sha_olm_service.dart:261-273`, `:1645-1657` | Commitment vid NFC och kontrollkoden över hela koden (redan beslutat, 0028). | Läst |
| 3 | Medel, nytt, gäller 0025 | Förslaget använder en nyckel per riktning ur mottagarens hemlighet. Den som fotograferar en enda QR-kod kan då öppna det yttre låset åt ena hållet, och dessutom skapa yttre paket som godtas åt det hållet. | 0025, “Nyckeln, per riktning” | En gemensam nyckel ur båda hemligheterna. Kontrollkoden över hela koden (0028) gör ändå att båda telefonerna vet vilka två koder som byttes. | Läst |
| 4 | Medel, nytt, gäller 0025 | Det yttre låset binder brevlåde-ID:t, som byts varje dygn. Men ett paket krypteras en gång och skickas om efter midnatt med ett nytt brevlåde-ID. Läggs det yttre låset vid krypteringen går ett omskickat paket inte att öppna. | `lib/crypto/src/olm_wire_format.dart:11-13`, 0025 “Paketet, version 4” | Lägg det yttre låset när paketet skickas, med en ny nonce varje gång. Olm-paketet inuti är detsamma. | Läst |
| 5 | Låg, nytt, gäller 0025 | Också under det yttre låset syns det på storleken om ett paket är ett första meddelande. | 0025, “Vad lagret inte klarar” | Fyll ut i det yttre lagret i stället, till fasta storlekar. Funktionen finns redan i `lib/crypto/src/padding.dart`. | Läst |
| 6 | Låg, känt | Brevlådorna räknas ur en fast X25519-nyckel som står i QR-koden. Den som kommer över nyckeln, eller knäcker den, kan följa alla brevlådor bakåt och framåt. | `lib/crypto/src/key_agreement.dart:56-108`, `sha_crypto_service.dart:165-180` | Räkna brevlådorna ur mötets hemlighet och ta bort adresseringsnyckeln ur koden. Då blir QR-koden lika stor som i dag. | Läst |
| 7 | Låg, känt (fråga 10) | Listan över hanterade paket är gemensam för alla kontakter. Den som kan två brevlåde-ID kan kopiera ett paket till fel brevlåda så att det riktiga sedan räknas som en dubblett. | `lib/crypto/src/sha_olm_service.dart:777-784` | Räkna hashen över kontakten och paketet tillsammans. | Läst |
| 8 | Låg, nytt | Gammal kod ligger kvar i kryptomodulen: paketformat 2 (`seal` och `open`) och en kontrollkod över adresseringsnycklarna med samma etikett som den riktiga. Appen anropar ingen av dem. | `lib/crypto/src/sha_crypto_service.dart:32`, `:145`, `:183`, `:214` | Ta bort den före den mänskliga granskningen, så att experten läser mindre kod. Behåll `padding.dart`, som fynd 5 vill använda. | Läst |
| 9 | Låg, nytt | Exemplet för nginx tillåter TLS 1.2. Appens klient använder TLS 1.3. | `relay/README.md:263` | Bara `TLSv1.3`, tillsammans med P-384 som reserv enligt rapporten efter NSA-varningen. | Läst |
| 10 | Upplysning | Olm-kontots nycklar skapas med bibliotekets egen slumpkälla, inte med appens blandade. Det är inget fel, men löftet om två slumpkällor gäller bara adresseringsnyckeln och pickle-nyckeln. | `lib/crypto/src/sha_olm_service.dart:149` | Skriv det i `lib/crypto/README.md`. | Läst |
| 11 | Upplysning | När biblioteket nekar en nyckel avbryts anropet med en Rust-panik i stället för ett vanligt fel. Appen fångar det, och texten innehåller ingen nyckel. Vart texten skrivs på Android är ej verifierat. | `flutter_vodozemac` 0.10.0, `rust/src/bindings.rs:640-652` | Kontrollera på en telefon att inget hamnar i systemloggen. | Kört (fångas), ej verifierat (loggen) |
| 12 | Upplysning | Valvet märker inte om en äldre fil läggs tillbaka. Det kräver root och ligger utanför hotmodellen. | `android/.../keystore/KeystoreVault.kt:52-112` | Ingen åtgärd. | Läst |

Relayn har ingen egen kryptografi. Den tar emot och lämnar ut paket, och TLS sköts av nginx framför. Därför finns inga fynd om relayns kod här.

## Svar: två lås och mötets nyckel

Frågorna står i den ordning som `docs/granskning/fragor.md` anger: 54–56, 40–49, 52 och 57–59.

### De två låsen (54–56)

- **54. De två låsen tillsammans.** Ja, konstruktionen uppfyller kravet. Det yttre låset använder en nyckel som aldrig har gått över nätet och som är oberoende av Olms nycklar. Då räcker det att ett av låsen håller. Det yttre låset kan inte försvaga Olm, eftersom det bara krypterar Olms färdiga chiffertext med en egen nyckel. Ordningen är rätt: det symmetriska ytterst gömmer också Olms offentliga nycklar. AES-256 och HKDF-SHA256 räcker mot en kvantdator. Grovers algoritm halverar som mest styrkan, till ungefär 128 bitar, och den går dåligt att köra parallellt. *Säker.*
- **55. Det som fortfarande är asymmetriskt.** Listan stämmer, men tre saker saknas. (1) Kedjan som levererar appen: TLS vid nedladdning, GitHub, pub.dev och crates.io. De låsta kontrollsummorna i SHA-256 hjälper där. (2) Flytt till ny telefon (0021) och introduktion via en vän (0020), om de någon gång ska bära hemligheten. (3) Push-servern ntfy. Inget på listan kan öppna det yttre låset, så länge hemligheten bara färdas i QR-koden, över NFC och i valvet. Att äldre och introducerade kontakter bara har Olm är godtagbart om appen visar det, vilket är beslutat. *Ganska säker.*
- **56. Mötesnyckeln genom en vän.** Det går, och mönstret är känt: en betrodd tredje part delar ut en nyckel till två som den redan har säkra kanaler till. Vännen känner hemligheten, men kan redan ljuga vid presentationen. Tre villkor: båda kanalerna har två lås, meddelandet binder hemligheten till bådas identitetsnycklar, och appen visar att nyckeln kom genom en vän tills ni har setts. Detaljerna bör en människa granska. *Ganska säker i princip, osäker i detaljerna.*

### Hur låset är byggt (40–49)

- **40. Lagret som helhet.** Ja. Ett yttre lager med en nyckel som delats i förväg är det vanliga sättet att skydda mot “spara nu, avkryptera senare”. Samma idé finns i WireGuard. Det försämrar inget i Olm. *Säker.*
- **41. Per riktning eller gemensam.** Välj en gemensam nyckel ur båda hemligheterna. Skälet emot var att telefonen inte vet vilken av sina koder den andra skannade. Men kontrollkoden över hela koden (0028) kräver ändå att båda vet det, och stämmer koderna så vet de det. Då måste en angripare ha sett båda QR-koderna, inte en. Det väger tyngre nu när kurvan kan vara svagare än man trott. *Ganska säker. Flödet vid QR måste provas på två telefoner.*
- **42. Kontrollkoden och fel hemlighet.** Ja, en kontroll behövs, och kontrollkoden över hela koden ger den. Det är säkert att visa 20 siffror ur en hash av hemligheten, om hashen har en egen etikett som inte används till något annat. Hemligheten har 256 bitar slump, och 66 bitar av en hash avslöjar inget användbart. *Säker.*
- **43. HKDF och associerad data.** Tomt salt är rätt när indata är 32 jämnt slumpade byte (RFC 5869). `info` bör innehålla etikett med version, riktning och en hash av båda hela koderna, inte bara identitetsnycklarna. Då binds nyckeln till allt som byttes vid mötet. Version och brevlåde-ID som associerad data räcker och löser frågan om huvudet i 0004 §5, förutsatt fynd 4 ovan. *Ganska säker.*
- **44. Nonce.** Slumpad nonce på 12 byte räcker. Gränsen är ungefär 2^32 paket per nyckel (NIST SP 800-38D). Med 10 000 paket om dagen tar det över tusen år. Nyckeln behöver inte bytas av det skälet. *Säker.*
- **45. Forward secrecy.** Det yttre lagret har ingen, och det är godtagbart i första versionen på två villkor. Hemligheten byts varje gång två personer skannar varandra igen, och den gamla raderas. På sikt blandas hemligheten in i Olms rotnyckel, se “Framåt”. Utan det gäller: beslagtagen telefon, inspelad trafik och en knäckt kurva ger all historik. *Ganska säker.*
- **46. Prova flera hemligheter.** Att AES-GCM inte binder nyckeln är inget problem här. De kända attackerna kräver att angriparen kan nycklarna, eller att de går att gissa. Här är de 256 slumpade bitar. Med en gemensam nyckel efter en godkänd kontrollkod finns dessutom inga obundna hemligheter att prova. *Säker om nyckelbindningen, ganska säker om förenklingen.*
- **47.** Stängd av ägaren. Se “Framåt” om var ML-KEM ändå kan ge nytta.
- **48. NFC.** Ja, lagret är värt att ha också för NFC-möten. Det skyddar mot alla som bara spelar in nätet. Appen ska säga att kameran är säkrast, vilket är beslutat. *Säker.*
- **49. Lagringen.** Samma valv räcker. Det finns inget starkare ställe i telefonen än en nyckel i Keystore. Se fråga 60 om ny upplåsning. *Ganska säker.*

### Hemligheten över NFC (52)

- **52.** Risken är verklig men smal: den kräver en förberedd antenn nära mötet. Mot den personen är Olm det enda låset, och om kurvan är knäckt läser hon allt. Jag bedömer det som godtagbart som ett uttalat lägre skydd, med tre tillägg. Commitment och kontrollkod över hela koden byggs. Kontakten visar om mötet skedde med kamera eller NFC, så att man kan skanna om med kamera senare. Det finns en inställning som stänger av NFC helt. *Osäker: det är en riskbedömning, inte matematik.*

### Mötet och kontrollkoden (57–59)

- **57. Commitment vid NFC.** Följ mönstret i ZRTP (RFC 6189) och Vaudenays protokoll för korta kontrollsträngar från 2005. Den som börjar skickar först en hash av sin kod. Den andra svarar med sin kod i klartext. Sedan öppnar den första sin. Det räcker att en sida binder sig. Mellanhanden får då ett enda försök med chansen 2^-66, så 20 siffror räcker med god marginal. ZRTP klarar sig med 16 bitar och Bluetooth med 6 siffror. QR behöver inget motsvarande: koderna visas en i taget, och den ordningen fungerar redan som ett låst kuvert. *Ganska säker. En människa bör välja exakt format.*
- **58. Kontrollkoden över hela koden.** Sätt ihop fält med fast längd, så att inget kan tolkas på två sätt: identitetsnyckel, engångsnyckel, adresseringsnyckeln om den finns kvar (fråga 59) och en hash av hemligheten med egen etikett, för varje telefon. Sortera de två blocken, lägg en ny etikett först och ta SHA-256. Ja, det är säkert att siffrorna syns (fråga 42). Vid QR använder telefonen den kod den visade senast. Stämmer inte siffrorna gör man om mötet. Visa samma kod under hela mötet i stället för en ny vid varje öppning. *Ganska säker.*
- **59. Brevlådorna från mötets hemlighet.** Ta en egen nyckel ur samma HKDF som det yttre låset, med en egen etikett per riktning, och räkna brevlåde-ID med HMAC-SHA256 över dygnet som i dag. Då behövs ingen adresseringsnyckel alls för kontakter som har mötts, och en asymmetrisk del försvinner. Mottagaren hittar brevlådan direkt om kontakten sparas först när båda har skannat och kontrollkoden stämmer. Det löser också fråga 1, 51 och 61. *Ganska säker.*

### Så skulle jag ändra förslaget i 0025

Det här går längre än 0028, som medvetet inte föreslår någon egen nyckelhärledning eller något eget schema. Det är AI-granskningens svar på ägarens begäran, inte ett beslut, och det är kryptoexperten som väljer.

1. Kontakten blir klar först när båda har skannat och kontrollkoden över hela koden stämmer.
2. En HKDF-SHA256 över båda hemligheterna, med en hash av båda koderna i `info`, ger fyra nycklar med egna etiketter: yttre lås åt vardera hållet och brevlådor åt vardera hållet.
3. Adresseringsnyckeln tas bort ur `shaid:3`. Koden blir 96 byte, som i dag.
4. Det yttre låset läggs när paketet skickas. Utfyllnaden flyttas till det yttre lagret.
5. När en kontakt har två lås kastas paket utan yttre lås, och paket som inte går att öppna med det yttre låset räknas men visas inte.

Allt är granskade delar som redan finns i appen. Sammansättningen är ändå ny och ska godkännas av en människa.

## Svar: övriga frågor

### De två frågorna från kodgranskningen 2026-12-07

- **Olms nyckelutbyte utan nollkontroll.** Stängd. vodozemac 0.11.2, som SHA bygger, nekar nycklar som ger bara nollor, både i det första nyckelutbytet (`src/olm/shared_secret.rs:87-89` och `:106-108`) och i varje ratchet-steg (`src/olm/session/root_key.rs:57`). Matrix skrev i februari 2026 att kontrollen skulle komma i en senare version, och den finns nu. Provet matade in sju kända nycklar av låg ordning, som engångsnyckel och som identitetsnyckel. Alla fjorton nekades, och en riktig kod gick igenom. *Säker, kört.*
- **Samma pickle-nyckel och startvärde.** Det stämmer att krypteringen är deterministisk: samma konto sparat två gånger ger samma text, och två olika konton får samma första 16 byte (kört). Det har ingen praktisk följd. Formatet läcker bara om två sparade tillstånd börjar likadant, ingen nyckel. Och den som kan se texterna har redan öppnat valvet, där pickle-nyckeln ligger bredvid. Det som skyddar är valvets AES-256-GCM med en nyckel i Keystore och en ny slumpad IV vid varje skrivning. En egen nyckel per tillstånd behövs inte. *Säker.*

### Frågorna 1–39

| Nr | Svar | Hur säker |
| --- | --- | --- |
| 1 | En fast X25519-nyckel räcker inte på sikt. Kontrollkoden ska täcka allt som byts (0028), och bäst är att brevlådorna räknas ur mötets hemlighet så att nyckeln kan tas bort (fråga 59). | Ganska säker |
| 2 | 20 siffror räcker vid QR, där koderna visas en i taget. Vid NFC räcker de bara med commitment (fråga 57). | Ganska säker |
| 3 | Ingen utfyllnad utöver den som finns behövs i dag. Med det yttre lagret bör utfyllnaden flyttas dit (fynd 5). | Ganska säker |
| 4 | Inte godtagbart på sikt. Nycklarna i klartext gör att servern kan känna igen avsändare, och de är just det en attack mot kurvan behöver. Godtagbart i den interna prototypen. Det yttre låset löser det. | Säker |
| 5 | Nej, brevlåde-ID:t behöver inte ligga inuti. Associerad data i det yttre låset räcker. I dag kan ett flyttat paket bara störa, inte läsas. | Säker |
| 6 | Behåll Olm version 1. Version 2 är inte standardiserad och ligger bakom en experimentflagga i biblioteket. En MAC på 8 byte ger en chans på 2^-64 per försök, och ett misslyckat försök kastas bara. | Säker |
| 7 | Valvets nyckel räcker inom hotmodellen. Appen får lova att historiken tas bort ur appen, inte att den är säkert raderad. Säkert raderat blir det först vid `resetIdentity()`, när nyckeln förstörs. | Säker |
| 8 | Ordningen håller: kryptera, spara sessionen och paketet i en skrivning, skicka sedan (`sha_olm_service.dart:348-378`). Om en skrivning ändå går förlorad och en meddelandenyckel används två gånger läcker bara om två texter börjar likadant. Det är rätt att prova sparade sessioner före `createInboundSession`, som Olm-specifikationen rekommenderar. Pickle-nyckeln är rätt hanterad. | Ganska säker |
| 9 | Ja, det yttre lagret behövs. | Säker |
| 10 | Ja, räkna hashen per kontakt (fynd 7). | Säker |
| 11 | Väggklockan räcker. Olm nekar själv ett paket som spelas upp igen, så ett hopp i klockan kan bara ge fel felrad. | Säker |
| 12 | Råden är godtagbara men bör sägas försiktigare: en enstaka rad kan vara en störning. När två lås är byggt ska paket som inte klarar det yttre låset räknas tyst och inte visas. Då kan bara den som har hemligheten få fram en rad. | Ganska säker |
| 13 | Ja, sätt en gräns per hämtrunda och spara hasharna i en skrivning per runda. Inte en kryptofråga. | Ganska säker |
| 14 | Argumentet håller som jag läser koden (`:894-939`). En kontakt med fel klocka kan bara förlora sina egna meddelanden. Jag har inte testat det utöver repots egna tester. | Ganska säker |
| 15 | En timme och en minuts spridning är godtagbart. Brevlådorna byts ändå varje dygn. Det som visar ett nytt möte i dag är det första meddelandets typ, och det göms av det yttre låset med utfyllnad. | Ganska säker |
| 16 | Ja, lägg alla profilpaket i samma storlek, så att det inte syns om det finns en bild. | Ganska säker |
| 17 | Hör till granskningen av Flutter-lagret. Begränsa bildens mått före avkodning. | Ej kryptofråga |
| 18 | Ja, att slänga hela filen är rätt. | Säker |
| 19 | Ja, 72 timmar räcker, eftersom servern bara sparar paket i 48. | Säker |
| 20 | Nej, inget mer behövs för bitar. | Säker |
| 21 | Marginalen räcker för en fil, men inte säkert för två filer i rad som hämtas i fel ordning. Biblioteket sparar högst 40 överhoppade nycklar per kedja (`receiver_chain.rs:50`). Hämta en kontakts äldsta brevlåda först. | Ganska säker |
| 22 | (P1) är godtagbart. Servern ser redan tiderna. (P2) kostar mycket trafik för lite vinst. Det är ägarens avvägning. | Osäker |
| 23 | Behåll hashen. Den fångar fel i hopsättningen och lovar inget utöver det Olm redan ger. | Säker |
| 24 | Argumentet håller: paket som skrivs före tillståndet lämnar aldrig telefonen om tillståndet inte sparas (`:380-475`). Det som återstår är ett filsystem som ljuger om att data är sparad. | Ganska säker |
| 25 | Det räcker. Att minnas förstörda fil-id i 72 timmar efter omstart är en liten förbättring. | Ganska säker |
| 26 | Ja, sätt ett tak per kontakt, till exempel tre påbörjade filer. Låg prioritet. | Ganska säker |
| 27 | Ja, godtagbart. | Säker |
| 28 | Samma svar som fråga 7. | Säker |
| 29 | Att appen säger det räcker som minst. Bättre: kontrollera att Orbot är installerat med rätt signatur och säger sig vara igång innan porten används. | Ganska säker |
| 30 | (I2) är värt det vid de längre intervallen, så att servern inte ser brevlådorna komma genom samma krets. 32 hexsiffror från systemets slumpkälla är rätt. | Ganska säker |
| 31 | Ja. Appen bör bara säga att Tor döljer IP-adressen för servern, tills det yttre låset är byggt. | Säker |
| 32 | Godtagbart bara som ett eget val med tydlig text. Att byta push-adress varje dygn hjälper inte mot en server som ser samma anslutning. | Ganska säker |
| 33 | Rekommendera VPN eller Tor, kräv det inte. Säg tydligt att push-servern ser IP-adressen hela tiden. | Osäker |
| 34 | En signal per minut räcker. Falska signaler behövs inte i första versionen. | Ganska säker |
| 35 | Samma maskin är bra. En egen maskin hjälper bara om någon annan driver den, och en tredje part är sämre. | Ganska säker |
| 36 | Tre dygn är godtagbart. Färre är bättre, eftersom anmälan kopplar ihop dygnens brevlådor för servern. | Osäker |
| 37 | Ja, det är rätt att hoppa över Web Push-krypteringen för en tom signal på samma maskin. Flyttas ntfy till en annan maskin måste relayn bevisa vem den är. | Ganska säker |
| 38 | Godtagbart. Appens egen lagring räcker för token. | Ganska säker |
| 39 | Reglerna räcker. En kontakt som fyller platserna förstör bara notiserna för sin egen chatt. | Ganska säker |

### Frågorna 50, 51, 53, 60 och 61

| Nr | Svar | Hur säker |
| --- | --- | --- |
| 50 | En ny kod per försök och en tidsgräns räcker inte. I dag krävs ungefär 2^33 nyckelpar, och dem kan mellanhanden räkna fram i förväg eftersom identitetsnycklarna är fasta (några dygn på en vanlig dator, uppskattat). Med kontrollkoden över hela koden räcker i stället vanliga hashar, och 2^33 hashar tar sekunder på ett grafikkort. Commitment behövs alltså i båda fallen (fråga 57). | Ganska säker |
| 51 | Ja, det väger tyngre med NFC, där en mellanhand är möjlig. Löses av kontrollkoden över hela koden, eller av att nyckeln tas bort (fråga 59). | Säker |
| 53 | Godtagbart. Den som avlyssnar är på plats och ser er ändå. | Ganska säker |
| 60 | Ja, på sikt. En nyckel som kräver ny upplåsning gör app-låset kryptografiskt och inte bara en skärm. SHA hämtar bara när appen är öppen, så kostnaden är liten. Två saker måste provas på telefoner: att appen frågar igen utan att tappa en skrivning, och vad som händer när fingeravtryck läggs till eller tas bort. Inte brådskande. | Ganska säker |
| 61 | Regeln räcker som den är i dag. Den behövs inte längre om brevlådorna räknas ur mötets hemlighet. | Ganska säker |

### Frågorna 62–66 (tillagda på `main` efter granskningen)

| Nr | Svar | Hur säker |
| --- | --- | --- |
| 62 | Ja, välj en gemensam nyckel. Mötet behöver ingen bestämd ordning och inget mer behöver skickas: kontrollkoden över hela koden (0028) stämmer bara om båda telefonerna har samma två koder. Se svaret på fråga 41 och följdfrågan 67. | Ganska säker. Flödet vid QR måste provas på två telefoner |
| 63 | Ja, mot den som inte såg mötet räcker det yttre låset som bevis för avsändaren, på två villkor: nyckeln är gemensam (fråga 62), och paket utan yttre lås kastas när kontakten har två lås. Med en nyckel per riktning kan den som fotograferade en kod skapa yttre paket åt det hållet. Svaret på fråga 58 ändras inte: hashen av hemligheten ska ingå i kontrollkoden. | Ganska säker |
| 64 | Utöver det yttre låset, inte i stället för. Det yttre låset gömmer Olms offentliga nycklar och är oberoende av biblioteket. Rotnyckeln ger något annat: gamla nycklar raderas steg för steg, så forward secrecy håller också mot en knäckt kurva. Det ändrar svaret på fråga 45 till det bättre. Hur rotnyckeln och kedjenyckeln räknas fram måste en människa bestämma. | Ganska säker om idén, osäker om genomförandet |
| 65 | Rättningen i biblioteket räcker. Provet matade in sju kända nycklar av låg ordning som engångsnyckel och som identitetsnyckel, och alla fjorton nekades. Också varje ratchet-steg nekar (`src/olm/session/root_key.rs:57`). En utbytt engångsnyckel som inte är av låg ordning gör bara att det första meddelandet inte går att öppna. Inget mer behövs före (P2). | Säker, kört |
| 66 | Valvet räcker. Se "Samma pickle-nyckel och startvärde" ovan. | Säker |

## Framåt: AI och kvantdatorer

SHA:s starkaste skydd mot både AI och kvantdatorer är det som redan är beslutat: en slumpad hemlighet på 256 bitar som byts öga mot öga. Den har ingen matematisk struktur att angripa. Resten av avsnittet handlar om att låta mer av appen vila på den.

### Fyra hot, och vad de träffar

| Hot | Träffar | Träffar inte |
| --- | --- | --- |
| Inspelad trafik och en kvantdator senare | Curve25519 i Olm, TLS och adresseringsnyckeln | AES-256, SHA-256, HKDF och mötets hemlighet |
| En ny klassisk attack mot 256-bitars kurvor, kanske funnen med AI | Samma som ovan, men redan nu. Dessutom äkthet: falska TLS-certifikat med P-256 | Samma som ovan. RSA-4096 för APK:n är inte utpekat |
| AI som hittar fel i kod och protokoll snabbare än förr | All kod: appen, vodozemac, Flutter, Android | Inget är undantaget. Skyddet är färre delar, snabba uppdateringar och granskning |
| AI som lurar människor (falska röster, falska sidor) | Den som hämtar appen från fel ställe | Mötet öga mot öga, som inte går att förfalska på distans |

NSA uppmanade 1 december 2026 till omedelbar övergång och pekar ut elliptiska kurvor under P-384. Myndigheten har inte sagt vad som upptäckts. Att P-256 och Curve25519 är knäckta är en tolkning, inte bekräftat. En sak är värd att säga rakt ut: AI kan också hitta attacker mot de nya kvantsäkra algoritmerna, som är yngre än kurvorna. Därför är ägarens beslut att bara lita på symmetriska nycklar för innehållet klokt, och det har blivit klokare sedan december.

### Åtgärder i prioritetsordning

| Nr | Åtgärd | Vad den ger | Kräver | Hur säker |
| --- | --- | --- | --- | --- |
| 1 | Bygg två lås (F33) med ändringarna i avsnittet ovan | Innehållet tål en knäckt kurva. Olms offentliga nycklar göms för servern | Mänsklig granskning (G6). Inget nytt beroende | Säker |
| 2 | Byt hemlighet vid varje nytt möte och radera den gamla | En enkel form av forward secrecy för det yttre låset | Ingår i F33 | Säker |
| 3 | Blanda in mötets hemlighet i Olms rotnyckel | Olms egen ratchet får en start som inte beror på kurvan. Gamla nycklar raderas steg för steg, så forward secrecy håller även mot en knäckt kurva, utan en egen ratchet | vodozemac har funktionerna sedan 0.11.0 och 0.12.0 (`Session::from_root_key_material` och `from_root_key_material_inbound`), men bara bakom flaggan `low-level-api` och inte i Dart-paketet 0.10.0. Kräver ändrat paket, ägarens beslut och en mänsklig expert | Ganska säker om idén, osäker om genomförandet |
| 4 | Följ PQXDH i Olm | Ett kvantsäkert inre lås också för kontakter utan mötesnyckel (äldre och introducerade), och läkning efter en stulen nyckel | Matrix arbetar på det (matrix-spec 2492, öppnat 4 december 2026, utan datum). Kommer som en vanlig uppdatering. Kräver att ägaren tar upp beslutet från 2026-12-07 igen (0027) | Ganska säker |
| 5 | ML-KEM-768 över NFC | Stänger avlyssningsrisken vid NFC: den som lyssnar får ingen hemlighet. Nyckeln (1 184 byte) och svaret (1 088 byte) ryms över NFC men inte i en QR-kod | Ett nytt beroende, och att ägaren ändrar beslutet från 2026-12-07 för just NFC. Bara värt det om NFC ska vara lika säkert som kameran | Osäker |
| 6 | TLS mot relayn: hybrid X25519MLKEM768, P-384 som reserv, bara TLS 1.3, certifikat med P-384 eller RSA 3072 | Skyddar brevlåde-ID, tider och storlekar på vägen | Rader i driftanvisningen vid G2. Appen väntar på Dart | Ganska säker |
| 7 | HKDF-SHA512 i det nya lagret | Följer NSA:s lista (SHA-384 eller SHA-512). Ingen känd svaghet i SHA-256 motiverar det | Finns redan i paketet `cryptography`. Valfritt | Osäker om nyttan |
| 8 | Kvantsäker signering av APK:n när Android stöder det | Äkthet mot en framtida kvantdator | Planen står i `docs/release.md` | Ganska säker |
| 9 | Håll kryptot utbytbart | Varje paket och varje etikett har redan en version. Lägg till ett test som visar att en äldre version nekas när en nyare är bunden | Litet | Säker |
| 10 | Använd AI som försvarare | En AI-granskning som den här på varje ändring i `lib/crypto/`, fuzzning av allt som läser data utifrån (QR-koden, paketen, NFC-ramarna), och snabb uppdatering när RustSec varnar | Tid, inga nya beroenden i appen | Ganska säker |

### Om ML-KEM och hybrider

Ett hybridutbyte (klassisk kurva plus ML-KEM) är rätt verktyg där två parter inte har kunnat mötas. SHA:s kontakter har mötts, och en hemlighet som byts vid mötet är starkare än varje nyckelutbyte: den kan inte knäckas av ny matematik. ML-KEM ger därför nytta på tre ställen, och bara där: i TLS (åtgärd 6), för kontakter utan mötesnyckel (åtgärd 4) och mot avlyssning av NFC (åtgärd 5). Bygg inget av det själv. Ta det från TLS-biblioteket och från vodozemac när det kommer.

### Vad som fortfarande kräver en människa

Sammansättningen i F33, formatet för commitment vid NFC och åtgärd 3 är nya sammansättningar av granskade delar. En AI-granskning kan ha missat något som en erfaren kryptograf ser. Grinden G6 bör stå kvar.

## Nya frågor till den mänskliga kryptoexperten

De här frågorna ersätter inte listan i `fragor.md`. De är det jag helst vill att en människa bekräftar, i den här ordningen.

1. Är en gemensam nyckel ur båda hemligheterna, bunden till en hash av båda koderna, rätt byggd? Och håller antagandet att en godkänd kontrollkod betyder att båda telefonerna har samma två koder?
2. Är det rätt att ta bort adresseringsnyckeln och räkna brevlådorna ur mötets hemlighet? Vad ska introducerade kontakter använda i stället?
3. Vilket exakt format ska commitment vid NFC ha, och kan kontrollkoden då kortas?
4. Kan mötets hemlighet blandas in i Olms rotnyckel med vodozemacs lågnivåfunktioner, och hur ska rotnyckeln och kedjenyckeln räknas fram?
5. Räcker det att det yttre låset bevisar avsändaren om kurvan inte håller, när paket utan yttre lås kastas?
6. Är mötesnyckeln genom en vän (fråga 56) säker med de tre villkoren?
7. Ska nyckeln i Keystore kräva ny upplåsning (fråga 60), och med vilken tidsgräns?

## Kontrollerat utan anmärkning

- **AES-GCM:** anroparen kan inte välja nonce, den slumpas alltid (`lib/crypto/src/aes_gcm.dart:23-35`). Läst.
- **Valvet:** AES-256-GCM med en nyckel som skapas i Keystore (StrongBox, annars TEE), slumpad IV från Keystore, postens namn som associerad data, krav på upplåst telefon, skrivning med tillfällig fil och fsync, och nyckeln raderas först vid återställning (`KeystoreVault.kt`). Läst.
- **Spara före sändning**, och varje försök utgår från det sparade läget (`sha_olm_service.dart:348-378`, `:796-859`). Läst, och täckt av repots tester (kört).
- **Första meddelanden** provas mot sparade sessioner och sedan mot en ny, kontrollerad mot kontaktens identitetsnyckel (`:822-859`). Läst.
- **Bibliotekets feltexter** sparas eller visas aldrig (`:807-813`, `:1620-1627`). Läst.
- **Adresseringsnyckeln** kontrolleras mot nycklar av låg ordning (`key_agreement.dart:83-86`, `met_contact.dart:69-71`). Läst.
- **Slumpen för långlivade nycklar** blandas ur två källor med HKDF (`entropy.dart:44-77`). Läst.
- **QR-koden** läses med kontroll av längd och version (`contact_code.dart:57-85`). Läst.
- **Kontrollkoden** är 20 siffror ur SHA-256, ungefär 66 bitar, med försumbar snedfördelning (`sha_olm_service.dart:1645-1657`). Läst.
- **Beroendena:** `flutter_vodozemac` 0.10.0 bygger vodozemac 0.11.2, som har novembers säkerhetsrättningar. Läst i `Cargo.lock`.
- **Relayn** har ingen egen kryptografi, bara `crypto/rand` för ett instans-ID (`relay/relay.go:73`). Läst ytligt.

## Källor

Öppnade 2026-12-18:

- [Filippo Valsorda om NSA:s råd](https://words.filippo.io/nsa-advisory/)
- [PQC Security: The NSA’s December 2026 Post-Quantum Advisory](https://pqc-security.org/articles/nsa-december-2026-post-quantum-advisory-elliptic-curves)
- [Matrix: analysis of reported issues in vodozemac](https://matrix.org/blog/2026/02/analysis-of-reported-issues-in-vodozemac/)
- [matrix-spec 2492: Quantum-resistant key agreement in Olm](https://github.com/matrix-org/matrix-spec/issues/2492)
- [vodozemac, källkod och ändringslogg](https://github.com/matrix-org/vodozemac) (taggarna 0.11.2 och 0.12.0)
- [SHA: förbättringsförslag för krypteringen efter NSA-varningen](https://claude.ai/artifact/Upqf9qJ5R1EN2tZ1UFbSx6) (ligger i ägarens projekt och kan troligen bara öppnas av ägaren)

Ur minnet, inte öppnade i dag: NIST SP 800-38D (gränsen för slumpade nonces), RFC 5869 (HKDF), RFC 6189 (ZRTP), Vaudenays artikel om korta kontrollsträngar från 2005, Grovers algoritm, storlekarna för ML-KEM-768 (FIPS 203) och NSA:s lista CNSA 2.0. NSA:s eget dokument är inte läst direkt, bara genom återgivningarna ovan.
