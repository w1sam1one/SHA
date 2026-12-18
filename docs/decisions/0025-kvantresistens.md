# 0025 – Skydd mot framtida kvantdatorer (G23)

Status: **Accepted by owner, 2026-12-03.** Del 1 skulle byggas först när
kryptoexperten hade godkänt den och [0027](0027-tva-las.md) (G6). Sedan
2026-12-18 byggs den före G6, se nedan.

**Ändrat 2026-12-07 ([0027](0027-tva-las.md), G25):** del 1 är inte
längre ett extra lager utan **SHA:s huvudlås**, för alla kontakter som har
mötts. Ägaren 2026-12-07: "SHA:s meddelanden ska aldrig vara beroende av
asymmetrisk kryptering för sin sekretess. Jag väljer A: två lås. Nyckeln
från mötet är huvudlåset, och Olm ligger kvar innanför." Förslaget i del 1
(hemligheten, nyckeln per riktning, paket version 4, `shaid:3`, K1) är
oförändrat. Det som står nedan om "ett extra lager" ska läsas så. Hur
appen visar kontakter utan två lås (K1) står i 0027.

**Ändrat 2026-12-07 kväll (0027):** skyddet mot kvantdatorer vilar bara på
symmetriska nycklar från mötet. ML-KEM (fråga 47, "Varför inte något
annat") planeras inte, varken i stället eller som ett tredje lås. Del 2
(hybrid-TLS) är oförändrad.

**Ändrat 2026-12-18 (ägarens beslut, "bygg nu"):** del 1 byggs i den
interna prototypen före G6, med tre ändringar ur AI-granskningen. Hur den
byggs står i [0029](0029-motets-nyckel-som-den-byggs.md), som gäller där
den och del 1 nedan säger olika (nyckeln, brevlådorna, QR-koden och när
låset läggs).

**Ändrat 2026-12-18 (efter NSA:s varning):** se avsnittet "Efter NSA:s
varning (2026-12-18)" sist. Kort: hotet är inte längre bara "en kvantdator
senare" utan också en möjlig ny klassisk attack mot 256-bitars kurvor
(inte bekräftad), appen
erbjuder X25519MLKEM768 sedan Flutter 3.47.9 (T0 är uppfylld), och relayns
reserv och certifikat blir P-384. Del 1 ändras inte av NSA-avsnittet (men av 0029, ovan) och är ännu inte
byggd.

Skrivet 2026-12-03, efter ägarens beslut samma dag. Följer upp den öppna
frågan i [0003](0003-protocol-library.md) ("Öppen fråga för kryptoexpert")
och punkt 9 i listan sist i [0004](0004-olm-integration-design.md). Ingen
kod, inga tester och inga beroenden ändras i den här PR:en.

## Beslut

Beslutat av ägaren 2026-12-03, i projektets chatt:

> Ja till 0026, ja till 0025 och ja till 0024, med alla rekommendationer.

Det betyder, punkt för punkt under "Ägaren beslutar" längst ned:

1. **(2):** ja. Förslaget med hemlighet per visning, nyckel per riktning
   och paket version 4 går till kryptoexperten. Inget av det byggs före
   hens svar (F33).
2. **Befintliga kontakter:** (K1), de behålls utan lagret och uppgraderas
   vid nästa möte.
3. **QR-koden:** `shaid:3` med 179 tecken, om den går att läsa på två
   telefoner.
4. **Debug-bygget:** "Kopiera koden" lämnar hemligheten utanför.
5. **(7) servern:** Debian 13 och raden i nginx. Inskrivet i
   `relay/DRIFT.md` och `relay/README.md` 2026-12-03 (F32).
6. **(7) appen:** (T0), vänta på Dart, med ett test i CI som märker när
   Darts klient börjar erbjuda X25519MLKEM768 (F32).

Resten av dokumentet är underlaget som beslutet bygger på. Därifrån är
bara status och det här avsnittet ändrade, och 2026-12-07 (0027) raden om
texten under (K1) och ägarens val för NFC under "NFC".

**Kort:**

- **(2) En hemlighet från mötet.** Varje gång QR-koden visas får den 32 nya
  slumpbyte. Paketen får ett lager till, utanför Olm, med en nyckel som
  kommer från hemligheten. Hemligheten går aldrig över nätet, så den som
  spelar in trafiken i dag kan inte öppna den med en kvantdator senare,
  utan att också ha sett QR-koden. Det är en ny sammansättning av granskade
  delar och **kräver kryptoexperten (G6)**. Inget av det byggs förrän hen
  har godkänt den (ägarens beslut).
- **(7) Hybrid-TLS (X25519MLKEM768) mellan appen och relayn.** Servern
  klarar det gratis om den kör Debian 13 (OpenSSL 3.5). Appen klarar det
  inte i dag: Darts egen TLS erbjuder bara X25519, P-256 och P-384
  (provat i den här sessionen, se "Fakta"). Det går bara med en annan
  HTTP-klient i appen, alltså ett nytt beroende, eller genom att vänta på
  Dart. Ingen ny kryptografi i appen.

## Ägarens beslut (2026-12-03)

> 1. Kvantresistens: jag väljer (2) en hemlighet från mötet som extra
>    lager, och (7) hybrid-TLS (X25519MLKEM768) mellan appen och relayn.
>    Skriv underlaget ("Proposed – owner decides") för båda. Bygg inget av
>    (2) förrän kryptoexperten godkänt. Ta med:
>    - En ny hemlighet för varje möte. QR-koden görs om varje gång den
>      visas, så att den som mött båda parter inte kan räkna fram nyckeln.
>    - Nytt QR-format och vad som händer med befintliga kontakter.
>    - För (7): vad Dart-klienten stöder och vad servern behöver vid G2
>      (OpenSSL 3.5 eller senare).

Ägaren skrev samma dag om NFC vid mötet (punkt 3 i samma meddelande): "Ta
med risken för avlyssning och reläattacker, och hur det påverkar
hemligheten i (1)." NFC har ett eget underlag (0026, skrivs i en annan
tråd). Hur NFC påverkar hemligheten står under "NFC" nedan.

## Problemet

- **Olm har ingen del som tål kvantdatorer.** Olm bygger på Curve25519
  (0003, "Kända brister"). Den som spelar in trafiken i dag kan, med en
  tillräckligt stor kvantdator i framtiden, räkna fram nycklarna och läsa
  allt som spelades in. Det kallas "spara nu, avkryptera senare".
- **Vad en sådan angripare har:** allt som går mellan appen och relayn.
  Det är TLS runt brevlåde-ID och Olm-paket. TLS med bara X25519 faller
  också för en kvantdator, och då syns brevlåde-ID:n, tider, storlekar och
  Olm-paketen, med avsändarens identitetsnyckel i klartext i typ 0 (0004
  §4).
- **Två lager, två olika skydd:**
  - (7) skyddar vägen mellan telefonen och servern. Den som driver servern
    ser samma som i dag.
  - (2) skyddar innehållet hela vägen, också mot den som driver servern
    eller tar en kopia av serverns minne.

## Fakta

### Kört i den här sessionen (2026-12-03, molnmiljön, inte på en telefon)

- **Darts TLS-klient.** Dart SDK 3.13.5 (samma Dart som Flutter 3.47.7 i
  CI, enligt Flutters releaselista; arkivets SHA-256 kontrollerat) på Linux
  x64. `HttpClient` med en `SecurityContext` mot en liten Go-server som
  skriver ut klientens hälsning:
  - klienten erbjöd grupperna **X25519, P-256 och P-384**, inte
    X25519MLKEM768;
  - handskakningen blev TLS 1.3;
  - ett andra prov, mot en server som bara godtar X25519MLKEM768, hängde
    och avbröts. Det räknas inte som bevis; listan ovan är beviset.
- **Inget val i Dart.** `SecurityContext` i Dart 3.13.5 har ingen metod för
  att välja grupper (`dart-sdk/lib/io/security_context.dart`, lästa
  metoder: certifikat, nycklar, CA:er och ALPN). Appen kan alltså inte slå
  på X25519MLKEM768 i `dart:io`, ens om BoringSSL under har stödet.
- **Det testprogram som användes** ligger inte i repot. Det var en Go-server
  med `GetConfigForClient`, som skrev ut `ClientHelloInfo.SupportedCurves`,
  och fyra rader Dart.

### Läst i repot (2026-12-03, `main` efter #142)

- **QR-koden** är `shaid:2:<base64url av 96 byte>`, 136 tecken:
  Olm-identitetsnyckeln, en ny engångsnyckel och adresseringsnyckeln, 32
  byte var. Största längd är 160 tecken
  (`lib/features/qr/contact_code.dart:30-44`). Koden visas med
  felkorrigering H (`lib/features/qr/my_qr_screen.dart:195`).
- **En ny engångsnyckel per visning**, och kontot sparas innan koden visas
  (0004 §1, §8). En visad engångsnyckel sparas tills den används eller
  städas (0004 §8).
- **Mötet:** B skannar A, lägger till A, sedan skannar A B
  (`docs/testprotokoll.md`, 3.1–3.4). Ofta visar den ena sin kod innan den
  har skannat den andra (0004 §8).
- **En kontakt som redan finns** och skannas igen ger "redan kontakt", eller
  en varning om adresseringsnyckeln är en annan
  (`lib/features/qr/scan_screen.dart:69-92`).
- **Paketet** är version 3: version (1) ‖ brevlåde-ID (16) ‖ Olm-typ (1) ‖
  Olm-meddelande (0004 §5). Huvudet är inte bundet till innehållet (0004
  §5, OGRANSKAT).
- **Granskade delar som redan finns:** `cryptography` 2.9.0
  (`pubspec.yaml:47`) med HKDF-SHA256 (`lib/crypto/src/key_agreement.dart:93`)
  och AES-256-GCM (`lib/crypto/src/aes_gcm.dart`), testade i det gamla
  formatet 2.
- **Relayn** ligger bakom nginx, som sköter TLS (`relay/DRIFT.md`, avsnitt
  3). DRIFT.md gäller i dag "Debian 13 eller Ubuntu 24.04".
- **Kostnaden för X25519MLKEM768 i relayn** är redan mätt i Go: cirka 2 300
  byte mer per ny anslutning, och 1–30 % mer CPU (`relay/DRIFT.md`, avsnitt
  8). Appen gör en ny anslutning för varje hämtning (0004 §9 (b)).

### Läst på nätet (2026-12-03)

- **nginx:** X25519MLKEM768 kräver att nginx är byggt mot OpenSSL 3.5 eller
  senare. Exempel i nginx blogg: nginx byggt mot "OpenSSL 3.5.1" på Debian
  13. Föreslagen rad:
  `ssl_ecdh_curve X25519MLKEM768:X25519:prime256v1;`. På OpenSSL 3.0 får
  raden `nginx -t` att misslyckas. Prova med
  `openssl s_client -groups X25519MLKEM768 -tls1_3 -connect …`, som ska
  skriva "Negotiated TLS1.3 group: X25519MLKEM768"
  (blog.nginx.org/blog/pqc-nginx, 2025-12-03).
- **OpenSSL i systemen** (getpagespeed.com, uppdaterad 2026-11-01):
  Debian 13 3.5.x, Debian 12 3.0.x, **Ubuntu 24.04 3.0.13**. Ubuntu 24.04
  räcker alltså inte.
- **Android:** Chrome och WebView har X25519MLKEM768 som standard sedan
  Chrome 131. Det fanns i mars 2026 inget offentligt besked om att
  Androids egen TLS (Conscrypt) gör det för alla appar
  (android.gadgethacks.com, 2026-03-25, en andrahandskälla).
- **Conscrypt 2.6.0** (biblioteket som en app kan ta med själv) "supports
  X25519MLKEM768 and MLKEM1024" (Conscrypts releasetext, citerad i
  github.com/nextcloud/android/pull/17334). Om det är påslaget från början
  står inte där.
- **Standarden:** RFC 10024 (augusti 2026) beskriver hybrider för TLS 1.3.
  Inte läst i detalj.

### Ej verifierat

- Att `dart:io` på Android erbjuder samma grupper som på Linux. Dart tar
  med sin egen BoringSSL och använder inte Androids TLS, så det borde vara
  samma, men det är inte provat på en telefon.
- Att Debians eget nginx-paket i Debian 13 är byggt mot systemets OpenSSL
  3.5 och erbjuder X25519MLKEM768 utan raden ovan. Källorna säger inte det
  rakt ut. Provas på servern vid G2.
- Om Cronet (Chromes nätdel som bibliotek) eller OkHttp med Conscrypt 2.6
  har X25519MLKEM768 påslaget från början, och om de går att använda genom
  Orbot.
- Tor: om Tors egen kryptering mellan noderna tål kvantdatorer. Den gäller
  bara för den som använder Orbot (0019).

---

# Del 1: (2) en hemlighet från mötet

**Kräver granskning av kryptoexpert.** Allt i den här delen är ett förslag
till kryptoexperten. Det är en ny sammansättning av granskade delar
(HKDF-SHA256 och AES-256-GCM), inte nya primitiver, men sammansättningen
är egen och får inte byggas innan hen har godkänt den. Förslaget följer
0003: "ett yttre AEAD-lager ovanpå Olm".

## Vad lagret ska klara

1. **Inspelning nu, kvantdator senare.** Den som bara har spelat in
   trafiken ska inte kunna läsa något, ens om Olm och TLS faller.
2. **En ny hemlighet vid varje visning** (ägarens krav). Den som har mött
   A och B var för sig har sett andra hemligheter än de A och B visade för
   varandra, och kan inte räkna fram deras nyckel.
3. **Inget går över nätet.** Hemligheten finns bara i QR-koden och i de två
   telefonernas valv.
4. **Olm ändras inte.** Lagret ligger utanför Olm, så Olms skydd finns kvar
   precis som i dag. Faller det yttre lagret är man tillbaka i dagens läge,
   inte sämre.
5. **Ingen egen ratchet och ingen ny primitiv** (`CLAUDE.md`, "Aldrig").

## Vad lagret inte klarar

- **Den som såg QR-koden.** Den som fotograferar eller avlyssnar mötet
  (eller NFC-bytet, se nedan) får hemligheten. Då skyddar lagret inte mot
  den personen, och Olm är det enda skyddet, som i dag.
- **En stulen eller hackad telefon.** Hemligheten sparas i valvet så
  länge kontakten finns. Den som får ut valvet och har spelat in
  trafiken kan öppna det yttre lagret för alla meddelanden, också gamla.
  Olm har forward secrecy, men inte mot en kvantdator: med en kvantdator
  och inspelad trafik faller Olm ändå. Lagret ger alltså ingen forward
  secrecy. Att byta nyckeln steg för steg vore en egen ratchet och ingår
  inte (fråga 45).
- **Den som driver servern** ser brevlåde-ID, tider och storlekar som i
  dag. En sak blir bättre: Olm-typen och avsändarens identitetsnyckel i de
  första meddelandena (typ 0, 0004 §4) hamnar under det yttre lagret, så
  servern ser dem inte längre direkt, bara på storleken. Utan hemligheten
  gäller det inte, så det är inte ett löfte för kontakter utan lagret.
- **Två som skannar samma visning.** Skannar både B och Eva samma visade
  kod, får båda samma `s_A`, och Eva kan öppna det yttre lagret i
  riktningen B → A. "En ny hemlighet per visning" skyddar bara om varje
  visning skannas av en person. Att koden bara syns medan man håller in
  (ägarens punkt 2, egen tråd) hjälper.

## Förslaget

### Hemligheten

- När QR-koden visas skapar appen 32 slumpbyte med samma slumpkälla som i
  dag (`lib/crypto/src/entropy.dart`), en ny för varje visning.
- Hemligheten sparas i valvet **tillsammans med engångsnyckeln** som visas
  i samma kod, och innan koden visas. Den lever lika länge som
  engångsnyckeln och städas med den (0004 §8).
- Den som skannar sparar den andras hemlighet hos kontakten.

### Nyckeln, per riktning

Mötet är inte i en bestämd ordning: ofta visar A sin kod innan A har
skannat B, och appen gör en ny kod varje gång den visas. A vet därför inte
vilken av sina egna koder B skannade. En gemensam nyckel av båda
hemligheterna går då inte att räkna fram förrän A har hört av B.

Förslaget är därför **en nyckel per riktning, från mottagarens
hemlighet:**

```
s_B = hemligheten i B:s kod, som A skannade
nyckel A → B = HKDF-SHA256(
    ikm  = s_B,
    salt = (tom),
    info = "SHA/v4/outer" ‖ A:s Olm-identitetsnyckel ‖ B:s Olm-identitetsnyckel,
    längd = 32)
```

- **A skickar till B** med en nyckel från `s_B`. A har skannat B:s kod och
  vet alltså `s_B`.
- **B tar emot** och vet inte säkert vilken av sina visade koder A
  skannade. B provar sina sparade, ännu obundna hemligheter, en i taget.
  Den som fungerar binds till kontakten A, och resten ligger kvar för
  andra möten. Det blir högst lika många försök som sparade, obundna
  hemligheter. Vid vanlig användning är det några få, men taket är detsamma
  som för engångsnycklarna: upp till 5 000, städade efter 30 dagar (0004
  §8). Förslaget är ett eget, lägre tak, till exempel de 20 senaste
  visningarna, så att ett paket som inte går att öppna inte kostar tusentals
  försök (fråga 46).
- **Den som mött båda** (ägarens krav): Eva som träffade A förra veckan
  såg en annan `s_A` än den B såg. Hon kan inte räkna fram nyckeln mellan
  A och B. ✓
- **Den som fotograferade bara den ena koden** kan öppna det yttre lagret
  i en riktning, men inte i den andra.

**Alternativet, en gemensam nyckel av båda hemligheterna,** skulle kräva
att den som fotograferar ser båda koderna. Men då måste appen veta vilken
av sina egna koder den andra skannade innan den kan skicka något, och det
kräver att mötet sker i en bestämd ordning eller att något mer skickas.
Fråga 41 till kryptoexperten.

### Paketet, version 4

| Fält | Byte | Innehåll |
| --- | --- | --- |
| version | 1 | `4` |
| brevlåde-ID | 16 | som i dag (0004 §3) |
| nonce | 12 | slump, ny för varje paket |
| ciffertext | resten | AES-256-GCM av hela innehållet i version 3 efter brevlåde-ID:t, alltså Olm-typ (1) ‖ Olm-meddelande |
| tagg | 16 | AES-GCM |

- **Associerad data:** version ‖ brevlåde-ID. Då är huvudet bundet till
  innehållet, vilket det inte är i dag (0004 §5). Det svarar delvis på
  fråga 5 i 0004 (fråga 43 nedan).
- **Olm-typen** flyttas in under det yttre lagret. Servern ser den då
  inte direkt, men den syns fortfarande på storleken (0004 §4).
- **28 byte mer per paket** (12 nonce + 16 tagg). Utfyllnaden i 0004 §4
  sker inuti Olm som i dag, så alla paket växer lika mycket. **Relayns
  tak måste höjas:** i dag är det 65 712 byte, precis det största paketet
  i version 3 (`relay/limits.go`, 0004 §5). Version 4 blir som störst
  65 740 byte. `maxPacketSize` i relayn, `client_max_body_size` och
  `client_body_buffer_size` i nginx (`relay/README.md`) och relayns test
  för gränsen (65 740 tas emot, 65 741 avvisas) ändras i samma PR som
  version 4.
- **Slumpad nonce på 12 byte** med samma nyckel: AES-GCM tål ungefär 2³²
  meddelanden per nyckel med slumpade nonces. En kontakt skickar långt
  färre. Fråga 44.
- **Nyckeln räknas fram när den behövs** och raderas ur minnet efteråt,
  som de andra nycklarna (`lib/crypto/src/wipe.dart`). Bara hemligheten
  sparas.

### Var det byggs

- Allt i `lib/crypto/`, bakom `CryptoService` (`CLAUDE.md`, "Så arbetar
  Claude"). Bara de delar som redan finns: `Hkdf` och `AesGcm.with256bits`
  ur `cryptography` 2.9.0. Inget nytt beroende.
- Koden märks `OGRANSKAT (0029)` (ändrat 2026-12-18, förut 0025) och
  står under "Före första utdelning" i `docs/ROADMAP.md`.

## Nytt QR-format: `shaid:3`

| | `shaid:2` i dag | `shaid:3` |
| --- | --- | --- |
| Olm-identitetsnyckel | 32 | 32 |
| Ny engångsnyckel | 32 | 32 |
| Adresseringsnyckel | 32 | 32 |
| Mötets hemlighet | – | **32, ny vid varje visning** |
| Sammanlagt | 96 byte | 128 byte |
| Som text | 8 + 128 = 136 tecken | 8 + 171 = **179 tecken** |

- **Gränsen** på 160 tecken i `contact_code.dart` höjs till 200.
- **QR-kodens storlek** (räknat ur standardens tabell för felkorrigering H
  och byte-läge, inte provat): från version 11 (61 × 61 rutor) till
  version 14 (73 × 73). Koden blir tätare men ska fortfarande gå att läsa
  på en vanlig skärm. Provas på två telefoner innan formatet bestäms
  (fråga 3 till ägaren).
- **Lägre felkorrigering (Q)** skulle ge en mindre kod, men ändrar hur
  tålig den är. Inte föreslaget nu.
- **Ingen kontrollsumma** i koden, som i dag (0004 §1 (a)). En felläst
  hemlighet märks först när det första meddelandet inte går att öppna.
  Fråga 42.
- **Kontrollkoden (20 siffror) ändras inte.** Den räknas som i dag på de
  två Olm-identitetsnycklarna. Hemligheten får inte synas på skärmen och
  kan därför inte ingå direkt. Fråga 42.
- **Hemligheten är det enda hemliga i koden.** I dag innehåller koden
  bara offentliga nycklar ("inget hemligt", 0004 §1, och meningen om den
  offentliga nyckeln i butikstexterna och integritetspolicyn, godkänd
  2026-11-30). Med `shaid:3` blir det fel. Tre följder:
  - **"Kopiera koden"** och **"Ange kod manuellt"** i debug-bygget
    (testprotokollet 3.6) lägger hemligheten i urklipp. Förslag: debug-
    bygget visar `shaid:3` utan hemligheten när den kopieras, och en sådan
    kontakt får inget yttre lager.
  - **Butikstexterna och integritetspolicyn** säger att QR-koden bara har
    en offentlig nyckel (`docs/butikstexter.md`, `docs/integritetspolicy.md`).
    Den meningen ändras, liksom det om vad servern ser i typ 0 (se "Vad
    lagret inte klarar").
  - **Texterna** om QR-koden ses över (texter i appen, butikstexter och
    integritetspolicy) när det byggs. Ägaren läser dem i efterhand
    (`CLAUDE.md`, beslut 5).
- **Skärmdumpar:** appen stänger redan av skärmdumpar, skärminspelning och
  miniatyren bland senaste appar (`FLAG_SECURE`,
  `android/app/src/main/kotlin/se/sha/sha/MainActivity.kt:22-27`). En
  kamera som fotograferar skärmen stoppas inte av det. Att koden bara syns
  medan man håller in (ägarens punkt 2, egen tråd) minskar den risken.

## Befintliga kontakter

I dag är det bara ägaren som har appen, med kontakter i formatet
`shaid:2`. De måste fortsätta fungera.

- **(K1) Behåll dem utan lagret, och uppgradera vid nästa möte**
  (rekommenderas).
  - De fortsätter att skicka och ta emot version 3, som i dag.
  - Under kontakten står en kort rad. Texten föreslås i 0027
    ("Befintliga kontakter"); ägaren valde 2026-12-07 "Saknar
    mötesnyckel. Skanna varandras QR-koder nästa gång ni ses."
  - Skannar man en befintlig kontakts `shaid:3`-kod, och Olm- och
    adresseringsnyckeln är samma som förut, sparar appen hemligheten och
    skickar från då bara version 4. I dag ger det "redan kontakt"
    (`scan_screen.dart:92`), så den delen ändras.
  - **Ingen nedgradering:** varje kontakt har två hemligheter, den
    andras (som man skickar med) och den egna (som man tar emot med). Den
    egna binds till kontakten först när ett paket i version 4 från den
    har gått att öppna. Från då godtar appen bara version 4 från den
    kontakten och kastar version 3. Innan dess tas version 3 emot som i
    dag, annars försvinner meddelanden från den som ännu inte har skannat
    den nya koden.
  - En angripare på nätet kan inte göra om ett paket i version 4 till
    version 3 utan nyckeln. Regeln skyddar mest mot att en kontakt, eller
    en äldre app, fortsätter att skicka utan lagret.
- **(K2) Ta bort dem,** och be båda mötas igen.
  - Enklast i koden, men alla gamla chattar försvinner.
- **(K3) Skicka en ny hemlighet inuti Olm.** Rekommenderas inte: den som
  har spelat in trafiken kan med en kvantdator läsa hemligheten när Olm
  faller, och då ger lagret inget skydd.

**Gamla koder:** när `shaid:3` är byggt läser appen bara `shaid:3`, och en
`shaid:2`-kod ger samma text som `shaid:1` i dag: "Koden kommer från en
äldre version av SHA. Be den andra uppdatera appen." Det går, eftersom
appen inte är utdelad.

## Varför inte något annat

- **Blanda hemligheten in i Olm.** vodozemacs Dart-API tar ingen extra
  hemlighet (0004 §3, "Olm ger ingen gemensam hemlighet som appen kan
  läsa"). Det skulle kräva ett ändrat bibliotek.
- **ML-KEM i QR-koden** (en kvantsäker offentlig nyckel i stället för en
  hemlighet). Den som fotograferar koden skulle då inte få något hemligt.
  Men en ML-KEM-768-nyckel är 1 184 byte, alltså cirka 1 600 tecken. Det
  ryms inte i någon QR-kod med felkorrigering H (största, version 40, tar
  1 273 byte), och det finns inget granskat ML-KEM i appen i dag (`cryptography`
  2.9.0 har det inte, ej kontrollerat i detalj). Det vore ett nytt
  beroende och ett nytt protokoll. Nämns som fråga 47.
- **Ett annat protokoll än Olm** med kvantsäker nyckelutväxling (till
  exempel PQXDH eller ML-KEM i en ny ratchet). Det finns inte i
  `flutter_vodozemac` och vore ett byte av protokoll, inte ett lager.

## NFC

NFC vid mötet har ett eget underlag,
[0026](0026-nfc-vid-motet.md), med ett avsnitt om hemligheten ("Hur det
påverkar hemligheten i 0025"). Kort:

- **NFC bär exakt samma text som QR-koden.** Med `shaid:3` innehåller den
  hemligheten.
- **Avlyssning.** NFC-trafik kan fångas längre bort än de få centimeter
  som behövs för att läsa: 20–90 cm uppmätt för kortets svar, och 1–6,5 m
  med egna antenner (0026, "Avlyssning", ej provat). Den som lyssnar får
  båda koderna, alltså båda riktningarnas hemlighet. Med QR måste den som
  vill ha hemligheten se skärmen; med NFC räcker en antenn i närheten,
  och ingen märker något. Mot den personen ger lagret inget skydd, och Olm
  är det enda skyddet, som i dag.
- **Reläattack.** Någon för NFC-trafiken vidare mellan två telefoner som
  inte står bredvid varandra. Hemligheten passerar då genom angriparen.
  Byts en Olm-nyckel märks det på kontrollkoden (20 siffror), om den
  jämförs. Byts bara hemligheten märks det inte på kontrollkoden:
  meddelandena kommer inte fram, eller angriparen kan öppna det yttre
  lagret men inte Olm.
- **Slutsatsen:** med NFC är hemligheten bara så hemlig som "ingen
  lyssnade inom några meter". Lagret skyddar fortfarande mot den som bara
  spelar in internettrafik, men mot den som var på plats skyddar det
  mindre än med QR.
- **Vad 0026 föreslår:** bygg NFC nu med det QR-koden bär i dag, där inget
  är hemligt. När 0025 är byggt väljs (a) NFC bär hemligheten, (b) NFC bär
  den aldrig, eller (c) kryptoexperten avgör om ML-KEM ska användas i
  stället. 0026 påpekar att ML-KEM ryms i ett NFC-byte, fast inte i en
  QR-kod (se "Varför inte något annat"). Fråga 48 nedan.
- **Ägaren valde (a) 2026-12-07 (0027):** hemligheten byts över NFC på
  samma sätt som i QR-koden när del 1 byggs. Risken ovan går till
  kryptoexperten (fråga 48 och 52).

## Frågor till kryptoexperten

Samma frågor står i `docs/granskning/fragor.md` (40–49).

40. **Lagret som helhet.** Är ett yttre AES-256-GCM-lager med en nyckel
    från en hemlighet som bara bytts vid mötet rätt sätt att skydda mot
    "spara nu, avkryptera senare", ovanpå Olm? Försämrar det något av det
    Olm ger?
41. **Per riktning eller gemensam.** Förslaget använder mottagarens
    hemlighet för varje riktning, så att mötet kan ske i valfri ordning.
    Är det godtagbart att den som fotograferade bara den ena koden kan
    öppna det yttre lagret i den riktningen? Är en gemensam nyckel av båda
    hemligheterna värd att mötet måste ske i en bestämd ordning?
42. **Kontrollkoden och fel hemlighet.** Kontrollkoden täcker inte
    hemligheten. Behövs en kontroll av att båda har samma hemlighet, till
    exempel några siffror ur en hash av den, eller räcker det att det
    första meddelandet inte går att öppna?
43. **HKDF och associerad data.** Är `info` = etikett ‖ båda
    Olm-identitetsnycklarna, med tomt salt, rätt? Ska
    adresseringsnycklarna också ingå? Räcker version ‖
    brevlåde-ID som associerad data, och löser det frågan om huvudet i
    0004 §5?
44. **Nonce.** Slumpad nonce på 12 byte med en statisk nyckel per
    riktning. Räcker det, eller ska nyckeln bytas efter ett visst antal
    meddelanden (och hur, utan en egen ratchet)?
45. **Forward secrecy.** Lagret har ingen. Är det godtagbart, eller ska
    hemligheten bytas, till exempel vid varje nytt möte eller efter en
    tid? Ett sätt att byta den steg för steg vore en egen ratchet och är
    inte föreslaget.
46. **Prova flera hemligheter.** Mottagaren provar sina obundna
    hemligheter i tur och ordning, högst ett tak (förslag: 20). AES-GCM
    binder inte nyckeln, så ett paket kan i teorin gå att öppna med flera
    nycklar. Är det ett problem här, där angriparen inte vet nycklarna,
    eller behövs en nyckelbindning? Är taket rimligt?
47. **ML-KEM i stället.** Är en ML-KEM-nyckel i QR-koden (eller utbytt
    vid mötet på annat sätt) värd den större koden och ett nytt bibliotek,
    eftersom den skyddar också mot den som fotograferar?
    *Stängd (ägaren 2026-12-07 kväll, 0027): skyddet mot kvantdatorer
    vilar bara på symmetriska nycklar från mötet, och inget ML-KEM
    planeras. Står kvar för historiken; kryptoexperten behöver inte svara.*
48. **NFC.** Med NFC (0026) kan hemligheten avlyssnas på några meters
    håll. Är lagret då fortfarande värt att ha för NFC-möten, och ska
    appen säga något om det?
49. **Lagringen.** Hemligheten ligger i samma valv som Olm-tillståndet
    (0005). Räcker det, eller ska den skyddas på annat sätt?

---

# Del 2: (7) hybrid-TLS mellan appen och relayn

**Ingen ny kryptografi i appen.** Hybrid-TLS är en standard
(X25519MLKEM768, RFC 10024) och görs helt av TLS-biblioteken. Det kräver
inte kryptoexperten, men ett nytt beroende i appen kräver ägarens beslut
(`CLAUDE.md`, "Aldrig").

## Vad det skyddar och inte

- **Skyddar:** den som spelar in trafiken mellan telefonen och servern
  kan inte senare, med en kvantdator, se brevlåde-ID, Olm-paket eller vilka
  anrop som gjordes. Utan (2) är det det enda skyddet för Olm-paketen mot
  den som bara spelar in nätet.
- **Skyddar inte:** den som driver servern eller tar en kopia av den. Den
  ser allt innanför TLS, som i dag.
- **Certifikatet** är fortfarande ECDSA eller RSA från Let's Encrypt. Det
  gör inget för inspelad trafik: certifikatet kontrolleras bara när
  anslutningen görs, och en kvantdator senare kan inte ändra en gammal
  anslutning.
- **Med Orbot** går TLS-anslutningen till relayn genom Tor (0019). Samma
  sak gäller där: hybrid-TLS hjälper bara om appens klient kan det.

## Servern vid G2

- **Debian 13**, inte Ubuntu 24.04. Debian 13 har OpenSSL 3.5, Ubuntu
  24.04 har 3.0.13, som inte kan X25519MLKEM768.
- **I nginx**, i blocket för relayn i `relay/README.md` (som DRIFT.md
  avsnitt 3 hänvisar till), en rad till:

  ```nginx
  ssl_ecdh_curve X25519MLKEM768:X25519;
  ```

  X25519 står kvar, så att appen fungerar som i dag. *Ändrat 2026-12-18:*
  raden är nu `ssl_ecdh_curve X25519MLKEM768:secp384r1;`, eftersom appen
  väljer X25519MLKEM768 sedan Flutter 3.47.9 (se sist). Blocket har i dag
  `ssl_protocols TLSv1.2 TLSv1.3;`. Att ta bort TLS 1.2 är ett eget val,
  utanför ägarens beställning, och föreslås inte här.
- **Prova på servern:**

  ```sh
  nginx -t
  openssl s_client -groups X25519MLKEM768 -tls1_3 -connect relay.example.se:443 </dev/null 2>&1 | grep -i group
  ```

  Den ska skriva X25519MLKEM768. Ej provat, eftersom servern inte finns än.
- **Kostnad:** cirka 2 300 byte mer per ny anslutning, och 1–30 % mer CPU
  i relayn (mätt i Go, DRIFT.md avsnitt 8). nginx är inte mätt. Bara de
  telefoner som erbjuder X25519MLKEM768 kostar mer.
- **Ingen ändring i relayn.** Det är bara nginx.

## Appen

Darts egen TLS kan inte (se "Fakta"). Alternativen:

- **(T0) Vänta på Dart** (rekommenderas nu).
  - Servern är redo från G2, och appen får det utan ändring den dag Dart
    erbjuder X25519MLKEM768.
  - Ett test i CI skriver vilka grupper appens klient erbjuder (en utökning
    av `relay/tlsprobe` och `test/chain/tls_resumption_test.dart`). Testet
    förväntar sig dagens tre grupper och faller den dag listan ändras, så
    att det märks vid en uppgradering av Flutter. Då uppdateras testet och
    det här underlaget.
  - Men inget skydd i appen förrän Dart har det, och det finns inget datum.
- **(T1) `cronet_http`** (Dart-teamets paket) med Cronet inbyggt i appen,
  inte från Google Play-tjänster.
  - Chromes nätdel. Chrome har X25519MLKEM768 som standard sedan version
    131, men om Cronet har det påslaget är **ej verifierat**.
  - Nya beroenden: `cronet_http`, `http` och Cronet-biblioteket. APK:n
    växer med flera MB per arkitektur (ej mätt). Licensen ska kontrolleras
    mot AGPL (0012).
  - Relay-klienten byggs om från `HttpClient` till `package:http`. Tor
    genom Orbot (`TorProxy`, F28) bygger på `HttpClient` och en egen
    tunnel; om Cronet kan gå genom Orbot är ej kontrollerat.
  - Att varje hämtning är en ny anslutning utan återupptagning (0004 §9
    (b)) måste gå att ställa in, ej kontrollerat.
- **(T2) `ok_http` med Conscrypt 2.6 eller senare** inbyggt.
  - Conscrypt 2.6 "supports" X25519MLKEM768. Om det är påslaget från
    början är ej verifierat.
  - Samma nackdelar som T1: nya beroenden, ombyggd klient, Orbot ej
    kontrollerat.
- **(T3) Androids egen TLS** genom Kotlin, utan nytt beroende.
  - Inget offentligt besked om att Androids egen TLS har X25519MLKEM768
    (mars 2026). Ger troligen inget i dag.

**Rekommendation:** gör serverns del vid G2 (gratis, ingen risk), och
(T0) i appen tills vidare, med testet som märker när Dart har stödet. Vill
ägaren ha skyddet i appen före Dart, är (T1) eller (T2) ett eget beslut om
ett nytt beroende. Claude kontrollerar då först, med prov, att det
verkligen erbjuder X25519MLKEM768, fungerar med Orbot och inte återupptar
sessioner, och skriver resultatet här.

---

## Det här skulle ändras (när det byggs)

- **(2), efter G6:** `lib/crypto/` (hemligheten, nyckeln, paket version 4),
  `contact_code.dart` (`shaid:3`, 200 tecken), kontakterna och valvet
  (hemligheten per kontakt och per visad engångsnyckel), skanningen
  (uppgradering av en befintlig kontakt), testprotokollet (avsnitt 3),
  0004 §1 och §5, `docs/granskning/ogranskat.md`, relayns tak
  (`relay/limits.go`, `relay/README.md` och testet för gränsen), och texterna om
  QR-koden. Tester först: samma nyckel på båda sidor, olika per riktning,
  ny hemlighet per visning, version 3 kastas från en kontakt med
  hemlighet, fel hemlighet ger ingen klartext, och en mutation per regel.
- **(7), vid G2:** `relay/README.md` (raden i nginx) och `relay/DRIFT.md`
  (Debian 13, provet).
  Med (T0): testet av klientens grupper.

## Ägaren beslutar

1. **(2):** godkänns förslaget som underlag till kryptoexperten, med
   hemlighet per visning, nyckel per riktning och paket version 4? Ja
   eller nej. Inget byggs före kryptoexpertens svar (ägarens beslut
   2026-12-03).
2. **Befintliga kontakter:** (K1) behåll och uppgradera vid nästa möte
   (rekommenderas), eller (K2) ta bort?
3. **QR-kodens storlek:** godkänns `shaid:3` med 179 tecken (version 14),
   om den går att läsa på två telefoner? Ja eller nej.
4. **Debug-bygget:** ska "Kopiera koden" ta med hemligheten, eller lämna
   den utanför (rekommenderas)?
5. **(7) servern:** Debian 13 och raden i nginx vid G2? Ja eller nej.
   Rekommenderas: ja.
6. **(7) appen:** (T0) vänta på Dart med ett test som märker ändringen
   (rekommenderas), (T1) `cronet_http`, (T2) `ok_http` med Conscrypt,
   eller (T3) Androids egen TLS?

## Källor (lästa 2026-12-03)

- https://blog.nginx.org/blog/pqc-nginx
- https://www.getpagespeed.com/server-setup/nginx/nginx-openssl35-debian-ubuntu
- https://android.gadgethacks.com/news/android-17-quantum-safe-security-whats-protected-and-whats-not/
- https://github.com/nextcloud/android/pull/17334 (Conscrypts releasetext
  för 2.6.0, citerad)
- https://www.rfc-editor.org/rfc/rfc10024 (bara titeln och datumet)
- Flutters releaselista
  (`storage.googleapis.com/flutter_infra_release/releases/releases_linux.json`)
  och Dart SDK 3.13.5 (`storage.googleapis.com/dart-archive/…`), körd.

---

# Efter NSA:s varning (2026-12-18)

Skrivet 2026-12-18. Ägaren i projektet samma dag, efter en genomgång av
nyheterna med sju förslag:

> fixa alla fel och ta reda på om det appen Är  verkligen kvant och AI
> resesistent, krypter mässigt.

Orden står i projektets tråd "Förbättra kryptering efter senaste
nyheterna", som svar på rapporten med de sju förslagen. Gjort här: Flutter
3.47.9 (förslag 1), P-384 i relayns TLS (3), hotbilden (4), nya frågor
(5) och provet av hybrid-TLS i appen (6). Inte gjort: F33 (2), och PQXDH
(7) som bara följs.

Det här avsnittet ändrar inte del 1. Ägaren beslutade samma dag att F33
byggs i prototypen före G6
([0029](0029-motets-nyckel-som-den-byggs.md)).

## Vad som har hänt

- **Läst på nätet 2026-12-18, andrahandskällor:** NSA uppmanade 2–3
  december 2026 till omedelbar övergång till kvantsäker kryptering, efter
  att AI-företag hade rapporterat upptäckter som påverkar "vissa
  kryptosystem som används i dag". Listan över godkända algoritmer
  tillåter av elliptiska kurvor bara P-384 och P-521. Ingen myndighet har
  sagt vilka algoritmer upptäckterna gäller.
- **Tolkningar, inte bekräftade:** flera kryptografer läser listan som
  att 256-bitars kurvor (P-256, X25519, Ed25519) är svagare än man trott,
  och att attacken är klassisk, alltså utan kvantdator.
- **Inte utpekat:** RSA, P-384, ML-KEM och symmetrisk kryptering
  (AES-256, SHA-256). NSA:s egna dokument är inte lästa direkt.

## Vad det betyder här

- **"En kvantdator senare" ska läsas som "en kvantdator, eller en ny
  attack mot kurvan".** Allt i det här underlaget och i 0027 som sägs om
  en framtida kvantdator gäller också en klassisk attack mot Curve25519.
  Skillnaden är tiden: en sådan attack kan komma tidigare.
- **Del 1 behöver inte ändras.** Det yttre låset är bara HKDF-SHA256 och
  AES-256-GCM med en hemlighet som aldrig går över nätet. Inget i
  nyheterna rör de delarna.
- **Utan del 1 vilar innehållet bara på Curve25519** (Olm). Så är det i
  dag, eftersom F33 inte är byggt.

## Appen: T0 är uppfylld

- **Kört 2026-12-18 (molnmiljön, Linux x64, inte på en telefon):** Darts
  `HttpClient` i Dart 3.13.7 (Flutter 3.47.9) mot en liten Go-server
  (Go 1.26.0) som skriver ut klientens hälsning och den valda gruppen.
  - Klienten erbjöd **X25519MLKEM768, X25519, P-256 och P-384**, i den
    ordningen. Dart 3.14.3 gav samma lista.
  - Mot en server som föredrar X25519MLKEM768 blev den valda gruppen
    X25519MLKEM768, i TLS 1.3.
  - Mot en server som bara godtar P-384 blev den P-384, och anropet gick
    igenom.
  - Testprogrammet ligger inte i repot.
- **Testet i repot** (`test/chain/tls_resumption_test.dart`) föll med
  Flutter 3.47.9, som det skulle, och förväntar sig nu den nya listan.
- **Flutter 3.47.9** valdes för att 3.47.8 rättar hur `dart:io` litar på
  certifikat (GHSA-frr6-h895-5pxp, läst i en andrahandskälla; versionerna
  och datumen står i Flutters releaselista). `pubspec.yaml` kräver nu
  Dart 3.13.7 eller senare.
- **Ej verifierat:** att `dart:io` på Android erbjuder samma grupper som
  på Linux. Dart tar med sin egen BoringSSL, så det borde vara samma.

## Servern: P-384 i stället för X25519 och P-256

- **Raden i nginx** blir `ssl_ecdh_curve X25519MLKEM768:secp384r1;`.
  Appen väljer X25519MLKEM768. En klient som inte kan det får P-384, inte
  X25519. Då vilar ingen anslutning på bara en 256-bitars kurva.
- **Certifikatets nyckel** blir P-384
  (`certbot --key-type ecdsa --elliptic-curve secp384r1`). Certbot väljer
  annars P-256. Certifikatet skyddar inte inspelad trafik, men det
  hindrar en mellanhand när anslutningen görs, och en klassisk attack kan
  användas direkt.
- **Ej provat med nginx.** Provet ovan är mot en Go-server. Kommandona
  för provet på servern står i `relay/DRIFT.md`, avsnitt 3.
- **Kvar som det är:** `ssl_protocols TLSv1.2 TLSv1.3`. Att ta bort
  TLS 1.2 är fortfarande ett eget val.

## Det som inte ändras

- AES-256-GCM och HKDF-SHA256 (`cryptography` 2.9.0, senaste versionen).
- `flutter_vodozemac` 0.10.0, senaste versionen, som bygger vodozemac
  0.11.2 med säkerhetsrättningarna från november 2026 (läst i paketets
  `Cargo.lock` och ändringslogg).
- Ägarens beslut 2026-12-07 att inte använda ML-KEM eller PQXDH som
  tredje lås. Matrix planerar PQXDH i Olm (matrix-spec #2492, läst). Kommer
  det i `flutter_vodozemac` kan ägaren ta upp frågan igen.

## Nya frågor till kryptoexperten

Frågorna 62–66 i `docs/granskning/fragor.md`.

## Källor (lästa 2026-12-18)

- Schneier on Security, 2026-12-03:
  https://www.schneier.com/blog/archives/2026/12/nsa-urging-transition-to-post-quantum-cryptography.html
- Filippo Valsorda om NSA:s råd: https://words.filippo.io/nsa-advisory/
- Symbolic Software, 2026-12-02:
  https://symbolic.software/blog/2026-12-02-post-quantum-transition/
- Matrix, PQXDH i Olm: https://github.com/matrix-org/matrix-spec/issues/2492
- vodozemacs ändringslogg:
  https://github.com/matrix-org/vodozemac/blob/main/CHANGELOG.md
- Flutters releaselista:
  https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json
- Om Flutter 3.47.8 (andrahandskälla):
  https://youssefsalem.dev/en/articles/flutter-3-47-8-tls-security-update
