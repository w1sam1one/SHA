# Vad som är testat

Alla tester körs i CI på varje PR (`.github/workflows/ci.yml`):

- **`flutter`-jobbet:** `flutter analyze` och `flutter test`. Olm-biblioteket
  byggs för datorn med `tool/build_native_host.sh` och relayn med
  `tool/build_relay.sh`.
- **`app-android`-jobbet:** testerna i `integration_test/` på en emulator
  (API 35, x86_64).
- **`app-arm64`-jobbet:** bygger debug-APK:n för riktiga telefoner
  (arm64-v8a), som `docs/prototyp.md` beskriver, och kontrollerar att
  Flutter, Olm och alla andra inbyggda bibliotek finns med för arm64. APK:n
  laddas inte upp och körs inte.
- **`relay`-jobbet:** `go vet` och `go test -race`.
- **`spike-vodozemac`-jobbet:** spikens egna tester (0003).

## Per område

| Område | Tester | Var | Körs |
| --- | --- | --- | --- |
| R1–R7 från spiken, krascher enligt §6, sessionsnummer, `resetIdentity()` | 26 | `test/crypto/olm_service_cases.dart` | Datorn och emulatorn (R8) |
| Kontakter, sessionsregeln 0006, engångsnycklar §8 | 15 | `test/crypto/olm_contacts_test.dart` | Datorn |
| Radering av gamla sessioner, 0009 (iv): varje villkor, motexemplet, utkorgen, omstart, tillstånd från före F2 | 16 | `test/crypto/olm_session_removal_test.dart` | Datorn |
| Historiken, 0010 (B): egna poster med slumpade namn, krasch vid varje skrivning, full post och dubbletter vid gränsen, rensning, skadad eller oläsbar post, återställning | 14 | `test/crypto/olm_history_test.dart` | Datorn |
| Storlekstabellen §4 med riktiga Olm-meddelanden, kedjeindex 127/128/16 384 | 6 | `test/crypto/olm_sizes_test.dart` | Datorn |
| Utfyllnaden (A) | 8 | `test/crypto/olm_padding_test.dart` | Datorn |
| Paketformat 3 | 6 | `test/crypto/olm_wire_format_test.dart` | Datorn |
| Mötets nyckel (F33, 0029): räkningarna mot fasta vektorer och paketformat 4 | 25 | `test/crypto/meeting_key_test.dart`, `test/crypto/packet_v4_test.dart` | Datorn |
| Mötet i Olm-lagret (0029): lediga och bundna koder, svarsmärket, det yttre låset, bekräftelsen och stängningen av det gamla | 44 | `test/crypto/olm_meeting_test.dart`, `test/crypto/olm_meeting_lock_test.dart` | Datorn |
| Mötet i transporten och på skärmen (F33): bekräftelsen, brevlådorna, arket, raden under kontakten | 38 | `test/features/meeting_transport_test.dart`, `test/widget/meet_test.dart`, `test/widget/meeting_row_test.dart` | Datorn |
| Kontrollen i bakgrunden (F37, 0030): frågan, markörerna, det som sparas utanför valvet, valet och manifestet | 37 | `test/features/background_check_test.dart`, `test/features/background_service_test.dart`, `test/widget/background_settings_test.dart`, `test/security/background_test.dart` | Datorn (Android-delen läses bara i källkoden) |
| Läskvitton och ringarna (F38, 0031) | 23 | `test/features/receipt_payload_test.dart`, `test/features/receipt_transport_test.dart`, och delar av `test/widget/chat_screen_test.dart` | Datorn |
| En chatt under en annan sida, bakom låset eller med appen i bakgrunden visar och kvitterar inget (F39) | 10 | `test/widget/covered_chat_test.dart` | Datorn |
| Inställningar och felräknare i valvposten | 5 | `test/crypto/olm_settings_test.dart` | Datorn |
| Valvet: skriva, läsa, stora poster, återställning, misslyckad skrivning, avbruten återställning, byte som kan nollas | 7 | `integration_test/vault_test.dart` | Emulatorn |
| Valvets felkoder | 6 | `test/crypto/android_keystore_vault_test.dart` | Datorn |
| Mätningen i 0005 och med 50 sessioner | 2 | `integration_test/olm_service_test.dart` | Emulatorn |
| QR-koden `shaid:2` | 4 | `test/features/contact_code_test.dart` | Datorn |
| Skannern (0012 (C1)): koden som "Min QR" ritar, 100 slumpade koder, koderna som `zxing2` bara läser vridna eller kastar fel på, utfyllda rader, en bild i taget | 12 | `test/features/qr_decoder_test.dart` | Datorn |
| Kameran: start, bakgrund och tillbaka, även mitt i en start, att lämna skärmen, nekad behörighet, ficklampan | 5 | `test/widget/qr_camera_test.dart` | Datorn (en låtsaskamera) |
| Release-manifestet: bara behörigheterna i `docs/release.md`, punkt 0, ingen krävd hårdvara | – | `.github/scripts/check-manifest.py` | CI (emulatorjobbet) |
| `FLAG_SECURE` i alla byggtyper, i källkoden: `onCreate` är exakt `super.onCreate` och flaggan, `setFlags` anropas bara där, inget annat ändrar fönstrets flaggor, och det finns ingen annan aktivitet i koden eller i någon byggtyps manifest (F11) | 2 | `test/security/flag_secure_test.dart` | Datorn |
| Skärmbilderna till butiken (F11): den riktiga appen, fem skärmar, rätt skärm i varje bild och inte låset, ingen bild svart eller tom, och inga bilder på en enhet där SHA redan har en identitet. Att `FLAG_SECURE` är satt följer av källkoden (raden ovan) och är inte kontrollerat medan testet kör | 1 | `integration_test/screenshots_test.dart` | Emulatorn |
| Certifikatets fingeravtryck (F13, 0014 (2b)): samma värde, eller "inte skapat än (G9)", i README, SECURITY.md och `docs/hemsida.md`, i rätt form, och en länk till releaserna i alla tre | 2 | `test/release/fingerprint_test.dart` | Datorn |
| Appens signatur i "Teknisk information" (F14, 0014 (2c)): fingeravtrycket, att det inte bevisar något, ett debug-bygge, ett fel, och att telefonens svar kontrolleras | 4 | `test/widget/app_signature_test.dart` | Datorn (en låtsastelefon) |
| Appens signatur på emulatorn: Android ger ett fingeravtryck i rätt form, och ett testbygge är ett debug-bygge | 1 | `integration_test/app_signature_test.dart` | Emulatorn |
| Ingen signeringsnyckel eller `key.properties` i repot (F13, 0014), enligt `git ls-files` | 2 | `test/security/no_keys_test.dart` | Datorn |
| Ändringsloggen (F12): den översta versionen är den i `pubspec.yaml`, versionCode minskar nedåt i filen, bara den översta är "inte släppt", och texten följer 0002 | 2 | `test/release/changelog_test.dart` | Datorn |
| Butikstexterna (F11) och hemsidan: förbjudna ord enligt 0002 på svenska och engelska, längderna, hemsidans text, och inget löfte om öppen källkod förrän `LICENSE` är AGPL-3.0 | 4 | `test/security/store_texts_test.dart` | Datorn |
| Android-biblioteken på licenssidan (0012): listan i `assets/licenses/android.txt` jämförs med Gradles lista för release-bygget, varje rad i Gradles träd måste ha en exakt version, licensnamnet ur bibliotekets POM måste stå på en kort lista, och ett bibliotek under BSD eller MIT måste ha sin text på sidan | – | `.github/scripts/android-licenses.py`, provat med `test-ci-scripts.sh` | CI (emulatorjobbet) |
| JSON-texten v3 | 6 | `test/features/message_payload_test.dart` | Datorn |
| Relay-klienten mot en server på datorn | 11 | `test/features/relay_client_test.dart` | Datorn |
| Transporten med två appar och en låtsasserver: 204, 507, 429, dubbletter, krascher, rundor, kontaktens tid till 0009, historiken efter en omstart, "Spara inte", kallstart, kortare tid, en oläsbar post och intervallen i F19 | 27 | `test/features/transport_test.dart` | Datorn |
| Rundorna i §9 (b) och spamgränsen | 4 | `test/features/fetch_plan_test.dart` | Datorn |
| Hela kedjan mot den riktiga relayn | 5 | `test/chain/relay_chain_test.dart` | Datorn |
| Texterna i §10 | 5 | `test/features/notice_texts_test.dart` | Datorn |
| Inga loggar, inga felobjekt i texter, inget som liknar nycklar | 5 | `test/security/no_logging_test.dart` | Datorn |
| Inga kryptoord i texter, inga löften som inte håller (0002, "Formuleringar i appen"), låsta Olm-versioner | 4 | `test/security/` | Datorn |
| Skärmar: chatten, QR-fliken, livscykeln, återställning, licenssidan (F5), vad servern ser och VPN-meningen (F5), kontrast | 22 | `test/widget/`, `test/ui/` | Datorn |
| App-låset (F4): låst vid start, avbrutet, den valda tiden i bakgrunden (direkt, 5 och 15 minuter, och direkt när inställningarna inte är lästa) mätt med telefonens tid sedan start, telefonens egen fråga, en långsam PIN-skärm, inget skärmlås, fel håller det låst, en öppen sida bakom låset, hemskärmen bakom låset, en notis, skärmen täckt vid återkomst, åter i bakgrunden under kontrollen, kanalen till Android, ett nytt val medan appen är öppen låser inte | 24 | `test/widget/app_lock_test.dart` | Datorn (en låtsastelefon) |
| Relayn: gränser, loggar utan IP, spamgräns | – | `relay/*_test.go` | Datorn |
| Slumptal för långlivade nycklar (`entropy.dart`) | 3 | `test/crypto/entropy_test.dart` | Datorn |
| X25519, HKDF och brevlåde-ID (används för §3 (A)), och det gamla formatet 2 | 19 | `test/crypto/crypto_service_test.dart` | Datorn |
| AES-256-GCM och utfyllnaden i format 2 | 9 | `test/crypto/aes_gcm_test.dart`, `test/crypto/padding_test.dart` | Datorn |
| Serverns adress, intervallen (F19: 5 s till 60 min, eget värde 5 s till ett dygn, val sparade före F19), varningen för för många kontakter, historikens längd (också "För alltid"), låstiden och tangentbordet | 10 | `test/features/transport_settings_test.dart` | Datorn |
| Inställningarnas sidor (F17): en per område, Integritet, Historik med "För alltid", "Radera alla chattar" som frågar först, Om SHA med versionen, Server och hämtning med åtta val, eget värde och varningen (F19) | 8 | `test/widget/settings_test.dart` | Datorn |
| "Radera alla chattar" (F17): historiken, det lästa men inte visade och chattarna tas bort, det som väntar på att skickas tas också bort (G15), också medan utkorgen skickas; "För alltid" tar inte bort något efter tio år, och ett meddelande som kommer under raderingen blir kvar | 3 | `test/features/transport_test.dart` | Datorn |
| "Radera en kontakt" (F17, G15): kontakten, chatten, historiken, utkorgen och inställningarna om kontakten tas bort och inget skickas sedan; en kontakt som raderas under en hämtning läses inte och sparas inte igen; en radering som inte går att spara ger felet och kontakten visas igen; sidan frågar först | 4 | `test/features/transport_test.dart`, `test/widget/settings_test.dart` | Datorn |
| Granskningen 2026-12-27 (F39): äldre brevlåda läses före nyare också när svaret kommer sist, ett nekat paket stoppar bara sig självt och kan tas bort, en klocka som hoppar framåt raderar inte historiken, en kontakt som tas bort mitt i en läsning sparas inte igen, en blockering gäller från nästa paket; "Kom kanske inte fram" efter 48 timmar | 21 | `test/features/lost_messages_test.dart`, `test/features/delivery_test.dart`, `test/widget/chat_screen_test.dart` | Datorn |
| `removeContact` och `clearOutbox` i Olm-lagret (G15): allt om kontakten tas bort och en annan kontakt rörs inte, inställningarna i samma skrivning, krasch mellan historikposten och tillståndet, ny kontakt efter nytt möte, och sessionerna läser vidare förbi paket som aldrig skickades | 7 | `test/crypto/olm_remove_test.dart` | Datorn |
| Inkognitotangentbordet (F17): varje textfält sätter `enableIMEPersonalizedLearning`; chatten, namnet och sökningen följer inställningen, och sökningen är inkognito medan inställningarna läses och när de inte går att läsa | 5 | `test/security/keyboard_test.dart`, `test/widget/chat_screen_test.dart` | Datorn |
| Versionen från Android (F17) | 1 | `integration_test/app_signature_test.dart` | Emulatorn |
| Utseende (F17): Ljust och Mörkt väljer palett, Som telefonen följer telefonen, textstorleken läggs på telefonens, sidan sparar valen, ingen skärm väljer palett själv, QR-koden mörk på ljust i ljust tema, skannern alltid mörk | 7 | `test/widget/appearance_test.dart` | Datorn |
| Tema per chatt (F18): Svartvitt ger chatten den svartvita paletten, menyn sparar valet för just den chatten, bara kontakt-ID:n läses ur inställningarna | 2 | `test/widget/chat_screen_test.dart`, `test/features/transport_settings_test.dart` | Datorn |
| Blockera (F17): ingen hämtning och inget skickat för en blockerad kontakt, inte heller i rundan, utkorgen skickas efter avblockering, en blockering under en pågående hämtning eller sändning gäller direkt, chatten visar det, dialogen frågar först och tar inte bort något som sparats under tiden, TalkBack säger "Blockera", bara kontakt-ID:n läses | 5 | `test/features/transport_test.dart`, `test/features/transport_settings_test.dart`, `test/widget/settings_test.dart`, `test/widget/chat_screen_test.dart` | Datorn |
| Kontrast i alla tre paletterna (F17, F18 Svartvitt): text 4,5:1 på alla ytor, status, knappar och bubblor, QR-koden 7:1, fältkanter 3:1; Svartvitt behåller grönt, varning och fara | 18 | `test/ui/contrast_test.dart` | Datorn |
| "Verifierad i person" | 3 | `test/security/trust_display_test.dart` | Datorn |
| Olm i appbygget: biblioteket laddas och en session går åt båda hållen | 2 | `integration_test/olm_build_test.dart` | Emulatorn |
| Debug-APK:n för arm64: bygget går igenom, och Flutter, Olm och varje inbyggt bibliotek som APK:n har för något annat ABI finns för arm64-v8a | – | `.github/scripts/check-apk-abi.py`, provat med `test-ci-scripts.sh` | CI (`app-arm64`) |

## Mutationer

Varje ny regel har minst en avsiktlig ändring som visade att ett test
faller (`CLAUDE.md`). De står i respektive PR:
[#20](https://github.com/w1sam1one/SHA/pull/20),
[#22](https://github.com/w1sam1one/SHA/pull/22),
[#23](https://github.com/w1sam1one/SHA/pull/23),
[#24](https://github.com/w1sam1one/SHA/pull/24),
[#25](https://github.com/w1sam1one/SHA/pull/25),
[#26](https://github.com/w1sam1one/SHA/pull/26) och
[#43](https://github.com/w1sam1one/SHA/pull/43), med rättningar i
[#44](https://github.com/w1sam1one/SHA/pull/44), och i PR:erna från
helhetsgranskningen 2026-11 (#57 och senare).

## Mätt

- **0005, på emulatorn:** tillståndet var 844–847 KiB, en skrivning till
  valvet tog högst 49 ms och kryptering med sparande högst 83 ms. Gränsen är
  300 ms.
- **50 sessioner för en kontakt:** högst 16 ms.
- **nginx 1.24 med relayn**, provat lokalt: 65 712 byte tas emot och 65 713
  stoppas (`relay/README.md`).

## Inte testat

- Hela testprotokollet på riktiga telefoner (arm64): G3 och villkor 1 i
  0003. Ägaren har provat appen på två telefoner, senast 2026-12-21. CI
  bygger APK:n för arm64 men kör den inte.
- Att ta bort skärmlåset (`KeystoreVault.kt`): provat en gång på emulatorer
  2026-12-27 (hotmodellen), men inte med ett test i CI.
- Bygget för 32-bitars arm (armeabi-v7a), som `flutter build apk --debug`
  också gör.
- Ett fsync som misslyckas, och ett strömavbrott mitt i en skrivning.
- StrongBox och farten på en riktig telefon (F6).
- Kedjeindex från 2 097 152 (4 byte).
- Hela storlekstabellen på Android; R7 kontrollerar tre rader där.
- TLS mot relayn i kedjetesterna (nginx provades för hand, P5).
- ~~En fast testvektor för brevlåde-ID (0004 §11.4), och för kopian av
  kontrollkoden i `sha_crypto_service.dart`~~: finns sedan 2026-11-29 i
  `test/crypto/fixed_vectors_test.dart`, räknade på sidan med Pythons
  `cryptography` från RFC 7748:s X25519-nycklar, och de två kopiorna av
  sifferfunktionen ger samma kod (F16 a-1). Kontrollkodens 20 siffror har
  en vektor sedan #67 (`test/crypto/verification_digits_test.dart`).
- TalkBack (F6).
- Skannern med en riktig kamera: att kameran startar, stängs och läser en
  kod på en telefon, och hur fort (G3). Emulatorn i CI har ingen kamera.
