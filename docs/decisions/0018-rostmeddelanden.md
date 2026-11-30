# 0018 – Röstmeddelanden

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt d). Rättat
samma dag efter en oberoende granskning. Inget är byggt.

## Ägarens beslut (2026-11-30)

1. **(R1)** egen Kotlin-kod i minnet.
2. **(K1)** AAC LC.
3. **(L1)** 960 000 byte (cirka 3:54).
4. **(B1)** inspelningen slängs när appen går i bakgrunden.
5. Ja, håll in knappen för att spela in.
6. Ja, `RECORD_AUDIO` läggs till och CI:s kontroll ändras enligt
   underlaget.
7. Texterna i appen godkänner ägaren i varje PR när de byggs; PR:en listar
   dem.

## Ägarens beställning (2026-11-30)

> Röstmeddelanden: mikrofonbehörigheten läggs tillbaka och frågas först
> vid första inspelningen. Samma bituppdelning som bilder.

## Varför ett beslut behövs

- **En ny behörighet.** Appen tar i dag uttryckligen bort mikrofonen, och
  flera dokument lovar att inget ljud spelas in. Det löftet ändras.
- **Hur ljudet spelas in och spelas upp** avgör om ljud i klartext hamnar på
  telefonens lagring, och om nya beroenden behövs.
- **Formatet** avgör vilka telefoner som kan spela in (`minSdk` är 28).
- **Längden** avgör hur många bitar ett meddelande blir, och servern ser
  antalet.

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Mikrofonen tas bort i dag.** Kameraplugin lägger till `RECORD_AUDIO`,
  och appens manifest tar bort den med `tools:node="remove"`, med
  kommentaren "The app records no sound"
  (`android/app/src/main/AndroidManifest.xml:13-18`).
- **CI stoppar den.** `.github/scripts/check-manifest.py:31-36` godtar bara
  `CAMERA`, `INTERNET` och `USE_BIOMETRIC`, och testet av skripten kräver
  att ett manifest med `RECORD_AUDIO` avvisas
  (`.github/scripts/test-ci-scripts.sh:169`). `docs/release.md:39` säger
  samma sak.
- **Skannern spelar inte in ljud:** `enableAudio: false`
  (`lib/features/qr/qr_camera.dart:106`, kommentaren på `:14`). Inget test
  kontrollerar det i dag; det har räckt att behörigheten saknas.
- **Löften i dokumenten:** "Inget ljud spelas in" (`docs/data-safety.md:61-62`,
  `docs/integritetspolicy.md:54`, engelska `:98`), och README säger att
  release-bygget bara begär `CAMERA`, `INTERNET` och `USE_BIOMETRIC`
  (`README.md:128`).
- **Bitarna** följer 0017: 48 000 byte per bit, högst 20 bitar, alla i
  hinken 65 536, sparade i egna valvposter.
- **`minSdk` är 28** (Android 9, `android/app/build.gradle.kts:76`).
- **Appen hämtar och kör bara när den är öppen**, och `pause()` stoppar allt
  när den inte syns (`lib/features/transport/transport.dart`, klassens
  kommentar).

### Läst på nätet (2026-11-30)

- **Androids format** (https://developer.android.com/media/platform/supported-formats):
  - AAC LC: kodare och avkodare på alla versioner; behållare 3GPP, MPEG-4
    och ADTS (rå AAC).
  - HE-AACv1: kodare från Android 4.1.
  - Opus: **kodare först från Android 10**, avkodare från Android 5.0.
- **`MediaRecorder.OutputFormat.OGG`** (Opus i Ogg) och `AAC_ADTS` finns
  (https://developer.android.com/reference/android/media/MediaRecorder.OutputFormat).
- **`MediaDataSource`** finns från API 23, och `MediaPlayer.setDataSource(MediaDataSource)`
  spelar upp från minnet utan fil
  (https://developer.android.com/reference/android/media/MediaDataSource,
  https://developer.android.com/reference/android/media/MediaPlayer).
- **Behörigheter** (https://developer.android.com/training/permissions/requesting):
  fråga när användaren börjar använda funktionen. Trycker användaren "Neka"
  mer än en gång visar Android inte frågan igen; det räknas som ett
  permanent nej.
- **pub.dev** (2026-11-30): `record` 7.2.0 (BSD-3-Clause, utgivare
  cow-level.ovh, publicerad 2026-11-11) med `record_android` 2.3.0
  (BSD-3-Clause); `just_audio` 0.10.6 (Apache-2.0 och MIT, utgivare
  ryanheise.com); `audioplayers` 6.8.1 (MIT, utgivare blue-fire.xyz).

### Räknat

AAC LC, en kanal, 16 kHz och 32 kbit/s ger 4 000 byte ljud per sekund.
ADTS lägger till ett huvud på 7 byte för varje ram om 1 024 samplingar,
alltså 15,6 ramar och cirka 109 byte per sekund. Tillsammans cirka 4 109
byte per sekund:

| Längd | Byte med ADTS | Bitar (48 000 byte) |
| --- | --- | --- |
| 12 s | 49 312 | 2 |
| 1 min | 246 562 | 6 |
| 2 min | 493 125 | 11 |
| 3 min | 739 688 | 16 |
| 3 min 53 s | 957 488 | 20 |
| 4 min | 986 250 | 21, fler än 0017 godtar |

- En bit är cirka 11,7 sekunder ljud.
- **Gränsen sätts i byte, inte i tid:** inspelningen stannar när filen når
  960 000 byte, samma största storlek som en bild i 0017 (20 bitar). Med
  32 kbit/s blir det cirka 3 minuter och 54 sekunder. Kodarens verkliga
  bithastighet kan avvika något, så tiden är ungefärlig (**ej mätt**).
- Samma regler och gränser som för bilder gäller: 6 sådana per kontakt,
  riktning och dygn, och relayns minne delas med bilderna (0017, "Räknat").

### Ej verifierat

- Ljudkvaliteten med AAC LC på 32 kbit/s och 16 kHz: **ej provat**.
- Att Androids `MediaPlayer` spelar upp ADTS från en `MediaDataSource` på
  alla telefoner från Android 9: **ej provat**.
- Att Android 12 och senare visar en symbol när mikrofonen används, och att
  Android 9 och senare stänger av mikrofonen för appar i bakgrunden: från
  minnet, **ej läst** här.
- Vad `record_android` lägger till i manifestet: **ej läst**.

## Så skulle det fungera

1. **Första gången du trycker på mikrofonknappen** visar appen först en
   egen förklaring och sedan Androids fråga om mikrofonen. Ingen fråga
   innan dess, och ingen vid start.
2. **Inspelningen sker i minnet:** `AudioRecord` läser ljudet och Androids
   AAC-kodare (`MediaCodec`) gör om det, bit för bit. Inget skrivs
   okrypterat till lagringen. Det som sparas (steg 5 och 7) ligger i
   valvposter, som är filer krypterade med valvets nyckel
   (`KeystoreVault.kt:33-34`).
3. **Bara medan appen syns.** Går appen i bakgrunden, eller låses
   telefonen, avbryts inspelningen och slängs.
4. **Högst 960 000 byte**, cirka 3 minuter och 54 sekunder. Inspelningen
   stannar då av sig själv. Appen visar hur mycket som är kvar.
5. **Skickas som bitar** enligt 0017, med `"k":"röst"` och längden i
   millisekunder i första biten. Ingen ny kryptografi.
6. **Spelas upp från minnet** med `MediaPlayer` och en `MediaDataSource`.
   Inget okrypterat skrivs till lagringen.
7. **Sparas som historiken** (0010 (B)), i egna valvposter.
8. **Skannern** spelar fortfarande inte in ljud (`enableAudio: false`),
   även när mikrofonen är tillåten. Ett test kontrollerar det.

## Alternativ

### R. Hur ljudet spelas in och upp

- **(R1) Egen Kotlin-kanal:** `AudioRecord` och `MediaCodec` i minnet,
  `MediaPlayer` med `MediaDataSource`.
  - Inget nytt beroende, och inget ljud i klartext på lagringen.
  - Kostnad: uppskattat 300–400 rader Kotlin och Dart, och tester på
    emulatorn (som har en låtsasmikrofon, **ej provat**).
- **(R2) `MediaRecorder` till en fil** i appens privata mapp, som läses och
  raderas direkt.
  - Mindre kod.
  - Men ljudet ligger i klartext på lagringen en stund, och en raderad fil
    kan finnas kvar på flashminnet (samma sak som 0010 säger om historiken).
- **(R3) `record` 7.2.0 för inspelningen och `just_audio` 0.10.6 eller
  `audioplayers` 6.8.1 för uppspelningen.**
  - Minst egen kod.
  - Nya beroenden med egen Android-kod; `just_audio` drar in bland annat
    `path_provider` och `rxdart`, `audioplayers` bland annat `http` och
    `path_provider` (pub.dev). Vad de skriver till disk och lägger i
    manifestet är **ej läst**.

### K. Format

- **(K1) AAC LC, en kanal, 32 kbit/s.** Kan spelas in på alla telefoner
  från Android 9.
- **(K2) Opus, 16–24 kbit/s.** Bättre röst per byte, så fler sekunder per
  bit. Men kodaren finns först från Android 10, så Android 9 kan inte spela
  in (bara spela upp).

### L. Största längd

- **(L1) 960 000 byte**, cirka 3 minuter och 54 sekunder (20 bitar, som
  en bild).
- **(L2) 480 000 byte**, cirka 1 minut och 57 sekunder (10 bitar).
- **(L3) 240 000 byte**, knappt 1 minut (5 bitar).

(L) beror på (M) i 0017: väljer ägaren 10 bitar där, går (L1) inte.

### B. När inspelningen avbryts

- **(B1) Släng den** när appen går i bakgrunden.
- **(B2) Spara den som utkast** och fråga när appen öppnas igen. Då måste
  ljudet sparas i valvet utan att ha skickats.

## Rekommendation

**(R1), (K1), (L1) och (B1).** Inget ljud i klartext på lagringen, inga nya
beroenden, alla telefoner från Android 9, och samma gräns som bilder.
Byggs efter bitarna i 0017 (F26a).

## Nya beroenden

**Inga med (R1).** Allt finns i Android: `AudioRecord`, `MediaCodec`,
`MediaPlayer` och `MediaDataSource`.

Om ägaren hellre vill slippa Kotlin-koden:

| Paket | Exakt version | Licens | Går ihop med AGPL-3.0 (0012) |
| --- | --- | --- | --- |
| `record` | 7.2.0 (med `record_android` 2.3.0) | BSD-3-Clause | Ja |
| `just_audio` | 0.10.6 | Apache-2.0 och MIT | Ja |
| `audioplayers` | 6.8.1 | MIT | Ja |

Licenserna är lästa på pub.dev 2026-11-30, inte i paketen, och paketen
drar in fler paket som också måste godkännas (`CLAUDE.md`, "Aldrig").
Kostnaden för att slippa dem: Kotlin-kanalen, och att prova den på flera
telefoner (G3).

## Vad kryptoexperten behöver granska

Ingen ny kryptografi: bitarna är vanliga Olm-meddelanden enligt 0017. Det
som gäller där gäller här, och **röst kan byggas märkt `OGRANSKAT (0017)`
om ägaren har sagt ja till det i 0017**. Frågor till
`docs/granskning/fragor.md`:

1. Servern ser antalet bitar, alltså längden i steg om cirka 12
   sekunder. Är det godtagbart, eller ska röst alltid fyllas ut till ett
   fast antal bitar (0017 (P2))?
2. Inget annat än 0017:s frågor.

## Vad servern ser och lär sig

- **Samma som för en bild** (0017): en rad paket i den största hinken till
  samma brevlåda, från samma IP-adress. Antalet visar ungefär hur långt
  meddelandet är.
- **Inget ljud** och ingen uppgift om att det är röst, inte en bild: det
  ligger inuti det krypterade.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** raden som tar bort `RECORD_AUDIO`
  (`AndroidManifest.xml:18`) ersätts med appens egen
  `<uses-permission android:name="android.permission.RECORD_AUDIO"/>` och en
  kommentar om varför. `WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE` och
  `ACCESS_NETWORK_STATE` tas fortfarande bort.
- **CI:** `check-manifest.py` godtar `RECORD_AUDIO`, och raden i
  `test-ci-scripts.sh:169` byts mot en annan behörighet som ska avvisas, så
  att testet är lika strängt. Det är en ändring i ett test som följer av
  ägarens beslut, inte en sänkning av kravet.
- **Integritetspolicyn:** "Inget ljud spelas in" ersätts med att mikrofonen
  bara används medan du spelar in ett röstmeddelande, att ljudet aldrig
  sparas okrypterat, att det sparas krypterat som historiken, och att
  meddelandet skickas krypterat till kontakten. Engelska likadant.
- **Data safety:** "Ljud: röstinspelningar" skickas till kontakten,
  krypterade från telefon till telefon (samma fråga om Googles undantag).
  Behörigheten `RECORD_AUDIO` läggs till under "Behörigheter".
- **README (`README.md:128-131`), `docs/release.md:39`** och kommentaren i
  `qr_camera.dart:14`: listan över behörigheter.

## Texter i appen (förslag, ägaren godkänner)

- **Före Androids fråga:** "SHA behöver mikrofonen för att spela in
  röstmeddelanden. Den används bara medan du håller in knappen. Ljudet
  skickas och sparas bara krypterat."
- **Om du har nekat:** "Mikrofonen är avstängd för SHA. Du kan ge behörighet
  i telefonens inställningar." (samma form som kamerans text).
- **Under inspelningen:** "Spelar in … 0:12" och en stapel som visar hur
  mycket som är kvar. Ingen fast sluttid, eftersom gränsen är i byte.
- **När appen gick i bakgrunden:** "Inspelningen avbröts och slängdes."
- **Mottagna bitar som saknas, och bitar som inte stämmer:** samma texter
  som för bilder i 0017, med "röstmeddelande" i stället för "bild".

"Håller in knappen" förutsätter att knappen ska hållas in. Väljer ägaren en
knapp som trycks en gång för start och en gång för stopp, ändras texten.

## Så testas det

- **Manifestet:** release-manifestet begär `CAMERA`, `INTERNET`,
  `USE_BIOMETRIC` och `RECORD_AUDIO`, inget annat. Mutation: att ta bort
  `tools:node="remove"` för `WRITE_EXTERNAL_STORAGE` får testet att falla.
- **Skannern:** ett test kräver `enableAudio: false` i `qr_camera.dart`.
  Mutation: `true` får testet att falla.
- **Behörigheten (widgettest med låtsastelefon):** ingen fråga vid start;
  förklaringen före Androids fråga; texten efter ett nej.
- **Inspelningen (emulatorn):** 5 sekunder ger cirka 20 500 byte AAC i
  ADTS; ingen okrypterad fil i appens mappar efteråt; inspelningen stannar
  vid 960 000 byte och blir aldrig mer än 20 bitar; den slängs vid
  `pause()`. Mutation: en gräns i tid (4:00) i stället för i byte får
  testet att falla.
- **Uppspelningen (emulatorn):** ett inspelat meddelande spelas upp från
  minnet, och ingen okrypterad fil skrivs.
- **Bitarna:** som i 0017, med 20 bitar röst genom en riktig relay i CI.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24, i
ägarens ordning a–g, och förs in i färdplanen när underlaget är beslutat.

- **F27 – Röstmeddelanden**, efter F26a: behörigheten, inspelning och
  uppspelning i Kotlin, manifestet och CI, texterna, integritetspolicyn och
  `docs/data-safety.md`.

## Ägaren beslutar

1. Hur ljudet spelas in och upp: **(R1)** egen Kotlin-kod i minnet,
   **(R2)** `MediaRecorder` till en fil, eller **(R3)** `record` och
   `just_audio` eller `audioplayers`? Rekommenderas: (R1).
2. Format: **(K1)** AAC LC på alla telefoner, eller **(K2)** Opus från
   Android 10? Rekommenderas: (K1).
3. Största längd: **(L1)** 960 000 byte (cirka 3:54), **(L2)** 480 000
   byte (cirka 1:57) eller **(L3)** 240 000 byte (knappt 1 minut)?
   Rekommenderas: (L1), om ägaren väljer 20 bitar i 0017.
4. När appen går i bakgrunden: **(B1)** släng inspelningen, eller **(B2)**
   spara den som utkast? Rekommenderas: (B1).
5. Håll in knappen för att spela in? Ja eller nej. Rekommenderas: ja.
6. Får `RECORD_AUDIO` läggas till och CI:s kontroll ändras enligt ovan? Ja
   eller nej.
7. Godkänns texterna i appen ovan? Ja eller nej.
