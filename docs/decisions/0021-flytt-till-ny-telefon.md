# 0021 – Flytt till ny telefon

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt g). Rättat
samma dag efter en oberoende granskning. **Bara underlag:** inget byggs nu,
och inget av alternativen med nycklar byggs före kryptoexperten.

## Ägarens beslut (2026-11-30)

Ägaren godkänner underlaget med de rekommenderade svaren:

1. Kryptoexperten granskar **(G2)** ny identitet med besked genom den gamla.
2. Nej, (G3) byggs inte före granskningen.
3. Ja, historiken kan flyttas som användarens val, bara så mycket som
   relayn rymmer på ett dygn.
4. Nej, en kontakt som godkänner ett byte behåller inte "verifierad i
   person", tills kryptoexperten har svarat.
5. Ja, flytten kräver telefonens lås på den gamla telefonen.

Bara underlag: inget byggs före G20.

## Ägarens beställning (2026-11-30)

> Säker flytt till ny telefon med QR öga mot öga. Bara underlag än så
> länge.

## Varför ett beslut behövs

- **I dag går det inte att flytta.** 0001 D1 säger att en ny telefon är en
  ny nyckel, och att alla måste ses igen. Appen har ingen säkerhetskopia
  (`allowBackup="false"`), och butikstexterna säger det.
- **Att flytta Olm-tillståndet är ett nytt protokollsteg** med en känd fara:
  ett gammalt eller dubblerat läge får aldrig användas (0004 §6). Det är
  kryptoexpertens sak före bygget.
- **Vad kontakterna ska se** när någon byter telefon ändrar vad
  "verifierad i person" betyder (`CLAUDE.md`, "Ägarens fasta val", och 0001
  D1, som bara ägaren ändrar).

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Vad som finns på telefonen** (`docs/granskning/hotmodell.md`,
  "Tillgångar"):
  - Olm-kontot och sessionerna, kontakterna, in- och utkorgen och
    inställningarna i valvposten `olm.state.v1`;
  - pickle-nyckeln i `olm.pickle-key.v1`;
  - X25519-nyckeln för brevlådorna i identitetens post;
  - historiken i egna poster `h.<slumpat>` (0010 (B)).
- **Valvets nyckel kan inte flyttas:** den ligger i Android Keystore, "is
  non-exportable, bound to this app's UID"
  (`android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt:29-31`).
  En flytt måste alltså läsa ut innehållet och kryptera det på nytt i den
  nya telefonens valv.
- **Ingen säkerhetskopia:** `allowBackup="false"`, `fullBackupContent="false"`
  och `data_extraction_rules` (`android/app/src/main/AndroidManifest.xml:39-41`).
- **"Ett gammalt läge får aldrig läsas in igen"** (0004 §6). En kontopickle
  från innan en engångsnyckel användes godtar samma första meddelande igen
  (spikens R6, `spike/vodozemac/test/olm_spike_test.dart:403-482`).
- **Olm tar fram AES-nyckeln och IV:t ur meddelandenyckeln, utan slump**
  (vodozemac 0.11.2, `src/cipher/key.rs:40-63`; 0004 §6). Två telefoner som
  skickar från samma sparade läge krypterar alltså två olika texter med samma
  nyckel och samma IV, och mottagaren kan bara läsa den första; den andra
  ger "kom fram för sent" (0004 §10).
- **Kontrollkoden** räknas på de två Olm-identitetsnycklarna (0004 §1). En
  ny telefon med en ny identitet har en ny kod hos alla kontakter.
- **Texter som berörs:** "Det finns ingen säkerhetskopia. Tappar du
  telefonen måste ni träffas och skanna varandras QR-koder igen."
  (`docs/butikstexter.md:70`, engelska `:105`); identitetsskärmen och
  "Teknisk information" säger samma sak om att ses.
- **Bitarna i 0017** bär data som vanliga Olm-meddelanden, men med relayns
  gränser: högst cirka 6,1 MB per brevlåda, alltså per riktning och
  UTC-dygn, och 192 MiB för hela servern i driftinstruktionen (0017,
  "Räknat"). Tillståndet (cirka 850 KiB) ryms; en historik med många bilder
  ryms inte på ett dygn och skulle ta flera dygn, eller lämnas kvar.
- **Typ 0 bär avsändarens identitetsnyckel i klartext**
  (`src/olm/messages/pre_key.rs:111-127`; 0016; PR #90).

### Ej verifierat

- Hur stort tillståndet och historiken blir hos en användare med många
  kontakter och bilder. Tillståndet var cirka 850 KiB i mätningen (0010).
- Om Androids egen flytt mellan telefoner rör appens filer när backup är
  avstängd. Enligt manifestet ska den inte göra det; **ej provat**.

## Ett gemensamt första steg: två telefoner som ses

Alla alternativ med flytt börjar likadant, öga mot öga:

1. På den nya telefonen: "Flytta från en annan telefon". Den skapar en
   tillfällig identitet och visar en QR-kod, som vid ett vanligt möte.
2. På den gamla telefonen: "Flytta till en ny telefon". Appen kräver
   telefonens lås (som app-låset, F4) och skannar den nya telefonens kod.
3. Den nya telefonen skannar den gamla telefonens kod.
4. Båda visar en kontrollkod, och användaren jämför dem.
5. Den gamla telefonen frågar en sista gång: "Flytta allt till den här
   telefonen? Den här telefonen slutar då att fungera för SHA."
6. Det som flyttas går som vanliga Olm-meddelanden mellan de två telefonerna,
   i bitar (0017), genom servern. Ingen ny kryptografi för själva
   överföringen. Relayns gränser gäller: cirka 6,1 MB per dygn i en
   riktning, så en stor historik kan inte flyttas på en gång.

## Alternativ

### (G0) Ingen flytt, som i dag

- Ny identitet, och alla kontakter måste ses och skanna igen (0001 D1).
- Ingenting att granska, ingen risk med dubbla lägen.
- Historiken och namnen du gav går förlorade.

### (G1) Flytta hela tillståndet

Den gamla telefonen skickar konto, sessioner, kontakter, adresseringsnyckel
och historik. Den nya läser in dem och fortsätter som samma identitet.

- **För:** inget märks för kontakterna; samma brevlådor och samma
  kontrollkoder.
- **Mot:**
  - **Två telefoner med samma läge.** Fortsätter den gamla telefonen efter
    utläsningen, även en kort stund, har de två olika framtider från samma
    läge: samma meddelandenycklar och IV för olika texter, meddelanden som
    går förlorade, och engångsnycklar som kan godtas två gånger (R6).
  - Därför måste den gamla telefonen **frysas** (spara att den är fryst,
    sluta skicka och hämta) innan något läses ut, och **raderas**
    (`resetIdentity()`, valvets nyckel först) när den nya har bekräftat.
    Den nya får inte skicka något före bekräftelsen.
  - **En stulen, upplåst gammal telefon** kan flytta din identitet till en
    främmande telefon. Kontakterna märker inget. Telefonens lås i steg 2 är
    det enda skyddet.
  - Det som flyttas är nyckelmaterial i klartext inuti Olm, och Olms
    pickles flyttas mellan två valv. **Ett nytt protokollsteg som
    kryptoexperten måste granska före bygget.**

### (G2) Ny identitet, och kontakterna får ett besked genom den gamla

Den nya telefonen har en egen ny identitet. Den gamla telefonen skickar, på
varje kontakts befintliga verifierade session, ett besked: "Jag byter
telefon. Min nya nyckel är …", med den nya identitetsnyckeln, en ny
engångsnyckel för just den kontakten och den nya adresseringsnyckeln.
Kontaktens app frågar sin användare och startar sedan en ny session med den
nya telefonen.

- **För:**
  - Inget Olm-läge finns på två telefoner. Den gamla raderas efteråt.
  - Kontakterna ser bytet och kan säga nej. Ett stulet byte märks.
  - Beskedet kommer på en session som är verifierad i person, så det finns
    ett skäl att behålla "verifierad" (men det är ägarens och
    kryptoexpertens fråga).
- **Mot:**
  - **Ett nytt protokollsteg** (ett nyckelbyte som intygas av den gamla
    nyckeln), likt presentationen i 0020. **Kryptoexperten före bygget.**
  - Den gamla telefonen måste vara igång tills kontakterna har bytt, eller
    i 48 timmar, annars går meddelanden till den gamla identiteten förlorade.
  - Den nya telefonen behöver en engångsnyckel per kontakt, som den gamla
    får över den gemensamma sessionen.
  - En kontakt som inte öppnar appen på länge får beskedet sent.

### (G3) Flytta bara namn och historik, inte nycklar

Den nya telefonen får en ny identitet. Den gamla skickar namnen du gav,
datumen och historiken, inga nycklar. Kontakterna står som "väntar på nytt
möte" och blir vanliga kontakter när ni ses och skannar.

- **För:** inga nycklar flyttas, och inget nytt protokollsteg. Historiken
  och namnen finns kvar.
- **Mot:** alla måste fortfarande ses igen, som i (G0).

### Överföringen utan server

- **Wifi Direct, Bluetooth eller NFC:** inget går via servern, men nya
  behörigheter och ny nätkod. Rekommenderas inte.
- **En följd av QR-koder:** inget nät alls, men en QR-kod rymmer under 3
  kilobyte (från minnet, ej verifierat), och tillståndet är cirka 850 KiB.
  Hundratals koder. Inte rimligt.

## Rekommendation

**(G2) som mål**, att lämna till kryptoexperten, med **(G3)** som möjligt
första steg om ägaren vill ha något tidigare. (G1) rekommenderas inte: ett
dubblerat Olm-läge är den fara 0004 §6 är byggd för att förhindra, och en
stulen telefon kan flytta identiteten utan att någon märker det.

## Nya beroenden

**Inga.** Mötet använder skannern och QR-koden som finns, och överföringen
går som Olm-meddelanden i bitar (0017) genom servern.

## Vad kryptoexperten behöver granska

**Inget byggs nu** (ägarens beställning). Före ett bygge:

1. **(G1):** finns det ett säkert sätt att flytta Olm-konto och sessioner,
   eller ska det aldrig göras? Räcker frysning före utläsning och radering
   efter bekräftelse?
2. **(G2):** ett besked om ny nyckel, skickat på en verifierad session och
   godkänt av kontakten. Får kontakten behålla "verifierad i person", eller
   ska den bli "inte verifierad" tills ni ses? Behövs att beskedet signeras
   med den gamla identiteten (`Account::sign`), eller räcker Olm-sessionens
   autenticitet?
3. **(G2):** vad händer med meddelanden som är på väg till den gamla
   identiteten, och med sessioner som bara den gamla telefonen kan läsa?
4. **Mötet mellan de två telefonerna:** räcker en vanlig skanning åt båda
   håll, kontrollkoden och telefonens lås mot den som tar en upplåst
   telefon en stund?
5. **Historiken i klartext** inuti Olm mellan två egna telefoner: något att
   tänka på utöver det 0010 säger?
6. **Vad servern ser** (nedan): kan den koppla ihop den gamla och den nya
   identiteten, och spelar det roll?

## Vad servern ser och lär sig

- **(G1):** ett nytt samtal mellan två brevlådor, med många stora paket
  (bitar). Sedan samma brevlådor som förut, från en ny IP-adress.
- **(G2):** samma överföring, och sedan ett besked till varje kontakt, och
  nya typ 0-meddelanden med den nya identitetsnyckeln i klartext, till och
  från samma kontakter. Servern kan med stor sannolikhet koppla ihop den
  gamla och den nya identiteten.
- **(G3):** överföringen, och sedan inget förrän ni ses.
- Innehållet, namnen och historiken ser servern inte.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting, när överföringen går genom servern.
- **Integritetspolicyn:** att en flytt skickar dina kontakter och din
  historik krypterade till din nya telefon, genom servern, och att den gamla
  telefonen raderas.
- **Data safety:** ingen ny sorts data; flytten nämns.
- **Butikstexterna** (`docs/butikstexter.md:69`, `:104`): "Det finns ingen
  säkerhetskopia" gäller fortfarande, men meningen om en tappad telefon får
  ett tillägg om flytt, om ägaren väljer (G1) eller (G2).
- **`CLAUDE.md` och 0001 D1:** med (G1) och (G2) ändras att en ny telefon är
  en ny nyckel som kräver ett möte. Bara ägaren ändrar dem.

## Texter i appen (förslag, ännu inte för godkännande)

- **Den gamla telefonen:** "Flytta till en ny telefon. Ha båda telefonerna
  framför dig. När flytten är klar slutar den här telefonen att fungera för
  SHA."
- **Bekräftelsen:** "Stämmer kontrollkoden på båda telefonerna? Flytta bara
  till en telefon du själv har i handen."
- **Med (G2), hos en kontakt:** "`<namn>` har bytt telefon. Beskedet kom från
  `<namn>`s gamla telefon. Godkänn den nya?" och efteråt, om ägaren och
  kryptoexperten säger så: "Inte verifierad i person sedan bytet. Träffas och
  skanna för att verifiera."
- **Om flytten avbryts:** "Flytten avbröts. Inget har raderats på den gamla
  telefonen."

## Så skulle det testas

- **Frysningen (G1):** en gammal telefon som har påbörjat en flytt skickar
  och hämtar aldrig mer, även efter en omstart mitt i.
- **Inget dubbelt läge (G1):** ett test med två appinstanser och samma
  utlästa läge visar att bara en kan skicka. Mutation: att ta bort
  frysningen får testet att falla.
- **Beskedet (G2):** kontakten godkänner och får en ny session; säger nej
  och behåller den gamla; ett besked från fel session avvisas.
- **Mötet:** fel kontrollkod stoppar flytten; telefonens lås krävs.
- **Avbrott:** ingenting raderas på den gamla telefonen förrän den nya har
  bekräftat; den nya slänger ett halvt tillstånd.
- **Storleken:** tillståndet och en liten historik flyttas i bitar genom en
  riktig relay i CI, och en historik som är större än relayns gräns per dygn
  ger ett tydligt besked i stället för att flytten hänger.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24 och
G18, i ägarens ordning a–g, och förs in i färdplanen när underlaget är
beslutat.

- **G20 – Kryptoexperten granskar 0021** (grind), när ägaren vill gå vidare.
- **F30 – Flytt till ny telefon**, efter G20, med det alternativ ägaren
  väljer. (G3) skulle kunna byggas före G20, om ägaren vill.

## Ägaren beslutar

1. Vilket mål ska kryptoexperten granska: **(G0)** ingen flytt, **(G1)** hela
   tillståndet, **(G2)** ny identitet med besked genom den gamla, eller
   **(G3)** bara namn och historik? Rekommenderas: (G2).
2. Ska (G3) byggas som ett första steg före granskningen? Ja eller nej.
   Rekommenderas: nej, tills ägaren vet om (G2) blir av.
3. Ska historiken flyttas? Ja eller nej. Rekommenderas: ja, som användarens
   val i flytten, och bara så mycket som relayn rymmer på ett dygn (cirka
   6 MB); det som inte ryms följer inte med.
4. Ska en kontakt som godkänner ett byte (G2) behålla "verifierad i
   person"? Ja eller nej. Rekommenderas: nej, tills kryptoexperten har
   svarat.
5. Ska flytten kräva telefonens lås på den gamla telefonen? Ja eller nej.
   Rekommenderas: ja.
