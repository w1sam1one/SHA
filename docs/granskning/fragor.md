# Frågor till kryptoexperten

Numren följer listan "Kräver granskning av kryptoexpert" sist i 0004.

## AI-granskningen 2026-12-18 (inte G6)

Claude svarade 2026-12-18, på ägarens begäran, på frågorna 1–66 i
[`ai-kryptogranskning-2026-12-18.md`](ai-kryptogranskning-2026-12-18.md).
Det är en AI-granskning och **ersätter inte kryptoexperten**: frågorna
nedan står kvar, och svaren där är underlag som hen kan börja från och
ska bekräfta eller rätta. Svaren är märkta säker, ganska säker eller osäker (17 är ingen
kryptofråga och 47 är stängd). Följdfrågorna 67–70 sist i den här filen
kommer därifrån: 67 hör ihop med 41 och 62, 68 med 59, 69 med 43 och 70
med 3 och 4.

## Börja här: två lås (0027, byggs nu enligt 0029)

Ägaren beslutade 2026-12-07 ([0027](../decisions/0027-tva-las.md), G25)
att SHA:s meddelanden aldrig får bero på asymmetrisk kryptering för sin
sekretess. Nyckeln från mötet (0025 del 1) blir huvudlåset, ett yttre
AES-256-GCM-lager, och Olm ligger kvar innanför. Ägaren beslutade
2026-12-18 att det byggs i den interna prototypen före ditt svar, enligt
[0029](../decisions/0029-motets-nyckel-som-den-byggs.md), märkt
`OGRANSKAT (0029)`. Appen delas inte ut före din granskning. Läs 0029
före 0025 del 1: där de säger olika gäller 0029.

**Ordningen:** först 54–56 nedan, sedan 40–49 (0025 del 1, hur låset är
byggt), sedan 48 och 52 (hemligheten över NFC), sedan 57–59 (mötet och
kontrollkoden, 0028), och sist resten i nummerordning. Frågorna 62–66
(efter NSA:s varning, står sist) hör ihop med äldre frågor: 62 med 41, 63
med 58 och 64 med 45. 65 och 66 handlar om biblioteket.

**Bara symmetriska nycklar** (ägaren 2026-12-07 kväll, 0027): skyddet mot
kvantdatorer vilar bara på nyckeln från mötet. Inget kvantsäkert
asymmetriskt nyckelutbyte (ML-KEM, PQXDH, SPQR) planeras som tredje lås.

54. **De två låsen tillsammans.** Ett yttre AES-256-GCM-lager med en
    nyckel från mötet, runt ett oförändrat Olm-meddelande. Uppfyller det
    ägarens krav att sekretessen aldrig får bero bara på asymmetrisk
    kryptering, mot den som spelar in trafiken i dag och har en kvantdator
    senare? Är nycklarna i de två lagren oberoende nog, och kan det yttre
    lagret försvaga något av det Olm ger (eller tvärtom)? Är ordningen
    rätt, med det symmetriska lagret ytterst? Räcker AES-256 och
    HKDF-SHA256 mot en kvantdator?
55. **Det som fortfarande är asymmetriskt.** Är listan i 0027 (Olm,
    APK-signeringen, TLS, Tor, adresseringsnyckeln, kontrollkoden)
    komplett, och stämmer det att inget av det kan öppna det yttre låset
    eller visa innehållet? Är det godtagbart att kontakter från före
    lagret (K1) och introducerade kontakter (0020) bara har Olm tills de
    ses?
56. **Mötesnyckeln genom en vän** (0020, fråga 9). Ägaren beslutade
    2026-12-07 att introducerade kontakter bara har Olm tills de ses.
    Ägarens idé: vännen skapar en ny hemlighet och skickar den till båda
    genom kanalerna som redan har mötesnyckeln (två lås), så att också en
    introducerad kontakt får ett yttre lås. Går det, och i så fall hur med
    granskade delar? Inget byggs före svaret (G18).

## Frågorna i nummerordning (0004 och framåt)

1. **Brevlåde-ID** (§3 (A)): räcker en statisk X25519-nyckel bredvid Olm,
   eller ska kontrollkoden omfatta adresseringsnycklarna? **Viktig fråga**
   (ägaren 2026-11-29, efter helhetsgranskningen d-A2): i dag märks en
   utbytt adresseringsnyckel inte av koden, så en angripare kan se och
   flytta trafiken men inte läsa den. Appens text säger det sedan
   2026-11-29 (#72).
2. **Kontrollkoden** (§1): räcker 20 siffror ur SHA-256 av de två
   Olm-identitetsnycklarna?
3. **Utfyllnad utanför Olm** (§4 C): byggs inte. Behövs den med ett yttre
   lager?
4. **Storleken** (§4): är det godtagbart att typ 0 och kedjeindex syns?
   Och innehållet: ett Olm-meddelande av typ 0 bär avsändarens
   identitetsnyckel, basnyckeln och mottagarens engångsnyckel i klartext
   (vodozemac 0.11.2, `src/olm/messages/pre_key.rs:111-127`), så servern
   kan känna igen samma avsändare i flera brevlådor tills svaret har
   kommit, och koppla det till en QR-kod den har sett; med båda QR-koderna
   ser den vem som skriver till vem. Typ 1 har samma ratchet-nyckel och ett
   kedjeindex som räknar upp tills ett svar har lästs, så en konversations
   brevlådor kan kopplas ihop mellan dygn, mot målet i 0004 §3. Är det
   godtagbart, eller är det skäl för ett yttre lager (fråga 9)? (Hittat
   2026-11-30 under arbetet med beslutsunderlagen för ägarens beställning
   DEL 2.)
5. **Huvudet** (§5): behövs brevlåde-ID:t inuti det krypterade, med en
   kontroll efter avkrypteringen?
6. **Olm-version** (§5): version 1 (8 byte MAC) eller version 2 (32 byte)?
7. **Historiken** (§7, F3): byggd med (B) i 0010, egna valvposter med
   slumpade namn och valvets nyckel, inte en nyckel per konversation.
   Räcker det, och vad får appen lova om raderad historik?
8. **Pickles och återställning** (§6):
   - Hindrar ordningen i `sha_olm_service.dart` att ett gammalt läge läses
     in, och att en meddelandenyckel används två gånger?
   - Är det rätt att prova typ 0 mot sparade sessioner före
     `createInboundSession`?
   - Är pickle-nyckeln (32 byte från den blandade slumpkällan, i en egen
     valvpost) rätt hanterad?
9. **Ett yttre lager** med en hemlighet från QR-koden (0003): behövs det?

## Från de oberoende granskningarna i fas 1

10. **`seen` är gemensam för alla kontakter.** Ett paket som först hanteras
    under fel kontakt blir senare en dubblett. Ska hashen nycklas per
    kontakt?
11. **Hashar rensas efter väggklockan** (72 timmar). Ett hopp i klockan kan
    ge fel felrad. Räcker det, eller behövs en monoton klocka?
12. **Raderna "kunde inte läsas", "saknas" och "kom fram för sent"** kan
    visas av vem som helst som kan brevlådans ID (0004 §10, 0008 (i)). Är
    råden i dem, till exempel "träffas och skanna igen", rätt då?
13. **En översvämmad brevlåda** (1 000 paket) ger en valvskrivning per nytt
    paket. Behövs en gräns?
14. **Raderingen av gamla sessioner** (F2, 0009 (iv) med 24 h marginal):
    håller argumentet för att inget meddelande går förlorat, och är
    luckorna godtagbara (se `ogranskat.md`)?

## Från 0015, eget namn och egen bild (F24a och F24b)

15. **Profilen skickas automatiskt,** utan att användaren skriver. Är det
    godtagbart att det första paketet efter ett möte kommer inom en timme
    (0015 (C2)), eller visar det servern för mycket om när två personer
    möttes? Det som skulle ha gått medan appen var stängd skickas när den
    öppnas, utspritt över en minut (eller två sekunder per kontakt om de är
    fler än 30) och aldrig två i samma sekund. Är en minut för kort? Medan
    servern inte svarar krypteras ingen profil, så att de inte går i samma
    ögonblick när den svarar igen.
16. **Storleken.** Ett paket med bara namn ligger i hinken 256, också med
    det längsta namnet och ett löpnummer på nio siffror, som är det högsta
    som tas emot (testat, utan marginal: 255 byte). Ett paket med bild (F24b) hamnar oftast i
    hinken 16 384, men en liten bild (under cirka 2,9 kB, till exempel en
    enfärgad) hamnar i 4 096 eller 1 024: storleken visar alltså att det
    finns en bild och ungefär hur stor. Ska profilpaketen alltid ligga i samma hink, så att de inte går
    att skilja åt?
17. **Mottagaren avkodar en bild som kontakten har valt** (F24b), med
    Flutters avkodare. Det hör till granskningen av Flutter/Dart-lagret,
    inte till kryptot, men står här så att den inte glöms.

## Från 0017, bitar för bilder och röst (F26a)

Frågorna står i sin helhet i 0017, "Vad kryptoexperten behöver granska".

18. **Blandade bitar.** Räcker det att bitar med samma fil-id men olika
    antal, eller olika innehåll för samma nummer, gör att hela filen
    slängs?
19. **Saknade bitar.** Antalet, storleken och hashen ligger inuti det
    krypterade, så en avkortad fil visas aldrig som hel. Räcker 72 timmar
    innan en ofullständig fil tas bort?
20. **Återspelning.** Behövs något mer för bitar än för vanliga
    meddelanden (hashen i 72 timmar, och sedan Olms egna nycklar)?
21. **Ordningen.** Högst 20 bitar mot Olms 40 sparade nycklar. Räcker
    marginalen när brevlådorna hämtas i slumpad ordning, eller ska 0004
    §9 (b) ändras (0016, fråga 10)?
22. **Storleken.** Servern ser antalet bitar, alltså storleken i steg om
    48 000 byte. Är (P1) godtagbart, eller behövs (P2) med 5, 10 eller 20
    bitar?
23. **Hashen.** Behövs SHA-256 av hela filen (H2) när varje bit redan är
    skyddad av Olm, och lovar den något den inte håller?
24. **Två skrivningar.** Bitarna sparas i egna valvposter före
    tillståndet, under namn som tillståndet redan har i reserv
    (`ogranskat.md`, "0017"). Efter en krasch däremellan ligger paket kvar
    i valvet som aldrig skickas, och sessionen använder sedan samma
    nycklar för andra paket. Håller argumentet att ingen meddelandenyckel
    används för två paket som lämnar telefonen, med 0004 §6? Och, som
    redan gäller vanliga meddelanden: om bara den sista synkningen av
    tillståndets fil misslyckas kan appen ha läst ett nyare tillstånd än
    det som finns kvar efter ett strömavbrott.
25. **En bit som bryter mot reglerna** men har ett fil-id gör att hela
    filen slängs (`ogranskat.md`, "0017"). En kontakt kan bara förstöra
    sina egna filer så. Räcker det, och ska appen minnas förstörda filer
    också efter en omstart?
26. **Inget tak för det som väntar.** En kontakt kan lägga cirka 380
    bitar (25 MB) i valvet på 72 timmar. Behövs ett tak per kontakt?
27. **72 timmar på telefonens egen klocka,** från den första biten. Är
    det godtagbart att en framställd klocka tar bort ofullständiga filer
    för tidigt?
28. **Hela bilden i valvet.** En skickad eller mottagen bild sparas hel i
    en egen valvpost, i klartext under valvets nyckel, lika länge som
    historiken (`ogranskat.md`, "0017", F26b). Samma fråga som för
    historiken (0004 §7): räcker valvets nyckel, och är det godtagbart
    att en borttagen bild kan finnas kvar på flashminnet?

## Från 0019, Tor via Orbot (F28)

Ingen kryptografi ändras: TLS och Olm är som förut, och Tor ligger
utanför. Frågorna gäller hotmodellen.

29. **En falsk proxy.** Är Orbot inte igång kan en annan app lyssna på
    `127.0.0.1:8118`. Den ser serverns namn och när appen skickar och
    hämtar, och kan skicka trafiken direkt i stället för genom Tor. Den
    kan inte läsa eller ändra innehållet (TLS mot serverns namn). Appen
    kan inte kontrollera att det är Orbot. Räcker det att appen säger
    det?
30. **Isolering.** Med de längre intervallen får varje anrop ett eget
    namn för Tor (0019 (I2)), i snabbläget ett per start av appen (I1).
    Är (I2) värd fler kretsar, och är 32 hexsiffror från systemets
    slumpkälla rätt sorts namn?
31. **Det Olm lämnar i klartext** (hotmodellen): Tor döljer IP-adressen,
    men servern kan ändå känna igen samma avsändare i de första
    meddelandena och följa en konversation mellan dygn. Ska det påverka
    vad appen säger om Tor?

## Från 0024, notiser utan Google (borttaget)

**Gäller inte längre:** ägaren tog bort ntfy-idén 2026-12-23 ("Vi tar
bort ntfy iden nu."). Frågorna 32–39 står kvar som bakgrund och behöver
inget svar.

Förslaget i [0024](../decisions/0024-notiser-utan-google.md): relayn
skickar en tom signal genom ägarens egen ntfy-server (UnifiedPush) när ett
paket kommer, och appen visar bara "Nytt meddelande". Ägaren sa ja
2026-12-03 (G22). Det byggs efter G2, märkt `OGRANSKAT (0024)`. Ingen
kryptografi ändras, men metadata.

32. **Samma telefon.** Är det godtagbart att servern, för den som slår på
    notiser, ser vilka brevlådor som hör till samma telefon och kan följa
    den från dag till dag (krav 4 i 0004 §3), också efter att identiteten
    har återställts? Det gäller också kontakterna, som inte har valt
    notiser: servern ser deras IP-adress skriva till en telefon som den
    känner igen. Hjälper det att byta push-adress varje dygn, när
    ntfy-servern ändå ser samma anslutning?
33. **IP dygnet runt.** Är det godtagbart att push-servern ser telefonens
    IP-adress hela tiden, också när SHA är stängt? Ska appen kräva eller
    bara rekommendera VPN för den som har notiser på?
34. **Tiderna.** Signalen visar när telefonen får något. Räcker högst en
    signal per minut, eller behövs fördröjning eller falska signaler?
35. **Samma maskin.** Är det bättre eller sämre att ntfy står på samma VPS
    som relayn, jämfört med en egen maskin eller en tredje part? På samma
    maskin finns ingen tredje part, men allt hamnar hos en ägare.
36. **Anmälan i förväg.** Appen anmäler dagens brevlådor och de för
    kommande dygn (3 i förslaget). Ger det servern något den inte borde
    ha, och hur många dygn är rimligt?
37. **Okrypterad, tom signal.** Signalen har inget innehåll, och bara
    relayn får skicka (`127.0.0.1`). Är det rätt att då hoppa över Web
    Push-krypteringen (RFC 8291) och VAPID, eller ska de användas ändå?
38. **Mottagaren i appen.** Den är exporterad och godtar signaler med
    rätt token. Det värsta en annan app på telefonen kan göra är att visa
    en falsk "Nytt meddelande". Är det godtagbart? Token kan inte ligga i
    valvet om notisen ska fungera med låst telefon (Android 12 och
    senare). Räcker appens egen lagring?
39. **Anmälan utan konto.** Vem som helst som kan ett brevlåde-ID kan
    anmäla en adress till det. Räcker reglerna i förslaget (några få
    adresser per brevlåda, ingen ersätter en annan, avanmälan kräver
    adressen), och är det godtagbart att en kontakt kan fylla platserna
    för sin egen chatt?

## Från 0025, en hemlighet från mötet (inte byggt)

Förslaget i [0025](../decisions/0025-kvantresistens.md), del 1: varje
visning av QR-koden får 32 nya slumpbyte, och paketen får ett yttre
AES-256-GCM-lager utanför Olm, med en nyckel per riktning från
mottagarens hemlighet. Ägaren valde det 2026-12-03 (G23) och bad att inget
byggs före kryptoexpertens svar. Sedan 2026-12-07 är lagret huvudlåset
(0027), och de här frågorna kommer direkt efter 54–55.

40. **Lagret som helhet.** Är ett yttre AES-256-GCM-lager med en nyckel
    från en hemlighet som bara bytts vid mötet rätt sätt att skydda mot
    "spara nu, avkryptera senare", ovanpå Olm? Försämrar det något av det
    Olm ger?
41. **Per riktning eller gemensam.** Förslaget använder mottagarens
    hemlighet för varje riktning, så att mötet kan ske i valfri ordning.
    Är det godtagbart att den som fotograferade bara den ena koden kan
    öppna det yttre lagret i den riktningen? Är en gemensam nyckel av båda
    hemligheterna värd att mötet måste ske i en bestämd ordning?
42. **Kontrollkoden och fel hemlighet.** Kontrollkoden täcker inte
    hemligheten. Behövs en kontroll av att båda har samma hemlighet, till
    exempel några siffror ur en hash av den, eller räcker det att det
    första meddelandet inte går att öppna?
43. **HKDF och associerad data.** Är `info` = etikett ‖ båda
    Olm-identitetsnycklarna, med tomt salt, rätt? Ska
    adresseringsnycklarna också ingå? Räcker version ‖
    brevlåde-ID som associerad data, och löser det frågan om huvudet i
    0004 §5?
44. **Nonce.** Slumpad nonce på 12 byte med en statisk nyckel per
    riktning. Räcker det, eller ska nyckeln bytas efter ett visst antal
    meddelanden (och hur, utan en egen ratchet)?
45. **Forward secrecy.** Lagret har ingen. Är det godtagbart, eller ska
    hemligheten bytas, till exempel vid varje nytt möte eller efter en
    tid? Ett sätt att byta den steg för steg vore en egen ratchet och är
    inte föreslaget.
46. **Prova flera hemligheter.** Mottagaren provar sina obundna
    hemligheter i tur och ordning, högst ett tak (förslag: 20). AES-GCM
    binder inte nyckeln, så ett paket kan i teorin gå att öppna med flera
    nycklar. Är det ett problem här, där angriparen inte vet nycklarna,
    eller behövs en nyckelbindning? Är taket rimligt?
47. **ML-KEM i stället.** Är en ML-KEM-nyckel i QR-koden (eller utbytt
    vid mötet på annat sätt) värd den större koden och ett nytt bibliotek,
    eftersom den skyddar också mot den som fotograferar?
    *Stängd (ägaren 2026-12-07 kväll, 0027): skyddet mot kvantdatorer
    vilar bara på symmetriska nycklar från mötet, och inget ML-KEM
    planeras. Står kvar för historiken; kryptoexperten behöver inte svara.*
48. **NFC.** Med NFC (0026) kan hemligheten avlyssnas på några meters
    håll. Är lagret då fortfarande värt att ha för NFC-möten, och ska
    appen säga något om det?
49. **Lagringen.** Hemligheten ligger i samma valv som Olm-tillståndet
    (0005). Räcker det, eller ska den skyddas på annat sätt?

## Från 0026, NFC vid mötet (F31)

Byggt märkt `OGRANSKAT (0026)`: `lib/features/qr/nfc_protocol.dart`,
`lib/features/qr/nfc_meeting.dart` och `android/.../nfc/`. Det som skickas är samma kod som QR-koden,
sedan F33 med mötets hemlighet (0029), och kontrollkoden jämförs som vid QR. Se `ogranskat.md`, "0026".

50. **Kontrollkoden vid NFC.** En mellanhand som reläar kan se båda
    telefonernas nycklar innan hon väljer sina egna, och behöver då nära
    2^33 försök för att få samma 20 siffror. Räcker det med en ny kod för
    varje försök och en tidsgräns på 60 s, eller behövs något mer? Svaret
    ska vara ett granskat sätt; underlaget föreslår inget eget.
51. **Adresseringsnyckeln.** Kontrollkoden omfattar den inte (0004 §3).
    En mellanhand över NFC kan byta bara adresseringsnyckeln utan att
    koden ändras. Väger det tyngre med NFC än med QR?
52. **Hemligheten i 0025 över NFC.** Ägaren valde 2026-12-07 (a): NFC
    bär samma hemlighet som QR-koden (0026, "Ägarens beslut
    2026-12-07"). Är det godtagbart, när hemligheten är huvudlåset och
    NFC kan avlyssnas på några meters håll? Alternativen var att NFC
    aldrig bär den (b), eller att 0025 byter hemligheten på ett sätt som
    inte kan avlyssnas (c). Se 0026, "Hur det påverkar hemligheten i
    0025". *Ägaren 2026-12-07 kväll (0026, "Ägarens beslut 2026-12-07
    (kväll)"): risken godtas, och användaren väljer kamera eller NFC vid
    varje möte. Frågan gäller nu om risken är godtagbar.*
53. **Spår vid mötet.** Är det godtagbart att den som avlyssnar NFC ser
    vilka två identitetsnycklar som möttes, när och var?

## Från 0028, mötet och kontrollkoden (granskningen 2026-12-07, inte byggt)

Svar på fynd 2, 3 och 5 i den oberoende granskningen
([`kryptogranskning-2026-12-07.md`](kryptogranskning-2026-12-07.md),
[0028](../decisions/0028-motet-och-kontrollkoden.md)). Inget byggs före
kryptoexpertens svar (G6). Underlaget föreslår ingen egen konstruktion.

57. **Commitment vid NFC** (fynd 2, ägarens ja 2026-12-07; följer upp
    50). Vilket publicerat och granskat protokoll ska bytet följa, så att
    ingen av telefonerna ser den andras kod innan den har bundit sig till
    sin egen? Räcker det då med 20 siffror? Behöver QR något motsvarande?
58. **Kontrollkoden över hela koden** (fynd 3, (P2) i 0028, ägarens ja
    2026-12-07, G26; följer upp 1, 42 och 51). Hur ska
    identitetsnyckel, engångsnyckel, adresseringsnyckel och en hash av
    mötets hemlighet från båda telefonerna sättas ihop? Är det säkert att
    20 siffror ur en hash av hemligheten syns? Hur vet telefonen vilken
    av sina egna koder den andra skannade vid QR?
59. **Brevlådorna från mötets hemlighet** (fynd 5, ägarens ja
    2026-12-07; följer upp 1 och 45). Hur ska hemligheten blandas in med
    granskade delar (HKDF-SHA256, HMAC-SHA256), och hur hittar mottagaren
    brevlådan innan hemligheten är bunden?

## Från granskningen 2026-12-07, valvet (fynd 7)

Ägaren 2026-12-07: ingen ändring nu, men en fråga till kryptoexperten.
Bakgrunden står i [0011](../decisions/0011-app-las.md), steg 2, som också
väntar på G6.

60. **Ny upplåsning för pickle-nyckeln.** I dag kräver valvets nyckel i
    Android Keystore att telefonen är upplåst
    (`setUnlockedDeviceRequired`), men inte att användaren nyligen har
    låst upp på nytt. App-låset döljer bara skärmen (hotmodellen, "Den
    som har telefonen i handen, upplåst"). Bör nyckeln som skyddar
    pickle-nyckeln kräva ny upplåsning
    (`setUserAuthenticationParameters` med en tidsgräns), vägt mot
    hämtning i bakgrunden? SHA hämtar i dag bara när appen är öppen
    (0002, 0024 punkt 5). Appen skriver till valvet vid varje sändning
    och mottagning, så med en tidsgräns måste den fråga igen när tiden
    går ut medan den är öppen (0011), och en hämtning i bakgrunden
    senare ((N4) i 0024, inte vald) skulle inte gå utan upplåsning.

## Från kodgranskningen 2026-12-07 (fynd 1)

61. **En adressnyckel per kontakt.** Brevlådorna räknas ur
    adressnyckeln, och den står i QR-koden. Appen nekar nu en ny kontakt
    vars adressnyckel en annan kontakt redan har (`_startSession` i
    `lib/crypto/src/sha_olm_service.dart` och `met_contact.dart`). Det är
    ingen ny kryptografi, men regeln ligger i Olm-lagret. Räcker den, eller
    ska adressnyckeln bindas till Olm-nyckeln på annat sätt (jämför (P2) i
    0028)?

## Efter NSA:s varning i december 2026 (inte byggt)

Bakgrunden står i [0025](../decisions/0025-kvantresistens.md), "Efter
NSA:s varning (2026-12-18)". Antagandet i frågorna är att Curve25519 kan
vara svagare än man trott också mot en angripare utan kvantdator. Det är
inte bekräftat.

62. **Fråga 41 igen: en gemensam nyckel av båda hemligheterna.** Med en
    nyckel per riktning räcker ett foto av den ena QR-koden och en knäckt
    kurva för att läsa den riktningen. En gemensam nyckel kräver att
    angriparen har sett båda koderna. Är det nu värt att mötet sker i en
    bestämd ordning, eller att något mer skickas?
63. **Äkthet utan kurvan.** Kontrollkoden jämför Olms identitetsnycklar,
    som ligger på kurvan. Räcker det yttre låset (AES-256-GCM med mötets
    nyckel) som bevis för vem avsändaren är om Curve25519 inte håller,
    mot den som inte såg mötet? Ändrar det svaret på fråga 58, där en
    hash av hemligheten ingår i kontrollkoden?
64. **Mötets hemlighet in i Olm.** vodozemac kan starta en Olm-session
    från en rotnyckel som har räknats fram utanför Olm:
    `Session::from_root_key_material()` finns i 0.11.0 och 0.11.2 (bakom
    `low-level-api`), och mottagarens motsvarighet
    `Session::from_root_key_material_inbound()` kom i 0.12.0, som appen
    inte bygger (läst i uppströms ändringslogg 2026-12-18). Ingen av dem
    finns i Dart-paketet 0.10.0. Vore det
    bättre att låta mötets hemlighet ingå i Olms rotnyckel, i stället för
    eller utöver det yttre låset, så att nyckelbytet per meddelande inte
    vilar bara på kurvan? Ändrar det svaret på fråga 45 (forward secrecy)?
    Det är en fråga, inte ett förslag: inget sådant byggs utan ditt svar.
65. **Olms 3DH och nollvärden** (ägarens kodgranskning i projektet
    2026-12-07, som inte ligger i repot; den tog upp det ur Matrix egen
    genomgång av vodozemac från februari 2026). Äldre vodozemac nekade
    inte en motpart vars nyckel ger bara nollor i Olms 3DH. Det är rättat
    i vodozemac 0.10.0 (#298), och appen bygger 0.11.2, som nekar (läst i
    `src/olm/shared_secret.rs` och `src/types/curve25519.rs`). SHA har
    inga signerade nycklar, och engångsnyckeln i QR-koden täcks i dag inte
    av kontrollkoden. Räcker rättningen i biblioteket, eller behövs något
    mer före (P2) i 0028 och F33?
66. **Samma pickle-nyckel och startvärde** (samma kodgranskning). vodozemacs
    sparformat använder ett fast startvärde (IV) per nyckel. SHA använder
    en och samma nyckel (`olm.pickle-key.v1`) för kontot och för varje
    session, och sparar om dem vid varje meddelande
    (`lib/crypto/src/sha_olm_service.dart`). Allt ligger i valvet, som
    krypteras med AES-256-GCM av en nyckel i Android Keystore. Räcker
    valvet, eller ska varje tillstånd ha en egen nyckel?

## Från AI-granskningen 2026-12-18 (byggs nu enligt 0029)

Följdfrågor ur
[`ai-kryptogranskning-2026-12-18.md`](ai-kryptogranskning-2026-12-18.md),
"Så skulle jag ändra förslaget i 0025". De är förslag från en
AI-granskning. Ägaren beslutade 2026-12-18 att 67–69 byggs i den interna
prototypen före ditt svar (0029). 70 byggs inte. Ingen människa har
svarat på dem.

67. **Gemensam nyckel utan bestämd ordning** (följer upp 41 och 62).
    Kontrollkoden över hela koden ((P2) i 0028) stämmer bara om båda
    telefonerna har samma två koder. Kan en kontakt då sparas först när
    båda har skannat och koden stämmer, och nyckeln för det yttre låset
    räknas med en HKDF-SHA256 över båda hemligheterna, med en hash av
    båda koderna i `info` och en egen etikett per riktning? Finns det då
    några obundna hemligheter kvar att prova (fråga 46)?
68. **Brevlådorna ur mötets hemlighet, utan adresseringsnyckel** (följer
    upp 1, 51, 59 och 61). Om brevlådornas nyckel tas ur samma HKDF som
    det yttre låset, behövs då adresseringsnyckeln (X25519) alls för
    kontakter som har mötts? Utan den blir koden 96 byte, som
    `shaid:2` i dag (0029 lägger till 8 byte svarsmärke, fråga 71). Vad ska introducerade kontakter (0020) använda?
69. **Det yttre låset läggs när paketet skickas.** 0025 har version ‖
    brevlåde-ID som associerad data. Brevlåde-ID:t byts varje dygn, och
    ett paket krypteras i dag en gång och skickas om efter midnatt med
    ett nytt brevlåde-ID (`lib/crypto/src/olm_wire_format.dart`). Är det
    rätt att lägga det yttre låset vid varje sändning, med en ny nonce
    och samma Olm-paket inuti?
70. **Utfyllnad i det yttre lagret** (följer upp 3 och 4). Under det
    yttre låset syns ett första meddelande fortfarande på storleken. Bör
    utfyllnaden till fasta storlekar flyttas från Olm till det yttre
    lagret (`lib/crypto/src/padding.dart` finns redan), så att Olm-typen
    och kedjeindexets längd inte syns?

Nytt i 0029, inte ur AI-granskningen. Ingen har granskat det:

71. **Svarsmärket och mötets kod** (0029, "Mötets kod på telefonen").
    För att båda telefonerna ska räkna med samma två koder bär koden 8
    byte av en SHA-256 över den kod den svarar på, och telefonen håller
    reda på lediga och bundna koder i 10 respektive 30 minuter. Räcker 8
    byte, eftersom kontrollkoden och bekräftelsen fångar ett fel? Ser du
    ett flöde där två telefoner får olika nycklar utan att det märks,
    eller där en gammal kod kan spelas upp till skada?
72. **Bekräftelsen** (0029). En telefon slutar skicka med det den hade
    förut först när ett paket från kontakten har gått att öppna med den
    nya mötesnyckeln, och tar emot med det gamla tills den har sett att
    den andra har bytt, och 48 timmar till. Är det fönstret godtagbart
    mot "ingen nedgradering" (0025 del 1, K1), också när det kan stå
    öppet länge, och är det rätt att en server som slänger paket kan
    hålla kvar två kontakter på det gamla låset?
73. **Kontrollkoden över hela koden utan commitment** (följer upp 50, 57
    och 58). 0029 bygger (P2) före commitment. Då räcker ungefär 2^33
    vanliga hashar för en mellanhand vid NFC. Ska NFC vid mötet vara
    avstängt tills commitment finns, eller ska kontrollkoden vid NFC
    räknas på något annat sätt under tiden?

## Från 0030, kontroll i bakgrunden (ägarens ja 2026-12-23, steg ett byggt i F37)

Appen frågar servern med ett eget intervall om det finns något nytt,
också när den är stängd, och visar bara notisen "Nytt meddelande". Inget
tas emot eller dekrypteras i bakgrunden
([0030](../decisions/0030-hamtning-i-bakgrunden.md)).

74. **Kontroller dygnet runt.** Är det godtagbart att servern, för den
    som slår på läget, ser samma IP-adress fråga efter samma brevlådor
    varje runda, också när appen är stängd, och därmed kan koppla ihop
    dem och följa telefonen från dag till dag (krav 4 i 0004 §3)? Det
    gäller också kontakterna, som inte har valt läget. Är det bättre
    eller sämre än push i 0024, där servern fick listan direkt?
75. **Brevlådor utanför valvet.** Brevlåde-ID för några dygn framåt,
    egna markörer, serveradressen och inställningen för Tor sparas i
    appens egen lagring, så att kontrollen fungerar med låst telefon.
    Är det godtagbart, och hur många dygn är rimligt?
76. **Jämna anrop.** Kontrollerna sprids slumpvis inom rundan. Behövs
    mer, till exempel ett slumpat intervall eller falska brevlådor, för
    att mönstret inte ska peka ut telefonen?
77. **Svaret kastas, och dess storlek syns.** Kontrollen får hela
    paketen i svaret och kastar dem. Den som ser nätet ser då på
    storleken när något nytt kom. Bör relayn i stället få ett anrop som
    bara svarar ja eller nej, med lika stort svar varje gång, eller ger
    det servern något nytt?
78. **VPN eller Tor.** Ska appen kräva, eller bara rekommendera, VPN
    eller Tor via Orbot för den som slår på läget?

## Från 0031, läskvitton (byggt 2026-12-23, ägarens beslut samma dag)

Ett läskvitto är ett vanligt Olm-meddelande som räknar upp ID:n på det
som den öppna chatten har visat
([0031](../decisions/0031-ringar-for-skickat-och-last.md)). Det skickas
bara för ett meddelande som bad om det (`"q":1` inuti krypteringen),
efter 2 till 20 sekunders slumpad väntan, och bara om båda har slagit på
läskvitton.

79. **Kvittot som trafik.** Servern ser ett litet paket i motsatt
    riktning en stund efter en hämtning. Räcker den slumpade väntan, eller
    behövs mer (längre väntan, eller att kvittot bara följer med nästa
    riktiga meddelande) för att servern inte ska kunna säga när en chatt
    läses? Och åt andra hållet: gör kvittona, som är svar, mönstret
    "många meddelanden i rad utan svar" (0004 §4) svagare, eller är det
    en önskedröm?
80. **Kvittot som orakel.** En kontakt kan få veta att ett meddelande har
    visats, men bara ett som syns i chatten, bara om mottagaren har valt
    läskvitton, och aldrig för paket som inte gick att läsa. Finns det
    ändå något en kontakt kan lära sig ur kvitton, eller ur att de
    uteblir, som den inte borde?
