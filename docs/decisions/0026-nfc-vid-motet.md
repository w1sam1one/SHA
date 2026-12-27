# 0026 – NFC vid mötet (G24)

Status: **Accepted – ägaren beslutade 2026-12-03**, med alla
rekommendationer (se "Ägarens beslut 2026-12-03" sist). Punkt 4 avgjord
2026-12-07 (se "Ägarens beslut 2026-12-07" sist): NFC bär hemligheten
från mötet, som QR-koden, när 0025 del 1 byggs.
Punkt 4 i granskningen 2026-12-07 (se "Ägarens beslut 2026-12-07
(kväll)" sist): ägaren godtar risken med NFC, och användaren väljer kamera
eller NFC vid varje möte.
Skrivet 2026-12-03, efter ägarens beställning samma dag. Koden märks `OGRANSKAT (0026)` och
står i kryptoexpertens lista (`docs/granskning/ogranskat.md` och
`fragor.md`, frågorna från nummer 50) och i `docs/ROADMAP.md` under "Före
första utdelning", enligt "Ägarens beslut" 1 i `CLAUDE.md`.

**Kort:** två telefoner med NFC kan byta exakt samma text som QR-koden
bär, åt båda håll, i en enda beröring. Det går med Androids egna
funktioner (kortemulering, HCE, och läsarläge) och utan nytt beroende.
Det svåra är att en telefon i läsarläge inte samtidigt kan vara "kort",
så telefonerna måste turas om tills den ena läser den andra. Kontrollkoden
med 20 siffror behövs lika mycket som vid QR, eller mer: NFC är en
radiolänk som går att avlyssna på decimeter till meter och att reläa, och
det är kontrollkoden som avslöjar en mellanhand. Förslaget är att den
förblir obligatorisk.

## Ägarens beställning (2026-12-03)

> 3. NFC vid mötet: skriv underlaget och bygg efter mitt godkännande,
>    märkt OGRANSKAT och i kryptoexpertens lista.
>    - Jag valde NFC och inte Bluetooth för att det bara fungerar på några
>      centimeter, alltså bara när två personer verkligen står ihop.
>    - Om båda telefonerna har NFC: knappen "Håll ihop telefonerna" byter
>      samma data som QR-koden (HCE och läsarläge, åt båda håll i en
>      beröring). Annars QR som i dag.
>    - Liten text under knappen: "Håll bara ihop telefonen med den du ser
>      framför dig."
>    - Samma upplåsning som i punkt 2 innan NFC slås på.
>    - NFC är bara på medan mötessidan är öppen och telefonen är upplåst.
>      Det stängs av direkt efter ett lyckat byte, eller efter 60 sekunder
>      utan byte.
>    - Kontrollkoden med 20 siffror jämförs som vid QR. Skriv i underlaget
>      vad det skulle kosta i säkerhet att göra den frivillig vid NFC, så
>      bestämmer jag.
>    - Byggs med Androids egna funktioner i Kotlin, utan nytt beroende.
>    - Ta med risken för avlyssning och reläattacker, och hur det
>      påverkar hemligheten i (1).

"Punkt 2" är att QR-koden göms bakom upplåsning (fingeravtryck, PIN som
reserv). Den byggs i en egen tråd, och NFC återanvänder den. "(1)" är
underlaget om kvantresistens, en hemlighet från mötet som extra lager. Det
skrivs parallellt som 0025 och är inte mergat när det här skrivs.

## Varför ett beslut behövs

- **En ny väg in i appen.** NFC-tjänsten (HCE) är en del av appen som
  telefonens NFC-chip anropar. Den måste vara exporterad, och i dag får
  bara startsidan vara det (`.github/scripts/check-manifest.py`).
- **En ny behörighet:** `android.permission.NFC`. Den är "normal", alltså
  utan fråga till användaren, men syns under appens behörigheter.
- **En ny kanal vid mötet** med andra egenskaper än kameran: den kräver
  inte fri sikt, men kan avlyssnas och reläas över radio. Det påverkar
  vad kontrollkoden skyddar mot, och hemligheten i 0025.
- **Kontrollkoden.** Ägaren vill veta vad det kostar att göra den
  frivillig vid NFC.

## Fakta

### Läst i repot (2026-12-03, `main` efter #142)

- QR-koden är `shaid:2:` och 96 byte i base64url, 136 tecken: Olms
  identitetsnyckel, en ny engångsnyckel och adresseringsnyckeln
  (`lib/features/qr/contact_code.dart:32-38`, 0004 §1). Allt i den är
  offentligt. Gränsen är 160 tecken (`contact_code.dart:43`).
- Varje visning har en ny engångsnyckel, och kontot sparas innan koden
  visas (0004 §1 och §8). Oanvända nycklar städas efter 30 dagar.
- Kontrollkoden är 20 siffror, cirka 66 bitar, räknad på de två
  Olm-identitetsnycklarna. Den omfattar inte adresseringsnycklarna
  (`OGRANSKAT (0004 §1)` och `(0004 §3)`, `docs/granskning/ogranskat.md`).
- Vid mötet skannar båda varandras kod, och båda bekräftar att koden är
  lika innan kontakten sparas (`lib/features/qr/add_contact_sheet.dart`).
- Applåset använder redan telefonens egen upplåsning via en egen
  Kotlin-kanal (`se.sha.sha/app_lock`, `lib/features/lock/app_lock.dart`,
  `USE_BIOMETRIC` i manifestet). Inget bibliotek för biometri behövs.
- Appen har Kotlin-kod i `android/app/src/main/kotlin/` (lås, valv,
  profil, röst). NFC kan ligga bredvid som `nfc/`.
- `minSdk` är 28 (Android 9).
- Manifestkontrollen kräver att bara startsidan är exporterad och att ingen
  hårdvara krävs (`check-manifest.py`, rad 17–22 och
  `application_problems`).

### Läst på nätet (2026-12-03)

- **Läsarläge stänger av kortemulering.** Androids källkod
  (`NfcAdapter.java`, gren `android14-release`, kommentaren till
  `enableReaderMode`): "In this mode the NFC controller will only act as an
  NFC tag reader/writer, thus disabling any peer-to-peer (Android Beam) and
  card-emulation modes". Samma kommentar rekommenderar `FLAG_READER_NFC_A`
  och `FLAG_READER_SKIP_NDEF_CHECK` för att läsa en annan Android-telefon
  som kör HCE.
- **Android Beam finns inte längre.** I samma fil är
  `setNdefPushMessage` märkt `@removed` och gör inget. Det gamla sättet för
  två telefoner att byta data direkt kan alltså inte användas.
- **HCE** (developer.android.com, "Host-based card emulation overview"):
  - finns sedan Android 4.4;
  - en tjänst (`HostApduService`) registrerar ett AID, upp till 16 byte, i
    kategorin "other" för allt som inte är betalning;
  - har flera appar samma AID får användaren välja;
  - en app i förgrunden kan säga att dess tjänst ska föredras med
    `setPreferredService`;
  - `requireDeviceUnlock` gör att tjänsten bara anropas när telefonen är
    upplåst; utan den anropas den även när telefonen är låst;
  - till och med Android 9 fungerar HCE inte med skärmen släckt;
  - med "Secure NFC" påslaget (Android 10+) är kortemulering avstängd när
    telefonen är låst;
  - tjänsten ska vara `exported="true"` och skyddad med
    `android.permission.BIND_NFC_SERVICE`, och appen behöver behörigheten
    `NFC`;
  - "A reasonable upper bound is about 1 KB of data, which can usually be
    exchanged within 300 ms."
- **Reläattacker mellan Android-telefoner:** NFCGate (Klee m.fl., arXiv
  2008.03913) reläar NFC mellan två vanliga Android-telefoner över wifi
  eller Bluetooth, en som läsare och en som kort. I artikeln öppnas ett
  dörrlås på det sättet, och ett nätverk med 360 ms fördröjning
  (Frankfurt–Sydney) räckte fortfarande.
- **Avlyssning:** Diakos m.fl. 2013 (J. Engineering) mätte kortets svar
  enligt ISO 14443 A och kunde avlyssna på 20–90 cm, och pålitligt upp till
  40 cm även med svagaste fältet. Äldre försök med egna antenner som
  artikeln citerar nådde 1–6,5 m. Läsarens egen signal är starkare än
  kortets och hörs längre bort (inte mätt i artikeln).

### Ej verifierat

- Hur snabbt två telefoner hittar varandra när de turas om (se
  "Alternativ för vem som läser"). Det måste provas på två riktiga
  telefoner.
- `setDiscoveryTechnology` i Android 15, som kanske låter en telefon läsa
  och vara kort samtidigt. Dokumentationen gick inte att läsa från
  molnmiljön. Det byggs inte på det.
- Om alla telefoner med NFC också har HCE. Appen kontrollerar
  `FEATURE_NFC_HOST_CARD_EMULATION` och visar annars bara QR.
- Hur tillverkarnas egna NFC-inställningar (till exempel Samsung) påverkar.
- Hur lång tid det tar innan Android har registrerat tjänsten när appen
  slår på den (`setComponentEnabledSetting`).

## Så skulle det fungera

```
Ägaren öppnar "Lägg till kontakt"
   │
   ├─ telefonen saknar NFC/HCE eller det är av ▶ bara QR, som i dag
   │
   └─ trycker "Håll ihop telefonerna"
         │  upplåsning (samma som QR-koden, punkt 2)
         ▼
      appen gör en ny kod (ny engångsnyckel, kontot sparas först)
      NFC slås på: HCE-tjänsten + turas om med läsarläget
         │
         │  telefonerna hålls rygg mot rygg
         ▼
      läsaren: SELECT (SHAs AID)       ──▶ kortet svarar: version
      läsaren: sin kod                  ──▶ kortet svarar: sin kod
      läsaren: "klart"                  ──▶ kortet svarar: ok
         │
         ▼
      NFC stängs av direkt, på båda
      båda visar samma ark som vid QR: namn + kontrollkoden (20 siffror)
```

- **QR finns alltid kvar.** Appen kan bara veta om den egna telefonen har
  NFC, inte om den andra har det. Knappen visas därför bredvid QR-koden,
  och hittar telefonerna inte varandra visar man QR-koden som i dag.
- **Samma text som QR-koden.** Det som skickas är exakt strängen
  `shaid:2:…` (eller vad 0025 bestämmer), och den läses med samma
  `ContactCode.parse`. Inget nytt format för innehållet, bara en tunn
  ram runt det: kommandon enligt ISO 7816-4 (APDU), med en byte för
  ramens version. Blir koden längre än en APDU (255 byte) delas den i
  bitar. 1 KB tar enligt Google cirka 300 ms. Förslaget i 0025,
  `shaid:3` med 128 byte (179 tecken), ryms i en APDU.
- **AID:** ett eget AID i det privata intervallet (börjar med `F`), till
  exempel `F0 53 48 41 01` ("SHA", version 1). Det är inte registrerat
  hos någon. Om en annan app har valt samma får användaren välja, men
  `setPreferredService` gör att SHA går först medan sidan är öppen.
- **"Klart"-steget** finns för att båda ska veta att bytet gick hela
  vägen. Bryts kontakten innan, visar ingen av dem arket, och de håller
  ihop telefonerna igen inom de 60 sekunderna.
  - **Byggt (granskningen av F31 del 1):** kortet visar arket så fort
    `DONE` kommer, även om dess ok aldrig når läsaren. Bryts kontakten
    just då visar bara kortets telefon arket. Kontrollkoden avslöjar det
    (den andra visar ingen kod), och de gör om mötet.
- **En ny kod för varje försök**, med en ny engångsnyckel, som en ny
  QR-visning. Bryts ett byte, eller läser någon annan telefonen, görs en
  ny kod innan nästa försök. Annars kan en angripare se båda
  telefonernas koder i ett avbrutet försök och sedan välja sina egna
  nycklar i lugn och ro (se "Reläattacker"), och med 0025 skulle samma
  hemlighet återanvändas.

### När NFC är på

Ägarens krav, och hur de uppfylls:

| Krav | Hur |
|---|---|
| Bara när mötessidan är öppen | HCE-tjänsten är avstängd i manifestet (`android:enabled="false"`). Appen slår på den med `setComponentEnabledSetting` (med `DONT_KILL_APP`, annars avslutar Android appen) när knappen trycks, och av när sidan stängs, appen går till bakgrunden, efter bytet eller efter 60 s. Läsarläget följer aktiviteten och stängs av med `disableReaderMode`. |
| Bara när telefonen är upplåst | `requireDeviceUnlock="true"` i tjänstens XML-fil (`<host-apdu-service>`), och appen stänger av när skärmen släcks eller appen går till bakgrunden. |
| Av direkt efter ett lyckat byte | Både tjänsten och läsarläget stängs av när "klart" är bekräftat. |
| Av efter 60 s utan byte | En timer i Kotlin, inte bara i Dart, så att den gäller även om Flutter hänger. |
| Om appen kraschar med tjänsten på | Tjänsten svarar bara om ett möte är aktivt i minnet. Efter en krasch är minnet tomt, så den svarar "finns inte" (`6A82`). Appen stänger dessutom av tjänsten varje gång den startar. |
| Samma upplåsning som QR-koden | Kanalen från punkt 2 återanvänds. Ingen ny kod för upplåsning. |

### Alternativ för vem som läser

En telefon i läsarläge kan inte samtidigt vara kort (se "Fakta"). Om båda
bara läser hittar de aldrig varandra.

- **(A) Turas om på slump.** Båda är kort hela tiden och slår på
  läsarläget i korta perioder av slumpmässig längd (till exempel
  150–400 ms på, lika länge av). Förr eller senare läser den ena medan den
  andra är kort. När ett byte har börjat slutar båda att växla.
  - Användarna gör samma sak, och åt båda håll i en beröring, som ägaren
    vill.
  - Men det kan ta en stund innan de träffas, och det måste provas på
    riktiga telefoner (ej verifierat).
- **(B) Användaren väljer roll:** den ena trycker "Jag håller fram", den
  andra "Jag läser".
  - Säkert och snabbt.
  - Men ett val till för användaren, och lätt att båda väljer samma.
- **(C) `setDiscoveryTechnology` i Android 15+**, om den låter telefonen
  läsa och vara kort samtidigt.
  - Kan vara enklast.
  - Men ej verifierat, och bara på nya telefoner. Övriga behöver ändå (A).

- **(D) Låt telefonen sköta det själv.** Utan läsarläge växlar
  NFC-chipet redan mellan att läsa och att vara kort. Med HCE på och
  `enableForegroundDispatch` hittar två telefoner ofta varandra utan att
  appen växlar.
  - Inget eget växlande.
  - Men ej verifierat, fungerar inte på alla telefoner, och telefonen kan
    då också reagera på andra NFC-taggar.

Att slå läsarläget av och på var 150–400 ms kan vara långsamt för chipet
och spela systemljud (`FLAG_READER_NO_PLATFORM_SOUNDS` stänger av dem).
Det måste provas.

**Rekommendation: (A), och prova (D) först på två telefoner.** Om det visar sig vara för långsamt på riktiga
telefoner faller appen tillbaka på (B) efter några sekunder, och ägaren
får veta det i PR:en.

### Texter i appen (förslag)

- Knappen: **"Håll ihop telefonerna"**
- Under knappen: **"Håll bara ihop telefonen med den du ser framför dig."**
  (ägarens text)
- Medan NFC är på: "Håll telefonerna rygg mot rygg." och en nedräkning.
- Efter 60 s: "Ingen telefon hittades. Försök igen eller visa QR-koden."
- NFC avstängt i telefonen: "NFC är avstängt. Slå på det i telefonens
  inställningar, eller visa QR-koden." med en knapp till
  NFC-inställningarna.
- Om bytet bröts: "Bytet blev inte klart. Håll ihop telefonerna igen."
- Med TalkBack: knappen läses upp som vanligt, och appen säger
  "Klart. Jämför koden." efter bytet. NFC kan vara lättare än kameran för
  den som inte ser skärmen.

Ägaren läser texterna i efterhand (`CLAUDE.md`, "Ägarens beslut" 5).

## Avlyssning

**Vad som skickas är offentligt.** Koden innehåller bara offentliga
nycklar, samma som QR-koden (0004 §1). Den som avlyssnar kan inte läsa
några meddelanden och kan inte ta över kontakten.

**Vad avlyssnaren ändå får veta:**
- att två bestämda telefoner (identitetsnycklarna) möttes, var och när;
- adresseringsnycklarna, och därmed, för den som också kan se relayn,
  vilka brevlådor de två använder (0004 §3, `OGRANSKAT`). Det gäller
  också för den som fotograferar QR-koden i dag.

**Jämfört med QR:**

| | QR | NFC |
|---|---|---|
| Hur långt | Så långt en kamera ser skärmen, med zoom flera meter | 20–90 cm uppmätt för kortets svar, 1–6,5 m med egna antenner, läsarens signal längre |
| Kräver fri sikt | Ja | Nej, går genom väskor och väggar |
| Märks det | Ibland: någon med kamera | Nej |
| Hur länge | Medan koden visas | Bara under bytet, under en sekund |
| Skydd i appen | Koden göms tills man håller in (punkt 2) | Bara på i högst 60 s, och bara efter upplåsning |

Ingen av dem är hemlig. Det har ingen betydelse i dag, eftersom inget i
koden är hemligt. Det får betydelse med 0025.

## Reläattacker och mellanhänder

NFCGate visar att det är enkelt att reläa NFC mellan två vanliga
telefoner, också över lång väg. Tre fall:

1. **En mellanhand (MITM).** I praktiken en dold enhet mellan
   telefonerna, till exempel i ett skal eller under ett bord. På avstånd
   måste angriparen överrösta den riktiga signalen, och det är mycket
   svårare än att avlyssna. Mellanhanden byter ut båda koderna mot sina
   egna. Anna får Mallorys
   nyckel i stället för Bertils, och Bertil får Mallorys i stället för
   Annas. Mallory kan sedan läsa och ändra allt.
   - **Kontrollkoden avslöjar det:** Annas telefon räknar koden på (Anna,
     Mallory 2) och Bertils på (Mallory 1, Bertil). De blir olika, om inte
     Mallory hittar två egna nycklar som ger samma 20 siffror.
   - **Hur svårt det är beror på ordningen.** Måste Mallory välja sin
     nyckel innan hon ser den andras, krävs cirka 2^66 försök. Ser hon
     båda telefonernas nycklar först, vilket ett relä kan, räcker nära
     2^33 försök (födelsedagsgränsen), eftersom hon väljer båda sina
     nycklar fritt. Det är svårt men inte orimligt med grafikkort. Samma
     räkning gäller i princip för QR, men där måste hon byta bilderna i
     realtid. En ny kod för varje försök gör att ett avbrutet försök inte
     hjälper henne. Om det räcker är fråga 50 till kryptoexperten.
   - Utan kontrollkoden märks det inte alls.
2. **Fel person framför dig.** Personen framför Anna håller fram en telefon
   som bara reläar till Cecilia någon annanstans. Anna får Cecilias
   nyckel. Kontrollkoden stämmer, eftersom Cecilias telefon räknar samma
   kod och personen kan visa upp den.
   - Det här går redan i dag med QR: personen kan visa Cecilias QR-kod och
     kod på sin skärm. Det kräver att personen framför dig är med på det.
   - Inget i appen kan skydda mot det. Det är därför texten säger "den du
     ser framför dig": du litar på personen, inte på telefonen.
3. **Förbipasserande.** Någon håller en läsare mot din telefon medan
   sidan är öppen. De får din offentliga kod, och kan skicka sin egen. Du
   ser ett ark med en ny kontakt och en kod som inte stämmer med någon du
   ser, och avbryter. Det kan också störa mötet, eftersom NFC stängs
   efter ett byte; då trycker man igen. Upplåsningen, de 60 sekunderna och att NFC stängs
   efter ett byte gör fönstret litet.

## Vad det kostar att göra kontrollkoden frivillig vid NFC

Ägaren bestämmer. Det här är vad som går förlorat.

**Det kontrollkoden skyddar mot i dag (QR):** att någon byter ut koden på
vägen. Med QR är det svårt: den som vill byta måste täcka eller ändra det
kameran ser. Kontrollkoden är ändå obligatorisk, enligt 0001 D1.

**Med NFC är vägen en radiolänk.** Det är just den som går att reläa och
byta ut (fall 1 ovan), och utan att någon ser det. Att NFC bara når några
centimeter skyddar mot en angripare på avstånd, men inte mot en enhet som
ligger mellan telefonerna eller som de båda hålls mot.

Om kontrollkoden blir frivillig vid NFC:

- **En mellanhand märks inte.** Hela säkerheten vilar då på att det inte
  finns någon enhet mellan telefonerna. Det går inte att kontrollera med
  ögonen. Med obligatorisk kod måste mellanhanden dessutom hitta nycklar
  som ger samma kod (2^33–2^66 försök, se ovan); utan den behövs inga
  försök alls.
- **"Verifierad i person" betyder mindre.** En kontakt är i dag
  "verifierad i person" (`CLAUDE.md`, Målet; 0001 D1) för att koden har
  jämförts. Kontakter från NFC utan jämförd kod skulle inte vara det, och
  appen borde märka dem på ett annat sätt.
- **Kryptoexperten** har bara sett modellen med obligatorisk kod (0004
  §1). En frivillig kod skulle vara en ny fråga till G6.
- **Vinsten** är bekvämlighet: några sekunder vid mötet.

**Rekommendation: obligatorisk, som vid QR.** Arket är detsamma, och
appen läser upp koden med TalkBack.

## Hur det påverkar hemligheten i 0025

0025 föreslår en hemlighet från mötet som ett extra lager mot framtida
kvantdatorer. Den måste då överföras vid mötet, och det är här NFC och QR
skiljer sig.

- **En hemlighet är bara hemlig om kanalen är det.** Varken QR eller NFC
  är det (se "Avlyssning"). Den som spelar in mötet, med en kamera eller
  en antenn, får hemligheten. Det extra lagret skyddar då inte mot den
  angriparen, bara mot den som enbart ser relayn och nätet.
- **NFC är sämre på en punkt:** det kräver inte fri sikt, och märks inte.
  En antenn i en väska en meter bort räcker kanske (1–6,5 m med egna
  antenner, ej provat här). QR kräver en kamera som ser skärmen.
- **NFC är bättre på en punkt:** det sänds under en sekund, inte så länge
  koden visas.
- **Båda riktningarna.** I 0025 skyddas det jag skickar till dig med
  hemligheten i din kod. Den som avlyssnar NFC-bytet får båda koderna,
  alltså båda riktningarnas hemlighet. Med QR får den som filmar bara
  den kod som syns.
- **"Ny hemlighet per möte"** (ägarens krav i 0025): NFC gör det lika
  lätt som QR. Varje försök ger en ny kod, så en hemlighet som en
  förbipasserande eller ett avbrutet försök har sett används aldrig.

Alternativ för NFC när 0025 är byggt:

- **(a) NFC bär samma hemlighet som QR-koden**, och risken ovan står i
  appens texter och hotmodellen.
- **(b) NFC bär aldrig hemligheten.** Kontakter från NFC får då inte det
  extra lagret, eller måste också skanna QR.
- **(c) Kryptoexperten avgör** om 0025 ska byta hemligheten på ett sätt
  som inte kan avlyssnas, till exempel med ett granskat kvantsäkert
  nyckelutbyte (ML-KEM) i stället för en hemlighet i klartext. Ett
  NFC-byte har plats för det: ML-KEM-768 är cirka 1,2 KB åt ena hållet
  och 1,1 KB åt andra (ej provat här), och Google anger cirka 1 KB per
  300 ms. Det är inte ett förslag från det här underlaget, bara en fråga
  till kryptoexperten. Underlaget hittar inte på något eget.
  *Stängt 2026-12-07 kväll (0027): inget ML-KEM planeras, bara
  symmetriska nycklar från mötet.*

**Ägaren valde (a) 2026-12-07** (se sist, och [0027](0027-tva-las.md)).

**Rekommendation (2026-12-03):** bygg NFC nu med det som QR-koden bär i dag, där
ingenting är hemligt. När 0025 är beslutat följer NFC det, och frågan
(a)–(c) går till kryptoexperten (G6) tillsammans med 0025. Fram till dess
finns ingen hemlighet som kan läcka.

## Frågor till kryptoexperten (G6)

Står i `docs/granskning/fragor.md` som nummer 50–53 (0025 tar 40–49).

50. **Kontrollkoden vid NFC.** En mellanhand som reläar kan se båda
   telefonernas nycklar innan hon väljer sina egna, och behöver då nära
   2^33 försök för att få samma 20 siffror. Räcker det med en ny kod för
   varje försök och en tidsgräns på 60 s, eller behövs något mer? Svaret
   ska vara ett granskat sätt; underlaget föreslår inget eget.
51. **Adresseringsnyckeln.** Kontrollkoden omfattar den inte (0004 §3). En
   mellanhand över NFC kan byta bara adresseringsnyckeln utan att koden
   ändras. Väger det tyngre med NFC än med QR?
52. **Hemligheten i 0025 över NFC.** Ägaren valde (a) 2026-12-07. Är det
   godtagbart, när hemligheten är huvudlåset (0027)? Ägaren godtar
   risken (2026-12-07 kväll, se sist), och frågan gäller om den är
   godtagbar.
53. **Spår vid mötet.** Är det godtagbart att den som avlyssnar NFC ser
   vilka två identitetsnycklar som möttes, när och var?

## Det här skulle ändras (när det byggs)

- `android/app/src/main/kotlin/…/nfc/`: en `HostApduService`, läsarläget,
  timern och en kanal `se.sha.sha/nfc` till Flutter. Ingen kryptografi i
  Kotlin, bara bytes in och ut.
- `android/app/src/main/res/xml/`: tjänstens XML-fil med AID och
  `requireDeviceUnlock="true"`. Den syns inte i det sammanslagna
  manifestet, så ett eget test kontrollerar den.
- `AndroidManifest.xml`: `android.permission.NFC`,
  `uses-feature android.hardware.nfc` och `android.hardware.nfc.hce` med
  `required="false"`, och tjänsten med `enabled="false"`,
  `exported="true"`, `permission="android.permission.BIND_NFC_SERVICE"`,
  avsikten `android.nfc.cardemulation.action.HOST_APDU_SERVICE` och
  `meta-data` som pekar på XML-filen.
- `.github/scripts/check-manifest.py`: tillåter `NFC` och just den här
  tjänsten som exporterad, bara om den är skyddad med
  `BIND_NFC_SERVICE`. Ändrar inte `permissions:` i något arbetsflöde.
- `lib/features/qr/`: knappen, sidan och samma ark som i dag. Ingen ändring
  i `ContactCode` eller `CryptoService`.
- Tester: ramen (APDU) i Dart (Kotlin bär bara bytes och kontrolleras i
  källkoden, `test/security/nfc_test.dart`), att NFC stängs av efter byte,
  efter 60 s och i bakgrunden, att tjänsten svarar `6A82` utan aktivt möte,
  och att arket visas först efter "klart". Varje ny regel får en mutation.
- Ett test för två telefoner i `docs/testprotokoll.md`. Bytet mellan två
  riktiga telefoner kan inte provas i CI.
- `docs/integritetspolicy.md` och `README.md`: NFC-behörigheten.

## Nya beroenden

Inga. Androids `android.nfc` och `android.nfc.cardemulation` ingår i
plattformen. Upplåsningen finns redan (applåset).

## Ägaren beslutar

1. **NFC vid mötet** enligt det här underlaget (paket F31), byggt efter
   punkt 2 (upplåsningen). Rekommendation: ja.
2. **Vem som läser:** (A) turas om på slump, med (B) som reserv om det är
   för långsamt, och (D) provas först. Rekommendation: (A).
3. **Kontrollkoden vid NFC:** obligatorisk eller frivillig. Rekommendation:
   obligatorisk.
4. **Hemligheten i 0025 över NFC:** vänta på 0025 och kryptoexperten, och
   bygg NFC nu med dagens innehåll. Rekommendation: ja.
5. **Manifestet:** en exporterad tjänst till (skyddad med
   `BIND_NFC_SERVICE`) och behörigheten `NFC`, och manifestkontrollen
   ändras för det. Rekommendation: ja.
6. **Texterna** ovan, som ägaren läser i efterhand. Rekommendation: ja.

## Ägarens beslut 2026-12-03

> Ja till 0026, ja till 0025 och ja till 0024, med alla rekommendationer.

(Ägaren i projektet, 2026-12-03.) Det betyder punkt för punkt:

1. NFC vid mötet byggs som paket F31, efter den gömda QR-koden, som är
   klar (#145, `AppLock.confirm`).
2. (A): telefonerna turas om på slump; (D) provas på två telefoner, och
   (B) är reserven om det är för långsamt.
3. Kontrollkoden är obligatorisk vid NFC, som vid QR.
4. NFC bär det som QR-koden bär i dag. Hemligheten i 0025 över NFC väntar
   på kryptoexperten (fråga 52).
5. Behörigheten `NFC` och en exporterad tjänst skyddad med
   `BIND_NFC_SERVICE`; manifestkontrollen ändras för just den.
6. Texterna ovan, som ägaren läser i efterhand.

## Ägarens beslut 2026-12-07

> 4. NFC (0026): hemligheten från mötet ska bytas över NFC på samma sätt
>    som i QR-koden när del 1 byggs. Skriv in det i 0026.

(Ägaren i projektet, 2026-12-07, i samma meddelande som beslutet om två
lås, [0027](0027-tva-las.md).) Det betyder:

- Alternativ (a) under "Hur det påverkar hemligheten i 0025": NFC bär
  exakt samma text som QR-koden, alltså `shaid:3` med hemligheten, när
  0025 del 1 (F33) byggs. Inget ändras i NFC före det.
- Hemligheten från mötet är nu SHA:s huvudlås (0027). Den som avlyssnar
  ett NFC-byte får båda riktningarnas hemlighet, och då är Olm det enda
  låset mot den personen (se "Avlyssning"). Risken står i hotmodellen och
  appens texter när det byggs.
- Fråga 52 till kryptoexperten gäller nu om (a) är godtagbart, inte vilket
  alternativ som ska väljas. Säger kryptoexperten nej, kommer frågan
  tillbaka till ägaren.

## Ägarens beslut 2026-12-07 (kväll)

Svar på fynd 4 i den oberoende kryptogranskningen
([`docs/granskning/kryptogranskning-2026-12-07.md`](../granskning/kryptogranskning-2026-12-07.md)):
mötets hemlighet över NFC kan avlyssnas, alternativ (a) ovan. Ägaren i
projektet, 2026-12-07 kl. 21:47, ordagrant:

> 4: Jag accepterar riskerna med NFC men den valet ska utföras av
> användaren om de vill använda NFC eller Camera.

Ägaren skrev samma kväll hur det ska tolkas, ordagrant:

> 4. Ägaren godtar risken med NFC, och användaren väljer kamera eller NFC
>    vid varje möte. Kontrollera i koden att "Min QR" alltid erbjuder
>    kameran och att NFC aldrig startar utan att användaren trycker på
>    "Håll ihop telefonerna". När shaid:3 byggs (F33) ska texten under
>    knappen säga att kameran är säkrast och att NFC kan avlyssnas på nära
>    håll. Fråga 52 till kryptoexperten gäller nu om risken är godtagbar.

Det betyder:

1. **Ägaren godtar risken** att NFC-bytet kan avlyssnas på nära håll, och
   att den som avlyssnar då får båda riktningarnas hemlighet (se
   "Avlyssning" och "Hur det påverkar hemligheten i 0025"). (a) står
   kvar.
2. **Användaren väljer kamera eller NFC vid varje möte.** Ingen
   inställning, och inget val som appen gör åt användaren.
3. **Kontrollerat i koden** 2026-12-07 (`main` efter #153, läst, inte kört
   på en telefon):
   - "Min QR" (`lib/features/qr/my_qr_screen.dart`) bygger alltid
     QR-koden (`QrReveal`) och knappen "Skanna" till kameran
     (`ScanScreen.open`), oavsett NFC. Knappen "Håll ihop telefonerna"
     (`NfcMeetButton`) läggs till mellan dem bara om telefonen har NFC.
     Kameran finns också från kontaktlistan
     (`lib/features/contacts/contacts_screen.dart`).
   - NFC startar bara på ett ställe: `NfcMeeting.run` anropar
     `platform.start` (`lib/features/qr/nfc_meeting.dart`). `NfcMeeting`
     skapas bara när sidan `NfcMeetScreen` öppnas, och den öppnas bara av
     `NfcMeetScreen.open`, som bara anropas av knappen "Håll ihop
     telefonerna" och först efter telefonens lås, om telefonen har ett
     skärmlås (utan skärmlås finns inget att fråga med, som för QR-koden)
     (`lib/features/qr/nfc_meet_screen.dart`).
   - På Android-sidan är kortet av i manifestet (`android:enabled="false"`),
     och `MainActivity` stänger av det varje gång appen startar. Det slås
     på bara av "start" från knappens sida (`NfcChannel.kt`).
   - Test som redan körs i CI: `test/widget/nfc_meet_test.dart` ("NFC is
     not turned on without the phone's lock", ingen start när NFC är av i
     telefonen) och `test/security/nfc_test.dart` (tjänsten av i
     manifestet). Inget test visar i dag hela "Min QR" med NFC på och
     kontrollerar att kameran finns kvar. Ett sådant test läggs till när
     texten under knappen ändras i F33.
   - Telefonens eget NFC-chip styrs inte av appen. Det är på eller av i
     telefonens inställningar, som för alla appar.
4. **Texten under knappen när `shaid:3` byggs (F33).** Den ska säga att
   kameran är säkrast och att NFC kan avlyssnas på nära håll. Förslag,
   som ägaren läser i efterhand (`CLAUDE.md`, beslut 5):
   - sv: "Håll bara ihop telefonen med den du ser framför dig. Kameran är
     säkrast: NFC kan avlyssnas på nära håll."
   - en: "Only hold your phone to the phone of the person in front of you.
     The camera is safest: NFC can be overheard at close range."
   Fram till F33 bär NFC inget hemligt, och texten är som i dag.
   *Gjort 2026-12-27 (F39): texten och testet glömdes när F33 byggdes, och
   finns nu, med orden ovan.*
5. **Fråga 52 till kryptoexperten** gäller nu om risken är godtagbar.
   Säger kryptoexperten nej, kommer frågan tillbaka till ägaren.
