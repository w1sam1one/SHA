# 0015 – Eget namn och egen bild

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt a). Rättat
samma dag efter en oberoende granskning. Inget är byggt.

## Ägarens beslut (2026-11-30)

1. **(A1)** egen Kotlin-kod utan nytt beroende.
2. **(B1)** kontaktens bild bara i kontaktvyn.
3. **(C2)** profilen skickas utspritt över en timme.
4. **(D1)** 256 × 256 och högst 11 000 byte.
5. **(E2)** bilden efter markören i 0016.
6. Ja, profilen skickas automatiskt till en ny kontakt efter mötet.
7. Nej i första steget: alla kontakter får profilen.
8. Texterna i appen godkänner ägaren i varje PR när de byggs; PR:en listar
   dem.

## Ägarens beställning (2026-11-30)

> Eget namn och egen bild: skickas krypterat bara till kontakterna, aldrig
> till servern. EXIF tas bort. I kontaktvyn (tryck på bilden i chatten)
> visas först namnet jag gav personen, och under det personens eget namn
> och bild.

"Aldrig till servern" tolkas här som **bara krypterat genom servern**:
namnet och bilden går som vanliga Olm-meddelanden genom servern, som inte
kan läsa dem. Något annat sätt att nå kontakterna finns inte.

## Varför ett beslut behövs

- **En ny sorts meddelande.** Appen skickar i dag bara text som du själv
  skriver. En profil skickas utan att du skriver något, och den ändrar vad
  servern ser: fler paket, och kanske många på en gång.
- **Något kontakten själv påstår.** Namnet du gav vid mötet hör till en
  kontakt som är verifierad i person (0001, D1). Kontaktens eget namn och
  bild har ingen kontrollerat. Visas de på fel ställe kan en kontakt se ut
  som någon annan.
- **Bilden måste göras om på telefonen** så att platsuppgifter inte följer
  med. Det kräver antingen egen kod mot Androids API eller ett nytt
  beroende.
- **Bilden hämtas om vid varje hämtning** i 48 timmar (se "Fakta"). Det
  påverkar ordningen mot 0016.

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Kontakten har i dag bara namnet du skrev** vid mötet (`OlmContact.name`,
  `lib/crypto/src/olm_service.dart:44-65`; `Contact.name`,
  `lib/features/contacts/contacts_store.dart:24`). Det finns inget eget
  namn och ingen bild.
- **Chattens huvud** visar en rund bild med initialer och en färg ur
  identiteten (`ContactAvatar`, `lib/ui/avatar.dart:18-55`;
  `lib/features/chat/chat_screen.dart:91-95`). Det finns ingen kontaktvy,
  och inget händer när man trycker på bilden.
- **Texten i ett Olm-meddelande** är JSON `{"v":3,"id":…,"t":…,"m":…}`
  (`lib/features/chat/message_payload.dart:3-34`). Allt som saknar de
  fälten visas som ett meddelande som inte kunde läsas
  (`lib/features/chat/messaging_service.dart:59-71`). En profil behöver ett
  nytt fält, och appen måste känna igen det innan något visas.
- **Olm tar bara text** (`String`, 0004 §4), så en bild måste kodas, till
  exempel som base64. Det gör den 4/3 så stor.
- **Hinkarna** är 256, 1 024, 4 096, 16 384 och 65 536 byte
  (`lib/crypto/src/padding.dart:11`, `lib/crypto/src/olm_padding.dart:22-34`).
  Hinken 16 384 ger ett paket på 16 451 byte (typ 1) eller 16 558 byte
  (typ 0), och hinken 65 536 ger 65 603 respektive 65 710 byte (0004 §4,
  tabellen).
- **Hämtning raderar inget.** Relayn lämnar ut alla paket i brevlådan vid
  varje hämtning, tills de går ut efter 48 timmar (`relay/relay.go:120-163`,
  `relay/store.go:99-118`, `relay/limits.go:41`). Appen hämtar allt och
  känner igen dubbletterna först efter nedladdningen
  (`lib/features/transport/transport.dart:359-383`).
- **Kameran** används bara av skannern, med `enableAudio: false`
  (`lib/features/qr/qr_camera.dart:106`). Butikstexterna lovar "Kameran
  används bara för att skanna QR-koder." (`docs/butikstexter.md:71`, `:106`),
  och integritetspolicyn säger samma sak (`docs/integritetspolicy.md:53-54`).
- **Valvet** krypterar varje post direkt med Keystore-nyckeln, i StrongBox om
  telefonen har det
  (`android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt:66-83`,
  `:205-224`). Hela tillståndet är en post på cirka 850 KiB (0010, "Fakta"),
  och en skrivning får ta högst 300 ms (0005).
- **`MainActivity` är en `FlutterActivity`** med egna kanaler i Kotlin och
  `onActivityResult` (`android/app/src/main/kotlin/se/sha/sha/MainActivity.kt`).
  En bildväljare kan alltså startas med en vanlig intent, utan bibliotek.
- **`minSdk` är 28** (`android/app/build.gradle.kts:76`).

### Räknat

- **Bilden i en hink på 16 384:** 11 000 byte blir 14 668 tecken base64.
  Med resten av JSON-texten (cirka 300 byte) ryms det i 16 383 byte. Ett
  paket på 16 451 byte, lika stort som ett långt textmeddelande.
- **Vad det kostar att hämta om bilden** tills markören i 0016 finns. Paketet
  ligger i dagens brevlåda, som hämtas i 48 timmar:

  | Intervall | Hämtningar på 48 h | Data per kontakt och bildändring |
  | --- | --- | --- |
  | 5 sekunder (0016) | 34 560 | cirka 570 MB |
  | 1 minut | 2 880 | cirka 47 MB |
  | 5 minuter (standard) | 576 | cirka 9,5 MB |

### Läst på nätet (2026-11-30)

- **Androids bildväljare** (Photo Picker): finns på Android 11 och senare
  som får Googles systemuppdateringar. Android 4.4–10 kan få en
  bakåtporterad väljare genom Google Play-tjänster, men bara om appen lägger
  till en post `com.google.android.gms.metadata.ModuleDependencies` i
  manifestet. Annars används `ACTION_OPEN_DOCUMENT`, som finns från Android
  4.4. Appen får bara tillgång till de bilder användaren väljer. Väljaren
  kan också visa bilder från molntjänster.
  <https://developer.android.com/training/data-storage/shared/photo-picker>
- **`ImageDecoder`** finns från API 28, och **`Bitmap.CompressFormat.JPEG`**
  från API 1.
  <https://developer.android.com/reference/android/graphics/ImageDecoder>,
  <https://developer.android.com/reference/android/graphics/Bitmap.CompressFormat>
- **pub.dev** (API och poängsida, 2026-11-30):
  - `image` 4.13.1, MIT, utgivare taosengine.com, publicerad 2026-11-14.
    Drar in `archive` 4.7.1 (MIT), som drar in `posix` 6.5.4 (MIT, utgivare
    onepub.dev) och `ffi` (redan i låsfilen).
  - `image_picker` 1.2.4, Apache-2.0 och BSD-3-Clause, utgivare flutter.dev.
  - `flutter_image_compress` 2.5.1, MIT, utgivare fluttercandies.com.

### Ej verifierat

- Att `Bitmap.compress(JPEG)` skriver en fil utan EXIF, XMP och andra
  metadata. Det brukar sägas, men det är inte provat här. Testet nedan
  avgör det.
- Att `ImageDecoder` vrider bilden enligt EXIF-orienteringen. Gör den inte
  det, läses orienteringen med `android.media.ExifInterface` (i Android,
  inget bibliotek) och bilden vrids innan den görs om.
- Vilka format en viss telefon kan avkoda (HEIC finns inte på alla).
- Hur stor en bild på 256 × 256 bildpunkter blir som JPEG: uppskattat 8–20
  KB beroende på kvalitet, **ej mätt**.
- Hur snabbt valvet skriver en bild på en telefon med StrongBox (F6, avsnitt
  7, är inte kört).
- Flutters avkodare för mottagna bilder (Skia i Flutters motor) som yta för
  angrepp: inte granskad här.

## Så skulle det fungera

1. **Inställningar, avsnittet "Om dig":** ett namn (högst 40 tecken) och en
   bild. Båda är frivilliga. Bilden väljs med Androids bildväljare.
2. **Bilden görs om på telefonen** innan den sparas: den avkodas, vrids
   rätt, beskärs till en kvadrat, skalas till 256 × 256 och sparas som JPEG.
   Kvaliteten sänks stegvis tills filen är högst 11 000 byte. Bara den nya
   filen sparas; originalet kopieras aldrig in i appen.
3. **Profilen är ett vanligt Olm-meddelande** till varje kontakt, med ett
   nytt fält, till exempel `{"v":3,"id":…,"t":…,"p":{"n":"Sara","b":"<base64>","r":7}}`.
   `r` är ett löpnummer, och mottagaren behåller den profil som har högst
   nummer. Ingen ny kryptografi: samma session, samma utfyllnad.
4. **När den skickas:** när du ändrar namn eller bild, och en gång till en
   ny kontakt efter mötet (se alternativ C).
5. **Aldrig i QR-koden.** QR-koden är offentlig och kan fotograferas (0004
   §1). Namnet och bilden går bara genom Olm.
6. **Hos mottagaren** sparas namnet och bilden i en egen valvpost med
   slumpat namn, som historiken (0010 (B)), inte i tillståndets post.
7. **Kontaktvyn** öppnas när du trycker på bilden eller namnet i chattens
   huvud:
   - överst, stort: namnet du gav personen;
   - under det, märkt som personens eget val: personens namn och bild;
   - sedan "Verifierad i person" och datumet, som i dag.
8. **Namnet du gav används överallt annars:** i listorna, i chattens huvud
   och i alla texter med `<namn>` (0004 §10). Personens eget namn ersätter
   det aldrig.
9. **Namnet rensas:** styrtecken och tecken som vänder textens riktning
   (till exempel U+202E) tas bort. Det stoppar inte bokstäver som ser
   likadana ut i olika alfabet, till exempel kyrilliskt "а" och latinskt
   "a". Ett eget namn kan alltså ändå se ut som någon annans. Det är ett av
   skälen till att det bara visas märkt, under namnet du gav.

## Alternativ

### A. Hur bilden väljs och görs om

- **(A1) Egen Kotlin-kanal mot Androids API.** Bildväljaren startas med en
  intent: `MediaStore.ACTION_PICK_IMAGES` där den finns, annars
  `ACTION_OPEN_DOCUMENT`. Bilden görs om med `ImageDecoder`, `Bitmap` och
  `Bitmap.compress(JPEG)`.
  - Inget nytt beroende. Samma mönster som `AppSignatureChannel` och
    `AppLockChannel`.
  - Avkodningen sker i Androids egen kod. Bilden kommer från din egen
    telefon och du väljer den själv, men väljaren kan lämna vilken fil som
    helst, också från en molntjänst, och Androids avkodare läser den. Risken
    är mindre än för filer från andra, men inte noll.
  - Kostnad: uppskattat 200–300 rader Kotlin och Dart, och ett test på
    emulatorn. Telefoner kan bete sig olika (format, orientering).
- **(A2) `image` 4.13.1 i ren Dart** för omgörningen, och bildväljaren som i
  (A1).
  - Samma resultat på alla telefoner, och minnessäker avkodning.
  - Tre nya paket (`image`, `archive`, `posix`). Långsammare (ej mätt).
- **(A3) `image_picker` 1.2.4 och `flutter_image_compress` 2.5.1.**
  - Minst egen kod.
  - `image_picker_android` lägger till posten för Play-tjänster (0012,
    "Behörigheter i (C)"), och komprimeringen är maskinkod. Rekommenderas
    inte, av samma skäl som i 0012.
- **(A4) Ta bilden med appens kamera** (`camera` finns redan).
  - Inget nytt beroende.
  - Men `takePicture` skriver en fil (var och med vilka metadata är **ej
    läst**), och löftet att kameran bara används för QR-koder måste ändras.
    Rekommenderas inte i första steget.

### B. Var kontaktens egen bild visas

- **(B1) Bara i kontaktvyn.** Chattens huvud och listorna har initialerna
  som i dag.
  - En kontakt kan inte få sin chatt att se ut som någon annans i listan.
- **(B2) Också i chattens huvud och i listorna**, i stället för initialerna.
  Namnet är fortfarande det du gav.
  - Lättare att känna igen. Men en kontakt kan välja en bild på någon
    annan, och den syns då där du väljer vem du skriver till.

Ägaren skrev "tryck på bilden i chatten". Med (B1) är bilden i chattens
huvud fortfarande initialerna, och kontaktvyn öppnas när man trycker på
dem. Menade ägaren att kontaktens egen bild ska synas i chatten är det
(B2).

### C. När profilen skickas

- **(C1) Direkt till alla kontakter.**
  - Enklast.
  - Men servern ser en skur av lika stora paket från samma IP-adress till
    alla dina kontakters brevlådor inom några sekunder. Den får veta hur
    många kontakter du har, och att just de brevlådorna får paket från
    dig.
- **(C2) Till varje kontakt vid en slumpad tid inom en timme**, medan appen
  är öppen. Hinner appen stängas skickas resten nästa gång den öppnas.
  - Skuren försvinner. Samma IP-adress kopplar ändå ihop paketen över
    timmen.
- **(C3) Bara med nästa meddelande du skickar** till kontakten.
  - Ingen extra trafik.
  - Men en kontakt du sällan skriver till får aldrig se ändringen.

Profilen till en ny kontakt efter mötet hjälper också 0004 §8 (b): den
nya sessionen används snabbt, så engångsnyckeln kan städas. Skickas den
direkt kan servern se att två nya brevlådor får sina första paket samtidigt,
kanske från samma nät. Därför gäller (C2) också här.

### D. Bildens storlek

- **(D1) 256 × 256, högst 11 000 byte**, ett paket i hinken 16 384.
- **(D2) Högst 48 000 byte**, ett paket i hinken 65 536. Skarpare bild,
  men fyra gånger mer att hämta om (tabellen ovan), och paketet ser ut som
  en bit av en bild (0017).

### E. Ordningen mot 0016

- **(E1) Bygg allt nu.** Tills markören i 0016 finns hämtas bilden om vid
  varje hämtning: cirka 9,5 MB per kontakt och bildändring med 5 minuter.
- **(E2) Namnet och kontaktvyn nu, bilden när markören i 0016 finns.**
  Markören byggs då som första steg i 0016, före resten av det.

## Rekommendation

**(A1), (B1), (C2), (D1) och (E2).**

- (A1) håller appen fri från nya beroenden och från Play-tjänster.
- (B1) följer "säkerhet före bekvämlighet": det namn och den bild som styr
  vem du tror att du skriver till är de du själv har kontrollerat.
- (C2) tar bort skuren utan att kräva att du skriver.
- (D1) och (E2) håller nere det som hämtas om.

## Nya beroenden

**Inga med (A1).** Allt finns i Android (API 28) och Flutter.

Om ägaren hellre vill slippa Kotlin-koden:

| Paket | Exakt version | Licens | Drar in | Går ihop med AGPL-3.0 (0012) |
| --- | --- | --- | --- | --- |
| `image` | 4.13.1 | MIT | `archive` 4.7.1 (MIT), `posix` 6.5.4 (MIT) | Ja |
| `image_picker` | 1.2.4 | Apache-2.0, BSD-3-Clause | plattformspaket, post för Play-tjänster | Ja, men rekommenderas inte |
| `flutter_image_compress` | 2.5.1 | MIT | maskinkod för Android | Ja, men rekommenderas inte |

Licenserna är lästa på pub.dev 2026-11-30, inte i paketens egna filer, och
inget är provat med `flutter pub get`. 0012 säger att MIT, BSD-3-Clause och
Apache-2.0 inte krockar med AGPL-3.0.

Vad det kostar att slippa dem: Kotlin-kanalen och ett emulatortest, och
risken att någon telefon avkodar annorlunda.

## Vad kryptoexperten behöver granska

**Inget här är ny kryptografi.** Profilen är ett vanligt Olm-meddelande på
en befintlig session, med samma utfyllnad. Bygget behöver inte vänta på
granskningen och behöver ingen märkning `OGRANSKAT`.

Frågor till listan i `docs/granskning/fragor.md` (G6):

1. Profilen skickas automatiskt, utan att användaren skriver. Är det
   godtagbart att det första paketet efter ett möte kommer inom en timme
   (C2), eller visar det servern för mycket om när två personer möttes?
2. Ska profilpaketen alltid ligga i samma hink, så att ett paket med bara
   namn inte går att skilja från ett med bild? Med (D1) ligger ett paket
   med bild i hinken 16 384 och ett med bara namn i 256.
3. Mottagaren avkodar en bild som kontakten har valt, med Flutters
   avkodare. Det hör till granskningen av Flutter/Dart-lagret (F1), inte
   till kryptot, men står här så att den inte glöms.

## Vad servern ser och lär sig

- **Ett paket per kontakt** för varje ändring, i hinken 16 384 (med bild)
  eller 256 (bara namn). Det ser ut som ett meddelande.
- **Inget namn och ingen bild:** de är krypterade med Olm.
- **Med (C1)** en skur som visar antalet kontakter. **Med (C2)** är paketen
  utspridda över en timme, men samma IP-adress kopplar ändå ihop dem.
- **Efter ett möte** ett paket inom en timme till den nya kontaktens
  brevlåda.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting nytt med (A1). Bildväljaren behöver ingen
  behörighet. Posten för Play-tjänsternas bakåtporterade väljare läggs
  **inte** till; Android 9 och 10 får `ACTION_OPEN_DOCUMENT` i stället.
  `.github/scripts/check-manifest.py` kontrollerar sedan #85 också
  `allowBackup`, `usesCleartextTraffic` och att varje komponent säger
  `exported`, men en `service` med det namnet och `exported="false"` skulle
  gå igenom. Ett eget test bör stoppa den.
- **Integritetspolicyn** (`docs/integritetspolicy.md`), ett nytt stycke på
  svenska och engelska: ditt namn och din bild är frivilliga, skickas
  krypterade bara till dina kontakter, servern kan inte läsa dem, och bilden
  görs om så att platsuppgifter inte följer med. Under "På din telefon":
  kontakternas egna namn och bilder.
- **Data safety** (`docs/data-safety.md`): "Namn" och "Foton" skickas till
  kontakterna, krypterade från telefon till telefon. Samma fråga om Googles
  undantag som redan står under "Förslag till svar". Under "Vad som sparas
  på telefonen": din profil och kontakternas.
- **Butikstexterna:** "Kameran används bara för att skanna QR-koder" gäller
  fortfarande med (A1).
- **"Teknisk information":** ett stycke om profilen, och om att kontaktens
  eget namn och bild inte är kontrollerade.

## Texter i appen (förslag, ägaren godkänner)

Enligt 0002, "Formuleringar i appen". Inga ord från
`test/security/wording_test.dart`.

- **Inställningar, "Om dig":** "Ditt namn och din bild skickas krypterade
  till dina kontakter. Servern kan inte läsa dem. Båda är frivilliga."
- **Under bilden:** "Appen gör om bilden innan den sparas. Den blir mindre,
  och platsuppgifter och annan information i bildfilen följer inte med."
- **När bilden tas bort:** "Dina kontakter får veta att du har tagit bort
  bilden. Den som redan har fått den kan ha sparat den, till exempel genom
  att fotografera skärmen."
- **Kontaktvyn:** rubrikerna "Namnet du gav" och "Kallar sig", och under
  personens namn och bild: "Det här har `<namn>` valt själv. Det är inte
  kontrollerat."

Löftet om platsuppgifter får bara stå i appen om testet nedan finns och är
grönt.

## Så testas det

- **Profilen:** kodning och avkodning; högst löpnummer vinner och ett äldre
  ignoreras; en profil visas aldrig som en bubbla i chatten; namnet rensas
  från styrtecken och U+202E; längdgränsen.
- **Storleken:** en bild på 11 000 byte, kodad som profil, hamnar i hinken
  16 384 (`OlmPadding`).
- **Omgörningen, på emulatorn:** en JPEG med GPS i EXIF, orienteringen 6
  och ett XMP-block ger en fil utan APP1- och APP13-segment, utan texterna
  `Exif` och `http://ns.adobe.com/xap`, vriden rätt (kontroll av
  bildpunkter) och högst 11 000 byte. Samma för en PNG.
- **Mutation:** att skicka originalet utan omgörning får testet att falla.
- **Kontaktvyn (widgettest):** namnet du gav står först, personens eget
  namn under och märkt; listorna och chattens huvud visar namnet du gav även
  när personens eget namn är ett annat.
- **(C2):** med en låtsasklocka får varje kontakt sitt paket en gång inom
  timmen, och aldrig två i samma sekund.
- **Lagringen:** kontaktens bild ligger i en egen valvpost, och
  `resetIdentity()` tar bort den.
- `no_logging_test` och `wording_test` gäller som förut, och läser de nya
  texterna.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24, i
ägarens ordning a–g, och förs in i färdplanen när underlaget är beslutat.

- **F24a – Eget namn och kontaktvyn**, utan bild.
- **F24b – Egen bild**, efter markören i 0016 (F25a).
- Integritetspolicyn, `docs/data-safety.md` och "Teknisk information" i
  samma PR som respektive del.

## Ägaren beslutar

1. Hur bilden väljs och görs om: **(A1)** egen Kotlin-kod utan nytt
   beroende, **(A2)** `image` 4.13.1, **(A3)** `image_picker` och
   `flutter_image_compress`, eller **(A4)** appens kamera? Rekommenderas:
   (A1).
2. Var kontaktens egen bild visas: **(B1)** bara i kontaktvyn, eller
   **(B2)** också i chattens huvud och listorna? Rekommenderas: (B1).
3. När profilen skickas: **(C1)** direkt, **(C2)** utspritt över en timme,
   eller **(C3)** med nästa meddelande? Rekommenderas: (C2).
4. Bildens storlek: **(D1)** 256 × 256 och högst 11 000 byte, eller
   **(D2)** högst 48 000 byte? Rekommenderas: (D1).
5. Ordningen: **(E1)** allt nu, eller **(E2)** bilden efter markören i
   0016? Rekommenderas: (E2).
6. Ska profilen skickas automatiskt till en ny kontakt efter mötet? Ja
   eller nej. Rekommenderas: ja.
7. Ska du kunna välja vilka kontakter som får din profil? Ja eller nej.
   Rekommenderas: nej i första steget (alla kontakter får den).
8. Godkänns texterna i appen ovan? Ja eller nej.
