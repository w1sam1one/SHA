# 0017 – Bilder

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt c). Rättat
samma dag efter en oberoende granskning. Inget är byggt.

## Ägarens beslut (2026-11-30)

1. **(M1)** 20 bitar och 960 000 byte.
2. **(S1)** alltid största hinken.
3. **(H2)** också SHA-256 av hela filen.
4. **(P1)**, tills kryptoexperten har svarat.
5. **(R1)** samma gränser i relayn.
6. Ja, bitarna får byggas före granskningen, märkta `OGRANSKAT (0017)`.
7. Ja, bilder sparas lika länge som historiken.
8. Nej, en mottagen bild kan inte sparas i telefonens bilder.
9. Texterna i appen godkänner ägaren i varje PR när de byggs; PR:en listar
   dem.

## Ägarens beställning (2026-11-30)

> Bilder: komprimerade, plats och metadata borttagna, delade i krypterade
> bitar som skickas som vanliga Olm-meddelanden (ingen ny kryptografi).
> Ange maxstorlek och vad relayns gränser klarar.

## Varför ett beslut behövs

- **En bild är mycket större än ett paket.** Det största paketet rymmer
  48 000 byte bild (se "Räknat"), så en bild blir flera paket. Hur bitarna
  hålls ihop och kontrolleras är ett nytt format ovanpå Olm, även om
  kryptot är detsamma.
- **Relayns gränser och minne sätter taket**, både per kontakt och dygn och
  för hela servern.
- **Lagringen på telefonen ändras.** Utkorgen och inkorgen ligger i dag i
  tillståndets enda valvpost (0005). En bild där gör varje skrivning för
  långsam.
- **Mottagaren avkodar en fil som någon annan har gjort.** Det är en ny yta
  för angrepp i appen.

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Relayns gränser:**
  - största paket 65 712 byte (`relay/limits.go:32`, `PacketV3.maxPacketSize`
    i `lib/crypto/src/olm_wire_format.dart:29`);
  - 1 000 paket och 8 MiB per brevlåda (`relay/limits.go:43-44`); varje
    paket räknas som sin längd plus 64 byte (`relay/store.go:12`, `:66`,
    `:75`);
  - 512 MiB totalt som standard (`relay/limits.go:45`), men 192 MiB i
    driftinstruktionen för en VPS med 1 GB (`relay/DRIFT.md:96`);
  - paket lever i 48 timmar, och hämtning raderar inget
    (`relay/limits.go:41`, `relay/store.go:99-118`);
  - 120 anrop per minut och IP-adress (`relay/limits.go:47`).
- **En brevlåda är en riktning i en konversation under ett UTC-dygn**
  (0004 §3, `relay/README.md:80`). Taket per brevlåda gäller alltså per
  kontakt, riktning och dygn.
- **Appen läser högst 8 MiB + 4 000 byte** i ett svar
  (`lib/features/transport/relay_client.dart:69`).
- **Utfyllnaden:** största texten är 65 535 byte UTF-8, i hinken 65 536
  (`lib/crypto/src/olm_padding.dart:25`). Olm tar bara text, så en bild
  måste kodas, till exempel som base64.
- **Utkorgen** skickar i ordning. Svarar servern `507` för en kontakt väntar
  resten av den kontaktens paket, i samma ordning
  (`lib/features/transport/transport.dart:339-343`).
- **Olm sparar högst 40 överhoppade meddelandenycklar** per kedja. Kommer
  ett meddelande mer än 40 steg för tidigt går de hoppade förlorade, och den
  äldsta sparade nyckeln trängs ut när förrådet är fullt (vodozemac 0.11.2,
  `src/olm/session/receiver_chain.rs:50`, `:62-68`, `:202-217`). En lucka på
  mer än 2 000 ger fel direkt (`:31`, `:189`). 0004 §10 beskriver vad
  användaren då ser.
- **Tillståndet** (konto, sessioner, kontakter, in- och utkorg) är en enda
  valvpost på cirka 850 KiB, och en skrivning får ta högst 300 ms (0005;
  0010, "Fakta"). Historiken ligger i egna valvposter med slumpade namn
  (0010 (B)).
- **SHA-256** finns redan bakom `CryptoService` (`_crypto.sha256` i
  `lib/features/transport/transport.dart:566`).
- Hur en bild väljs och görs om utan nya beroenden står i 0015 (A1).

### Räknat

- **En bit:** 48 000 byte bild blir 64 000 tecken base64. Med resten av
  JSON-texten (högst cirka 1 500 byte) ryms det i 65 535 byte. Paketet blir
  65 603 byte (typ 1, kedjeindex under 128), 65 604 byte (kedjeindex
  128–16 383), 65 605 byte (kedjeindex från 16 384) eller 65 710–65 712
  byte (typ 0). Alla ryms i relayns 65 712.
- **Per brevlåda:** varje bit kostar 65 667 byte i relayns räkning. 8 MiB
  rymmer **127 bitar**, alltså cirka **6,1 MB bild per kontakt, riktning
  och UTC-dygn**, minus det som textmeddelanden tar. Taket på 1 000 paket
  nås inte först.
- **En full brevlåda i ett svar:** 127 × (4 + 65 603) = 8 332 089 byte, under
  appens 8 392 608.
- **Hela servern**, med paket som ligger kvar i 48 timmar:

  | Servern | Bitar på 48 h | Bilder på 20 bitar | Bilder på 7 bitar |
  | --- | --- | --- | --- |
  | 192 MiB (`relay/DRIFT.md`) | 3 065 | 153 | 437 |
  | 512 MiB (standard) | 8 175 | 408 | 1 167 |

  Det gäller alla användare tillsammans. För en prototyp med några få
  telefoner räcker det; för fler måste servern ha mer minne eller relayn
  ändras (alternativ R).
- **Förslaget till största bild: 20 bitar, 960 000 byte.**
  - 20 paket och 20 anrop för avsändaren, cirka 1,31 MB på servern.
  - För mottagaren ett eller två anrop med samlad hämtning (0016), eller
    lika många som i dag med en brevlåda åt gången, men med markören hämtas
    inget två gånger.
  - Olm klarar att den nyare av två brevlådor behandlas först, så länge den
    äldre har högst 40 olästa meddelanden i samma kedja (se "Ordningen"
    nedan). En bild som delas vid midnatt lägger högst 19 bitar i den äldre
    brevlådan, och lämnar plats för minst 21 olästa meddelanden före
    bilden.
  - En full brevlåda rymmer 6 sådana bilder per dygn och riktning.

### Läst på nätet (2026-11-30)

Se 0015: Androids bildväljare, `ImageDecoder` och `Bitmap.CompressFormat`,
och paketen på pub.dev.

### Ej verifierat

- Hur stor en bild blir som JPEG med långa sidan 1 600 bildpunkter och
  kvaliteten 80: uppskattat 200–500 KB, **ej mätt**.
- Att `Bitmap.compress(JPEG)` skriver utan metadata (se 0015).
- Att Flutters `ui.ImageDescriptor` läser bildens storlek ur huvudet utan
  att avkoda den (API:t är känt, men inte provat i den här Flutter-versionen).
- Hur snabbt valvet skriver 1 MB på en telefon med StrongBox (F6, avsnitt 7,
  inte kört). Valvet krypterar varje post direkt med Keystore-nyckeln
  (`KeystoreVault.kt:66-83`).

## Så skulle det fungera

### Avsändaren

1. **Välj bild** med Androids bildväljare (0015 (A1)).
2. **Gör om den på telefonen:** vrid rätt, skala så att långa sidan är högst
   1 600 bildpunkter, spara som JPEG med kvaliteten 80. Är filen större än
   960 000 byte sänks kvaliteten stegvis, och sedan storleken. Metadata
   följer inte med (testet i 0015). Originalet kopieras aldrig in i appen.
3. **Dela i bitar** om 48 000 byte. Varje bit blir ett vanligt
   Olm-meddelande med texten
   `{"v":3,"id":"<bitens id>","t":…,"k":"bild","b":"<bildens id>","i":<nummer>,"n":<antal>,"d":"<base64>"}`.
   Den första biten har också `"s":<storlek i byte>` och
   `"h":"<SHA-256 av hela filen, hex>"`.
   - Varje bit har ett eget `id`, och bitarna hålls ihop av `b`. Appen
     gömmer i dag ett andra meddelande med samma `id`
     (`lib/features/transport/transport.dart:285-299`,
     `lib/features/chat/message_store.dart:76`), så bitarna får aldrig gå
     den vägen. De sätts ihop före chatten, och bara den hela bilden blir
     ett meddelande i chatten, med `b` som id.
4. **Kryptera alla bitar i ordning och spara innan något skickas** (0004
   §6). Paketen sparas i egna valvposter med slumpade namn, och sedan
   tillståndet med sessionens pickle och listan över posterna. Kraschar
   appen mellan de två skrivningarna finns poster kvar som aldrig skickats,
   och de städas; sessionen är då oförändrad, och inget paket har lämnat
   telefonen.
5. **Skicka i ordning** som i dag. Utkorgen håller ordningen per kontakt,
   även vid `507`.

### Mottagaren

1. **Hämta med markören** (0016). I snabbläget kommer alla brevlådor i
   samma svar och behandlas äldst först. Med de längre intervallen hämtas
   de i slumpad ordning (se "Ordningen" nedan).
2. **Avkryptera varje bit** som ett vanligt meddelande, och spara biten i en
   egen valvpost innan tillståndet sparas (samma ordning som ovan).
3. **När alla `n` bitar finns:** sätt ihop dem, kontrollera storleken `s` och
   SHA-256 mot `h`. Stämmer det inte slängs allt.
4. **Kontrollera filen innan den avkodas:** den ska börja som en JPEG
   (`FF D8 FF`), och huvudet ska säga högst 2 048 bildpunkter per sida.
   Annat visas inte.
5. **Visa bilden** och spara den som historik enligt användarens val (0010
   (B)). Bitarna tas bort.
6. **Saknas bitar efter 72 timmar** (samma tid som hasharna sparas,
   `sha_olm_service.dart:47`) tas de som finns bort, och chatten säger att
   bilden inte kom fram helt.
7. **Bitar som inte stämmer med varandra** (samma bild-id men olika `n`,
   `i` utanför `n`, samma `i` två gånger med olika innehåll, för stor bild)
   slängs alla, och chatten säger att bilden inte kunde visas.

### Ordningen

- Inom en brevlåda kommer paketen i den ordning de lämnades
  (`relay/store.go:99-118`), och utkorgen skickar i ordning, även vid `507`.
  Fel ordning kan bara uppstå mellan två brevlådor, alltså vid midnatt
  (UTC), när den nyare brevlådan behandlas före den äldre.
- Olm sparar då nycklarna för de meddelanden som hoppas över, högst 40 per
  kedja (`receiver_chain.rs:50`, `:202-217`). Det som räknas är hur många
  **olästa meddelanden i samma kedja som ligger i den äldre brevlådan**.
  Är de fler än 40 går de äldsta förlorade. Meddelanden efter bitarna i den
  nyare brevlådan spelar ingen roll, eftersom de läses i följd.
- I snabbläget (0016) behandlas brevlådorna äldst först, och då uppstår
  inte fel ordning.
- Med de längre intervallen hämtas brevlådorna i slumpad ordning
  (`lib/features/transport/fetch_plan.dart:27`). Då är marginalen ovan det
  enda skyddet, om inte 0004 §9 (b) ändras så att varje kontakts tre
  brevlådor hämtas äldst först (0016, fråga 10). Samma risk finns redan för
  text i dag; bilder gör den större, eftersom de är många meddelanden i rad.

### Varför SHA-256 inte är ny kryptografi

Varje bit är redan skyddad av Olms MAC: ingen utom kontakten kan göra en
bit som appen godtar. Hashen är en kontrollsumma inuti den skyddade
kanalen. Den fångar fel i appens egen hopsättning och bitar som inte hör
ihop, även från en kontakts app som inte följer formatet. Den använder
SHA-256 som redan finns bakom `CryptoService`, utan nyckel. Kryptoexperten
får säga om den behövs (fråga 6 nedan).

## Alternativ

### M. Största bild

- **(M1) 20 bitar, 960 000 byte.** Bra bild i telefonstorlek, och hälften av
  Olms marginal.
- **(M2) 10 bitar, 480 000 byte.** Dubbelt så många bilder per brevlåda och
  på servern, men sämre bild.
- **(M3) 40 bitar.** Går inte: kommer meddelandena i omvänd ordning klarar
  Olm högst 41 i rad (40 sparade nycklar). Läses två textmeddelanden efter
  bilden före den första biten, går den biten förlorad.

### S. Hinken för den sista biten

- **(S1) Alla bitar i hinken 65 536.** Servern ser bara antalet bitar, alltså
  storleken avrundad uppåt till 48 000 byte.
- **(S2) Den sista biten i minsta hink som räcker.** Mindre plats, men
  servern ser storleken nästan exakt.

### H. Hur bitarna kontrolleras

- **(H1) Bild-id, nummer, antal och storlek.** Fångar saknade bitar och
  dubbletter.
- **(H2) Som (H1), plus SHA-256 av hela filen i första biten.** Fångar också
  bitar som inte hör ihop, och fel i hopsättningen.

### P. Dölja hur stor bilden är

- **(P1) Ingen utfyllnad av antalet.** Servern ser storleken i steg om
  48 000 byte.
- **(P2) Avrunda antalet bitar uppåt till 5, 10 eller 20** med tomma bitar.
  Servern ser bara tre storlekar, men det kostar upp till nästan dubbelt så
  mycket plats, och servern har lite att ge (tabellen ovan).

### R. Relayns plats

- **(R1) Behåll gränserna.** Räcker för prototypen.
- **(R2) Höj taket per brevlåda**, till exempel till 32 MiB, med svar som
  delas vid 8 MiB (0016). Fler bilder per dygn, men hela servern rymmer inte
  mer.
- **(R3) Låt mottagaren radera det den har läst.** Mycket mindre minne. Men
  det är en tredje funktion i relayn (0002 säger bara lämna och hämta), och
  den som känner ett brevlåde-ID kan då också radera paket innan mottagaren
  har hämtat dem. Kräver ett eget beslutsunderlag.

## Rekommendation

**(M1), (S1), (H2), (P1) och (R1).** Byggs efter markören i 0016 (F25a),
utan den hämtas varje bild om hundratals gånger (0016, "Räknat").

(P1) är en kompromiss med serverns minne. Kryptoexperten får säga om
storleken visar för mycket (fråga 5).

## Nya beroenden

**Inga.** Bildväljaren och omgörningen som i 0015 (A1), egen Kotlin-kod mot
Android. Visningen med Flutters egna `Image.memory` och `ui.ImageDescriptor`.
Bitarna, hashen och lagringen med kod som finns.

Alternativen är desamma som i 0015: `image` 4.13.1 (MIT, med `archive`
4.7.1 och `posix` 6.5.4, båda MIT), som går ihop med AGPL-3.0 enligt 0012.
Kostnaden för att slippa dem är densamma: Kotlin-koden och ett emulatortest.

## Vad kryptoexperten behöver granska

Ingen ny primitiv och ingen ny nyckel: bitarna är vanliga Olm-meddelanden.
Men formatet för bitarna och ordningen när de sparas är nya. **Det kan
byggas med det rekommenderade alternativet, märkt `OGRANSKAT (0017)`, om
ägaren säger ja i fråga 6 nedan.** `CLAUDE.md`, "Ägarens beslut" 1, gäller
bara punkterna i 0004; förebilden här är 0009, som ägaren lät bygga märkt
`OGRANSKAT (0009)` (`docs/granskning/ogranskat.md:3-5`). Punkten läggs då i
`docs/granskning/ogranskat.md` och under "Före första utdelning". Frågor:

1. **Blandade bitar.** Bitarna hålls ihop av ett bild-id (`b`) inuti det
   krypterade. Räcker det att bitar med samma `b` men olika `n` eller olika
   innehåll för samma `i` slängs?
2. **Saknade bitar och trunkering.** Servern kan hålla inne de sista
   bitarna. `n`, `s` och `h` ligger inuti det krypterade, så en avkortad bild
   visas aldrig som hel. Räcker 72 timmar innan en ofullständig bild tas
   bort?
3. **Återspelning.** Ett paket som lämnas igen känns igen på hashen i 72
   timmar, och efter det godtar Olm inte samma meddelandenyckel två gånger
   (0004 §10, raden "kom fram för sent"). Behövs något mer för bitar?
4. **Ordningen.** Högst 20 bitar och Olms 40 sparade nycklar. I
   snabbläget behandlas brevlådorna äldst först, med de längre intervallen
   i slumpad ordning. Räcker marginalen, eller ska 0004 §9 (b) ändras
   (0016, fråga 10)?
5. **Storleken.** Servern ser antalet bitar (bildens storlek i steg om
   48 000 byte), och när de kom. Är (P1) godtagbart, eller behövs (P2)?
6. **Hashen.** Behövs SHA-256 över hela filen (H2) när varje bit redan är
   skyddad av Olm, och lovar den något den inte håller?
7. **Två skrivningar.** Bitarna sparas i egna valvposter före tillståndet,
   både när de skickas och tas emot. Håller argumentet att ingen
   meddelandenyckel används två gånger, med 0004 §6?

## Vad servern ser och lär sig

- **En rad paket i den största hinken** till samma brevlåda, inom några
  sekunder, från samma IP-adress. Det ser ut som en bild eller ett
  röstmeddelande (0018), och antalet visar ungefär storleken.
- **Inget av innehållet**, inte heller bildens mått eller att det är en
  bild: allt det ligger inuti det krypterade.
- Servern kan **hålla inne bitar**. Då visas att bilden inte kom fram helt.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting nytt (bildväljaren behöver ingen behörighet,
  0015).
- **Integritetspolicyn:** bilder du skickar görs om så att platsuppgifter
  inte följer med, skickas krypterade och sparas på telefonen som
  historiken. Den engelska delen likadant.
- **Data safety:** "Foton" skickas till kontakten, krypterade från telefon
  till telefon (samma fråga om Googles undantag som i `docs/data-safety.md`).
  Under "Vad som sparas": bilder i historiken, och bitar som väntar i högst
  72 timmar.
- **Butikstexterna** kan nämna bilder när funktionen finns, enligt F11.

## Texter i appen (förslag, ägaren godkänner)

- **Knappen:** "Skicka bild".
- **Innan bilden skickas:** "Appen gör om bilden innan den skickas. Den blir
  mindre, och platsuppgifter och annan information i bildfilen följer inte
  med."
- **Medan bitar saknas:** "Bilden tas emot …"
- **Efter 72 timmar:** "En bild från `<namn>` kom inte fram helt."
- **Bitar som inte stämmer:** "En bild från `<namn>` kunde inte visas."
- **Om bilden inte går att göra tillräckligt liten:** "Bilden gick inte att
  göra tillräckligt liten för att skickas."
- **Full brevlåda (`507`):** samma text som i dag, "Meddelandet väntar.
  Servern har inte plats för det just nu. Appen försöker igen."

## Så testas det

- **Bitarna:** delning och hopsättning; bitar i omvänd och slumpad ordning;
  dubbletter; en saknad bit; olika `n`; `i` utanför `n`; fel hash; för stor
  bild; fler än 20 bitar avvisas.
- **Olm på riktigt** (som testerna i `test/crypto/`): 20 bitar som läses i
  omvänd ordning går alla att läsa; 41 i omvänd ordning går också, men
  inte 42, så att gränsen är dokumenterad i ett test.
- **Storleken:** varje bit blir ett paket på 65 603 byte (typ 1) och ryms i
  relayns gräns.
- **Krascher:** avbrott efter varje skrivning, både när bitar skickas och
  tas emot, som i 0004 §6. Ingen meddelandenyckel används två gånger.
- **Visningen:** en fil som inte är JPEG, och en JPEG vars huvud säger
  10 000 × 10 000, visas inte och avkodas inte.
- **Metadata:** testet i 0015, med en stor bild.
- **Hela kedjan i CI:** en bild på 20 bitar genom en riktig relay, med
  markören, och den kommer fram hel.
- **Mutationer:** att hoppa över hashkontrollen, och att godta fler än 20
  bitar, får var sitt test att falla.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24, i
ägarens ordning a–g, och förs in i färdplanen när underlaget är beslutat.

- **F26a – Bitar och lagring:** delning, hopsättning, kontroller och egna
  valvposter, gemensamt för bilder och röst (0018). Efter F25a.
- **F26b – Bilder:** välja, göra om, skicka och visa, med texterna,
  integritetspolicyn och `docs/data-safety.md`.

## Ägaren beslutar

1. Största bild: **(M1)** 20 bitar och 960 000 byte, **(M2)** 10 bitar och
   480 000 byte, eller **(M3)** 40 bitar? Rekommenderas: (M1).
2. Den sista biten: **(S1)** alltid största hinken, eller **(S2)** minsta
   hink som räcker? Rekommenderas: (S1).
3. Kontrollen: **(H1)** id, nummer, antal och storlek, eller **(H2)** också
   SHA-256 av hela filen? Rekommenderas: (H2).
4. Storleken: **(P1)** ingen utfyllnad av antalet, eller **(P2)** 5, 10
   eller 20 bitar? Rekommenderas: (P1), tills kryptoexperten har svarat.
5. Relayn: **(R1)** samma gränser, **(R2)** högre tak per brevlåda, eller
   **(R3)** radering efter läsning (eget underlag)? Rekommenderas: (R1).
6. Får bitarna byggas före granskningen, märkta `OGRANSKAT (0017)`? Ja
   eller nej.
7. Ska bilder sparas lika länge som historiken (0010 (B))? Ja eller nej.
   Rekommenderas: ja.
8. Ska det gå att spara en mottagen bild i telefonens bilder? Ja eller nej.
   Rekommenderas: nej (den lämnar då appens skydd).
9. Godkänns texterna i appen ovan? Ja eller nej.
