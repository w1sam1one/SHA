# SHA – Secure Human Authentication

> [!WARNING]
> **Ogranskad prototyp. Använd den inte för riktiga hemligheter. Koden är
> publik för insyn men får inte kopieras eller delas ut (All rights
> reserved).**
>
> Hittar du en säkerhetsbugg, rapportera den privat enligt
> [`SECURITY.md`](SECURITY.md), inte i ett öppet issue.

Säker meddelandeapp där två personer först **träffas fysiskt** och skannar
varandras QR-koder. Först då kan de skriva till varandra, end-to-end-krypterat.

Det här är en intern prototyp på väg mot version 1 (fas 2 och 3 i
[`docs/ROADMAP.md`](docs/ROADMAP.md)):
Flutter, Android, Riverpod, Olm via `flutter_vodozemac`, och en liten server
(`relay/`) som bara lämnar och hämtar krypterade paket. Kryptot är inte
granskat av en kryptoexpert än. Designen följer skisserna i SHA-canvasen
(Identitet · Min QR · Skanna · Kontakter · Chatt).

## Kontrollera appen

När appen delas ut (0014) är varje APK signerad med ägarens nyckel. Jämför
signeringscertifikatets fingeravtryck med det här innan du installerar.
Den första raden är i den form som `keytool` och de flesta verktyg visar,
den andra som `apksigner verify --print-certs SHA-x.y.z.apk` visar den
("SHA-256 digest", gemener utan kolon).

Signeringscertifikatets SHA-256: inte skapat än (G9)

Samma värde som apksigner visar det: inte skapat än (G9)

APK-filens egen SHA-256 står i varje release:
https://github.com/w1sam1one/SHA/releases

## Kom igång

```bash
flutter pub get
flutter test          # krypto-, protokoll- och widgettester
flutter analyze
flutter run           # Android-enhet eller emulator (API 28+, Android 9)
```

Att bygga appen för Android kräver också Rust via `rustup`: Olm-pluginet
`flutter_vodozemac` kompilerar sin Rust-del från källkod vid bygget.
Pluginet bygger med `rustup run stable`, lägger själv till Android-målen och
hämtar Rust-paket från crates.io, så bygget behöver nät.

`flutter test` behöver två saker som byggs först (som i CI):
- `./tool/build_native_host.sh`: Olm-biblioteket för datorn (Rust), för
  Olm-testerna;
- `./tool/build_relay.sh`: relayn (Go), för testerna av hela kedjan i
  `test/chain/`.

`flutter analyze` behöver inget av det.

Så provar du prototypen med två telefoner: [`docs/prototyp.md`](docs/prototyp.md).

Utan kamera (t.ex. emulator), i **debug-bygge**: tryck kopiera-ikonen på
**Min QR** på den ena enheten och använd **Ange kod manuellt** på
skannerskärmen på den andra. I release finns inte dessa – kontakter läggs bara
till genom att man träffas och skannar.

## Struktur

```
lib/
├── crypto/            All kryptografi – se lib/crypto/README.md
│                      (+ android/.../kotlin/se/sha/sha/keystore/)
├── core/              Riverpod-providers för krypto och lagring, id-generator
├── app/               MaterialApp, tema (färger och typsnitt från designen)
├── features/
│   ├── onboarding/    Skapar identiteten vid första start
│   ├── qr/            Min QR, Skanna, QR-formatet, "lägg till kontakt"
│   ├── contacts/      Kontaktlistan (sparas i Olm-tillståndet)
│   ├── chat/          Chattlista, chatt, meddelandets JSON-text, felraderna
│   ├── transport/     Servern: klienten, hämtningen och inställningarna
│   ├── settings/      Serverns adress, hur ofta appen hämtar, och historiken
│   ├── lock/          App-låset: telefonens eget lås vid start och efter 5 min
│   ├── app_info/      Appens egen signatur (fingeravtrycket)
│   └── home/          Bottennavigering
└── ui/                Delade widgets (avatar, identicon, Teknisk information)
```

Appen pratar bara med kryptot via `CryptoService` (`lib/crypto/crypto.dart`).
Meddelanden krypteras med Olm. På disk ligger ett meddelande i Olm-tillståndet
tills det har skickats eller visats (0005 (i)), och sedan i historiken så
länge användaren har valt under Inställningar, 30 dagar som standard (0010
(B)), eller, med "För alltid", tills användaren raderar den. Med "Spara inte"
finns texten bara i minnet tills appen stängs.

Hotmodell, granskningar, det som är testat och det som väntar på
kryptoexperten: [docs/granskning/](docs/granskning/README.md). Den första
säkerhetsgranskningen av MVP:n, före Olm: [docs/SECURITY_REVIEW.md](docs/SECURITY_REVIEW.md).

## QR-format

```
shaid:3:<104 byte, base64url utan "=">
```

De 104 byten är Olm-identitetsnyckeln, en ny engångsnyckel, mötets
hemlighet (32 slumpade byte) och ett svarsmärke på 8 byte
([0029](docs/decisions/0029-motets-nyckel-som-den-byggs.md)). **Koden är
hemlig:** visa den bara för den du träffar. Ur bådas hemligheter räknas
nycklarna till det yttre låset och till brevlådorna. Båda jämför en
20-siffrig kontrollkod innan kontakten läggs till. Det äldre `shaid:2`
(0004 §1), där allt är publikt, finns kvar för felsökning.

## Paket till servern

Ett paket är `4 || brevlåde-id || nonce || AES-256-GCM(Olm-typ ||
Olm-meddelande)` (0029). Brevlåde-id:t är en pseudonym som byts varje dygn
och skiljer sig per konversation och riktning. Servern ser brevlåde-id:n,
paketens storlek, tider och IP-adresser. Det yttre låset döljer det som Olm
annars lämnar i klartext. Kontakter från före 2026-12-19 har kvar det äldre formatet 3
(0004 §5), utan yttre lås, tills ni har mötts igen och mötet är bekräftat. Där ser servern också din Olm-identitetsnyckel i de första meddelandena
och kan koppla ihop samtalet mellan dygn
(`docs/granskning/hotmodell.md`). Ingen kryptoexpert har granskat det yttre
låset (G6).
Med valet "Direkt" hämtar appen alla brevlådor i samma fråga, och servern
ser då att de hör ihop även om IP-adressen ändras (0016).
Texten fylls ut till fem fasta storlekar innan Olm krypterar den. Detaljer i
`lib/crypto/README.md` och `relay/README.md`.

## Android-härdning

- Privat nyckel krypterad av en icke-exporterbar Keystore-nyckel (StrongBox om
  telefonen har det, annars TEE) som bara fungerar när telefonen är upplåst.
  Filerna ligger i `noBackupFilesDir`, som andra appar inte kan läsa.
- Appen visar var nyckeln skyddas och varnar om skärmlås eller
  säkerhetshårdvara saknas.
- Tangentbordet ombeds att inte lära sig av det du skriver (inkognitoläge).
- `network_security_config.xml`: ingen okrypterad trafik, bara systemets CA:er.
- `allowBackup="false"` och `data_extraction_rules.xml` – ingen moln-backup
  eller enhetsöverföring.
- `FLAG_SECURE` – inga skärmdumpar eller förhandsvisning i "senaste appar".
- Release-bygget begär `CAMERA`, `INTERNET`, `USE_BIOMETRIC`,
  `RECORD_AUDIO`, `NFC` och, för kontrollen i bakgrunden (0030),
  `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` och
  `ACCESS_NETWORK_STATE`, inget annat i appens eget manifest.
  - `CAMERA` behövs bara för att skanna QR-koder.
  - `INTERNET` behövs bara för servern som du själv ställer in under
    Inställningar (P6, 0002). Appen lämnar och hämtar krypterade paket där,
    bara över `https` och bara medan appen är öppen. Inga konton. Med
    valet "Också i bakgrunden" (Inställningar › Hämtning, av från början,
    0030) frågar appen också servern med jämna mellanrum om något har
    kommit medan den är stängd, och visar notisen "Nytt meddelande";
    inget hämtas in eller dekrypteras då. Ingen annan av appens egen kod använder nätet (läst, inte
    testat). Vad Googles bibliotek CameraX och media3 gör är inte
    kontrollerat (`docs/data-safety.md`).
  - `USE_BIOMETRIC` behövs bara för app-låset (F4, 0011 (B)): telefonens eget
    lås, till exempel fingeravtryck, PIN-kod eller mönster. Appen får bara
    veta ja eller nej.
  - `RECORD_AUDIO` behövs bara för röstmeddelanden (F27, 0018). Android
    frågar första gången du spelar in. Ljudet görs om i minnet och sparas
    och skickas bara krypterat. Skannern spelar inte in något ljud.
  - `NFC` behövs bara för "Håll ihop telefonerna" vid mötet (F31, 0026).
    NFC är på först efter telefonens lås, bara medan sidan är öppen, och av
    efter ett byte eller 60 sekunder. Det som skickas är samma kod som i QR-koden, med mötets
    hemlighet. Den som avlyssnar bytet på några meters håll kan få den, så
    kameran är säkrast (`docs/granskning/hotmodell.md`). Android frågar
    inget om den behörigheten.
- Typsnitten (Manrope, JetBrains Mono, SIL OFL) är inbäddade i `assets/fonts/`,
  så appen hämtar inga typsnitt från nätet.

## Nästa steg

- Se [`docs/ROADMAP.md`](docs/ROADMAP.md). Olm, kontakter som sparas och
  servern finns sedan P3–P6.
- En .onion-server, mixnät och täcktrafik mot servern. Tor via Orbot
  finns som ett val i appen (F28).
- App-låset steg 2: valvets nyckel kräver att telefonen har låsts upp
  (0011, efter G6). Steg 1, låsskärmen, finns sedan F4.

## Licens

Copyright © 2026 Wisam Husein. Alla rättigheter förbehållna. Ingen del får
användas, kopieras, ändras eller spridas utan skriftligt tillstånd. Se
[`LICENSE`](LICENSE). Typsnitt och paket från andra behåller sina egna licenser.
