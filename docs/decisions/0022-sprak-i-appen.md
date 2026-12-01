# 0022 – Språk i appen (G13)

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (F17, "Språk"; G13 i
[`docs/ROADMAP.md`](../ROADMAP.md)). (A) och (B2) är byggda 2026-11-30. Underlaget rör inte
kryptot. Det här är inte juridisk rådgivning.

## Ägarens beslut (2026-11-30)

1. **(A) nu och (B2) sedan.**
2. Ja, `flutter_localizations` (Flutter 3.47.7) och `intl` 0.20.3.
3. Ja, svenska och engelska.
4. Engelska om telefonen har ett annat språk.
5. Ja, valet sparas i Olm-tillståndets karta, med "Som telefonen" som
   standard.
6. Ja, de tre engelska meningarna i tabellen.
7. Ja, resten av de engelska texterna godkänns i klump i PR:en, med texterna
   som lovar något i en egen lista.
8. Ej besvarad för sig, men (A) är d-7, så d-7 görs nu.

## Ägarens beställning (2026-11-30)

> Inställningar ska ha **Språk** (under Utseende).

Underlaget tar också med d-7 från helhetsgranskningen, de engelska
systemtexterna (`docs/granskning/helhetsgranskning-2026-11.md:389-393`).
Färdplanen har d-7 i F16, "efter G3", och G13 säger att de ska tas
tillsammans.

## Varför ett beslut behövs

- **Nya beroenden.** Svenska systemtexter kräver `flutter_localizations`,
  ett paket ur Flutter-SDK:n, och det drar in `intl` från pub.dev. Ett
  beroende får bara läggas till om det står i ett godkänt underlag
  (`CLAUDE.md`, "Aldrig").
- **Nya texter som lovar något.** En engelsk app säger samma saker om
  servern, IP-adressen, historiken och låset som den svenska. Det som
  användaren ser och lovas bestämmer ägaren (`CLAUDE.md`, "Vad Claude
  bestämmer själv"). Reglerna i 0002, "Formuleringar i appen", har bara
  svenska meningar som får användas.
- **Testerna för ordval** läser i dag bara svensk text i Dart-filer.

## Fakta

### Läst i repot (2026-11-30, `main` efter #89)

- **Appen är på svenska, men Flutters egna texter är engelska.**
  `MaterialApp` har varken `locale`, `localizationsDelegates` eller
  `supportedLocales` (`lib/app/app.dart:18-26`). Då gäller Flutters
  standard, som bara är `Locale('en', 'US')`. Därför visar licenssidan
  "Licenses", och TalkBack läser "Back" och "Copy" (d-7).
- **Licenssidan** öppnas med `showLicensePage`
  (`lib/features/settings/about_page.dart:48`). Namnen på licenserna som
  appen själv lägger till är svenska, till exempel "Manrope (typsnitt)"
  och "Android-bibliotek" (`lib/app/licenses.dart:14-20`).
- **Inställningarna** sparas som en karta med text i Olm-tillståndets
  valvpost (`lib/features/transport/transport_settings.dart:72-75`, kartan
  på `:115-121`; `appSettings` och `saveAppSettings` i
  `lib/crypto/src/olm_service.dart:303-310`). En ny nyckel kräver ingen
  ändring i `lib/crypto/`. Tema och textstorlek i F17 (grenen
  `pm/f17-utseende`, inte på `main` än) sparas på samma sätt, och följer
  telefonen tills inställningarna är lästa.
- **Byte av språk medan appen är öppen:** aktiviteten startas inte om,
  eftersom manifestet har `locale|layoutDirection` i `android:configChanges`
  (`android/app/src/main/AndroidManifest.xml:50`). Flutter får det nya
  språket ändå.
- **Kotlin-koden har inga texter som användaren ser.** Låsets rubrik och
  text kommer från Dart (`promptTitle` och `promptText`,
  `lib/features/lock/app_lock.dart:101-102`; `AppLockChannel.kt:89-90`).
  Knapparna i Androids egen låsruta och i Androids frågor om behörigheter
  följer telefonens språk, inte appens.
- **Mängden text:** ungefär 250–300 textbitar i ett trettiotal filer under
  `lib/`. Det är räknat grovt med grep, inte exakt.
- **Testerna för ordval:**
  - `test/security/wording_test.dart` läser strängarna i alla `.dart`-filer
    under `lib/` utom `lib/crypto/`, och letar efter de svenska förbjudna
    orden (`:12-29`, `:67-78`).
  - `test/security/store_texts_test.dart` har redan en engelsk lista,
    `bannedEnglish` (`:10-22`), men använder den bara för butikstexterna,
    hemsidan och de offentliga dokumenten.
  - `test/security/ui_jargon_test.dart` stoppar "SHA-256", "AES",
    "StrongBox", "TEE" och "hash" i strängar med enkla citattecken, utom i
    `lib/ui/technical_info_sheet.dart` (`:11-20`).
- **Det finns redan engelska texter** i integritetspolicyn
  (`docs/integritetspolicy.md:62` och framåt) och i butikstexterna
  (`docs/butikstexter.md:74` och framåt). Den engelska butikstexten säger
  "The app is in Swedish." (`docs/butikstexter.md:107`).
- **Servern får inte veta språket.** Relay-klienten skickar ingen
  `User-Agent` och tar bort `Accept-Encoding`
  (`lib/features/transport/relay_client.dart:46`, `:122`, `:136`). Att
  `dart:io` inte heller skickar `Accept-Language` är **ej kontrollerat** i
  Darts källkod.

### Läst i Flutters källkod och på pub.dev (2026-11-30)

Flutters dokumentation på docs.flutter.dev är spärrad i molnmiljön. Det
här är läst i Flutters egen källkod för version 3.47.7, appens version
(`pubspec.yaml:27`), och i pub.dev:s API.

- **`flutter_localizations` 3.47.7** beror på `intl: ^0.20.3` och
  `path: ^1.9.1` (`packages/flutter_localizations/pubspec.yaml`).
  - Paketet har svenska texter för Material, Cupertino och widgets, till
    exempel "Tillbaka", "Kopiera" och "Licenser" (`material_sv.arb`). En
    text saknas på svenska: `licensesPackageDetailTextZero` är "No licenses"
    även i den svenska filen.
  - `GlobalMaterialLocalizations.delegates` ger alla tre delarna
    (`lib/src/material_localizations.dart:699-703`).
- **Standardvärdet** för `supportedLocales` är `Locale('en', 'US')`
  (`packages/flutter/lib/src/material/app.dart:254`).
- **"Powered by Flutter"** är fast text i Flutter
  (`packages/flutter/lib/src/material/about.dart:731`) och går inte att
  översätta.
- **Om telefonens språk inte finns bland appens** väljer Flutter det första
  språket i `supportedLocales` (`packages/flutter/lib/src/widgets/app.dart:154`
  och `:237`).
- **`intl` 0.20.3:** publicerad 2026-06-25 av dart.dev, licens
  BSD-3-Clause (pub.dev och `LICENSE` i dart-lang/i18n).
  - Den beror på `clock`, `meta` och `path`. Alla tre finns redan i
    låsfilen (1.1.3, 1.18.3 och 1.9.1; `pubspec.lock:92-99`, `:298-313`).
  - `intl` finns inte i låsfilen i dag.
- **Flutters licens**, som gäller `flutter_localizations`, är BSD-3-Clause
  ("Copyright 2014 The Flutter Authors", `LICENSE` i flutter/flutter
  3.47.7).
- **Flutters `gen-l10n` i 3.47.7:**
  - kräver `generate: true` under `flutter:` i `pubspec.yaml`
    (`packages/flutter_tools/lib/src/localizations/gen_l10n.dart:37-45`);
  - läser ARB-filer i `lib/l10n` och skriver Dart-filerna i samma mapp, om
    inget annat anges
    (`packages/flutter_tools/lib/src/commands/generate_localizations.dart:242`,
    `gen_l10n.dart:547`). Det gamla `package:flutter_gen` finns inte längre
    (`localizations_utils.dart:490-505`);
  - den skapade koden importerar alltid `package:intl/intl.dart`
    (`gen_l10n_templates.dart:11` och `:171`). Med `gen-l10n` måste `intl`
    alltså stå direkt i `pubspec.yaml`.
- **Språket som appen följer:** `MaterialApp` väljer språk ur listan
  `platformDispatcher.locales`, alltså telefonens språk i ordning
  (`packages/flutter/lib/src/widgets/localizations.dart:786` och `:813`).
- **Testerna:** `flutter_test` använder testmotorns språklista om testet
  inte sätter en egen med `localesTestValue`
  (`packages/flutter_test/lib/src/window.dart:297-303`). `localeTestValue`
  (`:280-286`) ändrar bara det första språket, som `MaterialApp` inte
  läser.

### Läst i Androids dokumentation (2026-11-30)

- Från Android 13 kan användaren välja språk per app i telefonens
  inställningar (`LocaleManager`, `android:localeConfig`; "Per-app language
  preferences"). Hur Flutter får veta det valet är **ej provat**.

### Ej verifierat

- Vad `flutter pub get` faktiskt skriver i låsfilen. Flutter finns inte i
  molnsessionen. Det ovan bygger på paketens `pubspec.yaml` och pub.dev.
- Hur mycket större APK:n blir med `flutter_localizations`, som har texter
  för alla sina språk. **Ej mätt.**
- Om `intl` eller `flutter_localizations` har data från CLDR (Unicode) som
  kräver en egen licenstext på licenssidan. `intl`:s `LICENSE` nämner bara
  BSD.
- Vilket språk testmotorn har från början. Troligen en-US.
- Inget av detta är provat på en telefon.

## Vilka språk

**Svenska och engelska.**

- Svenska är appens språk, och 0002 och ägarens godkända texter är skrivna
  på svenska.
- Engelska förstår flest av dem som inte läser svenska. Integritetspolicyn
  och butikstexterna finns redan på engelska.
- Fler språk kräver fler godkända översättningar och kan komma senare.

## Alternativ

- **(A) Bara Flutters egna texter på svenska** (d-7).
  - `flutter_localizations`, med `supportedLocales: [Locale('sv')]`.
    Appens egna texter är svenska som i dag.
  - Licenssidan visar "Licenser", och TalkBack läser "Tillbaka" och
    "Kopiera". "Powered by Flutter" står kvar på engelska.
  - Inget val under Inställningar, eftersom det bara finns ett språk. (A)
    ensamt ger alltså inte det ägaren har beställt, Språk under Utseende.
  - Nya beroenden: `flutter_localizations`, och `intl` indirekt.
  - Inga nya texter för ägaren att godkänna.
- **(B) Hela appen på svenska och engelska**, med valet Språk under
  Utseende. Bygger på (A). Två sätt:
  - **(B1) Flutters `gen-l10n`.** Texterna ligger i ARB-filer
    (`lib/l10n/app_sv.arb` och `app_en.arb`), och Flutter skapar Dart-koden.
    - Standardsättet i Flutter, och ett format som översättare känner.
      Plural och variabler skrivs med ICU-syntax.
    - `intl` 0.20.3 står då direkt i `pubspec.yaml`. Det är samma paket som
      (A) redan drar in, så låsfilen får inget mer än i (A).
    - `generate: true`, en `l10n.yaml` och skapade filer i `lib/l10n/`.
    - Testerna för ordval måste läsa ARB-filerna eller de skapade filerna,
      och `ui_jargon_test` måste få veta vilka texter som hör till "Teknisk
      information".
  - **(B2) Egna Dart-tabeller, utan fler paket än i (A).** En abstrakt
    klass med en getter per text, och en svensk och en engelsk klass.
    - Kompilatorn stoppar en text som saknas på ett av språken.
    - Testerna läser strängar i Dart-filer som i dag. De får den engelska
      listan och en ny regel för "Teknisk information".
    - Plural och datum skrivs för hand. Svenska och engelska har bara "en"
      och "flera", och appen har få sådana texter (till exempel antalet
      meddelanden som inte gick att läsa,
      `lib/features/chat/notice_texts.dart`).
    - Appens kod använder inte `intl`, men det finns i låsfilen genom (A).
  - **För båda:** varje text i appen flyttas till tabellen eller
    ARB-filen, ungefär 250–300 textbitar. Flutters egna texter följer
    appens val.
- **(C) Vänta.** Licenssidan och TalkBack är kvar på engelska tills
  vidare, och butikstexten säger fortfarande "The app is in Swedish."

## Hur valet sparas

- **I Olm-tillståndets karta,** som tema och textstorlek i F17: en ny
  nyckel, till exempel `language`, med värdet `system`, `sv` eller `en`.
  - Inget i `lib/crypto/` ändras.
  - Ett okänt eller trasigt värde blir `system`.
- **Innan inställningarna är lästa** följer appen telefonen. Kartan ligger
  i valvet och läses först när identiteten är läst. Första skärmen,
  återställningsskärmen och låsskärmen visas alltså på telefonens språk.
  Det gäller också temat i F17. Bara den som har valt ett annat språk än
  telefonens ser en kort växling.
- **Inte rekommenderat: Androids språkval per app** (Android 13 och
  senare). Valet ligger då hos Android, utanför valvet, och Android 9–12
  behöver ändå appens eget val.

## "Som telefonen" som standard

- **Valen:** "Som telefonen" (från början), "Svenska" och "English".
  Varje språk skrivs på sitt eget språk, så att den som har valt fel språk
  hittar tillbaka.
- **Var:** under Utseende, som ägaren vill. Undertexten visar det valda
  språket.
- **Om telefonen har ett annat språk** än svenska och engelska väljer
  Flutter det första språket i listan. Ägaren väljer vilket (fråga 4).
  Förslaget är engelska: den som har telefonen på till exempel arabiska
  eller finska förstår oftare engelska än svenska, och kan själv välja
  Svenska.

## Formuleringarna i 0002 på engelska

0002 och testerna har förbjudna ord på båda språken, men 0002 har bara
svenska meningar som *får* användas. En engelsk app behöver godkända
engelska meningar. Förslag, som i butikstexterna och integritetspolicyn:

| Svenska (godkänt, 0002 och 0008) | Engelska (förslag) |
| --- | --- |
| Servern sparar inte din IP-adress. | The server does not store your IP address. |
| Vi rekommenderar VPN om du inte vill att servern ska se din IP-adress. | We recommend a VPN if you do not want the server to see your IP address. |
| Servern kan inte läsa dina meddelanden. | The server cannot read your messages. |

Får inte användas, som på svenska: "anonymous" och andra former av
"anonym", "The server cannot see your IP address", "untraceable" och
"no logs". Listan finns redan i `bannedEnglish`
(`test/security/store_texts_test.dart:10-22`).

**Vem som godkänner:** ägaren. Förslaget är att Claude skriver alla
engelska texter i PR:en, med texterna som lovar något i en egen lista
först: servern, IP-adressen och VPN, historiken, låset, "Teknisk
information" och uppdateringskontrollen i 0014. Ägaren godkänner dem i
klump, som småsakerna i helhetsgranskningen. PR:en mergas inte förrän
ägaren har godkänt dem.

## Testa

- **Ordval på båda språken.** `wording_test` läser också de engelska
  texterna och letar efter `bannedEnglish`, som flyttas till en gemensam
  fil. Mutation: "Fully anonymous" i den engelska tabellen får testet att
  falla.
- **Jargong.** `ui_jargon_test` gäller båda språken, och undantaget för
  "Teknisk information" följer med texterna dit de flyttas. Mutation:
  "AES" i en vanlig engelsk text får testet att falla.
- **Att ingen text saknas.** Med (B2) stoppar kompilatorn det. Med (B1)
  jämför ett test nycklarna i de två ARB-filerna. Mutation: en text som
  tas bort på engelska.
- **Valet.**
  - "Som telefonen" följer telefonen: svenska ger svenska, engelska ger
    engelska, och ett tredje språk ger det språk som ägaren väljer i fråga
    4.
  - "Svenska" och "English" gäller oavsett telefonens språk.
  - Valet sparas och läses tillbaka, och ett okänt värde blir "Som
    telefonen".
- **Systemtexterna (A).** Ett widgettest öppnar licenssidan och hittar
  "Licenser", och tillbaka-knappen har etiketten "Tillbaka" för TalkBack.
  Mutation: utan `GlobalMaterialLocalizations.delegate` faller testet.
- **De befintliga widgettesterna** letar efter svenska texter. Med (B) och
  "Som telefonen" skulle de få engelska om testmotorns språk är engelska.
  De sätter därför språklistan till svenska med `localesTestValue`, eller
  väljer "Svenska" uttryckligen i appens inställningar, så att de inte
  beror på testmotorns språk. Ett test med `localesTestValue` satt till
  engelska visar att "Som telefonen" då ger engelska.
- **På en telefon** (`docs/testprotokoll.md`, "Tillgänglighet"): TalkBack
  läser svenska etiketter, telefonens språk byts medan appen är öppen, och
  valet English.

## Det här ändras också

- **Butikstexterna:** "The app is in Swedish." (`docs/butikstexter.md:107`)
  blir "The app is in Swedish and English." med (B). Butikstexterna behöver
  då ägarens ok igen.
- **Integritetspolicyn:** inget i sak, eftersom valet stannar på
  telefonen. Den engelska delen skriver historikens val på svenska med en
  översättning efter, till exempel "Spara inte" (do not keep)
  (`docs/integritetspolicy.md:92-93`). Med (B) används de engelska namnen
  på valen i stället.
- **Data safety-underlaget:** inget. Valet sparas som de andra
  inställningarna.
- **Licenssidan:** `intl` kommer med av sig själv, eftersom Flutter samlar
  Dart-paketens licenser (`lib/app/licenses.dart:4-9`).
  `flutter_localizations` hör till Flutter, vars licens redan finns där.
  Det är **ej provat**.
- **Färdplanen:** G13 och raden om d-7 i F16 ändras i den PR som bygger,
  inte här.

## Rekommendation: (A) nu, sedan (B2)

- **(A)** rättar d-7 med ett paket ur Flutter och ett litet, välkänt paket
  från Dart-teamet. Ägaren behöver bara godkänna beroendena.
- **(B2)** ger valet Språk utan fler paket än (A), och testerna för ordval
  kan fortsätta läsa Dart-filer. (B1) är bättre om fler språk och
  översättare kommer senare, och ett byte från (B2) till (B1) går att göra
  då.
- Valet sparas i Olm-tillståndets karta, med "Som telefonen" som standard.
- **Ordningen:** (A) i en egen liten PR (d-7 i F16). (B2) i F17, när ägaren
  har godkänt de tre engelska meningarna ovan. Resten av översättningen
  godkänns i PR:en.

## Nya beroenden

| Paket | Version | Varifrån | Licens | Går att kombinera med AGPL-3.0 (0012) |
| --- | --- | --- | --- | --- |
| `flutter_localizations` | Samma som Flutter, 3.47.7 (`sdk: flutter`) | Flutter-SDK:n | BSD-3-Clause (Flutters `LICENSE`) | Ja |
| `intl` | 0.20.3, indirekt via `flutter_localizations` (`^0.20.3`). Med (B1) direkt, med exakt version | pub.dev, utgivare dart.dev | BSD-3-Clause | Ja |

- `intl` drar in `clock`, `meta` och `path`, som redan finns i låsfilen.
- Inget nytt i Android-bygget, och ingen ny behörighet.
- Låsfilen checkas in. En nyare `intl` kommer bara genom Dependabot, som
  andra paket (0004 §12).
- Licensfrågan i 0012 gäller som förut. MIT, BSD-3-Clause och Apache-2.0
  krockar inte med AGPL-3.0 enligt 0012.

## Vad kryptoexperten behöver granska

**Inget.** Ingen kryptografi ändras, och inget nytt lämnar telefonen. De
engelska texterna i "Teknisk information" beskriver samma sak som de
svenska. Kryptoexperten kan läsa båda, men det är ingen ny punkt att
granska.

## Ägaren beslutar

1. **Alternativ:**
   - [ ] (A) bara systemtexterna;
   - [ ] (A) nu och (B2) sedan (rekommenderas);
   - [ ] (A) nu och (B1) sedan;
   - [ ] (C) vänta.
2. Godkänns `flutter_localizations` (Flutter 3.47.7) och `intl` 0.20.3
   enligt tabellen ovan? Ja eller nej.
3. Blir språken svenska och engelska? Ja eller nej.
4. Om telefonen har ett annat språk: engelska eller svenska?
   Rekommenderas: engelska.
5. Sparas valet i Olm-tillståndets karta, med "Som telefonen" som
   standard? Ja eller nej. Rekommenderas: ja.
6. Godkänns de tre engelska meningarna i tabellen ovan? Ja eller nej.
7. Godkänner ägaren resten av de engelska texterna i klump i PR:en, med
   texterna som lovar något i en egen lista? Ja eller nej.
8. Får d-7 göras nu? Färdplanen säger "efter G3", och fas 2b säger att
   appen är provad lokalt med två telefoner efter G3
   (`docs/ROADMAP.md:237`). Ja eller nej.

## Källor (lästa 2026-11-30)

- Flutter 3.47.7, källkoden:
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_localizations/pubspec.yaml
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_localizations/lib/src/l10n/material_sv.arb
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_localizations/lib/src/material_localizations.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter/lib/src/material/app.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter/lib/src/material/about.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter/lib/src/widgets/app.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_tools/lib/src/localizations/gen_l10n.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_tools/lib/src/localizations/gen_l10n_templates.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_tools/lib/src/localizations/localizations_utils.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_tools/lib/src/commands/generate_localizations.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter_test/lib/src/window.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/packages/flutter/lib/src/widgets/localizations.dart
  - https://raw.githubusercontent.com/flutter/flutter/3.47.7/LICENSE
- pub.dev, `intl`: https://pub.dev/api/packages/intl och
  https://pub.dev/api/packages/intl/score; licensen:
  https://raw.githubusercontent.com/dart-lang/i18n/main/pkgs/intl/LICENSE
- Android, "Per-app language preferences":
  https://developer.android.com/guide/topics/resources/app-languages.md.txt
- Spärrad i molnmiljön, **ej läst**: Flutters sida om lokalisering,
  https://docs.flutter.dev/ui/internationalization
