# 0023 – Notiser (G14)

Status: **Beslutat av ägaren 2026-11-30: (D) vänta** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (F17, "Notiser"; G14
i [`docs/ROADMAP.md`](../ROADMAP.md)). Inget är byggt. Det rekommenderade
alternativet ändrar inget i `lib/crypto/`.

## Ägarens beslut (2026-11-30)

1. **(D) vänta.** Inga notiser än.

Senare, när relayn är i drift (G2), skriver Claude ett eget underlag om
notiser utan Google, till exempel UnifiedPush. Frågorna 2–13 gäller inte
nu.

## Ägarens beställning (2026-11-30)

> Notiser: av från början. När de slås på är "Visa inte innehåll"
> standard. Skriv tydligt att de bara fungerar medan appen kör.

## Varför ett beslut behövs

- **En ny behörighet.** Från Android 13 kräver notiser behörigheten
  `POST_NOTIFICATIONS`. CI släpper i dag bara igenom `CAMERA`, `INTERNET`
  och `USE_BIOMETRIC` (`.github/scripts/check-manifest.py:31-36`).
- **Appen hämtar bara när den är framme.** "Målet" i `CLAUDE.md` säger
  "Appen hämtar själv, bara när den är öppen" (`CLAUDE.md:30-34`), och 0002
  och 0004 §9 säger samma sak (`docs/decisions/0002-transport-v1.md:33`,
  `docs/decisions/0004-olm-integration-design.md:747-748`). En notis om
  ett nytt meddelande kan då bara komma medan appen är framme. Annars måste
  hämtningen fortsätta i bakgrunden, och det får bara ägaren bestämma.
- **Innehåll utanför appen.** Android visar notisen, utanför app-låset och
  `FLAG_SECURE`. Vad den får visa ändrar vad appen lovar.
- **Mer metadata till servern**, om appen hämtar i bakgrunden.

## Fakta

### Läst i repot (2026-11-30, `main` efter #89)

- **Transporten stoppar när appen inte är framme.** `TransportLifecycle`
  kör den "only while the app is in front (0002)", och anropar `pause()`
  för varje läge utom `resumed`
  (`lib/features/transport/transport_lifecycle.dart:6-8`, `:36-42`).
  `pause()` stoppar alla timers (`lib/features/transport/transport.dart:200`).
- **Valvet fungerar bara när telefonen är upplåst.** Valvets nyckel skapas
  med `setUnlockedDeviceRequired(true)`
  (`android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt:225`).
  - "Låst" betyder det som `KeyguardManager.isDeviceLocked()` säger: att
    telefonen kräver skärmlåset för att öppnas igen. En telefon som hålls
    upplåst av Smart Lock, eller som inte har något skärmlås, räknas inte
    som låst.
  - Enligt Androids dokumentation gäller kravet från Android 12 också
    kryptering med en symmetrisk nyckel. På Android 11 och äldre gällde det
    bara dekryptering, så där går det att spara medan telefonen är låst.
  - Ett mottaget meddelande sparas i valvet innan det visas
    (`lib/crypto/src/olm_service.dart:258-259`, 0004 §6).
  - Transporten räknar redan med att en runda misslyckas när telefonen är
    låst (`transport.dart:424`).
  - **Slutsats, ej provad:** på Android 12 och senare kan appen inte ta
    emot ett meddelande medan telefonen är låst, även om den hämtar. Där
    kan notiser alltså bara komma medan telefonen är upplåst, om inte
    ordningen i 0004 §6 eller valvet ändras. Det rör kryptot, och föreslås
    inte här. På Android 9–11 kan mottagningen fungera med låst telefon
    (ej provat).
- **`FLAG_SECURE`** sätts på appens fönster
  (`android/app/src/main/kotlin/se/sha/sha/MainActivity.kt:18-23`). Enligt
  Androids dokumentation skyddar flaggan "the content of the window".
  Notiser ritas av Android, inte i appens fönster.
- **App-låset döljer bara appens skärm**
  (`lib/features/lock/app_lock.dart:97-99`). En notis syns utanför appen,
  också när SHA är låst.
- **Ingen loggning:** `test/security/no_logging_test.dart` stoppar loggning
  i Dart (`:16-28`) och i Kotlin (`:98-111`).
- **Egen Kotlin-kod:** appen har tre egna kanaler mot Android, för valvet,
  låset och signaturen, utan bibliotek (`MainActivity.kt:26-38`). Notiser
  kan byggas på samma sätt.
- **Notisikonen** `ic_stat_sha` finns i F21, på grenen `pm/f21-appikon`
  (`android/app/src/main/res/drawable/ic_stat_sha.xml`): "Not used until
  there are notifications (G14)". Den är inte på `main` än.
- **minSdk är 28** (`android/app/build.gradle.kts:76`). targetSdk är
  Flutters standard (`:77`), som är 36 i Flutter 3.47.7
  (`packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt:34`).
  Notiskanaler finns alltså alltid, och `POST_NOTIFICATIONS` gäller på
  Android 13 och senare.
- **Texter som säger att det inte finns notiser eller hämtning i
  bakgrunden:**
  - i appen: `lib/features/settings/server_settings_page.dart:134-135`
    ("Appen hämtar bara när den är öppen … Inga notiser.") och
    `lib/ui/technical_info_sheet.dart:115` ("Appen hämtar bara när den är
    öppen"). Meningen om servern på `:99-101` ("skickar inga notiser")
    stämmer fortfarande;
  - butikstexterna: `docs/butikstexter.md:61` och `:96` ("Det finns inga
    notiser." och "There are no notifications.");
  - `README.md:128-135`, `docs/data-safety.md:17` och `:21-24`,
    `docs/release.md:12-13` och `:244-249` (får inte lova att appen hämtar i
    bakgrunden);
  - `docs/testprotokoll.md:62` (steg 4.6: inget hämtas i bakgrunden).
- **Hämtningen i dag:** tre brevlådor per kontakt, dagens, gårdagens och
  förrgårdagens (`lib/features/chat/messaging_service.dart:103-110`), och
  varje hämtning är ett eget anrop med en ny anslutning
  (`lib/features/transport/relay_client.dart:121-133`).

### Läst i Androids dokumentation (developer.android.com, 2026-11-30)

- **`POST_NOTIFICATIONS`** ("Notification runtime permission"):
  - en behörighet som användaren ger medan appen körs, från Android 13
    (API 33);
  - i en nyinstallerad app är notiserna avstängda tills användaren säger
    ja. Med targetSdk 33 eller högre bestämmer appen när frågan visas;
  - "Don't allow" stänger alla appens notiskanaler;
  - en förgrundstjänst kräver inte behörigheten, men utan den syns
    tjänstens notis bara i "Task Manager", inte bland notiserna.
- **Låsskärmen** ("Create a notification", "Set lock screen visibility"):
  - `VISIBILITY_PUBLIC` visar hela notisen;
  - `VISIBILITY_PRIVATE` visar bara ikon och rubrik, eller en egen
    offentlig version (`setPublicVersion`);
  - `VISIBILITY_SECRET` visar ingenting;
  - användaren kan alltid begränsa mer i telefonens inställningar.
- **Android 15** döljer notisernas innehåll när skärmen delas, och visar då
  den offentliga versionen om det finns en ("Behavior changes: all apps",
  Android 15).
- **Förgrundstjänster** ("Foreground service types", "Foreground service
  timeouts", "Restrictions on starting a foreground service from the
  background"):
  - Från Android 14 måste varje tjänst ha en typ i manifestet, med
    behörigheten `FOREGROUND_SERVICE` och en behörighet för typen.
  - **`dataSync`**, för till exempel "Fetch data" och "Data upload or
    download", med `FOREGROUND_SERVICE_DATA_SYNC`.
    - **Gränsen på 6 timmar per dygn** gäller när appen har targetSdk 35
      eller högre (SHA har 36) **och** telefonen har Android 15 eller
      senare. Då anropar Android `onTimeout()`, som kom i Android 15, och
      tjänsten måste stoppa inom några sekunder. Tiden börjar om när
      användaren tar fram appen.
    - På Android 9–14 finns ingen sådan gräns.
    - Med targetSdk 35 eller högre får en `dataSync`-tjänst inte startas
      från `BOOT_COMPLETED`.
  - **`specialUse`**, för fall som ingen annan typ täcker, med
    `FOREGROUND_SERVICE_SPECIAL_USE` och en förklaring i manifestet
    (`PROPERTY_SPECIAL_USE_FGS_SUBTYPE`), som Google granskar i Play
    Console. Dokumentationen nämner ingen tidsgräns.
  - **Google Play** kräver troligen en deklaration i Play Console för
    varje typ av förgrundstjänst som appen använder, med en film som visar
    funktionen, inte bara för `specialUse`. Det bygger på sökresultat;
    Googles sida på support.google.com är spärrad i molnmiljön och **ej
    läst**. Play är uppskjutet (0014).
  - **`remoteMessaging`**: "Transfer text messages from one device to
    another. Assists with continuity of a user's messaging tasks when they
    switch devices." Beskrivningen gäller byte mellan enheter. Om den
    passar SHA är **ej prövat**.
  - Från Android 12 får en app inte starta en förgrundstjänst medan den är
    i bakgrunden, med några undantag. Medan appen är framme går det.
  - Från Android 14 kan användaren svepa bort tjänstens notis, utom när
    telefonen är låst ("Behavior changes: all apps", Android 14).
- **Tillbaka-knappen:** på Android 11 och äldre avslutar tillbaka-knappen
  startaktiviteten. Från Android 12 flyttas den i stället till bakgrunden
  ("Behavior changes: all apps", Android 12). `MainActivity` är en
  `FlutterActivity` (`MainActivity.kt:13`), och Flutters motor hör till
  aktiviteten.
- **En app i bakgrunden utan tjänst** är en "cached process", som Android
  kan döda när som helst och som ska sluta arbeta ("Processes and app
  lifecycle"). Från Android 14: "Shortly after an app process enters a
  cached state, background work is disallowed" ("Behavior changes: all
  apps", Android 14).
- **WorkManager och JobScheduler** kör periodiskt arbete tidigast var 15:e
  minut ("Define work requests"; `JobInfo.getMinPeriodMillis`). I Doze
  väntar arbetet till Dozes underhållsfönster. WorkManager vore dessutom
  ett nytt beroende (`androidx.work`).
- **Doze** stänger av nätet för appar ("Optimize for Doze and App
  Standby"). Enligt AOSP-källan får en process med förgrundstjänst ändå
  använda nätet i Doze (`NetworkPolicyManager.java`,
  `isProcStateAllowedWhileIdleOrPowerSaveMode` och
  `FOREGROUND_THRESHOLD_STATE`). Läst i spegeln aosp-mirror på GitHub,
  **ej provat** på en telefon.
- **Androids notishistorik** (AOSP-källan i aosp-mirror):
  - När historiken är påslagen sparar Android notisens rubrik och text i
    ett dygn (`NotificationManagerService.java:3531-3541`,
    `NotificationHistoryDatabase.java:56`), i användarens krypterade
    lagring.
  - Bara notiser som larmar, till exempel med ljud, vibration eller en ruta
    överst, sparas (`maybeRecordInterruptionLocked`,
    `NotificationManagerService.java:3523-3531`). En tyst notis sparas
    inte.
  - Det är notisens egen rubrik och text som sparas, inte den offentliga
    versionen.
  - Historiken är avstängd från början (`NOTIFICATION_HISTORY_ENABLED`,
    `NotificationHistoryManager.java:427`).
  - Spegeln kan vara äldre än Android 15 och 16, och tillverkarna kan ha
    ändrat det.
- **Appar med tillgång till notiser** (`NotificationListenerService`, till
  exempel appar för klockor) får varje notis från Android, om användaren
  har gett dem tillgång.

### Paket på pub.dev (2026-11-30)

- **`flutter_local_notifications` 23.0.4** (2026-11-23, utgivare
  dexterx.dev, BSD-3-Clause):
  - drar in `timezone`, `clock`,
    `flutter_local_notifications_platform_interface` 13.0.0 och paket för
    Linux, Windows och webben;
  - på Android: `androidx.core:core` 1.19.0 (appen har 1.13.1,
    `assets/licenses/android.txt:23`), `androidx.media:media` 1.1.0 och
    `com.google.code.gson:gson` 2.12.0;
  - kräver "core library desugaring" (`desugar_jdk_libs` 2.1.4) och
    `compileSdk` 37 i appen enligt README. Flutter 3.47.7 har 36 som
    standard;
  - lägger till `VIBRATE` och `POST_NOTIFICATIONS` i manifestet.
- **`flutter_foreground_task` 11.0.3** (MIT): en förgrundstjänst för
  Flutter. Drar in `shared_preferences`.
- **`workmanager` 0.10.10** (MIT): WorkManager, med minst 15 minuter.

Licenserna går att kombinera med AGPL-3.0 (0012), men paketen ger mer kod,
fler Android-bibliotek och fler behörigheter än det som behövs.

### Ej verifierat

- Inget av detta är provat på en telefon eller i emulatorn.
- Att Dart-koden fortsätter att köra när appen är i bakgrunden och en
  förgrundstjänst håller processen vid liv.
- Att Flutters motor försvinner med aktiviteten när appen sveps bort, och
  på Android 9–11 också när användaren trycker tillbaka (Flutters standard,
  från minnet). Tjänsten och dess notis kan då ligga kvar fast Dart har
  stannat, om inte tjänsten stoppas samtidigt (se (C)).
- Att tiden med låst telefon räknas in i Androids 6 timmar. Tjänsten är
  fortfarande en förgrundstjänst medan den pausar, så troligen gör den
  det.
- **Fel i Android 12–14** enligt dokumentationen för
  `setUnlockedDeviceRequired`, som gäller hela appen och inte bara
  notiserna:
  - utan ett säkert skärmlås fungerar en sådan nyckel inte alls, och den
    raderas när skärmlåset tas bort;
  - en upplåsning med "svag" biometri, till exempel ansiktet på många
    telefoner, gör inte nyckeln användbar igen.

  Felen är rättade i Android 15. Hur de påverkar SHA ska provas på
  telefoner med Android 12–14 i G3.
- Hur tillverkarnas egna batterisparlägen, till exempel hos Samsung och
  Xiaomi, behandlar tjänsten.
- Batteriet: **ej mätt**.
- Om en klocka eller en annan app som läser notiser får mer än det som står
  i notisen.
- Androids sidor på source.android.com och support.google.com är spärrade
  i molnmiljön. Notishistoriken är läst i AOSP-källan.

## Vad "medan appen kör" betyder i praktiken

| Läge | I dag | Med (C) nedan |
| --- | --- | --- |
| SHA är framme | Hämtar | Hämtar |
| SHA i bakgrunden, telefonen upplåst | Hämtar inte: transporten stoppar direkt | Hämtar, och notisen "SHA hämtar meddelanden" syns |
| Telefonen låst | Hämtar inte | Hämtar inte (förslag): på Android 12 och senare kan valvet inte spara |
| SHA bortsvept ur "senaste appar", eller tillbaka-knappen på Android 9–11 | Hämtar inte | Hämtar inte: tjänsten stoppar med appen |
| Efter omstart av telefonen | Hämtar inte förrän SHA öppnas | Samma |
| 6 timmar sedan SHA senast var framme, också med låst telefon | – | SHA stoppar tjänsten själv och säger till, på alla Android-versioner. På Android 15 och senare gör Android det också |

Utan en förgrundstjänst fryser Android appen strax efter att den har
lämnat skärmen (Android 14). WorkManager kör tidigast var 15:e minut, när
Android själv väljer, och är inte "medan appen kör".

## Alternativ

- **(A) Notiser bara medan appen är framme.** Till exempel när ett
  meddelande kommer i en annan chatt än den som är öppen.
  - Inget i "Målet" ändras.
  - `POST_NOTIFICATIONS` behövs ändå, på Android 13 och senare.
  - Men nyttan är liten. Appen visar redan nya meddelanden i
    chattlistan, och en ruta inne i appen behöver ingen behörighet.
- **(B) Hämtningen fortsätter en kort stund efter att appen har lämnat
  skärmen**, tills Android fryser eller dödar processen.
  - Opålitligt: ibland några sekunder, ibland några minuter, och olika
    mellan telefoner. Texten "fungerar bara medan appen kör" blir svår att
    göra sann.
  - "Målet" måste ändras ändå, eftersom appen hämtar i bakgrunden.
- **(C) En frivillig förgrundstjänst** med en notis som syns hela tiden
  medan den är på: "SHA hämtar meddelanden".
  - När användaren slår på Notiser startar SHA tjänsten, och transporten
    fortsätter när appen är i bakgrunden.
  - **Typen `dataSync`.** Android 15 och senare stoppar den efter 6
    timmar per dygn. **SHA stoppar själv efter 6 timmar** sedan appen
    senast var framme, på alla versioner, så att texten i appen stämmer
    också på Android 9–14. Tiden med låst telefon räknas med. När tiden är
    slut skriver SHA det i en notis.
  - **Pausar när telefonen är låst**, enligt `isDeviceLocked()`, och börjar
    igen när den låses upp. På Android 12 och senare kan valvet ändå inte
    spara medan telefonen är låst (se "Fakta"). På Android 9–11 skulle det
    gå, men pausen gör att appen beter sig likadant på alla versioner.
  - **Stoppar med appen:** när den sveps bort
    (`android:stopWithTask="true"`), när Flutters motor försvinner (till
    exempel med tillbaka-knappen på Android 9–11; `MainActivity` stoppar
    tjänsten när motorn tas bort) och när användaren sveper bort notisen.
    Notisen syns alltså alltid medan SHA hämtar i bakgrunden, och ligger
    inte kvar när Dart har stannat.
  - **Startar bara när SHA är framme:** när notiser slås på, och när
    appen öppnas med notiser på. Aldrig efter en omstart av telefonen.
  - Kotlin ur Android själv: `Service`, `NotificationManager`,
    `NotificationChannel` och `Notification.Builder`. Två kanaler:
    "Meddelanden" och "Hämtning" (tyst). Inget bibliotek.
  - Säger användaren nej till `POST_NOTIFICATIONS` slås Notiser av igen,
    med en förklaring: utan behörigheten finns inga notiser att visa.
  - **Inga notiser medan telefonen ligger låst.** Det följer av pausen, och
    på Android 12 och senare skulle det inte gå ändå. Ett meddelande som
    kommer då ger en notis först när telefonen har låsts upp och nästa
    runda har hämtat det.
  - **Ändrar "Målet", 0002 och 0004 §9** (se nedan), och vad servern ser.
  - Drar mer batteri (**ej mätt**).
- **(D) Vänta.** Inga notiser, och texterna står kvar som i dag.

## Vad notisen visar

Gäller (A) och (C).

- **"Visa inte innehåll"** (standard när notiser slås på):
  - notisen säger bara "Nytt meddelande", utan namn, text, antal eller
    kontaktens id;
  - namnet och texten lämnar aldrig appen: de skickas inte till Android
    alls. Det är skillnaden mot att bara dölja dem på låsskärmen, eftersom
    notishistoriken och appar med tillgång till notiser får notisens
    riktiga rubrik och text;
  - samma notis uppdateras, i stället för en ny för varje meddelande.
- **"Visa namn"** (val): namnet du har gett kontakten, men inte texten.
  - Namnet syns då utanför SHA, där app-låset inte skyddar det, och kan
    hamna i Androids notishistorik och hos appar med tillgång till notiser.
- **"Visa namn och text": rekommenderas inte.**
  - Texten syns förbi app-låset och `FLAG_SECURE`.
  - Den sparas i Androids notishistorik i ett dygn om historiken är på och
    notisen larmar, oavsett vad användaren har valt under Historik i SHA.
  - Den går till appar med tillgång till notiser, till exempel en klocka.
- **Låsskärmen:** förslaget är att SHA inte syns där alls
  (`VISIBILITY_SECRET`), varken "Nytt meddelande" eller "SHA hämtar
  meddelanden". Också "Nytt meddelande" visar för den som ser telefonen
  att du använder SHA och när det kommer meddelanden.
- **När man trycker** på notisen öppnas SHA, och app-låset frågar som
  vanligt. Notisen bär inget kontakt-id, så chattlistan visas.
- **Notiserna tas bort** när SHA öppnas, när notiser stängs av, vid
  "Radera alla chattar" och när identiteten återställs.
- **Inget loggas.** Kotlin-koden loggar inget (`no_logging_test.dart`), och
  med "Visa inte innehåll" får den bara den fasta texten.
- **På engelska:** om ägaren väljer (B) i
  [0022](0022-sprak-i-appen.md) behöver notisernas och inställningarnas
  texter också engelska, som ägaren godkänner.

## Vad servern ser med (C)

- **I dag** hämtar appen bara medan den är öppen, oftast korta stunder.
- **Med (C)** hämtar den vid varje intervall så länge telefonen är upplåst
  och tjänsten är på. Servern ser då:
  - **när telefonen används**, inte bara när SHA är öppen, eftersom
    hämtningen pausar när telefonen låses;
  - **varje ny IP-adress under dagen**, till exempel från wifi till
    mobilnätet, eftersom samma brevlådor hämtas från den nya adressen. Det
    är fråga (a) i 0002, men under timmar i stället för minuter;
  - **fler anrop.** Med de korta intervallen i F19 (från 5 sekunder,
    ägarens beslut 2026-11-30 i #89) blir det många fler.
- **VPN** döljer IP-adressen, men inte mönstret.
- **Snabbläget i 0016** (#93, inte beslutat) håller en fråga öppen hos
  servern och hämtar alla brevlådor i samma fråga, och föreslås stå under
  "Före första utdelning". Förslaget här är att (C) aldrig använder
  snabbläget i bakgrunden: där gäller minst 1 minut, också när användaren
  har valt ett snabbare intervall för när appen är öppen.
- **Att hämta också när telefonen är låst** rekommenderas inte. Servern
  skulle då inte se när telefonen låses upp, men den skulle se hämtningar
  dygnet runt, och appen kan ändå inte ta emot något på Android 12 och
  senare.
- **Intervallet i bakgrunden:** förslaget är användarens intervall, men
  aldrig tätare än 1 minut (fråga 8).
- Det här är ny metadata och hör till hotmodellen
  (`docs/granskning/hotmodell.md`). Förslaget är att (C) också står under
  "Före första utdelning" i färdplanen, som en punkt för kryptoexperten,
  på samma sätt som snabbläget i 0016 (fråga 12).

## Det här ändras

### Manifestet och `check-manifest.py`

- **(A) och (C):** `POST_NOTIFICATIONS`.
- **(C) dessutom:**
  - `FOREGROUND_SERVICE` och `FOREGROUND_SERVICE_DATA_SYNC`;
  - en tjänst med `android:exported="false"`,
    `android:foregroundServiceType="dataSync"` och
    `android:stopWithTask="true"`.
- **`check-manifest.py`:** de nya behörigheterna i listan, och nya
  kontroller: högst en tjänst, med typen `dataSync` och inget annat.
  Kontrollen att bara startaktiviteten är exporterad gäller redan
  (`:71-88`). `RECEIVE_BOOT_COMPLETED` är fortfarande inte tillåten. Nya
  fall i `.github/scripts/test-ci-scripts.sh`, med en mutation för varje.

### Dokument och texter

- **Integritetspolicyn** (`docs/integritetspolicy.md`, svenska och
  engelska): ett stycke om notiser. Med (C) också att appen hämtar medan
  den kör i bakgrunden, och vad servern då ser.
- **Data safety-underlaget** (`docs/data-safety.md`): raden om paketen
  (`:17`, "bara medan appen är öppen") och avsnittet "Behörigheter" (`:57`
  och framåt). "Ingen push" (`:22`) stämmer fortfarande.
- **Butikstexterna** (`docs/butikstexter.md:61` och `:96`): "Det finns inga
  notiser." skrivs om. Regeln på `:14` ("att appen hämtar i bakgrunden"
  får inte lovas) ändras med (C). Texterna behöver ägarens ok igen.
- **README** (`:128-135`) och **`docs/release.md`** (`:12-13`, `:244-249`).
- **`CHANGELOG.md`:** "Appen hämtar nya meddelanden bara när den är öppen"
  (`:23-24`) och "Notiser och hämtning i bakgrunden" under "Det här finns
  inte med" (`:44`).
- **`docs/prototyp.md:171`:** "Appen hämtar inte i bakgrunden och skickar
  inga notiser (0002)."
- **Hotmodellen:** den som ser låsskärmen, appar med tillgång till notiser,
  och vad servern ser med (C).
- **Testprotokollet:** steg 4.6 gäller med notiser av. Nya steg för
  notiser.
- **I appen:** `server_settings_page.dart:134-135` och
  `technical_info_sheet.dart:115`, och kommentarerna om att inget hämtas i
  bakgrunden i `lib/features/transport/transport.dart:137-138` och
  `transport_lifecycle.dart:6-8`.
- **Beslutsunderlagen** (bara ägaren): 0002 och 0004 §9, se nästa avsnitt.

### "Målet" i `CLAUDE.md`, 0002 och 0004 §9 (bara med (B) eller (C))

Bara ägaren ändrar dem. I dag, efter #89 (`CLAUDE.md:30-34`):

> Relay v1: bara lämna och hämta, inga konton, ingen push, ingen FCM. IP
> sparas aldrig på disk eller i loggar. Appen hämtar själv, bara när den är
> öppen, med 5, 10 eller 30 sekunder, 1, 5, 15 eller 60 minuter, eller ett
> eget värde på minst 5 sekunder (ägarens beslut 2026-11-30). VPN är en
> rekommendation (0002).

Förslag med (C): meningen "Appen hämtar själv, bara när den är öppen, med
… (ägarens beslut 2026-11-30)." byts mot två meningar:

> Appen hämtar själv när den är öppen, med 5, 10 eller 30 sekunder, 1, 5,
> 15 eller 60 minuter, eller ett eget värde på minst 5 sekunder (ägarens
> beslut 2026-11-30). Har användaren slagit på notiser hämtar den också
> medan den kör i bakgrunden, med en synlig notis, bara när telefonen är
> upplåst och högst en gång i minuten (0023).

"Ingen push, ingen FCM" står kvar. I 0002 får "Transport v1"
(`docs/decisions/0002-transport-v1.md:33`) och i 0004 kravet i §9
(`docs/decisions/0004-olm-integration-design.md:747-748`) en rad "Senare
beslut" med samma innehåll.

## Texter i appen (förslag, ägaren godkänner)

**Inställningar › Notiser** med (C):

- Valet **"Notiser"**, av från början.
- Texten under, alltid synlig:
  > Notiser fungerar bara medan SHA kör. När de är på fortsätter SHA att
  > hämta nya meddelanden medan du använder andra appar, och notisen "SHA
  > hämtar meddelanden" syns så länge. Medan telefonen är låst hämtas
  > inget, och du får inga notiser. Stänger du SHA eller startar om
  > telefonen hämtas inget förrän du öppnar SHA igen. Efter 6 timmar slutar
  > SHA hämta, om du inte har öppnat SHA under tiden.
  >
  > Det drar mer batteri. Servern ser då när du använder telefonen, inte
  > bara när SHA är öppen, och när din IP-adress byts under dagen. Vi
  > rekommenderar VPN om du inte vill att servern ska se din IP-adress.
- **"Vad notisen visar":**
  - "Visa inte innehåll": "Notisen säger bara "Nytt meddelande"."
  - "Visa namn": "Notisen visar namnet du har gett kontakten. Namnet syns
    då utanför SHA, där app-låset inte skyddar det."

**Notiserna:**

- "Nytt meddelande".
- "SHA hämtar meddelanden", med knappen "Stäng av".
- När SHA eller Android har stoppat tjänsten efter 6 timmar: "SHA har
  slutat hämta meddelanden. Öppna SHA för att fortsätta."

**När behörigheten saknas:** "Notiser är avstängda för SHA i telefonens
inställningar. Slå på dem där för att få notiser."

**Med (A)** i stället: "Notiser fungerar bara medan SHA är öppen på
skärmen."

**Hämtningstexterna** (`server_settings_page.dart:134-135` och
`technical_info_sheet.dart:115`), med (C): "Appen hämtar när den är öppen,
och om du har slagit på notiser även medan den kör i bakgrunden."

Texterna använder inga ord som 0002 förbjuder, och den sista meningen om
VPN är den godkända (0008). `test/security/wording_test.dart` kontrollerar
dem när de finns i koden.

## Testa

- **Valen:** Notiser är av från början, "Visa inte innehåll" är standard,
  valen sparas och läses tillbaka, och ett okänt värde blir av.
- **Innehållet lämnar inte appen med "Visa inte innehåll":** en låtsad
  kanal mot Android tar emot anropen. Testet tar emot ett meddelande med
  namn och text, och kontrollerar att kanalen bara fick den fasta texten.
  Mutation: att skicka namnet får testet att falla.
- **Transporten:**
  - med notiser av pausar den som i dag när appen inte är framme, och
    `test/widget/transport_lifecycle_test.dart` gäller som förut;
  - med notiser på och tjänsten igång fortsätter den i bakgrunden;
  - när telefonen låses pausar den, och när den låses upp börjar en runda.
  - Mutation: en transport som inte pausar när telefonen låses får ett test
    att falla.
- **Manifestet:** de nya fallen i `test-ci-scripts.sh`.
- **Loggning:** `no_logging_test.dart` gäller den nya Kotlin-koden utan
  ändring.
- **Emulatorn:** behörigheten ges med `adb`, tjänsten startar och stoppar,
  och notisen innehåller bara "Nytt meddelande". Hur notisens text läses ut
  i testet (till exempel `dumpsys notification`) är **ej provat**.
- **SHA:s egen gräns på 6 timmar:** ett test med en låtsad klocka visar att
  tjänsten stoppar efter 6 timmar sedan appen senast var framme, också om
  telefonen har varit låst, och att tiden börjar om när appen tas fram.
  Mutation: en gräns som bara räknar tid med upplåst telefon får testet
  att falla.
- **Motorn:** när Flutters motor tas bort stoppar tjänsten (ett
  emulatortest som avslutar aktiviteten; **ej provat** hur).
- **På en telefon** (testprotokollet och G3): batteriet under en timme med
  5 minuters intervall, låsskärmen, en telefon från en annan tillverkare än
  Google, tillbaka-knappen på Android 9–11, upplåsning med ansiktet och
  Smart Lock på Android 12–14, och Androids gräns på 6 timmar på Android
  15 och senare, som kan kortas med:

  ```sh
  adb shell device_config put activity_manager data_sync_fgs_timeout_duration <millisekunder>
  ```

## Rekommendation: (C) om ägaren vill ändra "Målet", annars (D)

**En tolkning:** beställningen säger att notiser "bara fungerar medan
appen kör", men inte att appen ska hämta i bakgrunden. Orden passar också
(A), där "kör" betyder "är öppen på skärmen". Att läsa dem som hämtning i
bakgrunden är Claudes tolkning, för att notiserna ska vara till nytta. Med
(C) kör appen så länge notisen "SHA hämtar meddelanden" syns. (A) ger
nästan ingen nytta, och (B) lovar något som inte håller.

**Rakt ut:** med (C) kommer det **inga notiser medan telefonen ligger
låst** (Android 12 och senare kan inte, och pausen gör att Android 9–11
beter sig likadant), bara medan den är upplåst och du gör något annat än
att använda SHA.

Med (C):

- Notiser är av från början, och "Visa inte innehåll" är standard.
  "Visa namn" är det enda andra valet. "Visa namn och text" finns inte.
- Inget från SHA på låsskärmen.
- Typen `dataSync`. SHA stoppar själv efter 6 timmar på alla versioner.
  Hämtningen pausar när telefonen är låst, tjänsten stoppar med appen,
  med Flutters motor och när notisen sveps bort, och den startar aldrig
  vid omstart.
- I bakgrunden användarens intervall, men aldrig tätare än 1 minut, och
  aldrig snabbläget i 0016.
- Egen Kotlin-kod, inga nya beroenden, och inget i `lib/crypto/`.
- **Ordningen:** ägaren mergar ändringen av "Målet", 0002 och 0004 §9
  först. Sedan bygger Claude Notiser i F17, i en egen PR med manifestet,
  texterna och dokumenten, på samma sätt som ägarens ändring av
  intervallen (G16, #89) kom före F19.

Väljer ägaren att inte ändra "Målet" är (D) bättre än (A): (A) ger nästan
ingen nytta, men kräver en ny behörighet och visar notiser utanför appen.

## Nya beroenden

**Inga** med (C) eller (A). Notiserna och tjänsten byggs med Androids egna
klasser (API 26 och senare; appens minSdk är 28).

| Paket | Version | Licens | Varför inte |
| --- | --- | --- | --- |
| `flutter_local_notifications` | 23.0.4 | BSD-3-Clause | Fler Android-bibliotek (Gson, `androidx.media`, nyare `androidx.core`), desugaring, `compileSdk` 37 och `VIBRATE`. Ger inte hämtningen i bakgrunden |
| `flutter_foreground_task` | 11.0.3 | MIT | Drar in `shared_preferences`. Det som behövs är några rader Kotlin |
| `workmanager` | 0.10.10 | MIT | Minst 15 minuter, när Android väljer. Inte "medan appen kör" |

Nya behörigheter, inte beroenden: `POST_NOTIFICATIONS`, och med (C)
`FOREGROUND_SERVICE` och `FOREGROUND_SERVICE_DATA_SYNC`.

## Vad kryptoexperten behöver granska

**Ingen kryptografi ändras**, och inget i `lib/crypto/`. Bygget behöver inte
vänta på granskningen. Men det ändrar metadata. Frågor till
`docs/granskning/fragor.md` (G6):

1. Är det godtagbart att servern med (C) ser när telefonen används, och kan
   följa IP-adressen under dagen genom samma brevlådor (0002 (a), krav 4 i
   0004 §3)?
2. Är det rätt att inte ta emot något medan telefonen är låst, i stället
   för att ändra valvet eller ordningen i 0004 §6?
3. Är "Visa namn" godtagbart som val, när namnet hamnar i Androids
   notishistorik och hos appar med tillgång till notiser?

## Ägaren beslutar

1. **Alternativ:**
   - [ ] (A) notiser bara medan appen är framme;
   - [ ] (B) en kort stund i bakgrunden;
   - [ ] (C) en frivillig förgrundstjänst (rekommenderas om "Målet" får
     ändras);
   - [ ] (D) vänta (rekommenderas annars).
2. Godkänns behörigheten `POST_NOTIFICATIONS`, och med (C)
   `FOREGROUND_SERVICE` och `FOREGROUND_SERVICE_DATA_SYNC`? Ja eller nej.
3. Med (C): typen `dataSync` eller `specialUse`? `dataSync` stoppas av
   Android efter 6 timmar per dygn på Android 15 och senare. För
   `specialUse` nämner dokumentationen ingen tidsgräns, men typen ska
   förklaras i manifestet. Google Play kräver troligen en deklaration för
   båda typerna om Play blir aktuellt (ej verifierat). Rekommenderas:
   `dataSync`.
4. Med (C): ska SHA själv stoppa efter 6 timmar på alla Android-versioner,
   så att texten i appen stämmer också på Android 9–14? Ja eller nej.
   Rekommenderas: ja. Med nej gäller gränsen bara på Android 15 och
   senare, och texten skrivs om.
5. Med (C): pausar hämtningen medan telefonen är låst? Ja eller nej.
   Rekommenderas: ja. Ett nej ger inga fler notiser på Android 12 och
   senare, eftersom valvet inte kan spara då, men servern ser hämtningar
   också när telefonen ligger låst. Det skulle bara göra skillnad på
   Android 9–11 (ej provat).
6. Valen för innehållet: "Visa inte innehåll" (standard) och "Visa namn".
   Ska också "Visa namn och text" finnas? Ja eller nej. Rekommenderas: nej.
7. Låsskärmen: ingenting från SHA, eller "Nytt meddelande"?
   Rekommenderas: ingenting.
8. Intervallet i bakgrunden: användarens intervall men aldrig tätare än 1
   minut, och aldrig snabbläget i 0016? Ja, eller nej (samma intervall som
   när appen är öppen, ner till 5 sekunder). Rekommenderas: ja.
9. Godkänns texterna i appen ovan? Ja eller nej.
10. Godkänns att notiserna byggs i egen Kotlin-kod utan nya beroenden, och
    att `flutter_local_notifications` inte används? Ja eller nej.
11. Ska Claude förbereda en PR som ändrar "Målet" i `CLAUDE.md`, 0002 och
    0004 §9 med meningarna ovan, som bara ägaren mergar? Ja eller nej.
12. Ska (C) stå under "Före första utdelning" i färdplanen, som en punkt om
    metadata för kryptoexperten? Ja eller nej. Rekommenderas: ja.
13. Ändras integritetspolicyn, Data safety-underlaget, butikstexterna,
    README, `CHANGELOG.md`, `docs/prototyp.md` och `docs/release.md` i
    samma PR som bygget? Ja eller nej.

## Källor (lästa 2026-11-30)

- Android, developer.android.com:
  - "Notification runtime permission":
    https://developer.android.com/develop/ui/views/notifications/notification-permission.md.txt
  - "Create a notification" (låsskärmen):
    https://developer.android.com/develop/ui/views/notifications/build-notification.md.txt
  - "Foreground service types":
    https://developer.android.com/develop/background-work/services/fgs/service-types.md.txt
  - "Foreground service timeouts":
    https://developer.android.com/develop/background-work/services/fgs/timeout.md.txt
  - "Restrictions on starting a foreground service from the background":
    https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start.md.txt
  - "Behavior changes: all apps", Android 12, 14 och 15:
    https://developer.android.com/about/versions/12/behavior-changes-all.md.txt,
    https://developer.android.com/about/versions/14/behavior-changes-all.md.txt
    och
    https://developer.android.com/about/versions/15/behavior-changes-all.md.txt
  - "Behavior changes: Apps targeting Android 15":
    https://developer.android.com/about/versions/15/behavior-changes-15.md.txt
  - "Processes and app lifecycle":
    https://developer.android.com/guide/components/activities/process-lifecycle.md.txt
  - "Optimize for Doze and App Standby":
    https://developer.android.com/training/monitoring-device-state/doze-standby.md.txt
  - "Define work requests":
    https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work.md.txt
  - `KeyGenParameterSpec.Builder.setUnlockedDeviceRequired`:
    https://developer.android.com/reference/android/security/keystore/KeyGenParameterSpec.Builder.md.txt
  - `WindowManager.LayoutParams.FLAG_SECURE`:
    https://developer.android.com/reference/android/view/WindowManager.LayoutParams.md.txt
  - `NotificationListenerService`:
    https://developer.android.com/reference/android/service/notification/NotificationListenerService.md.txt
- AOSP-källan, spegeln aosp-mirror (kan vara äldre än Android 15–16):
  - https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/main/services/core/java/com/android/server/notification/NotificationManagerService.java
  - https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/main/services/core/java/com/android/server/notification/NotificationHistoryDatabase.java
  - https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/main/services/core/java/com/android/server/notification/NotificationHistoryManager.java
  - https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/main/core/java/android/net/NetworkPolicyManager.java
  - https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/main/core/java/android/app/ProcessStateEnum.aidl
- Flutter 3.47.7:
  https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt
- pub.dev: https://pub.dev/api/packages/flutter_local_notifications,
  https://pub.dev/api/packages/flutter_local_notifications_platform_interface,
  https://pub.dev/api/packages/flutter_foreground_task och
  https://pub.dev/api/packages/workmanager, med `/score` för licenserna.
  README, `android/build.gradle.kts` och manifestet i paketarkivet för
  `flutter_local_notifications` 23.0.4.
- Underlag 0016 i PR #93 (grenen `pm/underlag-del2`, inte mergad), om
  snabbläget.
- Spärrade i molnmiljön, **ej lästa**: source.android.com (notishistoriken)
  och support.google.com (Play:s krav på deklaration av förgrundstjänster,
  bara sökresultat).
