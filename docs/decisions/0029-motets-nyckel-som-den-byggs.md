# 0029 – Mötets nyckel som den byggs (F33)

Status: **Accepted by owner, 2026-12-18, för den interna prototypen.**
Byggs före kryptoexpertens granskning (G6), märkt `OGRANSKAT (0029)`.
Ingen utdelning av appen till någon annan än ägaren förrän en
kryptoexpert har granskat det här underlaget och koden.

Bygger på [0025](0025-kvantresistens.md) del 1, [0027](0027-tva-las.md)
och [0028](0028-motet-och-kontrollkoden.md), med tre ändringar ur
AI-granskningen
([`ai-kryptogranskning-2026-12-18.md`](../granskning/ai-kryptogranskning-2026-12-18.md),
"Så skulle jag ändra förslaget i 0025"). Där det här underlaget och 0025
del 1 säger olika gäller det här. Ingen kod ändras i PR:en som lägger in
underlaget.

## Ägarens beslut

Ägaren i projektets chatt, 2026-12-18 kl. 22:44, ordagrant. Raderna med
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

Det ändrar ägarens beslut 2026-12-03 ("Bygg inget av (2) förrän
kryptoexperten godkänt") för den interna prototypen. Spärren mot
utdelning står kvar.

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

### Koden vid mötet: `shaid:3`

```
shaid:3:<base64url utan "=" av 96 byte>

I (32)  Olms identitetsnyckel
O (32)  en engångsnyckel
S (32)  mötets hemlighet, 32 slumpbyte ur appens blandade slumpkälla
```

- 136 tecken, lika lång som `shaid:2`. Adresseringsnyckeln finns inte
  med.
- **`S` är hemlig.** Den som ser koden ser hemligheten.
- Samma text går över NFC (ägarens val (a) i 0026).

### Mötets kod på telefonen

Varje telefon har högst en **aktuell kod** (`I`, `O`, `S`), sparad i
valvet innan den visas.

- En ny kod görs när det inte finns någon aktuell, när den aktuella är
  äldre än 10 minuter, eller när den är förbrukad.
- En kod är **förbrukad** när den både har visats (QR-koden har synts,
  eller koden har gått över NFC) och har använts i en sparad kontakt.
- "Min QR", skannern och NFC använder alla den aktuella koden. Den som
  skannar först och visar sin kod sedan visar alltså samma kod som den
  räknade med.
- Engångsnyckeln och hemligheten till en kod som aldrig användes städas
  som engångsnycklarna i dag (0004 §8).

Två som skannar samma visade kod: den andra får samma `S`, men inte den
andra telefonens hemlighet, och Olm ger bara en session per engångsnyckel
(0004 §2). Den andra personens möte går inte igenom och görs om.

### Kontrollkoden över hela koden ((P2) i 0028)

```
block(X)  = I_X || O_X || SHA-256("SHA/v4/secret-check" || S_X)      96 byte
låg, hög  = de två blocken i byteordning
siffror   = verificationDigits(SHA-256("SHA/v4/verification-code" || låg || hög))
```

- `verificationDigits` är appens befintliga funktion (20 siffror, 0004
  §1).
- Varje telefon räknar på sin aktuella kod och den kod den skannade.
  Siffrorna är lika bara om båda telefonerna har samma två koder.
- Hemligheten ingår som en hash med egen etikett, så siffrorna kan visas.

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

- "Låg" och "hög" är samma ordning som i kontrollkoden.
- Det blir fyra nycklar: yttre lås åt vardera hållet och brevlådor åt
  vardera hållet. Den enas sändnyckel är den andras mottagningsnyckel.
- Hos kontakten sparas `ikm`, `T` och vilken sida telefonen är, i samma
  valvpost som Olm-tillståndet (0005). Nycklarna räknas fram när de
  behövs.
- Ses två kontakter igen och skannar varandra, ersätts `ikm` och `T`, och
  de gamla raderas.

### Brevlådorna

```
brevlåde-ID = HMAC-SHA256(mailbox-key för riktningen,
                          "SHA/v4/mailbox" || dygn som 8 byte)[0..16]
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

- En kontakt med mötets nyckel tar bara emot version 4. Ett paket i
  version 3, eller ett som inte går att öppna med det yttre låset, räknas
  som ett trasigt paket och visas inte (som "inte ett paket" i dag, 0004
  §10).
- Det som kommer ut ur det yttre låset går till Olm precis som i dag.

### Befintliga kontakter (K1)

- En kontakt från `shaid:2` behåller version 3 och brevlådorna ur
  adresseringsnyckeln, och har raden "Saknar mötesnyckel. Skanna varandras
  QR-koder nästa gång ni ses." (ägarens text, 0027).
- När en sådan kontakt skannas igen med `shaid:3`, och Olm-nyckeln är
  densamma, visas den nya kontrollkoden. Godtas den sparas mötets nyckel,
  och från då skickar och tar telefonen bara emot version 4 i de nya
  brevlådorna. Det som låg kvar i de gamla brevlådorna hämtas inte.
- Det som väntar i utkorgen skickas med det yttre låset, eftersom låset
  läggs vid sändningen.
- Appen läser bara `shaid:3`. En `shaid:2`-kod ger "Koden kommer från en
  äldre version av SHA. Be den andra uppdatera appen."

### Debug-bygget

"Kopiera koden" kopierar en kod utan hemligheten, i formatet `shaid:2`
(ägarens beslut 2026-12-03, punkt 4), och bara debug-bygget läser
`shaid:2`. En kontakt som läggs till så får inget yttre lås.

## Vad som inte byggs nu

- **Commitment vid NFC** (0028 punkt 2). Schemat ska väljas av
  kryptoexperten. NFC bär `shaid:3` som det är.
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

Det som står kvar:

- Den som har sett **båda** koderna, till exempel genom att filma båda
  skärmarna eller avlyssna NFC-bytet, har det yttre låset. Då är Olm det
  enda låset.
- En upplåst telefon ger allt som finns i den, och det yttre låset har
  ingen forward secrecy (fråga 45).
- Ingen människa har granskat detta.

## Frågor till kryptoexperten

Frågorna 40–49, 54–55, 57–59 och 62–70 i
[`fragor.md`](../granskning/fragor.md) gäller. Det här underlaget följer
AI-granskningens svar på 41, 43, 58, 59, 62, 67, 68 och 69, och det är de
svaren kryptoexperten ska pröva först.
