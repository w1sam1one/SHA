# Underlag till Data safety (F10)

Vad SHA:s egen kod gör med data, med fil som källa. **Google Play är
uppskjutet (0014)**, så formuläret behövs bara om Play blir aktuellt
(`docs/release.md`, "Om Google Play blir aktuellt"); listan beskriver ändå
vad appen gör med data och är underlag till integritetspolicyn.

**Du måste själv kontrollera varje svar mot Googles definitioner innan du
skickar in**, om Play blir aktuellt. Listan säger vad koden gör, inte hur Googles formulär ska
tolkas, och den täcker inte vad Googles bibliotek (CameraX och media3) gör.
Allt nedan är läst i koden, inte provat på en telefon (G3).

## Vad som lämnar telefonen

| Data | Vart | Hur | Källa |
| --- | --- | --- | --- |
| Krypterade meddelanden (paket) | Den server som användaren skriver in under Inställningar | `https`, bara medan appen är öppen (med "Också i bakgrunden", 0030, frågar appen också medan den är stängd, och kastar svaret); innehållet är krypterat med Olm från telefon till telefon, och servern kan inte läsa det | `lib/features/transport/relay_client.dart`, `lib/features/transport/transport.dart`, `lib/crypto/src/sha_olm_service.dart` |
| Användarens eget namn och egen bild, om de är valda (0015) | Kontakterna, genom samma server | Som ett krypterat meddelande till varje kontakt; servern ser paketet och dess storlek (som visar om en bild är med) men kan inte läsa det. Bilden är omgjord på telefonen (256 × 256, utan Exif, XMP och IPTC) | `lib/features/transport/transport.dart` (`_planProfiles`, `_sendProfileTo`) |
| Bilder som användaren skickar i en chatt (0017) | Kontakten, genom samma server | Som krypterade meddelanden, högst 20 lika stora paket per bild; servern ser paketen och hur många de är (det visar ungefär bildens storlek) men kan inte läsa dem. Bilden är omgjord på telefonen (högst 1 600 bildpunkter per sida och 960 000 byte, utan Exif, XMP och IPTC); originalet sparas aldrig | `lib/features/chat/messaging_service.dart` (`sendImage`), `lib/features/chat/chat_image.dart`, `android/app/src/main/kotlin/se/sha/sha/profile/ProfileImageChannel.kt` |
| Brevlåde-ID (16 byte, byts varje dygn) | Samma server, i adressen | En pseudonym per kontakt, riktning och dygn. Med valet "Direkt" hämtas alla i samma fråga, och servern ser att de hör ihop även om IP-adressen ändras (0016) | `lib/features/chat/messaging_service.dart`, `lib/crypto/src/sha_crypto_service.dart` |
| Offentliga Olm-nycklar (i klartext i paketet), bara för kontakter från före 2026-12-19, tills ett nytt möte är bekräftat | Samma server | För alla andra ligger de innanför det yttre låset (0029), och servern ser dem inte. För de äldre: i de första meddelandena till en kontakt, och efter en ny skanning, tills ett svar har lästs: avsändarens identitetsnyckel (densamma till alla kontakter, och i QR-koden), basnyckeln och mottagarens engångsnyckel; i vanliga meddelanden avsändarens ratchet-nyckel. Så fungerar Olm | `lib/crypto/src/olm_wire_format.dart`, vodozemac 0.11.2 `src/olm/messages/pre_key.rs`, `docs/granskning/hotmodell.md` |
| IP-adress | Servern ser den, som vid all trafik | Relayns kod sparar den inte på disk eller i loggar. För spamgränsen finns den i RAM så länge det kommer anrop från adressen, även från andra på samma nät, och högst 90 sekunder efter det sista. Med valet "Använd Tor (kräver Orbot)" (0019, av från början) går trafiken genom Orbot och Tor-nätet, och servern ser en adress i Tor-nätet i stället; appen kan inte kontrollera att det är Orbot som svarar på porten | `relay/README.md`, `relay/ratelimit.go`, 0002, `lib/features/transport/relay_client.dart` |

Inget annat skickas av appens egen kod: inga konton, ingen analys, inga
kraschrapporter, inga annonser och ingen push. Det enda stället i `lib/`
som använder nätet är `lib/features/transport/relay_client.dart`
(`HttpClient`), och `pubspec.yaml` har inga paket för analys eller push.
Det är läst, inte testat: inget test hindrar att nätet används någon
annanstans.

ML Kit är borttaget (0012 (C1)). QR-koden läses i appen av `zxing2`, i ren
Dart (`lib/features/qr/qr_decoder.dart`). Om CameraX (via `camera`), eller
media3 som följer med det, skickar något till Google: **ej verifierat**.

## Vad som sparas på telefonen

Allt ligger krypterat i appens privata `noBackupFilesDir`, med en nyckel i
Android Keystore (`android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt`).
Backup och enhetsöverföring är avstängda (`allowBackup="false"`,
`android/app/src/main/res/xml/data_extraction_rules.xml`).

| Data | Hur länge | Källa |
| --- | --- | --- |
| Identitetens nyckelpar och Olm-kontot | Tills appen avinstalleras eller återställs (se nedan) | `lib/crypto/src/sha_crypto_service.dart`, `lib/crypto/src/sha_olm_service.dart` |
| Olm-sessioner per kontakt | Tills en nyare session har tagit över enligt (iv) i 0009, eller som ovan | `lib/crypto/src/sha_olm_service.dart` (`_removeOld`) |
| Engångsnycklar som har visats i en QR-kod men inte använts | 30 dagar | `lib/crypto/src/sha_olm_service.dart` (`keepUnusedOneTimeKeys`) |
| Mötets hemlighet, per kontakt (0029; nycklarna räknas fram när de behövs), och hemligheten i en kod som har visats | Tills kontakten tas bort, ett nyare möte har tagit över eller appen avinstalleras. En visad kod som ingen har svarat på raderas efter 30 minuter, vid nästa hämtning eller visning, och en kod från ett möte som aldrig blev bekräftat efter 30 dagar | `lib/crypto/src/sha_olm_service.dart` (`showMeetingCode`, `acceptMeeting`), `lib/crypto/src/meeting_key.dart` |
| Räknare för paket som inte gick att läsa | Tills appen har visat dem | `lib/crypto/src/sha_olm_service.dart` (`clearFailureCounts`) |
| Kontakter: namnet användaren skriver, när ni möttes, kontaktens offentliga nycklar | Som ovan | `lib/crypto/src/sha_olm_service.dart` |
| Kontaktens eget namn och egen bild (0015), i en egen post per kontakt | Tills kontakten skickar ett nytt, eller som identiteten | `lib/crypto/src/sha_olm_service.dart` (`keepContactProfile`) |
| Användarens eget namn och egen bild (omgjord; originalet sparas aldrig), löpnumret och vilka kontakter som har fått dem | Som identiteten; skickas krypterat till kontakterna | `lib/features/transport/transport_settings.dart`, `lib/features/transport/transport.dart` (`_planProfiles`) |
| Meddelanden som inte har skickats eller visats | Tills de har skickats eller visats | 0005 (i), `lib/crypto/src/sha_olm_service.dart` |
| Historiken: skickade och visade meddelanden | Den tid användaren väljer under Inställningar: Spara inte, 7 dagar, 30 dagar (standard), 1 år eller För alltid (tills användaren raderar dem, till exempel med "Radera alla chattar"). Sedan tas de bort ur appen; kopior kan finnas kvar i telefonens minne tills appen avinstalleras | 0010 (B), `lib/crypto/src/sha_olm_service.dart` (`_keepInHistory`, `_pruneHistory`), `lib/features/transport/transport.dart` (`deleteAllChats`) |
| Bilder i chattarna (0017): skickade och mottagna, hela, i en egen post per bild | Som historiken. Med "Spara inte" tills bilden har skickats eller visats; chatten håller den sedan i minnet tills appen stängs | `lib/crypto/src/sha_olm_service.dart` (`encryptAll`, `keepFile`, `markFileShown`), `lib/features/chat/chat_files.dart` |
| Bitar av en bild som är på väg in och inte har kommit fram helt | Tills bilden är hel, annars minst 72 timmar: de tas bort nästa gång appen hämtar från servern efter det | `lib/features/transport/incoming_pieces.dart` |
| Serverns adress och hur ofta appen hämtar | Som identiteten | `lib/features/transport/transport_settings.dart` |
| Bara med "Också i bakgrunden" (0030, av från början), **utanför valvet** i appens egen lagring: serverns adress, Orbots port om Tor är valt, brevlåde-ID för de dygn som hämtas nu och 3 dygn framåt, en markör per brevlåda, hur ofta kontrollen körs och notisens språk. Inga nycklar, namn eller meddelanden | Tills valet stängs av; brevlådorna byts ut varje gång appen öppnas | `lib/features/background/background_state.dart`, `android/app/src/main/kotlin/se/sha/sha/background/BackgroundStore.kt` |
| Hashar av hämtade paket (för att känna igen dubbletter) | Minst 72 timmar; de rensas vid nästa skrivning efter det | `lib/crypto/src/sha_olm_service.dart` (`keepHashes`) |

`resetIdentity()` raderar allt, valvets nyckel först
(`lib/crypto/src/crypto_service.dart`). Appen erbjuder det bara när nyckeln
inte går att läsa ("Radera och skapa ny identitet?",
`lib/features/onboarding/identity_recovery_screen.dart`). Annars raderar en
avinstallation allt.

## Behörigheter

- `CAMERA`: bara för att skanna QR-koder, och bara medan skannern är öppen
  och appen syns (`lib/features/qr/qr_camera.dart`). Bilderna läses i
  minnet och sparas eller skickas inte. Skannern spelar inte in något
  ljud (`enableAudio: false`, `test/security/microphone_test.dart`).
- `RECORD_AUDIO` (0018): bara för röstmeddelanden. Android frågar första
  gången användaren spelar in, aldrig vid start. Ljudet läses med
  `AudioRecord` och görs om till AAC LC i minnet (`MediaCodec`); inget
  skrivs okrypterat till lagringen, och en inspelning slängs när appen
  inte längre är i förgrunden
  (`android/app/src/main/kotlin/se/sha/sha/voice/VoiceChannel.kt`,
  `MainActivity.onPause`). Mikrofonen slås på när användaren håller in
  knappen i en chatt och av när den släpps; inspelningen skickas först
  när användaren trycker på "Skicka"
  (`lib/features/chat/voice_draft.dart`).
- `USE_BIOMETRIC`: bara för app-låset (0011 (B)). Telefonens eget lås,
  till exempel fingeravtryck, PIN-kod eller mönster; appen får bara veta ja
  eller nej, och
  inget sparas (`android/app/src/main/kotlin/se/sha/sha/lock/AppLockChannel.kt`).
- `NFC` (0026): bara för "Håll ihop telefonerna" vid mötet. På först
  efter telefonens lås, bara medan sidan är öppen och appen syns, och av
  efter ett byte eller 60 sekunder. Det som skickas är samma kod som i
  QR-koden, med mötets hemlighet (0029), och kan avlyssnas på några meters
  håll; inget sparas om den andra förrän användaren har bekräftat
  kontrollkoden
  (`android/app/src/main/kotlin/se/sha/sha/nfc/`, `lib/features/qr/nfc_meeting.dart`).
- `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` och
  `ACCESS_NETWORK_STATE` (0030): bara för kontrollen i bakgrunden, som är
  av från början. Notisen säger bara "Nytt meddelande", kontrollen
  fortsätter efter en omstart, och den körs bara när telefonen har nät.
  Android frågar om notiser först när användaren slår på valet
  (`android/app/src/main/kotlin/se/sha/sha/background/`).
- `INTERNET`: i appens egen kod bara för servern
  (`android/app/src/main/AndroidManifest.xml`). Behörigheten gäller hela
  appen, även biblioteken (se CameraX och media3 ovan).
- Det som biblioteken lägger till (`WRITE_EXTERNAL_STORAGE` och
  `READ_EXTERNAL_STORAGE`) tas bort ur manifestet. De lägger också till
  `RECORD_AUDIO` och `ACCESS_NETWORK_STATE`, som appen nu begär själv. CI
  kontrollerar att release-manifestet bara begär `CAMERA`, `INTERNET`,
  `USE_BIOMETRIC`, `RECORD_AUDIO`, `NFC`, `POST_NOTIFICATIONS`,
  `RECEIVE_BOOT_COMPLETED`, `ACCESS_NETWORK_STATE` och androidx.core:s interna
  `io.github.w1sam1one.sha.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`
  (`.github/scripts/check-manifest.py`, `docs/release.md`, punkt 0).

## Annat

- **Ingen loggning** i appkoden (`test/security/no_logging_test.dart`).
- **Urklipp:** appens egna kopieringsknappar finns bara i debugbyggen
  (`kDebugMode` i `lib/features/onboarding/identity_screen.dart` och
  `lib/features/qr/my_qr_screen.dart`). Vanliga textfält har systemets
  kopiera och klistra in.
- **Skärmdumpar** är avstängda (`FLAG_SECURE`,
  `android/app/src/main/kotlin/se/sha/sha/MainActivity.kt`).

## Förslag till svar (ej kontrollerade mot Googles definitioner)

- **Samlar appen in data?** Meddelandena går via en server men är krypterade
  från telefon till telefon. Google undantar data som är krypterad så att
  bara avsändare och mottagare kan läsa den; **kontrollera** att det gäller
  här (F9); samma fråga gäller det egna namnet (datatypen "Namn") och
  den egna bilden och bilderna i chattarna (datatypen "Foton"), som går
  krypterade till kontakterna. Kontrollera också IP-adressen och brevlåde-ID:n, som når
  servern okrypterade, och om spamgränsens 90 sekunder räknas som tillfällig
  behandling.
- **Delas data med tredje part?** Inte av appens egen kod. CameraX: se ovan.
- **Krypteras data under överföring?** Ja: `https`, och innehållet med Olm.
- **Kan användaren be att data raderas?** Allt på telefonen raderas när
  appen avinstalleras; det finns ingen egen knapp för det i vanlig
  användning. På servern finns paket i högst 48 timmar (`relay/limits.go`,
  `packetTTL`). Om Play kräver en raderingsfunktion i appen: kontrollera om
  Play blir aktuellt (0014).
