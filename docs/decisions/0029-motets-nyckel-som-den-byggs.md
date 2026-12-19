# 0029 – Mötets nyckel som den byggs (F33)

Status: **Ägaren beslutade 2026-12-18 att bygga nu, med AI-granskningens
tre ändringar, för den interna prototypen.** Detaljerna nedan (hur koden
vid mötet hålls ihop, etiketterna, vad som händer med gamla nycklar) är
Claudes, följer AI-granskningen där den säger något, och är inte lästa av
ägaren. Byggs före kryptoexpertens granskning (G6), märkt
`OGRANSKAT (0029)`. Ingen utdelning av appen till någon annan än ägaren
förrän en kryptoexpert har granskat det här underlaget och koden.

**Nyckelhärledningen här får inte ändras utan ägarens beslut**
(`CLAUDE.md`, "Aldrig" och beslut 7). Rättelser av fel i texten och
förtydliganden som inte ändrar vad som räknas fram är undantagna.

Bygger på [0025](0025-kvantresistens.md) del 1, [0027](0027-tva-las.md)
och [0028](0028-motet-och-kontrollkoden.md), med tre ändringar ur
AI-granskningen
([`ai-kryptogranskning-2026-12-18.md`](../granskning/ai-kryptogranskning-2026-12-18.md),
"Så skulle jag ändra förslaget i 0025"). Där det här underlaget och 0025
del 1 säger olika gäller det här. Ingen kod ändras i PR:en som lägger in
underlaget.

## Ägarens beslut

Ägaren i projektets chatt, 2026-12-18 kl. 22:44 (svensk tid), ordagrant. Raderna med
`>` framför är det ägaren svarade på:

> > Bygga nu: appen blir kvantsäker snart. Nackdelen är att bara AI har
> > granskat konstruktionen, så låset märks som ogranskat
>
> bygg nu
>
> > Expertens tre ändringar är förbättringar av ritningen innan bygget.
> > En av dem rättar ett fel där meddelanden som skickas om efter midnatt
> > inte går att öppna.
>
> ta hansyns till det också

Spärren mot utdelning står kvar. Det här ändras i tidigare beslut, för
den interna prototypen:

- **2026-12-03, "Bygg inget av (2) förrän kryptoexperten godkänt"**:
  byggs nu.
- **2026-12-03, punkt 3, `shaid:3` med 179 tecken**: koden blir 147
  tecken, eftersom adresseringsnyckeln tas bort.
- **2026-12-03, "QR-koden görs om varje gång den visas"**: gäller
  fortfarande en kod som ingen har använt. En kod som telefonen redan har
  räknat med visas igen, tills den andra har skannat den (se "Mötets kod
  på telefonen"). Skälet till ägarens krav, att den som har mött båda inte
  ska kunna räkna fram nyckeln, uppfylls av att nyckeln kräver båda
  hemligheterna.
- **0028, (P2) "med kryptoexpertens konstruktion" och punkt 5 "efter
  G6"**: byggs nu, med konstruktionen nedan.
- **0026, hemligheten över NFC "väntar på kryptoexperten" (fråga 52)**:
  NFC bär hemligheten nu (ägarens val (a) 2026-12-07). Se "NFC utan
  commitment" nedan: det är en känd svaghet.
- **0025 del 1, K1 "ingen nedgradering"** och 0028 "appen tittar i båda en
  tid": se "Befintliga kontakter" nedan. Det gamla tas emot en tid efter
  att mötet är bekräftat.
- **0015, punkt 6 och (C2)**: ett paket skickas inom en timme efter
  varje godtaget möte, också till en kontakt som redan har profilen och
  också av den som inte har någon profil (se "Bekräftelsen"). Paketet är
  tomt och är inte profilen. Tiden är densamma som i (C2).
- **0027, "Ingen egen text för halvvägs"**: ett möte som inte är
  bekräftat får en egen rad (se "Bekräftelsen"), eftersom en gemensam
  nyckel kräver att båda har skannat.
- **0025, debug-koden som "`shaid:3` utan hemligheten"**: den blir
  `shaid:2` (se "Debug-bygget").

De tre ändringarna (AI-granskningens fynd 3, 6 och 4):

1. **En gemensam nyckel ur båda hemligheterna**, i stället för en nyckel
   per riktning ur mottagarens hemlighet.
2. **Brevlådorna räknas ur mötets hemlighet**, och adresseringsnyckeln
   tas bort ur QR-koden.
3. **Det yttre låset läggs när paketet skickas**, inte när meddelandet
   krypteras. Annars går ett paket som skickas om efter midnatt inte att
   öppna, eftersom brevlåde-ID:t har bytts.

**Ingen människa har granskat konstruktionen.** Den är satt ihop av
granskade delar som redan finns i appen (HKDF-SHA256, HMAC-SHA256,
AES-256-GCM, SHA-256 ur `cryptography` 2.9.0, och Olm). Sammansättningen
är ny. AI-granskningen märker sina svar "ganska säker", inte "säker", på
just de här punkterna.

## Vad som byggs

### Skrivsätt

- Etiketter är ASCII-text utan avslutande nolla. `||` är
  sammanfogning. Alla fält har fast längd.
- "Byteordning" är lexikografisk ordning på byte utan tecken, som
  `compareBytes` i `lib/crypto/src/key_agreement.dart`.
- Slump kommer ur appens blandade slumpkälla
  (`lib/crypto/src/entropy.dart`), utom noncen i paketet, som kommer ur
  `Aes256Gcm` som i dag (`Random.secure`).

### Koden vid mötet: `shaid:3`

```
shaid:3:<base64url utan "=" av 104 byte>

I (32)  Olms identitetsnyckel
O (32)  en engångsnyckel
S (32)  mötets hemlighet, 32 slumpbyte
R (8)   svarsmärket: åtta nollor, eller de första 8 byten av
        SHA-256("SHA/v4/reply" || C_andra), se nedan
```

- `C_X = I_X || O_X || S_X` (96 byte) är **koden**. `R` hör inte till
  koden: det säger bara vilken kod den här koden är ett svar på.
- 8 + 139 = 147 tecken. `shaid:2` är 136. Adresseringsnyckeln finns inte
  med.
- **`S` är hemlig.** Den som ser koden ser hemligheten.
- Samma text går över NFC (ägarens val (a) i 0026), alltid med `R` noll.

### Mötets kod på telefonen

Problemet som reglerna löser: nyckeln räknas ur båda koderna, så varje
telefon måste veta vilken av sina egna koder den andra har. Annars får de
olika nycklar, och eftersom brevlådorna räknas ur samma nycklar kommer
inga meddelanden fram.

Telefonen sparar sina koder i valvet innan de visas. En kod är **ledig**
tills den har använts i ett möte, och sedan **bunden** till den kod den
räknades ihop med. Bindningen sparas när kontrollkoden godtas och
kontakten sparas, inte när koden skannas. Avbryts rutan med
kontrollkoden sparas ingenting: en egen kod som gjordes för den
skanningen raderas, och en som redan fanns är fortfarande ledig.

Tiderna: en ledig kod räknas från att den gjordes, en bunden från att den
bands.

1. **Visa ("Min QR").** Normalt görs en ny, ledig kod, som visas med `R`
   noll. En ledig kod görs alltså om varje gång den visas.
   Undantaget: har telefonen bundit en kod genom att skanna en kod med
   `R` noll (regel 2), för mindre än 10 minuter sedan, och är det mötet
   inte bekräftat (se "Bekräftelsen"), visas den koden i stället, med `R`
   satt till märket för den andras kod. Finns flera gäller den senast
   bundna. Skärmen säger att koden är ett svar till den som nyss
   skannades, utan namn (andra kan se skärmen), visar kontrollkoden för
   det mötet, och har knappen "Ny kod" som visar en ny, ledig kod.
   En kod som bands enligt regel 3 eller över NFC visas aldrig igen: då
   har den andra redan telefonens kod.
2. **Skanna en kod med `R` noll.** Har telefonen redan en egen kod bunden
   till just den skannade koden används den. Annars räknar telefonen ihop
   den med sin egen senast visade lediga kod, om den gjordes för mindre
   än 10 minuter sedan. Annars görs en ny egen kod.
3. **Skanna en kod med `R` satt.** `R` ska vara märket för en av
   telefonens egna koder: en ledig som gjordes för mindre än 30 minuter
   sedan, eller en som är bunden till just den skannade koden. Då räknas
   de två ihop. Annars nekas koden, och inget sparas. Texten säger att
   koden inte hör till det här mötet och att båda ska visa sin kod igen:
   orsaken kan vara ett annat möte eller att den egna koden blev för
   gammal. (30 minuter, inte 10: den andras 10 minuter
   räknas från att den skannade, och då var den här koden redan gjord.)
4. **En bunden kod används aldrig med en annan kod.** Den som skannar en
   andra person får en ny egen kod.
5. **NFC.** Båda koderna byts i samma beröring. Telefonen räknar ihop den
   kod den skickade med den kod den fick.
6. **Städning.** En ledig kod raderas ur valvet 30 minuter efter att den
   gjordes. En bunden kods hemlighet finns sedan bara i mötets nyckel hos
   kontakten, och själva koden raderas när mötet är bekräftat eller
   ersatt av ett nytt, när kontakten tas bort, och senast efter 30
   dagar. Engångsnyckeln städas som i dag (0004 §8).

Det ger, för två personer A och B:

- **A visar, B skannar, B visar, A skannar** (det vanliga): B räknar ihop
  A:s kod med en ny egen och visar den med märket för A:s kod. A hittar
  sin kod på märket.
- **Båda visar först och skannar sedan varandra:** var och en räknar ihop
  den skannade koden med den den nyss visade.
- **A visar, B:s kamera fungerar inte, A skannar B först:** A räknar ihop
  B:s kod med den A visade, och visar sedan samma kod igen med märket. B
  hittar sin kod på märket.
- **B skannar A och sedan C innan A har skannat B:** B visar då koden för
  C. A:s telefon nekar den, eftersom märket inte hör till någon av A:s
  koder. De gör om.
- **B har skannat A och ska strax visa sin kod för C:** "Min QR" visar
  svaret till den som nyss skannades och säger det. B trycker "Ny kod".
- **A skannar B först efter mer än 10 minuter:** B visar då en ny, ledig
  kod, och A räknar ihop den med en ny egen. De har olika nycklar tills B
  skannar A en gång till. Båda ser raden om att mötet inte är klart. Är
  de nya kontakter kommer det de skriver fram först då (se
  "Bekräftelsen").

Två som skannar samma visade kod: den andra får samma `S`, men inte den
andra telefonens hemlighet, och Olm ger bara en session per engångsnyckel
(0004 §2).

### Kontrollkoden över hela koden ((P2) i 0028)

```
block(X)  = I_X || O_X || SHA-256("SHA/v4/secret-check" || S_X)      96 byte
låg, hög  = de två blocken i byteordning
siffror   = verificationDigits(SHA-256("SHA/v4/verification-code" || låg || hög))
```

- `verificationDigits` är appens befintliga funktion (20 siffror, 0004
  §1).
- Varje telefon räknar på de två koder den har räknat ihop. Siffrorna är
  lika bara om båda telefonerna har samma två koder.
- Vid QR skannar den ena före den andra. Den första ser siffrorna i
  rutan, och sedan på "Min QR" bredvid koden den visar (regel 1), så att
  de går att jämföra när den andra har skannat.
- Hemligheten ingår som en hash med egen etikett, så siffrorna kan visas.
- En kod med samma `I` som telefonens egen nekas, som i dag.

### Bekräftelsen

Kontakten sparas när den som skannade har godtagit kontrollkoden, som i
dag. Men telefonen kan inte veta om den andra har samma två koder förrän
något kommer fram. Därför släpper telefonen aldrig något den hade förut
för en nyckel som den inte har sett fungera.

- Ett möte är **bekräftat** när ett paket i version 4 från kontakten har
  gått att öppna med mötets nyckel.
- **Bekräftelsepaketet.** Efter ett godtaget möte skickar telefonen ett
  paket med den nya nyckeln, vid en slumpad tid inom en timme medan appen
  är öppen, som profilen i dag (0015 (C2)). Det är alltid ett
  Olm-meddelande utan innehåll, av en egen typ som inte visas och inte
  sparas i historiken, utfyllt till den minsta storleken. Så länge
  telefonens eget möte är obekräftat skickas paketet om en gång per
  dygn. En blockerad kontakt får inget förrän blockeringen hävs.
  Profilen skickas som i dag, för sig. (Ändrat 2026-12-19 när steget
  byggdes: först stod det att profilen var bekräftelsepaketet för den
  som har en. Då hade en profil behövt två regler för när den räknas
  som levererad. Ett eget tomt paket är enklare och lika stort för
  alla. Den som har en profil skickar alltså två paket inom timmen till
  en ny kontakt: det tomma och profilen.)
- **Paketet är skyldigt efter varje godtaget möte**, också när
  telefonens eget möte hinner bli bekräftat innan paketet har gått.
  Annars blir den andra telefonen aldrig bekräftad om ingen skriver.
- **Fråga och svar.** Paketet säger, innanför Olm, om avsändarens eget
  möte var obekräftat när det skrevs. Då har avsändaren inte sett vårt
  paket, och telefonen skickar sitt en gång till, högst en gång per
  dygn. Ett paket från en telefon vars möte är bekräftat besvaras inte,
  så två bekräftade telefoner skickar inget mer till varandra. (Tillagt
  2026-12-19 efter granskningen av steget: utan det blev en telefon vars
  bekräftelse kom bort stående som obekräftad tills den andra skrev.)
- **En kontakt som redan fanns:** tills mötet är bekräftat skickas allt
  annat som förut, med det kontakten hade innan (version 3, eller ett
  äldre mötes nyckel). Det gäller också en ändrad profil.
- **En helt ny kontakt** har inget sådant. Det användaren skriver skickas
  direkt med den nya nyckeln, som i dag, men ligger kvar i utkorgen tills
  mötet är bekräftat, högst 48 timmar (så länge sparar servern ett
  paket). Ersätts mötet av ett nytt innan dess, skickas det som ligger
  kvar en gång till med den nya nyckeln, i samma ordning. Olm-paketen är
  desamma, så ordningen i Olm håller (högst 40 överhoppade, 0003).
  Ett paket som väntar så skickas inte om vid varje hämtning, och hur
  det ser ut i chatten, också när det släpps efter 48 timmar, bestäms i
  bygget tillsammans med texterna.
- **Raden under kontakten** har två lägen, tills mötet är bekräftat: att
  den andra också behöver skanna, och, när telefonen vet att båda har
  skannat (koden hade ett svarsmärke, eller mötet var över NFC), att
  mötet väntar på bekräftelse. Texterna bestäms när de byggs (beslut 5 i
  `CLAUDE.md`).
- Telefonen hämtar under tiden ur både de nya brevlådorna och de gamla.

Vad det kostar:

- En server som slänger paketen som bekräftar håller kvar två kontakter
  på det gamla låset. Raden syns då på båda telefonerna. Servern kan redan
  i dag slänga paket.
- En ny kontakt där den andra aldrig skannar, eller skannar först efter
  48 timmar: det som skrevs dessförinnan kommer inte fram. Raden har sagt
  det hela tiden. I dag räcker det att en skannar.

### Nycklarna

```
C_X       = I_X || O_X || S_X                                        96 byte
T         = SHA-256("SHA/v4/meeting" || C_låg || C_hög)
ikm       = S_låg || S_hög                                           64 byte
nyckel(ändamål, riktning) = HKDF-SHA256(ikm, salt = tomt,
            info = "SHA/v4/" || ändamål || "/" || riktning || T, längd 32)

ändamål:   "outer-key", "mailbox-key"
riktning:  "L2H" från telefonen med det låga blocket, "H2L" åt andra hållet
```

- "Låg" och "hög" är samma ordning som i kontrollkoden: blocken jämförs,
  och koden med det låga blocket är `C_låg`.
- Det blir fyra nycklar: yttre lås åt vardera hållet och brevlådor åt
  vardera hållet. Den enas sändnyckel är den andras mottagningsnyckel.
- Hos kontakten sparas `ikm`, `T` och vilken sida telefonen är, i samma
  valvpost som Olm-tillståndet (0005). Nycklarna räknas fram när de
  behövs.
- Ses två kontakter igen och skannar varandra, sparas de nya `ikm` och `T`
  bredvid de gamla (se "Befintliga kontakter"). Ett nytt möte ersätter
  ett obekräftat. Det som är bekräftat, och det gamla som ännu tas emot,
  ligger kvar tills reglerna där raderar dem.
- Bygget får fasta testvektorer, räknade med ett annat verktyg än appen:
  RFC 5869 testfall 3 (tomt salt) och egna för `T`, de fyra nycklarna,
  brevlåde-ID:t, siffrorna och `R`.

### Brevlådorna

```
brevlåde-ID = HMAC-SHA256(mailbox-key för riktningen,
                          "SHA/v4/mailbox" || dygn)   de första 16 byten
dygn        = dygnets nummer som 8 byte, mest signifikanta först
```

Dygnet räknas som i dag (`WireFormat.epochOf`). För en kontakt med mötets
nyckel används adresseringsnyckeln inte alls.

### Paketet, version 4

| Fält | Byte | Innehåll |
| --- | --- | --- |
| version | 1 | `4` |
| brevlåde-ID | 16 | dagens brevlåda när paketet skickas |
| nonce | 12 | slump, ny för varje sändning |
| chiffertext | resten | AES-256-GCM av Olm-typ (1) ‖ Olm-meddelande |
| tagg | 16 | AES-GCM |

- Nyckeln är "outer-key" för riktningen. Associerad data är version ‖
  brevlåde-ID.
- **Låset läggs vid varje sändning.** Olm-paketet i utkorgen är detsamma;
  skickas det om får det dagens brevlåde-ID och en ny nonce.
- Största paketet blir 65 740 byte (65 712 + 28). Relayns gräns, nginx
  och appens gräns höjs till det.
- Utfyllnaden ligger kvar i Olm som i dag (0004 §4). Att flytta den till
  det yttre lagret (AI-granskningens fynd 5, fråga 70) ingår inte.

### Mottagning

- En kontakt med ett bekräftat möte tar bara emot version 4, utom så
  länge det gamla finns kvar (se nedan). Ett paket i version 3, eller ett som inte går att
  öppna med det yttre låset, räknas som ett trasigt paket och visas inte
  (som "inte ett paket" i dag, 0004 §10).
- Brevlåde-ID:t i paketets huvud ska vara den brevlåda paketet hämtades
  ur. Annars räknas paketet som trasigt.
- Det som kommer ut ur det yttre låset går till Olm precis som i dag.
  Dubbletter känns igen på Olm-paketet inuti, så ett paket som skickats om
  med ny nonce räknas inte som nytt.
- Ett paket som inte går att öppna med det yttre låset känns igen på en
  hash av hela paketet, så att det räknas en gång och inte vid varje
  hämtning.

### Befintliga kontakter (K1) och nya möten

- En kontakt från `shaid:2` behåller version 3 och brevlådorna ur
  adresseringsnyckeln, och har raden "Saknar mötesnyckel. Skanna varandras
  QR-koder nästa gång ni ses." (ägarens text, 0027).
- När en kontakt skannas igen med `shaid:3`, och Olm-nyckeln är densamma,
  visas den nya kontrollkoden. Godtas den sparas mötets nya nyckel som
  **obekräftad**, bredvid det kontakten hade förut (adresseringsnyckeln,
  eller ett äldre mötes nyckel).
- **Medan mötet är obekräftat** skickar telefonen bekräftelsepaketet med
  den nya nyckeln och allt annat med det gamla, och hämtar och öppnar med
  båda (se "Bekräftelsen"). Skannar bara den ena fungerar alltså allt som
  förut åt båda hållen, och den som skannade ser raden.
- **När mötet är bekräftat** skickar telefonen bara med den nya nyckeln.
  Det gamla tas fortfarande emot. Öppnar telefonen ett paket med det
  gamla har den andra inte bytt än, och då skickas bekräftelsepaketet en
  gång till, högst en gång per dygn.
- **Det gamla raderas** först när telefonen har sett att den andra har
  bytt: den har öppnat ett paket i version 4 från kontakten som varken är
  en profil eller en tom bekräftelse (en obekräftad telefon skickar allt
  sådant med det gamla). Sedan väntar den 48 timmar, så länge sparar
  servern ett paket, hämtar de gamla brevlådorna en sista gång och raderar
  det gamla. I läget "Direkt" räknas en brevlåda som hämtad också när
  servern inte hade något nytt i den, men bara om den stod före den
  sista brevlådan i svaret eller svaret var tomt (ett för långt svar
  slutar mitt i). Därefter gäller bara version 4 med den nya nyckeln (ingen
  nedgradering, 0025 del 1).
- **Kända brister:**
  - Skriver den andra aldrig något, ligger det gamla kvar. Så länge det
    tas emot kan den som har knäckt Olms nycklar lägga in ett paket i
    version 3. Hon kan inte läsa något nytt: allt som skickas har det
    yttre låset. (Fråga 72.)
  - Har den ena godtagit ett möte till, som den andra inte har, innan
    hennes bekräftelse för det förra har gått, skickas bekräftelsen med
    det nya mötets nyckel, som den andra inte kan öppna. Den andra står
    då kvar som obekräftad och frågar en gång per dygn, tills den första
    skriver ett vanligt meddelande eller de ses igen. (Hittat i
    granskningen av steg 3, 2026-12-19.)
  - En server som slänger alla paket med den nya nyckeln håller kvar den
    andra på det gamla låset. Raden syns då hos den personen.
- Appen läser bara `shaid:3`. En `shaid:2`-kod ger "Koden kommer från en
  äldre version av SHA. Be den andra uppdatera appen."

### Debug-bygget

"Kopiera koden" kopierar en kod utan hemligheten, i formatet `shaid:2`
(ägarens beslut 2026-12-03, punkt 4), och bara debug-bygget läser
`shaid:2`. En kontakt som läggs till så får inget yttre lås. 0025 skrev
"`shaid:3` utan hemligheten", men utan både hemlighet och adresseringsnyckel
har en kontakt inga brevlådor, så det gamla formatet används.

## Vad som inte byggs nu

- **Commitment vid NFC** (0028 punkt 2). Schemat ska väljas av
  kryptoexperten. NFC bär `shaid:3` som det är. Se "NFC utan commitment".
- **Utfyllnad i det yttre lagret** (fråga 70).
- **Mötets hemlighet i Olms rotnyckel** (fråga 64).
- **Introducerade kontakter** (0020) är inte byggda. De har ingen
  hemlighet från ett möte.
- Butikstexterna och integritetspolicyn lovar inget nytt (0027). En
  mening som blir fel när koden innehåller en hemlighet rättas.

## Vad det ger, och inte

Tabellen i 0027 gäller, med två skillnader mot en nyckel per riktning:

- Den som har fotograferat **en** QR-kod kan inte öppna det yttre låset åt
  något håll. Det krävs båda koderna.
- Servern ser inte längre Olms offentliga nycklar, och brevlådorna går
  inte att räkna fram ur en nyckel som står i en QR-kod utan hemligheten.

### NFC utan commitment

Kontrollkoden över hela koden gör en mellanhand vid NFC **billigare** än
i dag, så länge commitment saknas. I dag måste hon leta fram nyckelpar
(ungefär 2^33 per sida, några dygn). Med hela koden i kontrollkoden kan
hon i stället variera engångsnyckeln och hemligheten, och då räcker
ungefär 2^33 vanliga hashar, sekunder på ett grafikkort (AI-granskningens
svar på fråga 50). En sådan mellanhand har båda hemligheterna och sitter
också mitt i Olm. Det kräver en förberedd enhet mellan telefonerna vid
mötet. Vid QR finns inte svagheten, eftersom koderna visas en i taget.

Tills commitment är byggt är NFC alltså svagare än kameran, och svagare
än NFC är i dag. Appen säger redan att kameran är säkrast. Svagheten
kommer av kontrollkoden över hela koden, inte av att NFC bär hemligheten:
att låta NFC-möten vara utan mötesnyckel tar inte bort den. Före
utdelning ska därför commitment vara byggt, eller NFC vid mötet vara
avstängt i bygget som delas ut (`docs/ROADMAP.md`). Om NFC ska stängas av
redan i prototypen är ägarens val: i dag gäller (a) i 0026.

Det som står kvar:

- Den som har sett **båda** koderna, till exempel genom att filma båda
  skärmarna eller avlyssna NFC-bytet, har det yttre låset. Då är Olm det
  enda låset.
- En upplåst telefon ger allt som finns i den, och det yttre låset har
  ingen forward secrecy (fråga 45).
- Ingen människa har granskat detta.

## Frågor till kryptoexperten

Frågorna 40–49, 54–55, 57–59 och 62–73 i
[`fragor.md`](../granskning/fragor.md) gäller. Det här underlaget följer
AI-granskningens svar på 41, 43, 58, 59 och 62, och dess egna följdfrågor
67–69, som ingen har svarat på. Det är dem kryptoexperten ska pröva
först. Svarsmärket `R`, reglerna för mötets kod och bekräftelsen finns
inte i AI-granskningen: de är nya här och står som frågorna 71–73.
