# 0027 – Två lås: nyckeln från mötet utanpå Olm (G25)

Status: **Accepted by owner, 2026-12-07.** Inget av lagret byggs förrän
kryptoexperten har godkänt 0025 del 1 och det här underlaget (G6).
Skrivet 2026-12-07, efter ägarens beslut samma dag. Bygger på
[0025](0025-kvantresistens.md), del 1, och ändrar inte förslaget där, bara
vilken roll lagret har. Ingen kod, inga tester och inga beroenden ändras i
den här PR:en.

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
  gånger innanför. Samma gäller notisservern ntfy (0024).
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

**Förslag på hur appen visar det** (ägaren godkänner texten i PR:en):

- **I kontaktvyn**, för en kontakt utan två lås, en kort rad med en
  informationsikon:
  - sv: **"Skanna igen för fullt skydd"**
  - under, mindre: "Ni lade till varandra innan det här skyddet fanns. Ses
    och skanna varandras QR-koder igen, så får era meddelanden två lås."
  - en: **"Scan again for full protection"**, och "You added each other
    before this protection existed. Meet and scan each other's QR codes
    again to give your messages two locks."
- **När bara ena hållet är klart** visas samma rubrik med en annan text:
  - jag har skannat den andras nya kod, men inget paket med två lås har
    kommit tillbaka: "Be den andra skanna din QR-kod också." / "Ask them
    to scan your QR code too."
  - ett paket med två lås har kommit, men jag har inte skannat den andras
    nya kod: "Skanna den andras QR-kod också." / "Scan their QR code
    too."
- **När båda hållen är klara** försvinner raden. Ingen ny ikon eller nytt
  märke: två lås är det vanliga.
- **I chatten:** ingenting. Raden i kontaktvyn räcker.
- **Under "Teknisk information"** (där algoritmnamn får stå, 0022 (B2)),
  en rad: "Meddelanden till en kontakt som ni har skannat har två lås. Det
  yttre är AES-256-GCM med en nyckel från hemligheten i QR-koden, som
  aldrig skickas över nätet. Det inre är Olm. Kontakter som lades till
  före det här har bara Olm tills ni skannar igen."
- **Inga ord om kvantdatorer** i appens vanliga texter, och inga nya löften
  i butikstexterna eller integritetspolicyn förrän lagret är byggt och
  granskat (ägarens punkt 7).

Texterna byggs i F33, efter G6. Ägaren godkänner dem i den här PR:en.
"Fullt skydd" kan läsas som ett löfte. Det betyder här bara "två lås",
och skyddar inte mot den som såg mötet eller har telefonen (se ovan).

## Introducerade kontakter (0020, F29)

En kontakt som en vän har presenterat (0020) har inte mötts och har ingen
hemlighet från mötet. Den får bara Olm, och dess sekretess beror då på
asymmetrisk kryptering. Förslag: den behandlas som en kontakt utan två lås
och visar samma rad som ovan tills ni ses och skannar varandras koder,
utöver "Introducerad av [namn]"
(den är redan inte verifierad förrän ni har mötts). Att skicka en
hemlighet genom vännen vore samma sak som (K3) i 0025, och skyddar inte
mot en kvantdator. **Öppen fråga till ägaren, före F29** (efter G18):
godtas att introducerade kontakter bara har Olm tills ni ses, eller ska
F29 vänta eller strykas? Det påverkar inget som byggs nu.

## NFC (0026)

Ägaren 2026-12-07: hemligheten från mötet byts över NFC på samma sätt som
i QR-koden när del 1 byggs. Det är (a) i 0026 ("Hur det påverkar
hemligheten i 0025"). Risken att NFC kan avlyssnas på några meters håll
står kvar, och går till kryptoexperten (fråga 48 och 52).

## Frågor till kryptoexperten

Samma frågor står först i `docs/granskning/fragor.md`. Kryptoexperten
börjar med dem, och sedan 0025 del 1 (40–49) och 52.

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

## Det här skulle ändras (när det byggs)

Samma som i 0025 ("Det här skulle ändras", (2)), plus:

- Kontaktvyn: raden "Skanna igen för fullt skydd" och dess två lägen,
  med tester för när den syns och försvinner.
- "Teknisk information" (`lib/l10n/technical_sv.dart` och
  `technical_en.dart`): raden ovan.
- `docs/granskning/hotmodell.md`: två lås, och vad som fortfarande är
  asymmetriskt.
- 0026: NFC bär hemligheten, och NFC-delen av testprotokollet.

## Källor

- 0003 ("Öppen fråga för kryptoexpert"), 0004, 0020, 0025 och 0026, lästa
  i repot 2026-12-07 (`main` efter #150).
- Inget läst på nätet för det här underlaget.
