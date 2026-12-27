# Butikstexter och skärmbilder (F11)

**Utkast. Ägaren godkänner texterna innan de används** (`CLAUDE.md`: det
användaren får se och lova är ägarens). Texterna gäller appen som den är
när den släpps, alltså efter grindarna G6, G8 och G9–G11 i
[`docs/ROADMAP.md`](ROADMAP.md). Sedan 0014 används de på hemsidan
([`hemsida.md`](hemsida.md)) och i releasen, och senare kanske i F-Droid
eller Google Play. Längderna nedan är Plays och gäller bara där.

## Reglerna

- Inget som appen inte gör, och inget av det som `docs/release.md`, punkt 7,
  räknar upp: att raderad historik inte går att läsa, att app-låset skyddar
  nyckeln eller meddelandena på lagringen, att appen hämtar i bakgrunden
  eller att den har forward secrecy.
- Orden i 0002, "Formuleringar i appen". `test/security/store_texts_test.dart`
  stoppar de förbjudna orden i texterna nedan, på svenska och engelska, och
  kontrollerar längderna.
- Längderna är de som Play Console brukar ha: namn högst 30 tecken, kort
  beskrivning högst 80 och fullständig beskrivning högst 4 000. **Ej
  kontrollerat** mot Googles egna sidor; Play är uppskjutet (0014,
  `docs/play-krav.md`).

## Kontrollera före släppet

- [ ] `LICENSE` är bytt till AGPL-3.0 (G8). Först då läggs raden om
  källkoden till sist i båda texterna: "• Källkoden är öppen under
  AGPL-3.0." och "• The source code is open under AGPL-3.0." Den står
  inte i texterna nu, så att den inte kan klistras in för tidigt
  (granskningen av #49).
- [ ] Intervallen, historikens val och app-låsets tider stämmer med
  appen (`lib/features/transport/transport_settings.dart`,
  `lib/features/lock/app_lock.dart`). Raderna om historiken och låset
  ändrades i F17 (2026-11-30), och raden om hur ofta appen hämtar i F19
  (2026-11-30). Ägaren godkände de nya raderna 2026-11-30.
- [ ] Raden "The app is in Swedish and English." (förut "The app is in
  Swedish.") ändrades när engelskan slogs på (0022 (B2), 2026-11-30) och
  behöver ägarens ok.
- [ ] Att skärmdumpar är avstängda är provat på en riktig telefon
  (`docs/testprotokoll.md`, 1.4).
- [ ] Ägaren har godkänt texterna. Meningen om den offentliga nyckeln i
  "Vad servern ser" (2026-11-30) togs bort 2026-12-27: med mötets nyckel
  (0029) ser servern den inte, och nya användare har inga äldre kontakter.
  Samma dag kom raden om 48 timmar till. Ägaren läser båda i efterhand.

## Svenska

### Namn

```text
SHA
```

### Kort beskrivning

```text
Krypterade meddelanden med personer du har träffat och skannat QR-kod med.
```

### Fullständig beskrivning

```text
SHA är en app för krypterade meddelanden mellan personer som har träffats. Ni blir kontakter genom att skanna varandras QR-koder när ni ses. Det behövs inget telefonnummer och inget konto.

Så fungerar det
• Ni träffas och skannar varandras QR-koder. Då står kontakten som verifierad i person.
• Meddelandena krypteras på din telefon och kan bara läsas på era två telefoner. De går via en server vars adress du anger, och som bara tar emot och lämnar ut krypterade paket.
• Appen hämtar nya meddelanden bara när den är öppen, så ofta du väljer: direkt, från varje minut till varje timme, eller ett eget värde. Har du många kontakter kan det gå längre tid mellan hämtningarna. Vill du, kan appen fråga servern i bakgrunden om något har kommit och visa notisen "Nytt meddelande". Det är avstängt från början.

Vad servern ser
Servern kan inte läsa dina meddelanden. Den ser din IP-adress, brevlåde-id (olika för varje kontakt och riktning, och nya varje dygn), när du skickar och hämtar, och hur stora paketen är. Brevlådor som hämtas från samma IP-adress vid ungefär samma tid kan kopplas ihop. Med valet "Direkt" hämtas alla dina brevlådor i samma fråga, och servern ser att de hör ihop även om IP-adressen ändras.  SHA:s serverprogram sparar inte din IP-adress på disk eller i loggar, men den som driver servern kan ändå se och spara trafiken. Vi rekommenderar VPN om du inte vill att servern ska se din IP-adress.

Bra att veta
• Servern sparar ett meddelande i högst 48 timmar. Öppnar mottagaren inte appen innan dess kommer det inte fram.
• Historiken sparas i 30 dagar om du inte väljer något annat: Spara inte, 7 dagar, 30 dagar, 1 år eller För alltid, tills du raderar den själv.
• Har telefonen ett skärmlås, låses appen med det när den öppnas och när den har varit i bakgrunden så länge du väljer: direkt, efter 1, 5 eller 15 minuter (från början 5). Låset döljer skärmen.
• Skärmdumpar är avstängda i appen.
• Det finns ingen säkerhetskopia. Tappar du telefonen måste ni träffas och skanna varandras QR-koder igen.
• Kameran används bara för att skanna QR-koder.
```

## English

### Name

```text
SHA
```

### Short description

```text
Encrypted messages with people you have met and scanned a QR code with.
```

### Full description

```text
SHA is an app for encrypted messages between people who have met. You become contacts by scanning each other's QR codes when you meet. No phone number and no account are needed.

How it works
• You meet and scan each other's QR codes. The contact is then shown as verified in person.
• Messages are encrypted on your phone and can only be read on your two phones. They go through a server whose address you enter, which only receives and hands out encrypted packets.
• The app fetches new messages only while it is open, as often as you choose: instantly, from every minute to every hour, or a value of your own. With many contacts, the time between fetches can be longer. If you want, the app can ask the server in the background whether something has come and show the notification "New message". It is off from the start.

What the server sees
The server cannot read your messages. It sees your IP address, mailbox IDs (different for each contact and direction, new every day), when you send and fetch, and how large the packets are. Mailboxes fetched from the same IP address at about the same time can be linked. With the choice "Instantly" all your mailboxes are fetched in one request, and the server sees that they belong together even if the IP address changes.  SHA's server program does not store your IP address on disk or in logs, but whoever runs the server can still see and save the traffic. We recommend a VPN if you do not want the server to see your IP address.

Good to know
• The server keeps a message for at most 48 hours. If the receiver does not open the app before then, it does not arrive.
• The history is kept for 30 days unless you choose otherwise: not at all, 7 days, 30 days, 1 year or forever, until you delete it yourself.
• If the phone has a screen lock, the app is locked with it when it opens and after the time you choose in the background: at once, or after 1, 5 or 15 minutes (5 to begin with). The lock hides the screen.
• Screenshots are turned off in the app.
• There is no backup. If you lose your phone, you need to meet and scan each other's QR codes again.
• The camera is used only to scan QR codes.
• The app is in Swedish and English.
```

## Skärmbilder

> **Bara på en emulator, aldrig på en telefon där du använder SHA.**
> `flutter drive` och `flutter test` avinstallerar SHA när testet är klart,
> och ibland redan innan det börjar. Då raderas appens identitet,
> kontakter, sessioner och historik, och de går inte att få tillbaka
> (granskningen av #49).

Appen sätter `FLAG_SECURE` i alla byggtyper, så telefonens egna
skärmdumpar blir svarta. Det ändras inte för skärmbilderna
(`test/security/flag_secure_test.dart`). I stället tar ett test bilderna
genom Flutters egen ritning, i ett debug-bygge som aldrig är release-appen.
Starta en emulator och kör, med emulatorns namn från `flutter devices`:

```sh
flutter drive --driver=test_driver/screenshots.dart \
  --target=integration_test/screenshots_test.dart -d <emulator>
```

- Bilderna hamnar i `build/screenshots/`: identiteten, chattarna, Min QR,
  kontakterna och inställningarna.
- Appen måste starta som för en ny användare, och testet skapar en ny
  identitet. Har SHA redan en identitet på enheten, stannar testet före
  den första bilden, så att bilderna inte visar den och dess kontakter.
  Det skyddar bara bilderna, inte appens data: avinstallationen ovan sker
  ändå.
- CI kör samma test på emulatorn och kontrollerar att ingen bild är svart
  eller tom.
- **Inte med än:** en chatt med meddelanden. Den kräver en andra telefon
  eller en låtsasserver i testet.
- **Ej kontrollerat:** vilka storlekar och hur många bilder Play kräver,
  om Play blir aktuellt (0014).
