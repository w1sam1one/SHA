# Släppa SHA på hemsidan och i GitHub Releases – checklista

För ägaren. Appen delas ut som en signerad APK på hemsidan och i GitHub
Releases (0014, ägarens beslut 2026-11-25). Google Play är uppskjutet; se
"Om Google Play blir aktuellt" sist. Bara ägaren bygger release, signerar,
laddar upp och delar ut (`CLAUDE.md`, "Aldrig"). Det som inte har gått att
pröva är märkt **ej verifierat**.

> **Viktigt först:** detta är en förhandsversion. Kryptot är inte granskat
> av en kryptoexpert (G6), och appen får inte delas ut till någon annan än
> ägaren förrän det är gjort, `LICENSE` är AGPL-3.0 (G8) och allt under
> "Före första utdelning" i [`ROADMAP.md`](ROADMAP.md) är klart. Appen
> hämtar aldrig i bakgrunden (0002; se punkt 7). Med valet "Också i
> bakgrunden" (0030, av från början) frågar den bara om något har kommit. App-låset döljer bara
> skärmen. Hemsidan och releasen får inte lova något annat.

## 0. Innan du börjar

- **Målnivå (targetSdk).**
  - Appen delas inte ut på Google Play (0014), men målnivån behålls som
    Play kräver: Android 16 (API 36) för nya appar och uppdateringar från
    31 augusti 2026. Källa: developer.android.com/google/play/requirements/target-sdk,
    läst 2026-10-21.
  - Lägsta nivån är Android 9 (`minSdk` 28, 0014).
  - Bygget tar värdet från Flutter (`flutter.targetSdkVersion` i
    `android/app/build.gradle.kts`). Flutter 3.47.9 ger **36**, enligt
    `packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`.
  - Kontrollera *din* installation. Mappen visas som `flutterRoot` i
    `flutter --version --machine`:
    ```sh
    grep -n "targetSdkVersion: Int" "$(dirname "$(readlink -f "$(command -v flutter)")")/../packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt"
    ```
  - Står det lägre än 36: uppgradera Flutter (`flutter upgrade`) i stället för
    att ändra filen.
- **Behörigheter.**
  - Appens eget manifest (`android/app/src/main/AndroidManifest.xml`) begär
    bara `CAMERA`, `INTERNET`, `USE_BIOMETRIC` (app-låset, 0011 (B)),
    `RECORD_AUDIO` (röstmeddelanden, 0018), `NFC` (mötet, 0026) och, för
    kontrollen i bakgrunden (0030), `POST_NOTIFICATIONS`,
    `RECEIVE_BOOT_COMPLETED` och `ACCESS_NETWORK_STATE`.
    Kameran tas via `camera` (CameraX), och
    koden läses av `zxing2` i ren Dart (0012 (C1)). `camera` lägger till
    `WRITE_EXTERNAL_STORAGE` (och `READ_EXTERNAL_STORAGE`
    följer med). Appens manifest tar bort båda. `camera` lägger också till
    `RECORD_AUDIO`, och CameraX videodel drar in media3, som lägger till
    `ACCESS_NETWORK_STATE`. De begär appen själv sedan 0018 och 0030.
    Skannern spelar ändå inte in något ljud (`enableAudio: false`) och
    använder varken video, lagring eller nätverksstatus.
  - `INTERNET` finns i debug- och profilmanifesten. Flutter behöver den där
    för utvecklingsverktygen.
  - **Det färdiga release-manifestet** kontrolleras i CI. Emulatorjobbet
    slår ihop det med `processReleaseMainManifest`, utan att bygga en
    release-APK. Steget faller om manifestet begär något annat än `CAMERA`,
    `INTERNET`, `USE_BIOMETRIC`, `RECORD_AUDIO`, `NFC`,
    `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `ACCESS_NETWORK_STATE`
    och appens egen `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`,
    eller kräver någon hårdvara (`.github/scripts/check-manifest.py`). Hur
    ditt eget release-bygge slår ihop manifestet är **ej verifierat**.
  - Kontrollera efter ditt första release-bygge. Sammanslagningsrapporten
    visar vilket bibliotek som lagt till varje post. CI hittar den där
    (`find build/app/outputs/logs`):
    ```sh
    grep -n "uses-permission" build/app/outputs/logs/manifest-merger-release-report.txt
    ```
    Eller öppna APK-filen i Android Studio (Build › Analyze APK) och läs
    manifestet.
  - Allt utöver `CAMERA`, `INTERNET`, `USE_BIOMETRIC`, `RECORD_AUDIO` och `NFC` ska stå i
    `docs/data-safety.md` och integritetspolicyn. En post som slutar på
    `.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` kommer från androidx.core
    (`androidx.core:core:1.13.1` i CI:s sammanslagningsrapport) och är
    intern för appen.
- **App-ikonen** är loggan "Länkade ringar" (F21) som adaptiv vektorikon i
  `android/app/src/main/res/mipmap-anydpi-v26/`, från
  `docs/brand/sha-ikon.svg`. Titta på den på en riktig telefon, också som
  temaikon (Android 13 och senare), innan du släpper.

## 1. Skapa signeringsnyckeln (en gång, G9)

Utanför Play är den här nyckeln **appens egen signeringsnyckel**. Varje
version måste signeras med den, annars installerar telefonerna den inte som
en uppdatering. Försvinner den måste alla användare avinstallera och
förlorar sin identitet och sina kontakter (0014, "Signeringsnyckeln").

Kommandot är det från Flutters guide (docs.flutter.dev/deployment/android),
med 4096 i stället för 2048:

```sh
keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA \
        -keysize 4096 -validity 10000 -alias upload
```

- **RSA-4096** (ägaren 2026-12-07). Flutters guide skriver 2048. 4096 gör
  signeringen lite långsammare och ändrar inget annat (**ej verifierat**
  här). En kvantdator kan i framtiden förfalska en RSA-signatur oavsett
  längd; planen för det står under "Senare: kvantsäker signering".

- Namnet `upload` och filnamnet är kvar från Play-planen, så att
  `key.properties` fungerar som förut. De spelar ingen roll för
  användarna.
- keytool frågar efter lösenord och efter namn och organisation. Skriv
  lösenorden bara i terminalen, aldrig i en chatt eller ett ärende.
- Med nyare Java blir nyckelfilen PKCS12, och då används ett och samma
  lösenord för fil och nyckel (**ej verifierat** här).
- Saknas `keytool`, använd den Java som `flutter doctor -v` visar.
- Lägg aldrig nyckelfilen i repot. `*.jks` och `*.keystore` är ignorerade,
  och `test/security/no_keys_test.dart` stoppar en nyckelfil eller
  `key.properties` som ändå läggs till.

**Säkerhetskopia** (0014):

1. Två krypterade kopior offline, på olika platser, till exempel två
   USB-minnen.
2. Lösenordet för sig, på papper eller i en lösenordshanterare, inte med
   kopiorna.
3. Prova en återställning en gång: signera ett test-APK med en kopia och
   jämför fingeravtrycket.
4. Skriv ner fingeravtrycket på papper med kopiorna.

**Fingeravtrycket.** Läs certifikatets SHA-256:

```sh
keytool -list -v -keystore ~/upload-keystore.jks -alias upload | grep "SHA256:"
```

Skriv in värdet i två former, i stället för "inte skapat än (G9)", i
`README.md`, `SECURITY.md` och `docs/hemsida.md`, i backticks: som keytool
visar det (versaler och kolon), och som `apksigner` visar det (gemener utan
kolon). Den andra formen får du med:

```sh
keytool -list -v -keystore ~/upload-keystore.jks -alias upload \
  | sed -n 's/.*SHA256: //p' | tr -d ':' | tr A-F a-f
```

```text
Signeringscertifikatets SHA-256: `AB:CD:…`

Samma värde som apksigner visar det: `abcd…`
```

`test/release/fingerprint_test.dart` stoppar ett värde som skiljer sig
mellan filerna, mellan de två formerna, eller inte ser ut som ett
fingeravtryck. Kommandona är **ej verifierade** här.

## 2. Skapa `android/key.properties`

```sh
cp android/key.properties.example android/key.properties
```

Fyll i kopian:

| Fält | Värde |
| --- | --- |
| `storeFile` | Hela sökvägen till .jks-filen, t.ex. `/home/<namn>/upload-keystore.jks` eller `C:/Users/<namn>/upload-keystore.jks`. `~` fungerar inte. Använd `/`, inte `\`, även på Windows. |
| `storePassword` | Lösenordet till nyckelfilen. Ett `\` i lösenordet skrivs `\\`. |
| `keyAlias` | `upload` |
| `keyPassword` | Lösenordet till nyckeln. Ett `\` i lösenordet skrivs `\\`. |

Filen ignoreras av git (`android/.gitignore`). Kontrollera innan du
committar något:

```sh
git check-ignore -v android/key.properties   # ska visa en .gitignore-rad
git status --short                           # key.properties får inte synas
```

## 3. Bygg

1. Höj versionen i `pubspec.yaml`: `version: 1.0.0+1` → `1.0.0+2` osv.
   Siffran efter `+` (versionCode) måste öka för **varje** version som
   delas ut. Lägg samtidigt till ett avsnitt överst i
   [`CHANGELOG.md`](../CHANGELOG.md) med samma rubrik, och byt "inte
   släppt" mot dagens datum när versionen släpps.
   `test/release/changelog_test.dart` stoppar en version som inte stämmer
   med `pubspec.yaml` eller som går bakåt.
2. **Läs diffen sedan förra releasen** innan du bygger. Allt som har
   kommit in i repot får din signatur, också det som någon annan har
   ändrat (helhetsgranskningen 2026-11, e-12):
   ```sh
   git fetch --tags
   git log --format='%h %an %s' v<förra>..HEAD   # varje commit och vem som gjorde den
   git diff --stat v<förra>..HEAD
   git diff v<förra>..HEAD -- lib/crypto android .github pubspec.yaml pubspec.lock
   ```
   Läs särskilt kryptot (`lib/crypto/`), bygget och manifestet
   (`android/`), CI (`.github/`) och beroendena. Bygg inte om något i
   listan från `--stat` är okänt för dig. Första gången, utan en tidigare tagg: läs det som har
   ändrats sedan kryptoexpertens granskning (G6).
3. Bygg från den commit som ska släppas, med en ren arbetskopia
   (**ej verifierat**: inget release-bygge har gått att göra här):
   ```sh
   git status --short        # ska vara tomt
   flutter clean && flutter build apk --release
   ```
4. Utfil: `build/app/outputs/flutter-apk/app-release.apk`, med alla
   processortyper i samma fil (**ej verifierat**, också för Olm-pluginets
   Rust-del). Byt namn till `SHA-<version>.apk`, till exempel
   `SHA-1.0.0.apk`.
5. Kontrollera signaturen mot din nyckel. `apksigner` skriver
   certifikatets SHA-256 med gemener utan kolon, keytool med versaler och
   kolon; kommandot jämför dem:
   ```sh
   want=$(keytool -list -v -keystore ~/upload-keystore.jks -alias upload \
     | sed -n 's/.*SHA256: //p' | tr -d ':' | tr A-F a-f)
   apksigner verify --print-certs SHA-1.0.0.apk | grep -q "SHA-256 digest: $want" \
     && echo OK || echo FEL
   ```
   `apksigner` finns i Android SDK:s `build-tools`. Står det `FEL`, eller
   `CN=Android Debug` i utskriften: **dela inte ut filen**. Kommandot och
   utskriften är **ej verifierade** här.
6. Räkna ut filens SHA-256:
   ```sh
   sha256sum SHA-1.0.0.apk > SHA256SUMS
   ```

**Utan `android/key.properties`** (följer av `android/app/build.gradle.kts`
och Flutters Gradle-plugin; **ej verifierat** i ett riktigt bygge):
- Gradle skriver `VARNING: android/key.properties saknas …`.
- Release-paketet blir **osignerat**. Det signeras aldrig med
  debugnyckeln, och ett osignerat paket går inte att installera.
- Är `key.properties` ofullständig eller oläslig stoppas release-bygget med
  ett meddelande som bara nämner fältnamnen. Debug- och profilbyggen
  påverkas inte.

## 4. Prova på dina egna telefoner

Installera med ADB, som inte påverkas av Googles utvecklarverifiering
(0014):

```sh
adb install -r SHA-1.0.0.apk
```

- En release-APK med din nyckel är en annan signatur än debug-byggena i
  `docs/prototyp.md`. Telefonen godtar den inte som en uppdatering av ett
  debug-bygge: avinstallera debug-bygget först, och skanna varandra igen.
- Gå igenom `docs/testprotokoll.md`.

## 5. Publicera (G11)

Först när G6, G8 och allt under "Före första utdelning" i
[`ROADMAP.md`](ROADMAP.md) är klart.

Appen ska också vara registrerad hos Google innan den släpps öppet, se
punkt 6.

1. **Tagga** den commit du byggde från: `git tag v1.0.0 && git push origin
   v1.0.0`.
2. **GitHub Release** för taggen, med:
   - texten från versionens avsnitt i `CHANGELOG.md`;
   - certifikatets SHA-256 (samma som i README) och APK-filens SHA-256;
   - `SHA-1.0.0.apk` och `SHA256SUMS` som filer.
3. **Hemsidan** (`docs/hemsida.md`, adressen bestäms i G12): lägg till
   versionen, datumet, APK-filens SHA-256 och en länk till releasen under
   "Versioner". Integritetspolicyn
   ([`integritetspolicy.md`](integritetspolicy.md)) ska finnas på hemsidan
   (G10).
4. **`CHANGELOG.md`:** byt "inte släppt" mot datumet, i en commit efter
   releasen.
5. **Skärmbilder** till hemsidan tas **bara på en emulator** (testet
   avinstallerar SHA och raderar dess data), enligt
   [`docs/butikstexter.md`](butikstexter.md), "Skärmbilder".

## 6. Googles utvecklarverifiering

- Den globala starten är i januari 2027, i appbutiker först. Google anger
  inget datum för hemsidor eller för Sverige (läst 2026-12-27).
- Under testfasen: ADB. Inget konto behövs (0014, "Ändring 2026-12-27").
- Före det öppna släppet skapar du ett fullt konto (V1: 25 dollar, foto-id
  och adressbevis) och registrerar `io.github.w1sam1one.sha` med
  certifikatets SHA-256 från punkt 1. Läs Googles sidor igen först (F9).

## 7. Lova inget som saknas

Hemsidan, releasens text, skärmbilder och butikstexter får inte påstå att raderad
historik inte går att läsa, att app-låset skyddar nyckeln eller
meddelandena på lagringen, att appen hämtar i bakgrunden eller att den har
forward secrecy (0010 (B), F4, 0002; brevlåde-ID:n har ingen forward
secrecy enligt 0004 §3 (A), och kryptot är ogranskat till G6). Det som
saknas står i appens "Teknisk information" (`lib/l10n/technical_sv.dart`)
och i `docs/granskning/`. Orden i 0002, "Formuleringar i appen", gäller
också hemsidan och releasen. `test/security/wording_test.dart` kontrollerar appens
egna texter, och `test/security/store_texts_test.dart` butikstexterna i
[`docs/butikstexter.md`](butikstexter.md): förbjudna ord, längder och
inget löfte om öppen källkod före G8, men inte om innehållet stämmer.

## Senare: kvantsäker signering (APK Signature Scheme v3.2)

Ägaren 2026-12-07, om fynd 10 i den oberoende kryptogranskningen
([`granskning/kryptogranskning-2026-12-07.md`](granskning/kryptogranskning-2026-12-07.md)):

> 10: Behåll RSA-4096 (G9). Skriv i docs/release.md en plan för APK
> Signature Scheme v3.2 (hybrid med ML-DSA) när Android 17 och apksigner
> stöder det.

**Nu, för version 1.0:** RSA-4096 enligt punkt 1. Inget mer. Signaturen
visar att appen kommer från ägaren. Den låser inte meddelandena (0027,
"Det som fortfarande är asymmetriskt"), men en förfalskad uppdatering
kan läsa det som finns i telefonen (hotmodellen, "Den som får tag i
signeringsnyckeln").

**Vad v3.2 är** (läst 2026-12-07 på
source.android.com/docs/security/features/apksigning/v3-2):

- En hybrid: varje APK signeras med **både** en klassisk nyckel (RSA eller
  ECDSA) och en kvantsäker (ML-DSA-65 eller ML-DSA-87).
- Telefonen kontrollerar den från **Android 17** (API 37). Äldre Android
  hoppar över v3.2-blocket och använder de äldre schemana, så APK:n måste
  fortfarande ha ett v3.0- eller v3.1-block signerat med dagens nyckel.
- Det räknas som ett **nyckelbyte**: de två hybridnycklarna ska vara nya,
  inte dagens nyckel, och läggs till i appens signeringshistorik. Dagens
  nyckel ska i början behålla rätten att gå tillbaka (`ROLLBACK`).
- **Ej verifierat:** vilken version av `apksigner` (Android SDK
  `build-tools`) som kan skriva v3.2 och med vilka flaggor (sidan säger
  det inte), om Flutters bygge kan göra det eller om APK:n måste signeras
  för hand, och vilket fingeravtryck `apksigner verify --print-certs` och
  appens "Teknisk information" (F14) då visar.

**Planen, i ordning.** Bara ägaren gör stegen med nycklar (`CLAUDE.md`,
"Aldrig").

1. **Vänta** tills Android 17 finns på vanliga telefoner och `apksigner`
   i `build-tools` har v3.2 dokumenterat. Läs då sidan ovan och
   `apksigner`s dokumentation igen.
2. **Ett eget beslutsunderlag först** (`docs/decisions/`, "Proposed –
   owner decides"). Ett nyckelbyte är svårt att ångra (hur `ROLLBACK`
   fungerar i praktiken är ej verifierat), och det kan ändra
   fingeravtrycken som användarna jämför med
   (README, SECURITY.md, hemsidan, releasen, F14 och
   `test/release/fingerprint_test.dart`). Underlaget ska svara på det som
   är ej verifierat ovan.
3. **Två nya nycklar** på ägarens dator: en klassisk och en ML-DSA.
   Samma skydd och säkerhetskopior som i punkt 1 (0014), nu för tre
   nycklar. Dagens RSA-nyckel behövs fortfarande för äldre telefoner.
4. **Prova först** på egna telefoner: en med Android 17 eller senare och
   en äldre. Uppdateringen ska gå att installera över den gamla appen på
   båda, och kontakterna ska finnas kvar.
5. **Publicera** de nya fingeravtrycken på samma ställen som i dag, innan
   den första hybridsignerade versionen släpps.

Fram till dess: skyddet mot en vanlig förfalskning är att nyckeln bara
finns hos ägaren och att fingeravtrycket är publicerat på flera ställen
(0014 §2). Mot en kvantdator som räknar fram nyckeln ur certifikatet
finns inget skydd före v3.2.

## Om Google Play blir aktuellt

- Kraven för Play står i [`docs/play-krav.md`](play-krav.md) och
  underlaget till Data safety i [`docs/data-safety.md`](data-safety.md).
- Play kräver Play App Signing. Lämna då **din egen** signeringsnyckel till
  Google (PEPK) i stället för att låta Google skapa en ny, så att samma app
  kan uppdateras både från Play och från hemsidan (0014).
- Butikstexterna finns i [`docs/butikstexter.md`](butikstexter.md).
