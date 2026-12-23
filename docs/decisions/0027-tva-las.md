# 0027 – Två lås: nyckeln från mötet utanpå Olm (G25)

Status: **Accepted by owner, 2026-12-07.** Lagret skulle byggas först när
kryptoexperten hade godkänt 0025 del 1 och det här underlaget (G6). Sedan
2026-12-18 byggs det före G6, se "Ändrat 2026-12-18" nedan.
Skrivet 2026-12-07, efter ägarens beslut samma dag. Bygger på
[0025](0025-kvantresistens.md), del 1, och ändrar inte förslaget där, bara
vilken roll lagret har. Ingen kod, inga tester och inga beroenden ändras i
den här PR:en.

**Ändrat 2026-12-07 kväll:** ägaren valde att skyddet mot kvantdatorer bara
ska vila på symmetriska nycklar från mötet, utan ett kvantsäkert
asymmetriskt nyckelutbyte som tredje lås (se "Ägarens beslut 2026-12-07
(kväll): bara symmetriska nycklar" sist).

**Ändrat 2026-12-18 (ägarens beslut, "bygg nu"):** lagret byggs i den
interna prototypen före G6, enligt
[0029](0029-motets-nyckel-som-den-byggs.md). Nyckeln är där gemensam, ur
båda hemligheterna, så raderna i tabellen om "ett foto av den ena
QR-koden" gäller inte längre: ett foto av en kod öppnar inget.

**Ändrat 2026-12-18:** efter NSA:s varning i december 2026 ska "en
kvantdator senare" i det här underlaget läsas som "en kvantdator, eller
en möjlig ny klassisk attack mot Curve25519"
([0025](0025-kvantresistens.md), "Efter NSA:s varning (2026-12-18)").
Attacken är inte bekräftad. Tabellen nedan gäller på samma sätt, men en
klassisk attack kan komma tidigare. Beslutet ändras inte.

## Ägarens beslut (2026-12-07)

Ägaren i projektet, 2026-12-07:

> Mitt beslut 2026-12-07: SHA:s meddelanden ska aldrig vara beroende av
> asymmetrisk kryptering för sin sekretess. Jag väljer A: två lås.
> Nyckeln från mötet är huvudlåset, och Olm ligger kvar innanför.

I samma meddelande beställde ägaren det här underlaget, ändringarna i
0025, 0026, färdplanen och granskningspaketet, och en egen PR mot
`CLAUDE.md` ("Målet") som ägaren mergar själv. Butikstexterna och
integritetspolicyn ändras inte: "lova ingenting nytt förrän lagret är
byggt och granskat."

**Kort:**

- Varje paket låses två gånger. **Inre låset** är Olm, som i dag.
  **Yttre låset**, huvudlåset, är AES-256-GCM med en nyckel per riktning
  som räknas fram ur hemligheten från mötet (0025 del 1). Den hemligheten
  går aldrig över nätet.
- För att läsa ett meddelande måste en angripare ha **båda**: hemligheten
  från mötet (eller nyckeln från den) **och** ett sätt att knäcka eller gå
  runt Olm. Att bara knäcka den asymmetriska delen, till exempel med en
  framtida kvantdator, räcker inte.
- Alternativet B, att ta bort Olm och bara ha nyckeln från mötet, valdes
  bort.

## Beslutet

1. **Varje paket mellan två kontakter som har mötts låses med mötets
   nyckel runt Olm.** Det är paketet i version 4 i 0025 ("Paketet, version
   4"): AES-256-GCM, en nyckel per riktning från mottagarens hemlighet
   (HKDF-SHA256), en ny slumpad nonce per paket, och version ‖ brevlåde-ID
   som associerad data. Olm-meddelandet ligger oförändrat innanför.
2. **Det yttre låset är huvudlåset.** I 0025 var det "ett extra lager".
   Nu är det det lås som gör att sekretessen inte beror på asymmetrisk
   kryptering. Olm ligger kvar innanför, med det Olm ger i dag: en ny
   nyckel för varje meddelande, forward secrecy mot den som inte har en
   kvantdator, och att en stulen nyckel slutar gälla när samtalet går
   vidare.
3. **Inga nya byggstenar.** Bara HKDF-SHA256 och AES-256-GCM ur
   `cryptography` 2.9.0, som redan finns, och Olm via `flutter_vodozemac`.
   Ingen egen ratchet och ingen ny primitiv (`CLAUDE.md`, "Aldrig").
   Sammansättningen är ny och **kräver kryptoexperten (G6)**.
4. **Ordningen i färdplanen:** paketet F33 (mötets nyckel) står först
   bland de paket som väntar på G6, före notiser och andra funktioner.

## Vad "två lås" betyder, och inte betyder

| Angriparen har | Yttre låset (mötet) | Inre låset (Olm) | Kan läsa? |
| --- | --- | --- | --- |
| Inspelad trafik, i dag | håller | håller | nej |
| Inspelad trafik och en kvantdator senare | håller (symmetriskt) | faller | **nej** |
| Ett foto av den ena QR-koden | faller i den riktningen | håller | nej |
| Ett avlyssnat NFC-byte | faller åt båda hållen | håller | nej |
| Foto, inspelad trafik och en kvantdator senare | faller i den riktningen | faller | ja, i den riktningen |
| Avlyssnat NFC-byte, inspelad trafik och en kvantdator senare | faller åt båda hållen | faller | ja, åt båda hållen |
| Telefonens upplåsta valv | faller | faller för det som finns kvar i telefonen | det som finns i telefonen, som i dag |
| Upplåst valv, inspelad trafik och en kvantdator senare | faller, också för gamla paket | faller | ja, allt inspelat |

- **Symmetriskt.** Det yttre låset är bara HKDF-SHA256 och AES-256-GCM med
  en nyckel som aldrig har gått över nätet. Det allmänt kända läget är att
  en kvantdator i bästa fall halverar styrkan i en symmetrisk nyckel
  (Grovers algoritm), så AES-256 behåller ungefär 128 bitar. Det är inte
  kontrollerat mot en källa i det här underlaget, och är en del av fråga
  54.
- **Den som såg mötet.** Hemligheten är bara så hemlig som QR-koden eller
  NFC-bytet (0025 "Vad lagret inte klarar", 0026 "Avlyssning"). Mot den
  som fotograferade eller avlyssnade är Olm det enda låset, som i dag,
  och då beror sekretessen mot den personen på asymmetrisk kryptering.
  Ett foto ger bara den ena riktningen, ett avlyssnat NFC-byte båda.
- **En stulen telefon.** Valvet innehåller både hemligheten och
  Olm-tillståndet. Två lås hjälper inte mot den som har ett upplåst valv,
  och lagret ger ingen forward secrecy (0025, fråga 45): med valvet,
  inspelad trafik och en kvantdator går allt inspelat att läsa.
- **Metadata.** Låsen skyddar innehållet. Vad servern ser står i 0025
  ("Vad lagret inte klarar"): brevlåde-ID, tider och storlekar som i dag,
  men Olm-typen och avsändarens identitetsnyckel i typ 0 inte längre
  direkt, bara på storleken.

## Alternativet B: bara nyckeln från mötet, Olm tas bort

B vore enklare: ett symmetriskt lås med nyckeln från mötet, och inget
Olm. B valdes bort av två skäl:

1. **Ett foto eller en stulen nyckel öppnar allt tills man ses igen.**
   Nyckeln från mötet byts bara när två personer ses. Med B räcker ett
   foto av QR-koden, ett avlyssnat NFC-byte eller en stulen nyckel för att
   läsa alla meddelanden i den riktningen, både de som redan spelats in
   och alla nya, tills ni ses och skannar igen. Med A måste angriparen
   dessutom knäcka Olm, och Olm byter nycklar för varje meddelande.
2. **Kedjan vore egen kryptografi.** Det som hindrar en stulen nyckel från
   att gälla för alltid är att nyckeln byts steg för steg (en ratchet).
   Olm gör det, granskat. Att bygga det själv ovanpå en symmetrisk nyckel
   vore en egen ratchet, och det får Claude inte (`CLAUDE.md`, "Aldrig",
   och 0003).

B skulle också ta bort det som redan är byggt och testat i appen (0004,
fas 1), och göra 0004:s OGRANSKAT-punkter om Olm till något nytt som
måste granskas från början.

## Det som fortfarande är asymmetriskt

Det här är kvar och är asymmetriskt även med två lås. Inget av det skyddar
innehållet i meddelandena, och inget av det öppnar det yttre låset.

- **Olm (inre låset).** Curve25519. Faller för en framtida kvantdator, och
  då står det yttre låset ensamt (se tabellen).
- **Signeringen av APK:n.** Visar att appen kommer från ägaren (0014, G9).
  Skyddar äktheten, inte innehållet. En kvantdator kan i framtiden
  förfalska en signatur, men kan inte läsa gamla meddelanden med den.
- **TLS mellan appen och servern.** X25519 i dag, hybrid X25519MLKEM768
  när Dart har det (0025 del 2, F32, T0). Skyddar brevlåde-ID, tider och
  anrop mot den som lyssnar på nätet, inte innehållet: det är låst två
  gånger innanför. (Notisservern ntfy i 0024 är borttagen 2026-12-23.)
- **Tor via Orbot.** Tors kretsar använder asymmetriska nyckelutbyten.
  Om de tål kvantdatorer är ej verifierat (0025, "Ej verifierat"). Tor
  döljer IP-adressen, inte innehållet.
- **Adresseringsnyckeln** (X25519, 0004 §3 (A)). Brevlåde-ID:n räknas fram
  ur den. En kvantdator kan i framtiden koppla ihop brevlådor som hör till
  samma kontakter. Det är metadata, inte innehåll.
- **Kontrollkoden** (20 siffror) jämför Olm-identitetsnycklarna, som är
  asymmetriska. Den skyddar mot en mellanhand vid mötet, inte innehållet.

## Befintliga kontakter (K1)

Ägaren valde (K1) i 0025: kontakter från före lagret behålls och fungerar
som i dag tills ni ses igen. Med två lås betyder det att deras meddelanden
bara har ett lås, Olm, tills ni har skannat varandras nya koder.
Uppgraderingen och regeln mot nedgradering står i 0025 ("Befintliga
kontakter").

**När en kontakt har två lås:** när båda riktningarna har sin hemlighet,
alltså när appen har den andras hemlighet (man har skannat den andras nya
kod) och ett paket med två lås från kontakten har gått att öppna (den
egna hemligheten är bunden till kontakten, 0025).

**Så visar appen det** (ägaren 2026-12-07 kväll, se "Ägarens svar
2026-12-07 kväll" nedan):

- **I kontaktvyn**, för en kontakt utan två lås, en kort rad med en
  informationsikon. Ägarens text:
  - sv: **"Saknar mötesnyckel. Skanna varandras QR-koder nästa gång ni
    ses."**
  - en (förslag, samma innebörd): "No meeting key. Scan each other's QR
    codes next time you meet."
- **Samma rad för introducerade kontakter** (0020), utöver "Introducerad
  av [namn]" (se nästa avsnitt).
- **Raden syns tills båda hållen är klara**, också när bara det ena är
  det. Ingen egen text för halvvägs: ni ska ändå skanna varandras koder.
- **När båda hållen är klara** försvinner raden. Ingen ny ikon eller nytt
  märke: två lås är det vanliga.
- **I chatten:** ingenting. Raden i kontaktvyn räcker.
- **Under "Teknisk information"** (där algoritmnamn får stå, 0022 (B2)),
  en rad (förslag): "Meddelanden till en kontakt som ni har skannat har
  två lås. Det yttre är AES-256-GCM med en nyckel från hemligheten i
  QR-koden, som aldrig skickas över nätet. Det inre är Olm. En kontakt som
  saknar mötesnyckel har bara Olm tills ni skannar varandras koder."
- **Inga ord om kvantdatorer** i appens vanliga texter, och inga nya löften
  i butikstexterna eller integritetspolicyn förrän lagret är byggt och
  granskat (ägarens punkt 7).

Texterna byggs i F33 (före G6 enligt ägarens beslut 2026-12-18, 0029).
0029 lägger till en rad för ett möte som bara den ena har fullföljt.

## Introducerade kontakter (0020, F29)

En kontakt som en vän har presenterat (0020) har inte mötts och har ingen
hemlighet från mötet. **Ägaren 2026-12-07 kväll:** "Ja, introducerade
kontakter får bara Olm tills ni ses." Den visar raden "Saknar mötesnyckel"
ovan, utöver "Introducerad av [namn]", tills ni ses och skannar varandras
koder. Det är därför `CLAUDE.md` ("Målet") säger att sekretessen aldrig
får bero på asymmetrisk kryptering *för kontakter som har mötts*.

**Ägarens idé, en fråga till kryptoexperten** (0020, fråga 9, och
`fragor.md`, fråga 56): vännen F skapar en ny hemlighet och skickar den
till både A och N genom kanalerna A–F och F–N, som redan har mötesnyckeln.
Det skiljer sig från (K3) i 0025: där gick hemligheten bara inuti Olm,
här går den under två lås. Det är inte ett förslag på hur, och inget av
det byggs utan kryptoexpertens svar. Att tänka på:

- F känner hemligheten, men F kan redan läsa det A och N skriver genom att
  ljuga vid presentationen (0020, "Vad som kan gå fel").
- Det hjälper bara om både A–F och F–N har två lås. Saknar någon av dem
  mötesnyckeln, saknar också presentationen den.
- Den som såg A:s och F:s möte, eller F:s och N:s, får del av det som
  skyddar hemligheten.

## NFC (0026)

Ägaren 2026-12-07: hemligheten från mötet byts över NFC på samma sätt som
i QR-koden när del 1 byggs. Det är (a) i 0026 ("Hur det påverkar
hemligheten i 0025"). Risken att NFC kan avlyssnas på några meters håll
står kvar, och går till kryptoexperten (fråga 48 och 52).

## Frågor till kryptoexperten

Samma frågor står först i `docs/granskning/fragor.md`. Kryptoexperten
börjar med dem, och sedan 0025 del 1 (40–49), 52 och 57–59 (0028).

54. **De två låsen tillsammans.** Ett yttre AES-256-GCM-lager med en
    nyckel från mötet, runt ett oförändrat Olm-meddelande. Uppfyller det
    ägarens krav att sekretessen aldrig får bero bara på asymmetrisk
    kryptering, mot den som spelar in trafiken i dag och har en kvantdator
    senare? Är nycklarna i de två lagren oberoende nog, och kan det yttre
    lagret försvaga något av det Olm ger (eller tvärtom)? Är ordningen
    rätt, med det symmetriska lagret ytterst? Räcker AES-256 och
    HKDF-SHA256 mot en kvantdator?
55. **Det som fortfarande är asymmetriskt.** Är listan ovan (Olm,
    APK-signeringen, TLS, Tor, adresseringsnyckeln, kontrollkoden)
    komplett, och stämmer det att inget av det kan öppna det yttre låset
    eller visa innehållet? Är det godtagbart att kontakter från före
    lagret (K1) och introducerade kontakter (0020) bara har Olm tills de
    ses?

56. **Mötesnyckeln genom en vän** (ägarens idé 2026-12-07, se
    "Introducerade kontakter" ovan och 0020, fråga 9).

## Det här skulle ändras (när det byggs)

Samma som i 0025 ("Det här skulle ändras", (2)), plus:

- Kontaktvyn: raden "Saknar mötesnyckel. Skanna varandras QR-koder nästa
  gång ni ses.", med tester för när den syns och försvinner.
- "Teknisk information" (`lib/l10n/technical_sv.dart` och
  `technical_en.dart`): raden ovan.
- `docs/granskning/hotmodell.md`: två lås, och vad som fortfarande är
  asymmetriskt.
- 0026: NFC bär hemligheten, och NFC-delen av testprotokollet.

## Källor

- 0003 ("Öppen fråga för kryptoexpert"), 0004, 0020, 0025 och 0026, lästa
  i repot 2026-12-07 (`main` efter #150).
- Inget läst på nätet för det här underlaget.

## Ägarens svar 2026-12-07 kväll

Ägaren i projektet, 2026-12-07 kväll, på de tre frågorna i PR #151:

> 1. Byt texten till: "Saknar mötesnyckel. Skanna varandras QR-koder
>    nästa gång ni ses." Visa den också för introducerade kontakter.
> 2. Ja, rätt tolkat.
> 3. Ja, introducerade kontakter får bara Olm tills ni ses. Ändra raden
>    i PR 152 till: "Sekretessen får aldrig bero på asymmetrisk
>    kryptering för kontakter som har mötts." Lägg in idén i 0020 som en
>    fråga till kryptoexperten: vännen skapar en ny hemlighet och skickar
>    den till båda genom kanalerna som redan har mötesnyckeln.

Det betyder:

1. Texten ovan, under "Befintliga kontakter (K1)", ersätter förslaget
   "Skanna igen för fullt skydd".
2. Under "Före första utdelning" i `docs/ROADMAP.md` står kravet kvar:
   låsen granskade och F33 byggt innan appen delas ut.
3. Introducerade kontakter har bara Olm tills ni ses. Idén om vännens nya
   hemlighet är fråga 9 i 0020 och fråga 56 i `fragor.md`.

## Ägarens beslut 2026-12-07 (kväll): bara symmetriska nycklar

Efter den oberoende kryptogranskningen samma kväll
([`docs/granskning/kryptogranskning-2026-12-07.md`](../granskning/kryptogranskning-2026-12-07.md),
fynd 1) jämfördes två lås med ett kvantsäkert asymmetriskt nyckelutbyte
(ML-KEM, PQXDH, SPQR) som ett tredje lås. Ägaren i projektet, 2026-12-07
kl. 21:53, ordagrant:

> det låter som säkrast så kör vi på den symmetrisk nycklar bara

Ägaren skrev samma kväll vad det betyder, ordagrant:

> Svaret gäller alternativ A i jämförelsen: två lås (0027), där
> hemligheten från mötet är symmetrisk. Det betyder:
> - Mot kvantdatorer skyddas innehållet mellan kontakter som har mötts
>   bara med symmetriska nycklar från mötet. Inget kvantsäkert asymmetriskt
>   nyckelutbyte (ML-KEM, PQXDH, SPQR) planeras som tredje lås. Ta inte med
>   den frågan till kryptoexperten, eller ta bort den om den redan är
>   skriven. Skriv i stället beslutet i 0027.
> - Olm finns kvar innanför, som 0027 och Målet i CLAUDE.md säger. Olm ger
>   skydd framåt i tiden om en telefon stjäls, och en egen symmetrisk
>   ratchet i stället vore att hitta på kryptografi.
> - Beslutet gäller meddelandenas innehåll. Det ändrar inte hybrid-TLS
>   till servern (0025 del 2) eller signeringen av APK:n, som inte kan
>   göras med symmetriska nycklar.
> - Kvarstående risk i hotmodellen: den som har filmat QR-koden eller
>   avlyssnat NFC-bytet och senare har en kvantdator kan läsa det mötets
>   meddelanden. Introducerade kontakter har bara Olm tills de har mötts.

Det betyder för underlagen:

1. **Två lås, som ovan.** Inget ändras i förslaget: det yttre låset är
   symmetriskt (AES-256-GCM med en nyckel från mötets hemlighet), och Olm
   ligger kvar innanför.
2. **Inget tredje lås, och inget ML-KEM i stället.** Ingen fråga om ett
   kvantsäkert nyckelutbyte som tredje lås går till kryptoexperten.
   Fråga 47 (ML-KEM *i stället för* hemligheten, från 0025) och
   alternativ (c) i 0026 ("Hur det påverkar hemligheten i 0025") är
   stängda av samma beslut. De står kvar för historiken.
3. **Hybrid-TLS (0025 del 2, F32) och signeringen av APK:n** ändras inte.
   De står kvar under "Det som fortfarande är asymmetriskt" ovan.
4. **Hotmodellen** får den kvarstående risken: den som har filmat
   QR-koden eller avlyssnat NFC-bytet och senare har en kvantdator kan
   läsa det mötets meddelanden. Introducerade kontakter har bara Olm tills
   ni har mötts.
5. **`CLAUDE.md` ändras inte.** "Målet" säger redan att sekretessen aldrig
   får bero på asymmetrisk kryptering för kontakter som har mötts.
