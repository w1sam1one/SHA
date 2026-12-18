# 0028 – Mötet och kontrollkoden (granskningen 2026-12-07)

Status: **Accepted by owner, 2026-12-07.** Punkt 2 och 5 samma kväll,
punkt 3 ((P2), G26) senare samma kväll (se "Ägarens beslut om punkt 3"
sist). Inget av det skulle byggas förrän kryptoexperten hade svarat (G6),
som 0025 och 0027.

**Ändrat 2026-12-18 (ägarens beslut, "bygg nu"):** punkt 3 ((P2)) och
punkt 5 (brevlådorna) byggs i den interna prototypen före G6, enligt
[0029](0029-motets-nyckel-som-den-byggs.md), utan kryptoexpertens
konstruktion. Punkt 2 (commitment vid NFC) väntar fortfarande på
kryptoexperten. Tills den är byggd gör (P2) en mellanhand vid NFC billigare
än i dag (0029, "NFC utan commitment").

Skrivet 2026-12-07, efter ägarens svar samma kväll på den oberoende
kryptogranskningen ([`docs/granskning/kryptogranskning-2026-12-07.md`](../granskning/kryptogranskning-2026-12-07.md)).
Bygger på [0025](0025-kvantresistens.md), [0026](0026-nfc-vid-motet.md)
och [0027](0027-tva-las.md). Ingen kod, inga tester och inga beroenden
ändras i den här PR:en. Punkt 1 står i 0027 ("Ägarens beslut 2026-12-07
(kväll): bara symmetriska nycklar"), punkt 4 i 0026 ("Ägarens beslut
2026-12-07 (kväll)"), och punkt 6 i hotmodellen.

**Kort:**

- **Punkt 2, ja:** vid NFC skickar varje telefon först ett "låst kuvert"
  med sin kod (en commitment) och öppnar det först när den har fått den
  andras. Då kan en mellanhand inte se båda koderna innan hon väljer sina
  egna. Vilket publicerat och granskat protokoll som används väljer
  kryptoexperten. Inget Bluetooth.
- **Punkt 3, ja till (P2):** kontrollkoden räknas i dag bara på de två
  identitetsnycklarna. Den ska räknas på hela koden från båda telefonerna.
  Befintliga kontakter påverkas inte förrän ni ses igen.
- **Punkt 5, ja:** brevlådorna räknas också från mötets hemlighet, som är
  ny vid varje möte. Byggs med två lås i F33, efter G6.

## Ägarens ord

Ägaren i projektet, 2026-12-07 kl. 21:47, ordagrant:

> Jag vill lösa problemet under "Fyra fynd bör rättas före utdelning, och
> tre av dem gäller mötet"
>
> 1: Ta reda på om vilken lösning är bäst
> 2: lösningen låter bra men vi ska inte använda bluetooth då den har en
> längre sträcka.
> 3:förstår inte riktigt vad e lösningen.
> 4: Jag accepterar riskerna med NFC men den valet ska utföras av
> användaren om de vill använda NFC eller Camera.
> 5: Ja
> 6: Ja

Siffrorna är granskningens fynd 1–6. Ägaren skrev samma kväll i
projektets tråd hur svaren ska tolkas. För punkterna i det här underlaget,
ordagrant:

> 2. Ja till commitment vid NFC. Inget Bluetooth: SHA byter koder bara med
>    QR och NFC. Bluetooth nämndes i granskningen bara som ett exempel på
>    var tekniken används. Det exakta schemat ska tas från ett publicerat
>    och granskat protokoll och väljs av kryptoexperten. Underlaget
>    föreslår inget eget.
> 3. Inget beslut än. Skriv förslaget med status "Proposed – owner
>    decides" och förklara det enkelt. Ta med vad som händer med
>    befintliga kontakter när kontrollkoden byter version.
> 5. Ja: brevlådorna räknas också från mötets hemlighet, som är ny vid
>    varje möte. Det byggs med två lås i F33, efter G6.

## Punkt 2: commitment vid NFC (beslutat)

### Problemet (fynd 2, medel)

Kontrollkoden har 20 siffror, ungefär 66 bitar. Den räknas på de två
Olm-identitetsnycklarna
(`lib/crypto/src/sha_olm_service.dart:261-272`, siffrorna i
`verificationDigits`, `:1630-1642`).

En mellanhand vid NFC (en dold enhet mellan telefonerna, 0026
"Reläattacker") ser båda telefonernas koder **innan** hon skickar sina
egna. Hon kan då leta fram två egna nycklar som ger samma 20 siffror hos
båda. Det kräver ungefär 2^33 försök per sida, eftersom hon väljer båda
nycklarna fritt (födelsedagsgränsen). Det är svårt men inte orimligt med
grafikkort. Det stod redan i 0026 och fråga 50. Granskningen bekräftade
det och kallade det ett fynd som bör rättas före utdelning.

### Lösningen, enkelt

Ett **låst kuvert**:

1. Varje telefon skickar först ett kuvert med sin kod i (en hash av koden,
   en commitment). Kuvertet visar inte koden, men koden kan inte bytas
   efteråt.
2. Först när en telefon har fått den andras kuvert öppnar den sitt eget
   och skickar koden.
3. Varje telefon kontrollerar att koden den fick stämmer med kuvertet.

Då måste mellanhanden bestämma sig för sina nycklar innan hon ser de
riktiga. Hon kan inte längre leta i lugn och ro, och har bara en chans på
ungefär 2^66 att träffa samma kontrollkod. 20 siffror räcker då.

### Vad som är beslutat

- **Ja till commitment vid NFC.**
- **Inget Bluetooth.** SHA byter koder bara med QR och NFC. Granskningen
  nämnde Bluetooth bara som ett exempel på var tekniken används. Ägaren
  valde NFC och inte Bluetooth för att NFC bara fungerar på några
  centimeter (0026, "Ägarens beställning").
- **Schemat tas från ett publicerat och granskat protokoll, och väljs av
  kryptoexperten.** Underlaget föreslår inget eget: inte vilken hash,
  inte vad som ingår i kuvertet, och inte ordningen i bytet
  (`CLAUDE.md`, "Aldrig").
  - Samma idé finns till exempel i ZRTP (RFC 6189), där den ena sidan
    skickar en hash av sitt bidrag innan den ser den andras. Det är bara
    ett exempel som kryptoexperten kan börja med, från minnet och inte
    läst för det här underlaget. Det är inte ett val.
- **Byggs efter G6**, i F33. Det ändrar NFC-ramen
  (`lib/features/qr/nfc_protocol.dart` och `nfc_meeting.dart`): fler steg
  i bytet. Kotlin-sidan bär fortfarande bara bytes.

### Vad det inte gäller

- **QR.** En QR-kod visas åt ett håll åt gången och kan inte vänta på den
  andras kuvert. Med QR måste mellanhanden byta bilderna som kamerorna ser
  i realtid (0026, "Reläattacker"). Om QR behöver något mer är en del av
  fråga 50 och 57.
- **Fel person framför dig** (0026, fall 2). Den som själv reläar till
  någon annan kan visa upp den andras kontrollkod. Det skyddar inget
  protokoll mot. Därför säger texten "den du ser framför dig".

## Punkt 3: kontrollkoden över hela koden (beslutat (P2), G26)

### Problemet (fynd 3, medel)

QR-koden, och samma text över NFC, innehåller tre nycklar (0004 §1,
`lib/features/qr/contact_code.dart:35-38`):

1. Olm-identitetsnyckeln: vem du är.
2. En engångsnyckel: används för det första meddelandet.
3. Adresseringsnyckeln: brevlådorna räknas ur den (0004 §3).

Med `shaid:3` (0025) kommer **mötets hemlighet** till.

Kontrollkoden räknas i dag **bara på nummer 1**, från båda telefonerna.
Den som kan byta ut koden på vägen, till exempel ett NFC-relä, kan byta
**bara adresseringsnyckeln** utan att kontrollkoden ändras. Det är känt
sedan 0004 §3 och fråga 1 och 51, och appen säger det sedan 2026-11-29
(#72).

Vad angriparen får ut av det:

- **Adresseringsnyckeln:** hon kan se och flytta trafiken mellan er (vilka
  brevlådor, när), men inte läsa den. Innehållet är låst med Olm.
- **Mötets hemlighet** (med `shaid:3`): byter hon den, och sedan lägger om
  det yttre låset med den riktiga, märks det inte på kontrollkoden. Då
  står Olm ensamt mot henne, som mot den som avlyssnar NFC (0026,
  "Avlyssning"). Utan omläggning kommer meddelandena inte fram.
- **Engångsnyckeln:** gör att det första meddelandet inte går att öppna.
  Om det kan betyda mer avgör kryptoexperten.

### Förslaget, enkelt

**Räkna kontrollkoden på hela koden från båda telefonerna**:
identitetsnyckel, engångsnyckel, adresseringsnyckel och, med `shaid:3`, en
hash av mötets hemlighet. Då ändras de 20 siffrorna om någon av delarna
byts ut på vägen, och ni ser det när ni jämför.

- **Ni gör samma sak som i dag:** jämför 20 siffror. Bara det som räknas
  in i dem blir mer.
- **Hemligheten syns inte.** Bara en hash av den ingår, och av den syns
  bara 20 siffror. Det är granskningens förslag. Exakt hur väljer
  kryptoexperten (fråga 42 och 58).
- **Ingen egen kryptografi:** samma funktion för de 20 siffrorna och samma
  hash som i dag (`verificationDigits`, SHA-256), bara med mer in. Hur
  delarna sätts ihop godkänns av kryptoexperten innan det byggs.

### Det som måste lösas (ej verifierat)

- **Vilken av mina egna koder skannade du?** Appen gör en ny kod varje
  gång "Min QR" öppnas (0004 §1, §8). För att räkna kontrollkoden måste
  båda telefonerna veta vilka två koder som bytts. Vid NFC vet båda det,
  eftersom båda koderna går i samma byte. Vid QR vet telefonen bara vilken
  kod den visade senast. Har den andra skannat en äldre visning blir
  kontrollkoderna olika, och ni gör om mötet. Det är säkert men
  krångligare. Samma fråga finns för hemligheten (0025, "Nyckeln, per
  riktning"). Kryptoexperten och ett prov på två telefoner avgör.
- **Uppgraderingen vid nästa möte** (se nedan) behöver visa arket med den
  nya koden, i stället för "redan kontakt" (`met_contact.dart`).

### Befintliga kontakter när kontrollkoden byter version

Läst i koden 2026-12-07 (inte kört): kontrollkoden räknas bara **vid
mötet**, när arket "Lägg till kontakt" visas
(`lib/features/qr/met_contact.dart:76`,
`lib/features/qr/add_contact_sheet.dart`). Den sparas inte och visas inte
igen senare. Därför:

- **Befintliga kontakter fungerar som förut.** Inget räknas om, och inget
  i kontaktvyn ändras av den nya koden. Meddelandena påverkas inte:
  kontrollkoden är bara till för att jämföra vid mötet.
- **Nästa gång ni ses** skannar ni varandras nya koder (`shaid:3`, K1 i
  0025). Med (P2) visar appen då arket med kontrollkoden i den nya
  versionen, och att ni jämför den som vid ett första möte. Då täcker den
  också hemligheten och adresseringsnyckeln.
- **Båda måste ha samma version av appen.** Den nya kontrollkoden byggs
  ihop med `shaid:3`. En äldre kod (`shaid:2`) ger då texten "Koden kommer
  från en äldre version av SHA. Be den andra uppdatera appen." (0025,
  "Gamla koder"). Det går aldrig att jämföra en gammal och en ny
  kontrollkod med varandra, eftersom en telefon med den nya versionen inte
  läser den gamla koden.
- **Etiketten byts.** I dag räknas koden med etiketten
  `SHA/v2/verification-code`. Den nya får en ny etikett, så att de två
  versionerna aldrig kan ge samma siffror av misstag.
- **Appen är inte utdelad**, så i dag gäller det bara ägarens egna
  kontakter.

### Alternativ

- **(P1) Som i dag:** kontrollkoden på identitetsnycklarna. Ett utbytt
  adresseringsnyckel eller en utbytt hemlighet märks inte på koden.
  Kryptoexperten svarar på fråga 1, 42 och 51.
- **(P2) Hela koden från båda telefonerna** (granskningens förslag), i
  F33 med `shaid:3`, efter G6 och med kryptoexpertens konstruktion.

**Rekommendation: (P2)**, om kryptoexperten godkänner den. Den stänger
fynd 3 och en del av fråga 42 med samma 20 siffror som i dag. Kostnaden är
frågan om vilken kod som skannades vid QR (ovan), som måste provas.

## Punkt 5: brevlådorna från mötets hemlighet (beslutat)

### Problemet (fynd 5, låg)

Brevlåde-ID:n räknas i dag bara från adresseringsnycklarna: en statisk
X25519-nyckel som inte byts (0004 §3 (A),
`lib/crypto/src/sha_crypto_service.dart:165-180`). Den som stjäl den
nyckeln ur en telefon kan räkna fram **alla** brevlådor mellan er, bakåt
och framåt, och koppla ihop dem på servern. Det är metadata (vem, när, hur
mycket), inte innehåll.

### Beslutet

- **Brevlådorna räknas också från mötets hemlighet**, som är ny vid varje
  möte (0025).
- **Byggs med två lås i F33, efter G6.** Exakt hur hemligheten blandas in
  väljer kryptoexperten (fråga 59). Underlaget föreslår ingen egen
  nyckelhärledning (`CLAUDE.md`, "Aldrig").
- **Vad det ger:** en stulen adresseringsnyckel räcker inte längre. Den
  som också har hemligheten från ett möte kan räkna fram brevlådorna
  bara fram till nästa möte, när hemligheten byts.
- **Vad det inte ger:** den som har det upplåsta valvet har båda, som i
  dag (0027, "En stulen telefon").

### Att tänka på (ej verifierat)

- **Innan hemligheten är bunden.** Mottagaren vet inte säkert vilken av
  sina egna hemligheter avsändaren skannade förrän det första paketet har
  gått att öppna (0025, "Nyckeln, per riktning"). Räknas brevlådan med
  hemligheten måste mottagaren antingen titta i en brevlåda per obunden
  hemlighet, eller börja i en brevlåda utan den. Det påverkar fråga 46
  (taket på 20) och snabbläget i 0016.
- **Bytet vid nästa möte.** Paket som redan ligger i den gamla brevlådan
  måste fortfarande hämtas, så appen tittar i båda en tid.
- **Befintliga kontakter (K1)** har ingen hemlighet och behåller dagens
  brevlådor tills ni ses igen, som för låsen.

## Frågor till kryptoexperten (G6)

Står i `docs/granskning/fragor.md` som nummer 57–59.

57. **Commitment vid NFC** (fynd 2, ägarens ja 2026-12-07). Vilket
    publicerat och granskat protokoll ska bytet följa, så att ingen av
    telefonerna ser den andras kod innan den har bundit sig till sin egen?
    Räcker det då med 20 siffror? Behöver QR något motsvarande?
58. **Kontrollkoden över hela koden** (fynd 3, (P2) ovan, ägarens ja
    2026-12-07, G26). Hur ska
    identitetsnyckel, engångsnyckel, adresseringsnyckel och en hash av
    mötets hemlighet från båda telefonerna sättas ihop? Är det säkert att
    20 siffror ur en hash av hemligheten syns? Hur vet telefonen vilken
    av sina egna koder den andra skannade vid QR?
59. **Brevlådorna från mötets hemlighet** (fynd 5, ägarens ja
    2026-12-07). Hur ska hemligheten blandas in med granskade delar
    (HKDF-SHA256, HMAC-SHA256), och hur hittar mottagaren brevlådan innan
    hemligheten är bunden?

## Det här skulle ändras (när det byggs, i F33)

- `lib/features/qr/nfc_protocol.dart`, `nfc_meeting.dart`: stegen för
  commitment, enligt kryptoexpertens schema. Tester och mutationer för att
  en kod som inte stämmer med kuvertet avvisas.
- (P2): `verificationCode` i
  `lib/crypto/src/sha_olm_service.dart` och `CryptoService` med hela
  koden, ny etikett, och arket vid uppgraderingen av en befintlig kontakt
  (`met_contact.dart`). Märkt `OGRANSKAT (0028)`.
- `mailboxId` i `lib/crypto/src/sha_crypto_service.dart` med mötets
  hemlighet. Märkt `OGRANSKAT (0028)`.
- `docs/granskning/ogranskat.md`, `hotmodell.md` och `testprotokoll.md`.

## Ägaren beslutar (alla beslutade 2026-12-07)

1. **Punkt 2 och 5:** beslutade 2026-12-07 (se ovan).
2. **Punkt 3 (G26):** (P1) som i dag, eller (P2) kontrollkoden över hela
   koden från båda telefonerna, byggd i F33 efter G6. Rekommendation:
   (P2). Beslutat (P2), se nästa avsnitt.

## Ägarens beslut om punkt 3 (2026-12-07 kväll, G26)

Ägaren valde på ett beslutskort i projektets tråd, 2026-12-07 kl. 22:17
(svensk tid). Kortets fråga och det valda alternativet, ordagrant:

> Ska kontrollkoden räknas på hela QR-koden från båda telefonerna (G26)?
>
> **Ja, hela koden (P2)**: Byggs i F33 efter G6, med kryptoexpertens
> konstruktion. Ett utbytt adresseringsnyckel eller hemlighet syns då på
> de 20 siffrorna.

Det betyder:

1. **(P2)** enligt "Förslaget, enkelt" ovan: de 20 siffrorna räknas på
   identitetsnyckel, engångsnyckel, adresseringsnyckel och, med
   `shaid:3`, en hash av mötets hemlighet, från båda telefonerna.
2. **Byggs i F33, efter G6,** med kryptoexpertens konstruktion (fråga
   58). Underlaget föreslår ingen egen. Säger kryptoexperten nej, kommer
   frågan tillbaka till ägaren.
3. **Befintliga kontakter** som under "Befintliga kontakter när
   kontrollkoden byter version": inget ändras förrän ni ses igen, och då
   jämför ni den nya koden.
4. **Ej verifierat:** frågan om vilken av sina egna koder den andra
   skannade vid QR ("Det som måste lösas") provas på två telefoner när
   det byggs.

## Källor

- 0004 §1 och §3, 0016, 0025, 0026 och 0027, lästa i repot 2026-12-07
  (`main` efter #152 och #153).
- Koden, läst 2026-12-07 utan att något ändrades:
  `lib/crypto/src/sha_olm_service.dart:261-272` och `:1630-1642`,
  `lib/crypto/src/sha_crypto_service.dart:165-180`,
  `lib/features/qr/contact_code.dart:30-45`,
  `lib/features/qr/met_contact.dart:76-82`.
- Inget läst på nätet för det här underlaget. ZRTP (RFC 6189) nämns från
  minnet, som ett exempel.
