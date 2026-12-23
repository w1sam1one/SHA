# 0031 – Ringar för skickat och läst (F38)

Status: **Ägaren beslutade 2026-12-23: skickat och läst, utan steget
"mottaget", med läskvitton av från början.** Detaljerna nedan (kvittots
format, väntan, vad som sparas) är Claudes och är inte lästa av ägaren.
Byggt i den interna prototypen före kryptoexpertens granskning (G6),
märkt `OGRANSKAT (0031)`. Ingen ny kryptografi, inget nytt beroende och
ingen ändring i relayn.

Ändrar raden i F17 som sa "med flit inte: läskvitton". "Skriver…",
"senast online" och länkförhandsvisningar finns fortfarande med flit
inte.

## Ägarens beslut

Ägaren i projektets chatt 2026-12-23, ordagrant.

Kl. 10:04 (svensk tid), beställningen:

> Fixa det som kan göras nu, samt lägg som whatsapp ett bekräftelse
> symboler på om de har fått meddelandet eller inte. Samt om de läste
> det eller inte.
> Men istället för ☑ denna symbolen på WhatsApp använd vår symbol.
>
> ⭕en ring om meddelandet är skickat från min enhet
> ⭕⭕ Två när den personen har sätt den och de lyser.
> Men hur kan man göra det utan att behöva att skapa säkerhets risker.
> Undersök först [...]

Kl. 10:43, på frågan om vilka steg ringarna ska visa, där alternativen
var "Skickat och läst" (rekommenderat), "Skickat, mottaget och läst" och
"Bara skickat":

> A skickat och läst väljer jag men, jag förstår inte riktigt de två -
> röda ringar.

De två röda var kortets två nackdelar. De förklarades så här, och i samma
svar stod det hur det skulle bli:

> > 1. **Falsk notis:** Ett läskvitto skickas som ett litet krypterat
> > meddelande. Bakgrundskontrollen ser bara att något har kommit, så
> > ibland kan du få notisen "Nytt meddelande" fast det bara var ett
> > kvitto.
> > 2. **Servern ser lite mer:** Den kan inte läsa kvittot, men den ser
> > att ett litet paket skickas. Med tiden kan den gissa när ni läser
> > era chattar. Slumpad väntan innan kvittot skickas gör det svårare.
> >
> > [...] Läskvitton är av från början, om du inte säger annat, så två
> > ringar syns först när ni båda har slagit på dem.

Kl. 10:45 svarade ägaren:

> Aa det latt bra. Vad mer behöver jag bestäma nu

Alltså: skickat och läst, av från början, och den möjliga falska notisen
med bakgrundskontrollen (0030) är en känd nackdel som ägaren har godtagit.

## Varför inte "mottaget"

- Servern kan inte säga det. Hämtning raderar inget hos relayn, och den
  har inga konton (`relay/README.md`). Dess ord skulle inte heller gå att
  lita på.
- Då måste telefonen säga det själv, automatiskt, varje gång appen hämtar.
  Det berättar för kontakterna när appen är öppen: "senast online" med
  ett annat namn, som F17 med flit inte har.
- Just sådana kvitton har utnyttjats. Gegenhuber m.fl. visade 2024
  ("Careless Whisper", arXiv 2411.11194) att automatiska mottagningskvitton
  i WhatsApp och Signal går att använda för att i tysthet följa när någons
  telefon är aktiv.
- Det ger lite i SHA: appen hämtar bara när den är öppen, och kontrollen i
  0030 tar inte emot något. Mottaget och läst skulle oftast komma nästan
  samtidigt.

## Så fungerar det

### Vad ringarna betyder

| I chatten | Betyder |
| --- | --- |
| Ingen ring, "Inte skickat än" eller "Väntar på mötet" | Som förut |
| En ring | Servern har tagit emot paketet |
| Två ringar som hakar i varandra, kraftigare och ljusare | Kontaktens telefon har sagt att meddelandet har visats i den öppna chatten |

En ring visas alltid för ett skickat meddelande, också med läskvitton av.
Den bygger bara på det telefonen redan vet.

Ringarna är de två ur appens ikon (`docs/brand/sha-ikon.svg`). I ikonen
är den ena grön. I appen betyder grönt "verifierad i person" och inget
annat (`test/security/trust_display_test.dart`), så ringarna i chatten
ritas i bubblans egna färger: en ring i samma färg som tiden, två i
textens färg och med kraftigare linje. En skärmläsare får "Skickat"
eller "Läst".

### Kvittot

Ett vanligt Olm-meddelande på samma session, med samma utfyllnad och
samma yttre lås (0029) som allt annat:

    {"v":3,"id":…,"t":…,"r":[…],"f":[…]}

`r` är ID:n på textmeddelanden och `f` på filer (bilder och
röstmeddelanden), som avsändaren själv valde. Högst 24 ID:n per kvitto.
Upp till 5 ryms i den minsta paketstorleken (256), fler ger nästa
storlek (1024). Ett ID som är längre än appens egna (32 tecken) får
inget kvitto, så att en kontakt inte kan göra kvittot större än så.
Kvittot säger att meddelandena har visats, inte när.

Den som vill ha kvitton ber om det: med läskvitton på får varje
meddelande `"q":1` inuti krypteringen (för en fil i det första stycket).
Ett kvitto skickas bara för ett meddelande som bad om det. Det ger två
saker:

- **Ömsesidigt.** Den som har läskvitton av ber aldrig om något och får
  därför inga kvitton. Ingen berättar när den läser utan att den andra
  har valt att se det.
- **Äldre versioner.** En app från före 0031 ber aldrig om kvitton, så
  den får aldrig ett paket den inte förstår. Fältet `q` hoppar den över.

### Reglerna

1. Ett kvitto skickas bara för ett meddelande som chatten har visat:
   text, bild eller röstmeddelande. Aldrig för en profil, mötets
   bekräftelse (0029), ett paket som inte gick att läsa, en dubblett
   eller ett kvitto. Det går alltså inte att locka fram ett kvitto utan
   att mottagaren ser ett meddelande.
2. Bara med läskvitton på, både när meddelandet visas och när kvittot
   skrivs. Stängs de av däremellan skickas inget, inte heller senare.
   Ett kvitto som redan är skrivet och ligger i utkorgen går däremot
   ändå, som allt annat i utkorgen (till en blockerad kontakt först när
   blockeringen hävs). "Radera alla chattar" tar bort det, och det som
   var läst men inte skrivet.
3. Aldrig till en blockerad eller borttagen kontakt.
4. Ett kvitto för allt som lästes tillsammans, inte ett per meddelande.
5. Kvittot skrivs efter en slumpad väntan på 2 till 20 sekunder, så att
   paketet inte visar exakt när chatten öppnades. Väntan räknas från
   det första meddelandet som lästes: det som läses medan den pågår
   följer med i samma kvitto och kan alltså ha väntat kortare. Lämnar appen
   förgrunden innan dess skrivs kvittot då, och går med utkorgen nästa
   gång appen är öppen.
6. Samma meddelande nämns aldrig två gånger medan appen är igång.
7. Kvittot visas aldrig som ett meddelande, räknas inte som nytt och
   sparas inte i historiken, varken hos den som skickar eller den som
   tar emot det.
8. Den som tar emot ett kvitto markerar bara meddelanden i den
   kontaktens egen chatt som har lämnat telefonen. Ett kvitto kan inte
   markera något i en annan chatt, och inget som fortfarande väntar.
9. Med läskvitton av visas inga kvitton som kommer: de kastas.
10. På telefonen sparas bara att meddelandet är läst, på meddelandet i
    historiken eller på filen, i valvet. Ingen tid. Det försvinner med
    historiken. Utan historik finns det bara tills appen stängs.

Kommer ett kvitto bort stannar meddelandet på en ring. Servern kan inte
tända två ringar: kvittot går bara att skapa av den som har kontaktens
nycklar.

## Vad som är nytt för vem

| Vem | Vad som är nytt |
| --- | --- |
| Kontakten | Att du har läst, och ungefär när: ringarna tänds när kontaktens app hämtar nästa gång. Bara om ni båda har slagit på läskvitton. |
| Servern | Ett litet paket till i motsatt riktning en stund efter en hämtning. Den kan inte läsa det, och det är lika stort som ett kort svar. Över tid kan den gissa att sådana paket är kvitton, alltså ungefär när en chatt läses, och det hjälper den att para ihop en konversations två brevlådor. Det sista gör ett vanligt svar redan i dag. |
| Någon på nätet | En liten uppladdning till medan appen är öppen. |
| Den som kommer åt en upplåst telefon | Vilka skickade meddelanden som är lästa. Ingen tid. |

**Med kontrollen i bakgrunden (0030, F37, av från början):** ett kvitto är ett
paket som alla andra, så det ger notisen "Nytt meddelande" fast det inte
finns något nytt att läsa. Ägaren har godtagit det (se ovan). En egen
brevlåda för kvitton skulle ta bort de falska notiserna, men kräver en ny
härledning av brevlåde-ID och låter servern skilja kvitton från
meddelanden. Det föreslås inte nu.

## Det som ändrades

- **Appen:** `ReceiptPayload`, `q` i `MessagePayload` och i första
  stycket av en fil, `Transport.noteRead` med väntan och regler,
  inställningen `readReceipts` (Inställningar › Integritet), ringarna
  (`lib/ui/receipt_rings.dart`).
- **Lagringen i `lib/crypto/`:** två flaggor, inget kryptografiskt.
  `OlmService.markRead` sätter "läst" på ett skickat meddelande i
  historiken eller på en skickad fil, och en mottagen fil minns om den
  bad om kvitto.
- **Relayn:** inget.
- **En gammal bugg rättad på vägen:** en chatt som öppnades med ungefär
  tjugo olästa meddelanden eller fler blev aldrig klar. Varje meddelande
  som markerades som visat startade en ny genomgång av alla de andra.
  Nu går en genomgång i taget (`ChatController._markShown`).

## Texter i appen

- Inställningar › Integritet, rubrik: **Läskvitton**
- Reglaget: **Skicka och visa läskvitton**
- Under: "Av från början. På: dina kontakter ser att du har läst deras
  meddelanden, och du ser att de har läst dina. Det gäller bara kontakter
  som också har slagit på det. Kvittot skickas krypterat, som ett
  vanligt meddelande."
- För skärmläsare, vid ringarna: **Skickat** och **Läst**

## Ej verifierat

- Inget är provat på telefon. Provet står i `docs/testprotokoll.md`,
  5c.17 till 5c.19.
- Hur ringarna ser ut på en riktig skärm. De är ritade i kod och bara
  kontrollerade i widgettester (storlek och att de finns), inte sedda.
- Hur ofta falska notiser blir ett problem med 0030.
- Att kvitton gör mönstret "många meddelanden i rad utan svar" (0004 §4)
  svagare, eftersom ett kvitto är ett svar. Fråga 79 till kryptoexperten.

## Frågor till kryptoexperten

79 och 80 i `docs/granskning/fragor.md`.
