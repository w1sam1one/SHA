# Granskning av Flutter/Dart-lagret och bygget

Underlag för villkor 2 i 0003 ("Beslut") och 0004 §13 punkt 2 och 10.

## Lagren

| Lager | Var | Regler |
| --- | --- | --- |
| Kryptomodulen | `lib/crypto/` | Appen når den bara via `CryptoService` (`lib/crypto/crypto.dart`). Modulen importerar inget UI eller appkod (`test/security/no_logging_test.dart`). |
| Valvet, inbyggt | `android/app/src/main/kotlin/se/sha/sha/keystore/` | AES-256-GCM med en Keystore-nyckel, StrongBox om den finns, bara upplåst telefon från Android 9 (`KeystoreVault.kt:215-225`). Fasta felkoder, inga loggar. |
| Transporten | `lib/features/transport/` | Bara `dart:io`; `https` (och `http` till telefonen själv utanför release); ingen komprimering, inga omdirigeringar, en anslutning per anrop. |
| App-låset | `lib/features/lock/`, `android/app/src/main/kotlin/se/sha/sha/lock/` | Telefonens eget lås via plattformens `BiometricPrompt` (Android 11+) eller `KeyguardManager` (9–10). Inget bibliotek, ingen nyckel: svaret är bara ja eller nej. Tiden i bakgrunden med `elapsedRealtime`. Ett fel håller appen låst. |
| UI | `lib/features/`, `lib/ui/` | Inga kryptoord utanför texterna i "Teknisk information" (`lib/l10n/technical_sv.dart`, `technical_en.dart`); "servern", aldrig "relayn"; inga felobjekt i texter. |

## Beroenden

Från `pubspec.yaml`; exakta versioner står i `pubspec.lock`, som är
incheckad.

| Paket | Version | Varför |
| --- | --- | --- |
| `flutter_vodozemac`, `vodozemac` | 0.10.0 (exakt) | Olm (0003) |
| `flutter_rust_bridge` | 2.13.0 (exakt) | Bindningarna till Rust |
| `cryptography` | 2.9.0 (exakt sedan 2026-11-29, `build_pins_test.dart`) | AES-GCM, HKDF, SHA-256, X25519 |
| `flutter_riverpod` | ^3.4.3 | Tillstånd i appen |
| `qr_flutter` | ^4.1.0 | Visa QR-koden |
| `camera` | 0.12.2 (exakt) | Kameran för skannern (CameraX), 0012 (C1) |
| `camera_platform_interface` | 2.15.1 (exakt, dev) | Låtsaskameran i skannertesterna (`test/widget/qr_camera_test.dart`); samma version som `camera` drar in |
| `zxing2` | 0.2.4 (exakt) | Läsa QR-koden, i ren Dart, 0012 (C1) |
| `flutter_localizations` | ur Flutter 3.47.9 | Flutters egna texter på svenska, 0022 (A) |
| `intl` | 0.20.3 (indirekt, i låsfilen) | Dras in av `flutter_localizations`; appens kod använder det inte |
| `flutter_lints` | ^6.0.0 (dev) | Lintreglerna i `analysis_options.yaml` |

`test/security/olm_versions_test.dart` kontrollerar att Olm-paketen är
låsta.

## Bygget

- **Flutter 3.47.9**, kontrollerad med SHA-256 i CI (`ci.yml`).
- **Rust i Android-bygget är inte låst:** pluginets cargokit kör
  `rustup run stable cargo build` utan `--locked` (kommentaren överst i
  `ci.yml` och steget "Rust toolchain used by cargokit"). Värdbyggena (spiken och `tool/build_native_host.sh`) använder
  Rust 1.97.0 och `--locked`. 0004 §13 punkt 10: antingen låses det, eller
  så godtar ägaren det efter den här granskningen.
- **Cargokits byggverktyg (Dart) hämtas olåst.** `run_build_tool.sh` i
  pluginet skriver en egen `pubspec.yaml` utan låsfil och kör `dart pub get`
  vid varje Android-bygge, i CI och hos ägaren. Det gav `meta` 1.19.0,
  `petitparser` 7.1.0 och `web` 1.1.2 mot verktygets egen låsfil (1.18.3,
  7.0.2, 1.1.1) när granskaren provade (helhetsgranskningen 2026-11, f-2).
  Det är Dart-kod som styr Rust-bygget, och det hör till 0004 §13 punkt 10
  tillsammans med Rust ovan: ägaren godtar det eller så låses det i
  pluginet.
- **Actions är låsta till fulla SHA:er.** `permissions: contents: read`.
- **Dependabot** följer Actions, relayns Go-moduler och spikens Dart-paket
  (`.github/dependabot.yml`). Versionsuppdateringarna för appens Dart-paket
  är avstängda sedan 2026-11-27, eftersom Dependabot räknade fram låsfilen
  med en annan Flutter än 3.47.7; `pubspec.yaml` låser nu Flutter (`flutter: 3.47.9` sedan 2026-12-18),
  och förslaget till hur paketen sköts står i 0004 §12, punkt 4, och väntar
  på G7. Alerts och security updates väntar också på G7.
- **Kända sårbarheter i Rust och Go** letas efter varje måndag av jobbet
  "Known vulnerabilities" i `ci.yml` (kodgranskningen 2026-12-07, fynd 5):
  `cargo audit` mot pluginets egen `Cargo.lock` (262 paket) och
  `govulncheck` mot relayn. Dependabot ser ingetdera. Första körningen,
  2026-12-23, gav fyra träffar i `Cargo.lock`. Ingen av dem når appen
  enligt en läsning av varningarna och av vodozemacs kod, och skälen står i
  `.github/scripts/audit-rust.sh`:
  - `curve25519-dalek` 5.0.0 (RUSTSEC-2026-0620) räknar fel med AVX-512.
    Det gäller bara x86-datorer med ett särskilt bygge, inte telefoner, och
    inte X25519.
  - `serde_json` 1.0.154 (RUSTSEC-2026-0649, 0650 och 0659): vodozemac
    läser bara sina egna sparade tillstånd med det, inget från en kontakt
    eller servern.

  Undantagen tas bort när `flutter_vodozemac` uppdateras. En träff som inte
  är undantagen gör jobbet rött, och GitHub mejlar. Paket utan underhåll
  skrivs bara ut.
- **Debug och release:** debug-bygget har utvecklarhjälp (kopiera koden,
  ange koden för hand: `kDebugMode`) och går att felsöka. Hur appen delas
  ut: som APK från hemsidan och GitHub Releases (0014).

## Android

- **Behörigheter** i appens eget manifest: `CAMERA`, `INTERNET`,
  `USE_BIOMETRIC` (app-låset), `RECORD_AUDIO` (röstmeddelanden, 0018),
  `NFC` (mötet, 0026) och, för kontrollen i bakgrunden (0030),
  `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` och `ACCESS_NETWORK_STATE`.
  De två andra som biblioteken lägger till (lagringen) tas bort med `tools:node="remove"`.
  Kravet `camera.any` är valfritt (`tools:replace`), och androidx.core:s
  interna `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` får finnas. CI
  kontrollerar det sammanslagna release-manifestet
  (`.github/scripts/check-manifest.py`, `docs/release.md`, punkt 0).
- **Ingen backup** (`allowBackup="false"`, `data_extraction_rules.xml`), och
  valvet ligger i `noBackupFilesDir`.
- **`FLAG_SECURE`** (`MainActivity.kt`, `onCreate`): inga skärmdumpar.
- **`network_security_config.xml`:** ingen klartext och bara systemets
  CA:er. `dart:io` läser inte den filen; transportens egna regler står i
  `lib/features/transport/relay_client.dart:77`.
- **Tangentbordet** ombeds att inte lära sig av det som skrivs.

## Att granska särskilt

1. Att inga nycklar, ingen klartext och inga nonces loggas, och att
   bibliotekens feltexter aldrig visas (`test/security/no_logging_test.dart`
   och `lib/core/errors.dart`).
2. Plattformskanalen: att varje fel blir en fast kod, och att byte från
   kanalen kopieras innan de nollas (`android_keystore_vault.dart`).
3. Att `dart:io` gör samma TLS-kontroll som Android: bara systemets
   rotcertifikat, ingen `badCertificateCallback`.
4. Riverpod 3: att ingen provider ändras under ett bygge, och att
   `ref.mounted` kontrolleras efter `await`.
5. Att Rust i Android-bygget inte är låst (se ovan).
6. CameraX: vad den gör med kamerabilden, och om den använder nätet (ej
   verifierat). Den drar in media3, som begär `ACCESS_NETWORK_STATE`; den
   behörigheten tas bort ur manifestet. ML Kit är borttaget (0012 (C1)). `zxing2` har ett fel i hur
   den hittar koden: vissa koder läses bara när bilden vrids, så
   `lib/features/qr/qr_decoder.dart` vrider en bild som inte gav något
   (`test/features/qr_decoder_test.dart`).
