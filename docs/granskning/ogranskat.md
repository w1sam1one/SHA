# OGRANSKAT-punkterna

Varje punkt är byggd med det rekommenderade alternativet i 0004, eller med
ägarens val i ett senare beslut, och märkt `OGRANSKAT (0004 §N)` eller
`OGRANSKAT (0009)` i koden (`CLAUDE.md`, "Ägarens beslut", och 0009). Nedan: vad
som är valt, var det finns, och vad granskaren ska ta ställning till.

## Börja här: två lås (0027, 0025 del 1 och 0029, byggs nu)

Ägaren beslutade 2026-12-07 ([0027](../decisions/0027-tva-las.md), G25)
att sekretessen aldrig får bero på asymmetrisk kryptering, och 2026-12-18
att lagret byggs i den interna prototypen före G6 (F33,
[0029](../decisions/0029-motets-nyckel-som-den-byggs.md)). Koden märks
`OGRANSKAT (0029)` allteftersom den byggs. Kryptoexperten ska börja här,
före punkterna nedan.

- **Valt (ägaren):** (A) två lås. Ett yttre AES-256-GCM-lager runt ett
  oförändrat Olm-meddelande, med en gemensam nyckel ur båda telefonernas
  hemligheter från mötet (HKDF-SHA256, paket version 4, `shaid:3` utan
  adresseringsnyckel). Brevlådorna räknas ur samma hemligheter. Låset
  läggs när paketet skickas. Hemligheten byts också över NFC (0026, (a)).
  Kontakter från före lagret har bara Olm tills de ses igen (K1).
- **Var:** hur det byggs står i 0029. Byggt hittills:
  `lib/crypto/src/meeting_key.dart` och `packet_v4.dart` (räkningarna,
  inkopplade i appen sedan 2026-12-19), med vektorer i
  `test/crypto/meeting_key_test.dart`, och reglerna för mötets kod i
  `lib/crypto/src/sha_olm_service.dart` (`showMeetingCode`,
  `scanMeetingCode`, `acceptMeeting`), med flödena i
  `test/crypto/olm_meeting_test.dart`, och det yttre låset, bekräftelsen
  och stängningen av det gamla i samma fil (`sealForRelay`,
  `openFromRelay`, `closeOldLocks`) och i
  `lib/features/transport/transport.dart`, med flödena i
  `test/crypto/olm_meeting_lock_test.dart` och
  `test/features/meeting_transport_test.dart`. Mötet i appen är
  `lib/features/qr/met_contact.dart` och `my_qr_screen.dart`, med flödena
  i `test/widget/meet_test.dart`. Bakgrunden står i
  [0025](../decisions/0025-kvantresistens.md), del 1, och rollen som
  huvudlås i 0027. Ingen människa har granskat sammansättningen: den
  följer AI-granskningen 2026-12-18
  ([`ai-kryptogranskning-2026-12-18.md`](ai-kryptogranskning-2026-12-18.md)).
- **Byggt utan kryptoexpertens konstruktion:** kontrollkoden över hela
  koden ((P2) i 0028) och svarsmärket i koden, som inte finns i något
  tidigare underlag. NFC bär hemligheten utan commitment: en mellanhand
  vid NFC är då billigare än före (P2) (0029, "NFC utan commitment").
- **Granska, i den här ordningen:** frågorna 54–55 i `fragor.md` (låsen
  tillsammans, och det som fortfarande är asymmetriskt), sedan 40–49 och
  62–73 (hur låset är byggt), sedan 48 och 52 (NFC). Därefter punkterna
  nedan. Fråga 56 (mötesnyckeln genom en vän) hör till 0020 och G18.

## §1 – Kontrollkoden på Olm-nycklarna

- **Valt:** appens befintliga funktion (fyra grupper om fem siffror ur
  SHA-256 av de två nycklarna sorterade och sammanslagna), med de två
  Olm-identitetsnycklarna som indata.
- **Var:**
  - `lib/crypto/src/sha_olm_service.dart:937-949` (`verificationDigits`)
  - `lib/crypto/src/olm_service.dart:229`
- **Granska:** att 20 siffror (cirka 66 bitar) räcker mot en angripare som
  tar fram nycklar som ger samma kod, och att funktionen är identisk med den
  gamla (`ShaCryptoService.verificationCode`). Det sista är läst, inte testat
  med en fast testvektor (0004 §11.3).

## §3 (A) – En statisk X25519-nyckel för brevlådorna

- **Valt:** brevlåde-ID tas fram ur en egen X25519-nyckel bredvid Olm, med
  den befintliga HKDF-härledningen. Nyckeln står i QR-koden.
- **Var:**
  - `lib/features/qr/contact_code.dart:35`
  - `lib/crypto/src/key_agreement.dart:93-96`
  - `lib/crypto/src/sha_crypto_service.dart:117`, `:165`
- **Granska:**
  - kontrollkoden omfattar inte adresseringsnyckeln;
  - en ny skanning av en känd kontakt kräver samma adresseringsnyckel
    (`lib/features/qr/scan_screen.dart`);
  - räcker det, eller ska koden omfatta båda?

## §4 – Utfyllnad och vad storleken visar

- **Valt (A):** texten fylls ut med mellanslag till exakt B − 1 byte UTF-8
  innanför Olm, så att chiffertexten blir exakt B.
- **Var:**
  - `lib/crypto/src/olm_padding.dart:24`, `:33`, `:44`
  - `lib/crypto/src/sha_olm_service.dart:344` (`encrypt`), `:408`
    (`encryptAll`), `:789` och `:827` (`receive`)
- **Storleken visar ändå** hinken, typ 0 (allt före det första svaret, cirka
  106 byte större) och kedjeindex (1 byte till vid 128 och vid 16 384).
  Mätt med riktiga Olm-meddelanden (`test/crypto/olm_sizes_test.dart`).
- **Innehållet visar också** något i typ 0: avsändarens identitetsnyckel,
  basnyckeln och mottagarens engångsnyckel står i klartext i Olm:s
  meddelande (vodozemac 0.11.2, `src/olm/messages/pre_key.rs:111-127`). I
  typ 1 står avsändarens ratchet-nyckel och kedjeindex, och tills
  sessionen har läst ett svar är ratchet-nyckeln densamma och kedjeindexet
  räknar upp, så en konversations brevlådor kan kopplas ihop mellan dygn
  (mot 0004 §3). Typ 0 kommer också tillbaka efter varje ny skanning, när
  en ny session blir den som används.
- **Granska:** är det godtagbart att servern ser typ 0 och långa kedjor utan
  svar, och avsändarens identitetsnyckel i typ 0 (`fragor.md`, fråga 4)?

## §5 – Paketformat 3

- **Valt (a):** `[3][brevlåde-ID 16][Olm-typ 1][Olm-meddelande]`, största
  paket 65 712 byte, Olm version 1 (8 byte MAC).
- **Var:**
  - `lib/crypto/src/olm_wire_format.dart:16`, `:32`, `:52`
  - `relay/limits.go`
- **Granska:**
  - huvudet är inte bundet till innehållet: ett paket kan flyttas till en
    annan brevlåda och märks först när det inte går att läsa;
  - Olm version 1 eller 2 (32 byte MAC).

## §6 – Tillstånd, ordning och krascher

- **Valt (c på valvet, 0005 (A)):** hela tillståndet i en valvpost, skriven
  hel vid varje ändring. Varje försök börjar från den sparade pickeln.
- **Var:**
  - `lib/crypto/src/sha_olm_service.dart:34` (översikt), `:289` (`encrypt`:
    spara före sändning), `:355` (`receive`: hash först, sessioner efter
    nummer, typ 0 sist mot `createInboundSession`, allt sparat i en
    skrivning innan meddelandet lämnas ut), `:856` (pickle-nyckeln), `:869`
    (`_save`), `:912` (feltexten blir en fast typ)
  - `lib/crypto/src/olm_service.dart:175`
  - `android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt:76`
    (skrivningen: temporär fil, `fsync`, `rename`, `fsync` av mappen) och
    `:138` (återställningen raderar nyckeln först)
- **Granska:**
  - att ordningen hindrar att ett gammalt läge läses in och att en
    meddelandenyckel används två gånger;
  - att typ 0 först provas mot sparade sessioner;
  - hanteringen av pickle-nyckeln;
  - att en misslyckad skrivning kan ha landat på disk (`KeyVault.write`) och
    att anroparen då läser om.

## 0009 (iv) – Radering av gamla sessioner (F2)

- **Valt (iv), med 24 h marginal för klockor:** en session S hos kontakten
  K raderas bara när
  1. S inte har högst nummer;
  2. inget i utkorgen är krypterat på S;
  3. och 4. K har skrivit ett meddelande på en annan session, enligt K:s
     klocka mer än 48 h + 24 h efter att relayn tog emot vårt senaste paket
     på S (eller efter att S skapades);
  5. det har gått minst 48 h + 24 h på vår klocka sedan vi läste det
     första sådana meddelandet.

  Ett paket som skickas på S efter det nollställer villkor 4. Sessioner
  och paket i utkorgen som sparades före F2 saknar tiderna. De räknas
  försiktigt. För en sådan session räknas vårt senaste paket som skickat
  när tillståndet läses från disken, tills tillståndet sparas igen. Ett paket utan session håller kvar alla
  kontaktens sessioner tills det är skickat.
- **Var:**
  - `lib/crypto/src/sha_olm_service.dart:54` och `:58` (48 h och 24 h), `:328`
    (`markSent`: villkor 3), `:479` (`_markOld`: villkor 4), `:501`
    (`_removeOld`: alla villkor), `:740` (`removeOldSessions`), `:830`
    (tillstånd från före F2), `:872` (varje skrivning kör regeln)
  - `lib/crypto/src/olm_service.dart:189`, `:266`
  - Appen lämnar K:s tid `t` från JSON-texten
    (`writtenAt` i `lib/features/chat/messaging_service.dart`, som
    `lib/features/transport/transport.dart` anropar), och varje runda kör
    regeln (`removeOldSessions` i `_round`, `transport.dart`).
- **Granska:**
  - argumentet i 0009 för att inget meddelande går förlorat;
  - luckorna: en klocka som går mer än 24 h fel, vår egen klocka som
    ställs om, och en relay som håller kvar paket längre än 48 h;
  - att tiden `t` kommer från kontakten själv och bara är skyddad av Olm.
- **Argumentet bygger också på** två saker i appen, som inte får ändras
  utan att regeln ses över:
  - utkorgen skickar i ordning per kontakt: en full brevlåda (507) hoppar
    över resten för den kontakten, och andra fel stoppar allt
    (`sendPending` i `lib/features/transport/transport.dart`);
  - tiden `t` sätts innan texten krypteras
    (`lib/features/chat/messaging_service.dart:40`), så den är aldrig
    senare än krypteringen.
- **En raderad session** försvinner ur valvposten, men äldre kopior av
  posten kan finnas kvar på flashminnet. De är krypterade med samma
  Keystore-nyckel, och pickle-nyckeln finns kvar, så den som kan använda
  nycklarna kan läsa en sådan kopia fram till `resetIdentity()`. Skyddet i
  0004 §7, att nyckeln är borta, gäller alltså inte här.

## §7 – Historiken (F3, 0010 (B))

- **Valt (B), ägarens beslut, inte det rekommenderade (a) i 0004:**
  historiken ligger i egna valvposter med slumpade namn och valvets egen
  nyckel, inte en nyckel per konversation. Märkt `OGRANSKAT (0004 §7)`.
- **Var:** `lib/crypto/src/sha_olm_service.dart:609` (`_keepInHistory`:
  tillståndet först, posten sedan, ingen dubblett), `:658` (`_pruneHistory`:
  posten raderas först, tillståndet sparas sedan), `:692` (`_readEntry`: en
  skadad post hoppas över).
- **Granska:**
  - en raderad post kan finnas kvar på flashminnet och läsas med valvets
    nyckel tills `resetIdentity()` eller avinstallation; appen lovar bara
    att historiken tas bort ur appen;
  - posterna är per kontakt, så filernas tider och storlekar visar ungefär
    när och hur mycket man skrivit med varje (namnlös) kontakt, och hur
    många kontakter som har historik;
  - ett inkommande meddelandes id i historiken är hashen av paketet, som
    sparas så länge historiken finns (`seen` sparar den bara 72 h).

## G15 – Radera en kontakt och tömma utkorgen

Ägarens ja 2026-11-30 (G15). Ingen ny kryptografi: sparat tas bort, inget
annat ändras. Märkt `OGRANSKAT (G15)`.

- **Valt:**
  - `removeContact` tar bort kontakten ur tillståndet med sessionerna, det
    mötet gav (namn, adresseringsnyckel, tid), felräknarna, de använda
    engångsnycklarna, det som väntar i utkorgen till kontakten, det lästa
    men inte visade, historiken och det kontakten har sagt om sig själv
    (0015). Historikens och profilens valvposter raderas först
    och tillståndet sparas sedan, i en skrivning, som i `_pruneHistory`.
    Appens inställningar (blockerad, svartvitt, och att kontakten har fått
    din profil) rensas i samma skrivning, i tur och ordning med appens
    andra sparningar av inställningarna.
  - `removeFromOutbox` (2026-12-27) tar på samma sätt bort ett meddelande,
    eller en fil med alla bitar, som servern har nekat.
  - `clearOutbox` tar bort allt som väntar på att skickas, till alla
    kontakter ("Radera alla chattar"). Sessionerna lämnas som de är. En
    profil som väntade där går också; kontakten antecknas då som att den
    inte har fått profilen, så att den skickas igen.
- **Var:**
  - `lib/crypto/src/sha_olm_service.dart:566` (`clearOutbox`), `:584`
    (`removeContact`)
  - `lib/crypto/src/olm_service.dart` (`removeContact`, `clearOutbox`)
  - `lib/features/transport/transport.dart` (`deleteAllChats`,
    `deleteContact`, och `TransportSettingsStore.removeContact`)
- **Granska:**
  - **Paket som aldrig skickas.** Ett paket i utkorgen är redan krypterat,
    så sessionens kedja har gått förbi det. Kontakten ser en lucka i
    kedjan, som när relayn tappar ett paket. Räcker Olm:s gräns för luckor
    (vodozemac: högst 2 000, se 0003) om någon raderar en lång utkorg
    flera gånger?
  - **0009 (iv), villkor 2.** En session med ett paket i utkorgen raderas
    inte. När utkorgen töms faller det skyddet för de paketen. De skickas
    inte, så kontakten kan inte svara på dem, och `sent` och `qualified`
    rörs inte. Undantaget är ett paket som redan är på väg till relayn när
    utkorgen töms: det kan komma fram, `markSent` hittar det sedan inte,
    och sessionen räknas då inte som skickad på. En session som inte är
    den valda och redan har varit gammal i 72 timmar kan i det läget
    raderas fast kontakten kan svara på paketet. Är det godtagbart?
  - **De använda engångsnycklarna försvinner med kontakten.** Samma
    QR-kod som redan gav en session kan därför ge en till efter
    raderingen, om någon har sparat en bild av den. Kontakten har då
    redan förbrukat nyckeln och kan inte läsa det som skickas på den
    sessionen (visas som "för sent" hos kontakten). Är det godtagbart,
    eller ska nycklarna sparas kvar utan kontakten?
  - **Våra egna engångsnycklar** som kontakten fick vid mötet ligger kvar
    i kontot tills de används eller rensas efter 30 dagar (0004 §8).
    Appen hämtar inte längre kontaktens brevlådor, och ett paket som
    kommer in medan raderingen pågår läses inte
    (`transport.dart`, `fetch`).
  - **Det som inte tas bort:** hasharna av behandlade paket (`seen`,
    72 h, säger inte vems de var), relayns markörer per brevlåda (72 h,
    brevlåde-ID:n) och det som ligger kvar på flashminnet (som för
    historiken, §7). Kontakten har kvar sina sessioner och får inget
    veta; det den skickar ligger hos relayn i högst 48 timmar.
  - **Ordningen vid krasch:** kraschar appen mellan raderingen av
    historikposterna och skrivningen av tillståndet finns kontakten kvar
    med en tom historik, och raderingen kan göras om
    (`test/crypto/olm_remove_test.dart`). Samma gäller kontaktens profil:
    posten är borta, tillståndet listar den fortfarande, och den läses då
    som att kontakten inte har sagt något om sig själv.

## §7 – Kontaktens egen profil (F24a, 0015 punkt 6)

- **Valt:** det en kontakt har skickat om sig själv (ett eget namn, senare
  en bild) ligger i en egen valvpost per kontakt, med slumpat namn och
  valvets egen nyckel, som historiken. Posterna har samma sorts namn som
  historikens, så namnet visar inte vad posten innehåller. Märkt
  `OGRANSKAT (0004 §7)`.
- **Var:** `lib/crypto/src/sha_olm_service.dart` (`keepContactProfile`:
  namnet reserveras i tillståndet först, posten skrivs sedan hel, och bara
  ett högre löpnummer skrivs över; `_readProfile`: en skadad post hoppas
  över).
- **Granska:**
  - en överskriven post kan finnas kvar på flashminnet och läsas med
    valvets nyckel tills `resetIdentity()` eller avinstallation;
  - antalet poster och deras tider visar ungefär hur många kontakter som
    har skickat en profil och när;
  - profilen är ett vanligt Olm-meddelande på en befintlig session, med
    samma utfyllnad (0015, "Vad kryptoexperten behöver granska"): ingen ny
    kryptografi. Frågorna står i `fragor.md`, 15–17.
  - med en bild (F24b) är posten upp till cirka 15 kB. Mottagaren läser
    bilden bara om den är en JPEG på 256 × 256 och högst 11 000 byte utan
    annat än bilddata (`ProfileImage.check`), innan något avkodar den;
  - den egna bilden ligger bland inställningarna i tillståndets post
    (0015 punkt 6 gäller mottagaren). Posten skrivs om vid varje
    meddelande, så äldre kopior av bilden kan finnas kvar på flashminnet
    som resten av tillståndet, också efter att bilden har tagits bort.

## 0017 – Bitar för bilder och röst (F26a)

- **Valt:** (M1), (S1) och (H2) i 0017, efter ägarens beslut 2026-11-30:
  en fil på högst 960 000 byte delas i högst 20 bitar om 48 000 byte.
  Varje bit är ett vanligt Olm-meddelande på kontaktens session, med
  texten `{"v":3,"id":…,"t":…,"k":"bild","b":…,"i":…,"n":…,"d":…}`, och
  den första har också storleken `s` och SHA-256 av hela filen `h`. Ingen
  ny primitiv och ingen ny nyckel. Märkt `OGRANSKAT (0017)`.
- **Var:** `lib/features/chat/pieces.dart` (`Pieces.split`,
  `PiecePayload`, `PieceSet`).
- **Byggt i del 1:** delning, hopsättning och kontroller.
- **Byggt i del 2, lagringen:** `lib/crypto/src/sha_olm_service.dart`
  (`encryptAll`, `_keep`, `_reserved`, `_Large`).
  - Tillståndet håller 20 slumpade valvnamn i reserv, och fyller på dem
    i varje skrivning. En post skrivs bara under ett namn som det sparade
    tillståndet redan har i reserven.
  - **När bitar skickas:** alla krypteras i minnet på samma session, varje
    paket skrivs i en egen valvpost, och sist sparas tillståndet en gång,
    med sessionen, utkorgen och namnen. Först då får något paket lämna
    telefonen.
  - **När en stor text tas emot** (16 384 tecken eller mer): texten skrivs
    i en egen valvpost, och sedan sparas tillståndet med sessionen,
    paketets hash och namnet.
  - **Efter en krasch mellan skrivningarna** är sessionen och hasharna
    som förut. Posterna ligger kvar under reservnamn, läses aldrig, och
    tas bort eller skrivs över vid nästa användning.
  - **När något tas bort** (skickat, visat, tömd utkorg, raderad kontakt)
    sparas tillståndet först, med namnet tillbaka i reserven, och posten
    tas bort efteråt.
  - Meddelandets id står inuti posten och jämförs när den läses.
- **Byggt i del 3, mottagningen:**
  `lib/features/transport/incoming_pieces.dart` (`IncomingPieces`) och
  `PiecePayload.brokenWhole`.
  - En bit blir aldrig ett meddelande i chatten. Den väntar i inkorgen, i
    sin valvpost, tills filen är hel, förstörd eller för gammal. Efter en
    omstart hittas bitarna igen i inkorgen.
  - **Hel fil:** den lämnas över till den som visar filer, och först när
    den har sparat filen tas bitarna bort ur inkorgen. Efter en krasch
    däremellan, eller om överlämningen misslyckas, ligger bitarna kvar
    och filen sätts ihop och lämnas över en gång till.
  - **Bitar som inte passar ihop, eller en bit som bryter mot reglerna:**
    alla bitar av filen tas bort, också de som kommer senare medan appen
    är igång.
  - **72 timmar** räknas från när den första biten lästes, på telefonens
    egen klocka, och kontrolleras efter att en brevlåda har lästs.
  - En trasig bit utan användbart fil-id blir som förut ett meddelande
    som inte kunde läsas.
- Inget i appen skickar bitar än, och inget visar en mottagen fil. Det
  kommer med F26b.
- **Granska:**
  - varje bit fylls med mellanslag till den största hinken innan Olm
    krypterar den (S1), så servern ser antalet bitar men inte den sistas
    storlek. Antalet fylls inte ut (P1), så storleken syns i steg om
    48 000 byte;
  - bitar som inte passar ihop (annat antal, annat fil-id, samma nummer
    med annat innehåll, fel storlek eller fel hash) gör att hela filen
    slängs, och den visas aldrig;
  - hashen är en kontrollsumma utan nyckel, inuti det Olm redan skyddar.
    Den jämförs inte i konstant tid, eftersom den inte är hemlig;
  - 20 bitar mot Olms 40 sparade nycklar: 41 meddelanden i omvänd ordning
    går att läsa, av 42 går det första förlorat
    (`test/crypto/olm_pieces_test.dart`);
  - en bit som bryter mot reglerna redan för sig själv (till exempel ett
    nummer utanför antalet, eller fler än 20 bitar) läses inte alls. Den
    förstör filen om den säger sig vara en bit (`k`, `i`, `n` och ett
    fil-id `b`): då slängs allt med det fil-id:t från den kontakten (0017,
    "Mottagaren" 7). En kontakt kan bara förstöra sina egna filer så;
  - vilka filer som har tagit slut minns appen bara medan den är igång.
    Efter en omstart börjar en sen bit av en förstörd fil en ny fil, som
    aldrig blir hel och tas bort efter 72 timmar;
  - klockan för 72 timmar är telefonens egen. Ställs den fram tas
    ofullständiga filer bort för tidigt;
  - det finns inget tak för hur mycket som väntar. En kontakt kan skicka
    första bitar av många filer: relayn tar cirka 127 bitar per brevlåda
    och dygn, alltså cirka 380 bitar på 72 timmar, ungefär 25 MB i valvet
    och det dubbla i minnet medan appen är igång;
  - en bit räknas inte som att kontakten har skrivit (0009 (iv), villkor
    4), så en kontakt som bara skickar filer gör att gamla sessioner
    sparas längre, aldrig kortare;
  - ordningen "posterna först, tillståndet sedan" (0017, fråga 7): efter
    en krasch finns paket i valvet som är krypterade med nycklar som
    sessionen sedan använder igen för andra paket. De har aldrig lämnat
    telefonen och skickas aldrig, men ligger kvar i valvet tills de tas
    bort, och kan finnas kvar på flashminnet längre;
  - en mottagen stor text ligger i klartext i en egen valvpost, med
    valvets nyckel, som historiken (0004 §7). En borttagen post kan finnas
    kvar på flashminnet;
  - antalet poster och deras storlek visar för den som kan se appens
    filer ungefär hur många bitar som väntar;
  - en post som saknas eller är skadad: meddelandet tas bort ur utkorgen
    eller inkorgen, paketet skickas inte och texten visas inte. Appen
    säger inget om det än.

  Frågorna står i `fragor.md`, 18–24.

- **Hela filen sparas (F26b, 0017 "Mottagaren" 5).** Nya anrop i
  Olm-lagret (`keepFile`, `files`, `fileBytes`, `markFileShown`, och
  `file` i `encryptAll`), ingen ny kryptografi:
  - en skickad eller mottagen bild ligger hel och i klartext i en egen
    valvpost med valvets nyckel, som historiken (0004 §7). Posten börjar
    med ett märke, riktningen och filens id, så att en post inte tas för
    en annan fils (kontakten står inte i posten; två kontakters filer med
    samma id och riktning skiljs bara av postens namn). Tillståndet listar filens id, kontakt, riktning, sort,
    tid och postens namn;
  - **skickad:** posten skrivs under ett reservnamn tillsammans med
    bitarnas poster, och listas av samma skrivning av tillståndet som
    lägger bitarna i utkorgen. Antingen finns allt eller inget. Filen
    väntar tills den sista biten har lämnat utkorgen; då blir den historik
    (med tiden då) eller tas bort, i samma skrivning, efter valet i
    inställningarna;
  - **mottagen:** posten först, tillståndet sedan, och filen väntar tills
    chatten har visat den, som ett meddelande i inkorgen;
  - filer som är historik tas bort med historiken, efter tiden de
    sparades; väntande filer rörs inte av det. "Töm utkorgen" tar bort
    filer som väntar på att skickas, och en borttagen kontakt tar alla
    sina filer med sig;
  - en borttagen post kan finnas kvar på flashminnet, som historiken;
  - saknas eller skadas posten för en bit som väntar på att skickas tas
    filens övriga bitar och filen själv bort: den kan aldrig komma fram
    hel. Appen säger inget om det än;
  - en fil vars egen post saknas eller är skadad står kvar i listan utan
    innehåll tills historiken tar bort den;
  - antalet poster och deras storlek visar för den som kan se appens
    filer ungefär hur många bilder som sparas och hur stora de är;
  - tillståndet växer med cirka 200 byte per sparad fil, och listan med
    reservnamn krymper aldrig. Med lång historik och många bilder finns
    inget tak för det än.

  Frågan står i `fragor.md`, 28.

- **Appen skickar och tar emot bilder (F26b, del 2b).**
  `MessagingService.sendImage`, `Transport._fileEnded`, `ChatFiles`:
  - **skicka:** appens egen kontroll (`ChatImage.checkMade`) först, sedan
    SHA-256 via `CryptoService`, bitarna (`Pieces.split`) och
    `encryptAll` med hela filen. Inget lämnar telefonen före det;
  - **ta emot:** en hel fil kontrolleras (`ChatImage.checkReceived`: ren
    JPEG, högst 2 048 per sida, högst 960 000 byte) innan den sparas, och
    igen innan den lämnas ut för att avkodas. Annat sparas inte, och
    chatten säger en gång att bilden inte kunde visas;
  - **"Spara inte":** filen lämnar valvet när den har skickats eller
    visats. Chatten håller den då i minnet tills appen stängs, som den
    gör med texter;
  - byter användaren till "Spara inte" medan en chatt visar sparade
    bilder tas de bort ur valvet, och chatten kan då inte visa dem längre
    (texterna står kvar tills appen stängs);
  - beskedet om en bild som inte kom fram helt eller inte kunde visas
    finns bara i minnet, en gång, och sparas inte;
  - misslyckas sparandet av en mottagen bild ligger bitarna kvar i
    inkorgen, och filen sätts ihop igen nästa gång inkorgen läses;
  - bildens meddelande i chatten har id `file:in:<b>` eller
    `file:out:<b>`, inte `b` självt som 0017 säger: kontakten väljer `b`,
    och en skickad och en mottagen fil kan ha samma. Ett textmeddelande
    vars id börjar med `file:` får i chatten sin posts eget id, så att en
    kontakts text aldrig kan ta en bilds plats (granskningen av #133);
  - det finns inget tak för mottagna bilder som inte har visats (de
    ligger i valvet, cirka 6 MB per dygn och kontakt som mest genom
    relayn), och med "Spara inte" inget tak för bilderna i minnet tills
    appen stängs (cirka 1 MB per bild);
  - kraschar appen medan bitarna tas bort efter en sparad bild ligger
    några bitar kvar i 72 timmar. Med "Spara inte" säger chatten då att
    en bild inte kom fram helt, fast den har visats.
- **Skärmen för bilder (F26b, del 3).** `chat_picture.dart`,
  `chat_image_draft.dart`, `chat_screen.dart`:
  - **välja:** knappen "Skicka bild" öppnar Androids väljare. Den omgjorda
    bilden visas sedan med förklaringen, och skickas först när användaren
    trycker "Skicka". Den valda bilden ligger bara i minnet tills den
    skickas, ångras eller appen stängs, också om appen låses medan
    väljaren är öppen;
  - **visa:** bilden läses ur valvet när den kommer i bild
    (`ChatFiles.bytes`, som kontrollerar en mottagen bild igen), och
    avkodas av Flutter (Skia/Impeller) i den storlek den ritas, eller hel
    (högst 2 048 per sida) när användaren trycker på den. Det går inte att
    spara en bild till telefonens galleri (0017, fråga 8);
  - bilden läses ur valvet på nytt varje gång den rullas in i bild.
    Flutters bildcache håller dessutom avkodade bilder i minnet (den stora
    upp till 2 048 × 2 048) tills cachen själv byter ut dem eller appen
    stängs, också efter att chatten har stängts, appen har låsts, kontakten
    har tagits bort eller "Radera alla chattar" har körts. Inget i appen
    tömmer den;
  - går en bild inte att läsa ur valvet en gång visas "Bilden kan inte
    visas." tills den rullas ur bild och in igen;
  - misslyckas sändningen (till exempel ett låst valv) är den valda bilden
    borta ur utkastet, och användaren får välja den igen. Den tas ur
    utkastet först, så att den aldrig skickas två gånger;
  - ofullständiga bilder tas bort när 72 timmar har gått **och** appen
    har hämtat från servern (`IncomingPieces.expire` körs bara då). Med
    appen stängd, utan nät eller med kontakten blockerad ligger bitarna
    kvar längre. Integritetspolicyn säger det så;
  - "Bilden tas emot …" visas så länge bitar väntar, alltså upp till 72
    timmar om resten aldrig kommer. En kontakt kan få den raden att stå
    kvar genom att skicka en enda bit;
  - texten "Bilden gick inte att göra tillräckligt liten för att skickas"
    (0017) finns inte: telefonen krymper bilden steg för steg ned mot
    64 bildpunkter, så fallet uppstår inte i praktiken. Skulle det ändå
    hända ger Kotlin-koden samma fel som för en oläslig bild. En bild som inte går att läsa ger "Det gick
    inte att använda bilden. Välj en annan.";
  - kvar från del 2: ofullständiga filer tas bort efter att en brevlåda
    har lästs, inte efter hela rundan; och avsändaren får inget eget
    besked om en bit har försvunnit ur utkorgen för att dess valvpost
    saknas eller är skadad. Bilden försvinner då ur valvet, och chatten
    visar "Bilden kan inte visas." i dess ställe.
- **Röstmeddelanden, inspelningen (F27, del 1; 0018).**
  `android/app/src/main/kotlin/se/sha/sha/voice/VoiceChannel.kt`,
  `lib/core/clean_adts.dart`, `lib/features/chat/voice_clip.dart`:
  - ingen ny kryptografi. Ljudet läses med `AudioRecord` och görs om av
    Androids egen AAC-kodare (`MediaCodec`) i minnet; inget skrivs till
    lagringen här (`test/security/microphone_test.dart` läser källkoden);
  - gränsen är 960 000 byte, inte en tid: en ram som skulle ta filen över
    gränsen skrivs inte;
  - appens egen kontroll (`CleanAdts`) godtar bara hela ADTS-ramar med AAC
    LC, en kanal, 16 kHz, utan kontrollsumma och med ett block per ram.
    Den läser huvudena och avkodar inget. Den ser inte in i ramarnas
    innehåll, så en avsiktligt felaktig ram från en kontakt når ändå
    telefonens avkodare när uppspelningen byggs (del 2);
  - `MainActivity.onPause` slänger en pågående inspelning. I delat
    fönster kan det ske fast appen syns (Android 9);
  - **ej verifierat:** mikrofonen, Androids fråga, ljudkvaliteten och
    kodarens verkliga bithastighet på en riktig telefon. Emulatorn i CI kör
    bara kodaren på givna sampel.
- **Röstmeddelanden: uppspelning, skicka och ta emot (F27, del 2;
  0018).** `MessagingService.sendVoice`, `Transport._fileEnded`,
  `ChatFiles.bytes`, `VoiceChannel.kt` (`play`):
  - röst går samma väg som bilder (0017): samma bitar, med `"k":"röst"`,
    samma lagring av hela filen och samma historik. Ingen ny kryptografi;
  - **längden skickas inte** i första biten, fast 0018 säger det.
    Mottagaren räknar den ur filens ramar (`VoiceClip.check`), så det
    finns inget tal från kontakten att lita på eller kontrollera;
  - appens kontroll (`VoiceClip.check`) körs innan något skickas, innan en
    mottagen fil sparas, innan den lämnas ut (`ChatFiles.bytes`) och innan
    telefonen får den att spela (`MethodChannelVoiceRecorder.play`). En
    fil som säger sig vara röst men är en bild, eller tvärtom, sparas
    inte;
  - uppspelningen sker från minnet (`MediaPlayer` med en
    `MediaDataSource`), en i taget, och stoppas när appen inte längre är
    i förgrunden. Kontakten bestämmer innehållet i ramarna, så telefonens
    AAC-avkodare får data som appen inte har kunnat granska;
  - att uppspelningen stoppas i bakgrunden är **läst och kontrollerat i
    källkoden** (`microphone_test.dart`), inte kört;
  - **ej verifierat:** att ljudet hörs och hur det låter (emulatorn i CI
    har inget ljud), och uppspelning av ADTS från minnet på riktiga
    telefoner från Android 9.

- **Röstmeddelanden: skärmen (F27, del 3; 0018).** `voice_draft.dart`,
  `chat_voice.dart`, `chat_screen.dart`:
  - mikrofonen slås på när knappen hålls in och av när den släpps.
    Inspelningen skickas inte då: chatten visar hur lång den är, och
    användaren väljer "Skicka" eller "Avbryt". Det står inte i 0018, som
    bara säger att knappen hålls in; det är gjort som för bilderna, så
    att inget skickas av misstag;
  - en inspelning som inte är skickad ligger kvar **i minnet** tills den
    skickas, avbryts, kontakten tas bort eller appen stängs, också medan
    appen är låst. Den skrivs aldrig till lagringen;
  - tiden under inspelningen räknas med telefonens klocka, en gång i
    sekunden; stapeln visar hur mycket av 960 000 byte som är kvar;
  - telefonens signal att ett röstmeddelande har tagit slut säger inte
    vilket. Appen räknar en signal som kommer medan ett nytt startas
    till det gamla (`VoicePlaying`). Det bygger på ordningen i
    `VoiceChannel.kt`, där det gamla stoppas före svaret;
  - uppspelningen stoppas när chatten stängs, när kontakten tas bort
    och vid "Radera alla chattar". När appen låses ligger chatten kvar
    under låset; då är det `MainActivity.onPause` som stoppar ljudet,
    när appen lämnar förgrunden. Den stoppas
    **inte** när ett annat samtal eller en annan app vill ha ljudet:
    appen ber inte Android om ljudfokus;
  - inspelningen tas ur utkastet innan den skickas, så att den aldrig
    skickas två gånger. Går sändningen inte, är inspelningen borta, och
    ett fel från appens egen kontroll visas som "Det gick inte att spela
    in." (samma mönster som för bilder);
  - om appen går i bakgrunden i samma ögonblick som knappen släpps kan
    beskedet "Inspelningen avbröts och slängdes." utebli. Inget sparas;
  - ett mottaget röstmeddelande räknas som visat när det syns i chatten,
    inte när det har spelats. Med "Spara inte" lämnar det valvet då och
    går att spela tills appen stängs;
  - **knappen med TalkBack är inte byggd för det:** att hålla in en knapp
    med en skärmläsare ger en start och ett stopp direkt efter varandra.
    Den som använder TalkBack kan lyssna men i praktiken inte spela in.
    Det behöver ett eget sätt (tryck för start, tryck för stopp) och
    ägarens ord på texten;
  - **ej verifierat:** allt på en riktig telefon: mikrofonen, Androids
    fråga, att fingret följs medan fältet byts mot "Spelar in …", och
    hur det låter. Widgettesterna kör med en låtsad telefon.

- **Tor via Orbot: anslutningen (F28, del 1; 0019 (T2)).**
  `HttpRelayClient` med `TorProxy`, `Transport._client`. Ingen
  kryptografi ändras; det här är frågor till hotmodellen
  (`fragor.md`, 29–31):
  - med Tor valt görs varje anslutning till `127.0.0.1` och den port som
    är inställd (8118 från början), där Orbot ska lyssna. Appen ber om en
    tunnel till servern med serverns **namn** (`CONNECT`), så namnet slås
    upp av Tor och inte av telefonen, och TLS mot servern går i tunneln;
  - **aldrig direkt:** `findProxy` svarar bara med proxyn, och appens
    egen anslutningsfunktion vägrar allt annat än proxyn. Svarar ingen
    där misslyckas anropet (`RelayNoProxy`). Bara `https`;
  - **appen kan inte kontrollera att det är Orbot som svarar.** En annan
    app på telefonen kan lyssna på porten om Orbot inte är igång. Den
    ser serverns namn och tiderna, inte innehållet;
  - namnet för Tor (`Proxy-Authorization`) är 32 hexsiffror från
    systemets slumpkälla: ett per anrop med de längre intervallen (I2),
    ett per start av appen i snabbläget (I1). Det sparas aldrig. Innan
    den första hämtningen i snabbläget har börjat får anropen ett namn
    var;
  - tidsgränsen är 60 sekunder i stället för 30, och 60 plus väntan för
    ett väntande anrop (0019 föreslog väntan plus 20);
  - en trasig sparad inställning stänger aldrig av Tor: bara exakt
    `false`, eller ingenting sparat, betyder av;
  - valet finns under Inställningar › Server och hämtning (del 2), av
    från början, med porten (1–65535). Svarar ingen på porten blir
    läget `ServerStatus.noTor`, och chatten säger att appen inte når
    Orbot. Svarar något på porten men ger ingen tunnel är det ett
    vanligt "inget svar" (`unavailable`), och chatten visar inget
    besked, som utan Tor. Meddelandena väntar i båda fallen. Beskedet
    tas bort när Tor stängs av eller porten ändras, och annars först
    när servern har svarat;
  - appen frågar inte Android om Orbot är installerat (inget
    `<queries>` i manifestet, 0019). Valet går därför att slå på utan
    Orbot; då står beskedet i chatten;
  - **ej verifierat:** allt med riktig Orbot och Tor: att porten tar
    emot `CONNECT` från appen, att olika namn ger olika kretsar genom
    Orbot, och hur lång tid ett anrop tar. Testerna kör mot en låtsad
    proxy i Dart.

## 0026 – NFC vid mötet (F31)

- **Valt (ägaren 2026-12-03):** samma text som QR-koden byts över NFC, åt
  båda håll i en beröring: den ena telefonen läser (läsarläge), den andra
  svarar som kort (HCE). Tre kommandon: `SELECT` med SHAs AID, `EXCHANGE`
  med läsarens kod (kortet svarar med sin), och `DONE`. Först efter `DONE`
  visar båda samma ark som vid QR, och kontrollkoden är obligatorisk.
  - En ny kod (ny engångsnyckel) för varje försök: har telefonens kod gått
    ut i ett försök som inte blev klart, skickas den aldrig igen.
  - NFC är på bara efter upplåsning, medan sidan syns, och av efter bytet,
    efter 60 s eller när appen går till bakgrunden. Tjänsten är avstängd i
    manifestet och svarar "finns inte" (`6A82`) utan ett öppet möte.
  - Ingen kryptografi i Kotlin, bara bytes. Kotlin tömmer sina kommandon
    så fort telefonens kod har gått ut, som läsare eller som kort, så
    att den inte kan skickas igen innan appen har gjort en ny.
  - Kortet visar arket när `DONE` kommer, även om dess ok inte når
    läsaren. Då visar bara den ena telefonen arket, och kontrollkoden
    kan inte jämföras.
- **Var:**
  - `lib/features/qr/nfc_protocol.dart` (ramen, `NfcCard`)
  - `lib/features/qr/nfc_meeting.dart` (`NfcMeeting`, ny kod per försök)
  - `android/app/src/main/kotlin/se/sha/sha/nfc/NfcChannel.kt`,
    `NfcCardService.kt`, `res/xml/nfc_card_service.xml`
  - testerna `test/features/nfc_meeting_test.dart` och
    `test/security/nfc_test.dart`
- **Granska:** frågorna 50–53 i `fragor.md`: om 20 siffror räcker när en
  mellanhand kan se båda nycklarna först, adresseringsnyckeln, hemligheten
  i 0025 över NFC, och spåren vid mötet.
- **Ej verifierat:** bytet mellan två riktiga telefoner (CI kan inte prova
  NFC).

## Läskvitton (0031)

- **Byggt:** ett kvitto är ett vanligt Olm-meddelande med ID:n på det
  som chatten har visat, och ett meddelande ber om kvitto med `"q":1`
  inuti krypteringen (`lib/features/chat/receipt_payload.dart`,
  `Transport.noteRead`). Ingen ny kryptografi. Av från början.
- **Granska:** frågorna 79 och 80 i `fragor.md`: vad kvittot visar för
  servern som trafik, och vad en kontakt kan lära sig av det.
- **Ej verifierat:** provet på två telefoner.

## Byggs inte i prototypen, men står i listan sist i 0004

- §4 alternativ C (utfyllnad utanför Olm).
- §7 (a): en egen nyckel per konversation för historiken (se ovan).
- Ett yttre AEAD-lager med en hemlighet från QR-koden (0003). Förslaget
  står i 0025, del 1, och frågorna 40–49 i `fragor.md`. Sedan 2026-12-07
  är det SHA:s huvudlås (0027, se "Börja här" överst).

## Annat som granskaren bör känna till

- **Det gamla formatet 2** (AES-256-GCM med X25519 + HKDF, `seal`/`open` i
  `CryptoService`, `WireFormat`) finns kvar i `lib/crypto/`. `seal`, `open`
  och AES-GCM används inte längre av appen, men X25519 + HKDF från samma kod
  tar fram brevlådenycklarna (§3 (A)), och `WireFormat.epochOf` ger dagens
  nummer.
- **Slumptal för långlivade nycklar:** `lib/crypto/src/entropy.dart:44`
  blandar Dart och Android med HKDF-SHA256.
- **`seen`** (hashar av behandlade paket) är gemensam för alla kontakter och
  rensas efter 72 timmar efter väggklockan (granskningen av P3).
