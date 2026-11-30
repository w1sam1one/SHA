# 0016 – Long polling och samlad hämtning

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt b). Rättat
samma dag efter en oberoende granskning. Inget är byggt.

## Ägarens beslut (2026-11-30)

1. **(B4)**.
2. Ja: 5 s, 10 s och 30 s (byggda i F19) byts mot "Direkt (medan appen är
   öppen)" när long polling byggs, och egna värden blir minst 1 minut.
   Intervallen står i `CLAUDE.md`, "Målet", så den ändringen blir en PR som
   bara ägaren mergar.
3. F19 var redan byggt (se ovan).
4. Ja, standarden är kvar på 5 minuter.
5. Nej nu; frågan går till kryptoexperten.
6. Nej.
7. och 8. Underlaget hade inget rekommenderat svar. (B4) kräver båda, så de
   läses som ja: taken (väntan 25 s, 256 brevlådor, 2 000 väntande, 50 per
   adress, pausen 30 s), och att en hämtning som väntar ryms i "bara lämna
   och hämta". Ägaren kan säga emot i PR:en för F25b.
9. Ja, snabbläget står under "Före första utdelning".
10. **Ordning**, om kryptoexperten inte invänder.
11. Texterna i appen godkänner ägaren i varje PR när de byggs; PR:en listar
    dem.

Byggs i ordningen F25a (markören) först, sedan resten enligt färdplanen.

## Ägarens beställning (2026-11-30)

> Long polling, och att hämta alla brevlådor i ett anrop. Det är så vi
> klarar 5 s och snabbare utan större server. Underlaget ska visa vad
> servern lär sig när brevlådorna hämtas tillsammans, hur det påverkar Tor,
> och vad som händer med gränsen per IP när flera VPN-användare delar samma
> IP.

Andra uppgifter från ägaren samma dag: intervallen blir 5 s, 10 s, 30 s,
1, 5, 15 och 60 minuter och ett eget värde (minst 5 s). Med 3 brevlådor per
kontakt och 120 anrop per minut och IP-adress räcker det till ungefär 3
kontakter vid 5 s, 6 vid 10 s, 20 vid 30 s och 40 vid 1 minut.

## Varför ett beslut behövs

- **Relayns protokoll ändras.** 0002 säger "bara lämna och hämta". En
  hämtning som väntar, och som tar flera brevlådor på en gång, är fortfarande
  en hämtning, men det är ägarens sak att säga att den ryms i beslutet.
- **Hur appen hämtar ändras.** 0004 §9 (b) och ägarens beslut 2026-11-29 om
  öppningsrundan bygger på att varje brevlåda hämtas för sig.
- **Servern får veta mer.** Brevlådor som hämtas i samma anrop hör ihop,
  oavsett IP-adress. Det rör den öppna frågan (a) i 0002 och krav 4 i 0004
  §3. Det gäller också kontakterna, som inte själva har valt läget.
- **Det krockar med arbete som redan pågår** (se nästa avsnitt).

## Pågående arbete som det här krockar med

- **F19 – Hämtintervall** i färdplanen (fas 2b, från PR #87, mergad
  2026-11-30): 5 s, 10 s, 30 s, 1, 5, 15 och 60 minuter och ett eget värde,
  **med dagens sätt att hämta** och en varning när intervallet är för tätt
  för antalet kontakter. F19 väntar på G16.
- **PR #89 (grind G16, öppen):** föreslår 5 s, 10 s och 30 s i `CLAUDE.md`,
  "Målet", som ägarens beslut 2026-11-30. Bara ägaren mergar den.
- **Vad det betyder för det här underlaget:**
  - Alternativ (B1) nedan är F19 som det står. Det fungerar för ett fåtal
    kontakter, men med 5 s hämtas varje meddelande om tiotusentals gånger
    (se "Räknat").
  - Fråga 2 nedan föreslår att 5, 10 och 30 s ersätts av ett val, "Direkt".
    Det ändrar ägarens beslut i #89 och F19. Säger ägaren ja ska #89 ändras
    före merge.
  - **F19 bör vänta på beslutet om det här underlaget**, eller byggas som
    det står (dagens hämtning med varningen) och sedan byggas om.

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Tre brevlådor per kontakt: kontrollerat, stämmer.**
  `MessagingService.inboxMailboxes` ger dagens, gårdagens och förrgårdagens
  brevlåda, `[today, today - 1, today - 2]`
  (`lib/features/chat/messaging_service.dart:103-110`). Dagen är
  UTC-dygnet (`WireFormat.epochOf`, `lib/crypto/src/wire_format.dart:45-46`).
  Transporten hämtar alla tre för varje kontakt
  (`lib/features/transport/transport.dart:462`).
- **Gränsen per IP:** 120 anrop per minut och klient (`relay/limits.go:47-48`),
  räknat per IPv4-adress och per IPv6-/64 (`clientKey`,
  `relay/ratelimit.go:31-47`), i fasta fönster på en minut (`allow`,
  `relay/ratelimit.go:49-65`). Den gäller både `POST` och `GET`
  (`relay/relay.go:79`, `:131`). Över gränsen: `429` med `Retry-After`
  (`relay/relay.go:178-191`).
- **Appen håller sig under 100 anrop per minut** (`perMinute = 100`,
  `lib/features/transport/fetch_plan.dart:21-42`). Ryms inte alla brevlådor
  i intervallet blir rundan längre. **Ordningen är slumpad**
  (`fetch_plan.dart:27`).
- **Varje hämtning är ett eget anrop med en ny anslutning**, utan
  återanvändning (`lib/features/transport/relay_client.dart:121-136`), och
  ger upp efter 30 sekunder (`:55`).
- **Hämtning raderar inget.** `GET` lämnar ut alla paket i brevlådan, varje
  gång, tills de går ut efter 48 timmar (`relay/relay.go:120-163`,
  `relay/store.go:99-118`, `relay/limits.go:41`). Appen känner igen
  dubbletterna först efter nedladdningen (`transport.dart:359-383`).
- **Öppningsrundan** hämtar alla brevlådor inom 5 sekunder när appen öppnas
  (`transport.dart:170`), sedan följer rundorna intervallet.
- **Intervallet sparas i hela minuter** (`'interval'` i
  `lib/features/transport/transport_settings.dart:117`, läses på
  `:125-138`). 5 sekunder går inte att spara i dag. Standard är 5 minuter
  (`:85`).
- **Relayns tidsgränser:** läsning 30 s, skrivning 2 min, inaktiv anslutning
  60 s (`relay/limits.go:53-55`). Vid avstängning väntar relayn högst 10 s
  (`relay/limits.go:51`). **Antalet samtidiga anslutningar har inget tak**
  (`relay/README.md:100-102`).
- **Servern i drift** är tänkt som en VPS med 1 GB: `-max-total-mib 192`,
  `GOMEMLIMIT=400MiB`, `MemoryHigh=500M` och `MemoryMax=600M`
  (`relay/DRIFT.md:96-131`). Inget av det är mätt.
- **Vad användarna har fått veta:** "Brevlådor som hämtas från samma
  IP-adress vid ungefär samma tid kan kopplas ihop."
  (`docs/integritetspolicy.md:35-36`, engelska `:77-78`; samma i
  `docs/butikstexter.md:64` och `:99`). Butikstexterna nämner intervallen
  (`docs/butikstexter.md:61` och `:96`).
- **Vad servern redan kan koppla ihop i dag**, utan IP-adressen. PR #90
  (öppen) skriver in båda i hotmodellen, `fragor.md` (fråga 4) och README:
  - **Typ 0** (alla meddelanden före det första svaret) bär avsändarens
    Olm-identitetsnyckel, basnyckeln och engångsnyckeln i klartext
    (vodozemac 0.11.2, `src/olm/messages/pre_key.rs:111-127`).
  - **Typ 1** bär ratchet-nyckeln och kedjeindex i klartext
    (`src/olm/messages/message.rs:253-261`). Samma ratchet-nyckel används
    tills avsändaren har läst ett svar. Servern kan alltså redan i dag koppla
    ihop en konversations brevlådor mellan dygn och mellan IP-adresser, så
    länge den ena skriver utan att ha läst något svar.

### Räknat: ägarens siffror

Med 3 brevlådor per kontakt och en hämtning per brevlåda och intervall:

| Intervall | Anrop per minut och kontakt | Kontakter vid 120/min (relayn) | Kontakter vid 100/min (appens egen gräns) |
| --- | --- | --- | --- |
| 5 s | 36 | 3 | 2 |
| 10 s | 18 | 6 | 5 |
| 30 s | 6 | 20 | 16 |
| 1 min | 3 | 40 | 33 |

Ägarens siffror stämmer mot relayns gräns. Appen stannar själv vid 100, och
varje skickat paket och öppningsrundan räknas också, så i praktiken blir det
färre. Med fler kontakter blir rundan längre än intervallet, och "5 s"
gäller då inte.

### Räknat: data som hämtas om

Varje hämtning lämnar ut allt som ligger i brevlådan, i 48 timmar:

| | Var 5:e sekund | Varje minut | Var 5:e minut |
| --- | --- | --- | --- |
| Hämtningar av en brevlåda på 48 h | 34 560 | 2 880 | 576 |
| Ett kort textmeddelande (322 byte + 4) | cirka 11 MB | cirka 0,9 MB | cirka 0,19 MB |
| En bild på 20 bitar (0017, 1,31 MB) | cirka 45 GB | cirka 3,8 GB | cirka 0,76 GB |

Slutsats: **5 sekunder kostar mycket data utan en markör**, även för text,
och bilder (0017) går inte utan den med något intervall.

### Ej verifierat

- Minne per öppen anslutning i Go och nginx: uppskattningarna nedan är
  **inte mätta**.
- nginx standardvärden: `proxy_read_timeout` 60 s och `worker_connections`
  768 i Debians `nginx.conf`, båda från minnet. nginx.org och
  Debian-paketet gick inte att läsa från molnmiljön 2026-11-30.
- Hur länge mobiloperatörer håller en tyst anslutning öppen. Kan vara
  kortare än 25 s hos vissa (**ej mätt**).
- Hur fort ett meddelande kommer fram i snabbläget (**ej mätt**).
- Batteriet.

## Så skulle det fungera

### Relayn

1. **En markör per paket.** Varje paket får vid ankomsten ett nummer: tiden
   sedan relayn startade, i mikrosekunder, och alltid större än förra
   paketets i hela servern. Relayn har också ett slumpat
   **instansnummer** (8 byte) som byts vid varje start.
   - `GET /v1/mailbox/{id}?after=<markör>` lämnar bara ut paket efter
     markören, och svaret har två nya huvuden med den nya markören och
     instansnumret. Utan `after` är svaret som i dag.
   - Byts instansnumret börjar appen om från noll. Paketen försvann ändå
     vid omstarten (0008 (f)).
   - Markören är en tid, inte ett löpnummer, så den visar inte hur mycket
     trafik servern har.
2. **Samlad hämtning med väntan:** `POST /v2/fetch`.
   - Kroppen: version (1 byte), väntetid i sekunder (1 byte, 0–25), antal
     (2 byte, högst 256), och för varje brevlåda brevlåde-ID (16 byte) och
     markör (8 byte). Brevlåde-ID:na står i kroppen, inte i adressen.
   - Finns det paket efter markören i någon av brevlådorna svarar relayn
     direkt. Annars väntar den tills ett paket kommer till någon av dem,
     eller tills väntetiden har gått.
   - Svaret: instansnumret (8 byte), en flagga (1 byte) som säger om relayn
     väntade som begärt, och för varje brevlåda med nya paket: ID (16), ny
     markör (8), antal (2) och paketen som i dag (4 byte längd och paketet).
     En okänd och en tom brevlåda ger samma svar: ingenting.
   - Högst 8 MiB per svar. Finns det mer stannar relayn vid en paketgräns,
     och appen frågar igen direkt.
3. **Gränsen per IP:** ett anrop räknas en gång, när det kommer.
4. **Tak för väntande anrop:** högst 2 000 totalt (ny flagga, till exempel
   `-max-waiting`) och högst 50 per klient (IPv4-adress eller IPv6-/64).
   Över taket svarar relayn direkt, utan att vänta och utan `429`, och
   flaggan säger att den inte väntade. Då stängs inte användare bakom en
   delad adress ute.
5. **Avstängning** väcker alla väntande anrop, eftersom väntan (25 s) är
   längre än avstängningens 10 s.
6. **nginx:** ett block för `/v2/fetch`, `proxy_read_timeout` längre än
   väntan, och fler `worker_connections` (`relay/README.md`,
   `relay/DRIFT.md`).
7. **Fortfarande bara lämna och hämta.** Relayn kontaktar aldrig appen. Den
   svarar bara senare. Inga konton, ingen push, ingen FCM.

### Appen

- **Snabbläget** (5 s, 10 s, 30 s och egna värden under 60 s): ett anrop i
  taget med alla brevlådor och väntan 25 s.
  - Ett nytt anrop görs direkt efter ett svar med paket, eller efter en
    väntan som gick ut.
  - Säger flaggan att relayn inte väntade, och svaret var tomt, pausar appen
    i 30 sekunder före nästa anrop. Annars blir det en tät slinga mot
    relayn som slutar i `429`.
- **Längre intervall** (1, 5, 15, 60 minuter och egna värden från 60 s):
  som i dag, varje brevlåda för sig vid en slumpad tid i slumpad ordning
  (0004 §9 (b)), men med markören, så att inget hämtas två gånger.
- **Bara när appen är öppen**, som i dag. `pause()` avbryter anropet som
  väntar.
- **Ordningen paketen behandlas i:**
  - I snabbläget kommer alla brevlådor i samma svar, och appen behandlar
    dem äldst först: förrgårdagens, gårdagens, dagens.
  - Med de längre intervallen hämtas brevlådorna i slumpad ordning
    (`fetch_plan.dart:27`), och den nyare kan behandlas före den äldre.
    Det enda skyddet då är Olms marginal på 40 sparade nycklar (0017). Ett
    alternativ är att ändra 0004 §9 (b): tiderna slumpas som i dag, men
    varje kontakts tre brevlådor får sina tider i ordningen äldst först.
    Det gör ordningen mindre slumpad, och är ägarens och kryptoexpertens
    sak (fråga 10 nedan).
- **Markörerna sparas** med paketens hashar i samma skrivning (0004 §6,
  steg 3). Hasharna finns kvar som skydd mot dubbletter.
- **Intervallet sparas i sekunder** under en ny nyckel. Gamla värden i
  minuter läses som förut.

## Vad servern lär sig när brevlådorna hämtas tillsammans

### I dag

- **Genom IP-adress och tid** (0004 §9 (b) och öppningsrundan): vid varje
  öppning kommer alla brevlådor från samma IP-adress inom 5 sekunder. Ägaren
  godtog det 2026-11-29. Bakom en delad adress (VPN, operatörens NAT, Tor)
  är kopplingen osäker.
- **Genom det Olm lämnar i klartext** (se "Fakta", PR #90), oberoende av
  IP-adress:
  - samma ratchet-nyckel i typ 1 binder ihop **en konversations**
    brevlådor mellan dygn, tills ett svar har lästs;
  - identitetsnyckeln i typ 0 visar samma avsändare i de första
    meddelandena till olika kontakter.

### Det nya med samlad hämtning

1. **Säker gruppering av alla dina konversationer.** Brevlådorna i ett
   anrop hör till samma app. Servern vet hur många kontakter du har
   (antalet brevlådor delat med 3), och att de alla skriver till samma
   person, utan att gissa och oavsett IP-adress. I dag binder Olm bara ihop
   brevlådor inom en konversation.
2. **Från dag till dag, för alla konversationer.** Listan har dagens,
   gårdagens och förrgårdagens brevlådor, och nästa dag är två tredjedelar
   desamma. Servern kan följa dig och varje kontakts brevlådor från dag till
   dag, även när ett svar har lästs och ratchet-nyckeln har bytts. Krav 4 i
   0004 §3 ("ID:n kan inte kopplas ihop mellan dagar") gäller då inte alls
   mot servern i snabbläget. I dag är det redan försvagat av
   ratchet-nyckeln.
3. **Vem som pratar med vem.** När någon lämnar ett paket i brevlåda X, och
   ditt anrop innehåller X, vet servern att du tar emot det den personen
   skickar. Det håller även när din IP-adress byts: ny VPN-server, ny
   Tor-krets, från mobilnät till wifi.
4. **Det gäller också dina kontakter.** Deras brevlådor till dig grupperas
   och följs, fast det är du som har valt snabbläget.
5. **När appen är öppen.** Ett anrop är öppet hela tiden, i stället för
   utspridda anrop.

### Vad som skulle kunna minska det

- **Fyll ut listan med slumpade brevlåde-ID:n** till ett fast antal, till
  exempel jämna 30. Det döljer det exakta antalet kontakter, men inte
  kopplingarna, och servern kan med tiden se att vissa ID:n aldrig får
  paket. Kostar lite.
- **Bara dagens brevlådor i det väntande anropet**, och de äldre för sig vid
  slumpade tider. Mindre koppling mellan dagar i ett och samma anrop, men
  IP-adress, tid och ratchet-nyckel kopplar ändå. Ett paket som en
  avsändare med annan klocka lämnar i gårdagens brevlåda kommer då fram
  senare.
- **Ett anrop per kontakt.** Ingen gruppering mellan kontakter, men lika
  många anrop som kontakter, och de kopplas ändå genom IP-adressen.

## Hur det påverkar Tor

- Med Tor (0019) ser servern en adress i Tor-nätet, inte din.
- Men med samlad hämtning **kopplar listan ihop brevlådorna, inte
  IP-adressen**. Att byta krets eller utgång hjälper då inte mot
  grupperingen eller mot kopplingen från dag till dag.
- Allt går genom en krets åt gången. Att hålla isär kretsarna per brevlåda
  (0019, "Isolering") hjälper bara med de längre intervallen, där varje
  brevlåda hämtas för sig, och inte mot det Olm lämnar i klartext.
- Många Tor-användare delar få utgångsadresser. Se nästa avsnitt.

## Gränsen per IP när många delar samma adress

- **Dagens sätt att hämta, med 5 s och 3 kontakter:** en användare gör
  cirka 100 anrop i minuten (appens tak). Två SHA-användare bakom samma
  VPN-adress får `429`, och båda får vänta enligt `Retry-After` (högst en
  timme, `relay_client.dart:72-73`). Med dagens standard, 5 minuter, och 10
  kontakter gör en användare cirka 6 anrop i minuten, så ett tjugotal ryms
  bakom samma adress.
- **Med väntande anrop:** cirka 2,4 anrop i minuten per användare när inget
  händer (60 / 25), plus ett för varje gång ett paket väcker anropet och ett
  för varje skickat paket. Det räcker till ungefär 50 användare som inte
  skriver, bakom samma adress, innan gränsen på 120 nås.
- **Tor:** utgångsadresserna delas av många, så det gäller ännu mer. Och en
  angripare som använder Tor kan byta utgång och slippa gränsen. Bakom Tor
  skyddar gränsen per IP sämre åt båda håll (0019).
- **Taket på 50 väntande anrop per adress** drabbar delade adresser först.
  Därför svarar relayn direkt över taket, i stället för `429`, och appen
  pausar enligt flaggan.

## Resurser på en liten VPS

Uppskattat, **inte mätt**. En användare med ett väntande anrop kostar:

| | Uppskattning |
| --- | --- |
| Relayn (Go) | 20–40 KiB: en goroutine, två buffertar på 4 KiB, anropet och registreringen av upp till 256 brevlåde-ID:n |
| nginx | 30–100 KiB: TLS-anslutningen till telefonen, anslutningen till relayn och buffertar |
| Fildeskriptorer | 2 i nginx, 1 i relayn |
| TLS-handskakningar | cirka 2,4 per minut, mot cirka 100 per minut med dagens sätt att hämta, 5 s och 3 kontakter |

- **1 000 användare samtidigt:** cirka 40 MB i relayn, cirka 100 MB i nginx
  och 3 000 fildeskriptorer. Det bör rymmas på 1 GB tillsammans med 192 MiB
  paket, men det måste mätas.
- **nginx tar slut först:** med 768 anslutningar per arbetsprocess (ej
  verifierat) och två per användare räcker det till cirka 380 användare per
  process. `worker_connections` och `worker_rlimit_nofile` höjs i
  `relay/DRIFT.md`.
- **Mätning:** ett Go-test som öppnar 2 000 väntande anrop mot relayn och
  läser `runtime.MemStats`, och ett belastningsprov med nginx före G2.
  Lasttestet i F22 kan ta med det.

## Alternativ

- **(B1) Som i dag, med de nya intervallen och varningen** (F19 som det står
  i färdplanen). Fungerar för 2–3 kontakter vid 5 s, men allt hämtas om:
  cirka 11 MB per textmeddelande på 48 timmar vid 5 s, och bilder går inte.
- **(B2) Bara markören**, varje brevlåda för sig. Inget hämtas om, men 5 s
  räcker fortfarande bara till 2–3 kontakter.
- **(B3) Markören och samlad hämtning utan väntan:** ett anrop per
  intervall. 12 anrop i minuten vid 5 s, cirka 10 användare per adress.
  Servern lär sig grupperingen.
- **(B4) Markören, samlad hämtning med väntan i snabbläget, och varje
  brevlåda för sig från 1 minut.** Snabbt för den som vill, och samma
  koppling som i dag för den som väljer ett längre intervall.
- **(B5) Som (B4), men samlad hämtning för alla intervall.** Mindre kod.
  Servern lär sig grupperingen för alla.

## Rekommendation

**(B4).** Standarden förblir 5 minuter, med varje brevlåda för sig.
**Markören byggs först**, eftersom bilden i 0015 och bitarna i 0017
behöver den, och den hjälper också (B1).

Snabbläget är ett val som användaren gör åt sig själv, men det avslöjar
också grupperingen av kontakternas brevlådor. Texten i appen säger det.
Eftersom snabbläget släpper krav 4 i 0004 §3 mot servern föreslås det stå
under "Före första utdelning" i färdplanen, som en punkt för
kryptoexperten.

Med väntande anrop beter sig 5 s, 10 s och 30 s likadant: appen hämtar så
fort servern har något. Att visa tre val som gör samma sak vore missvisande.
Förslaget är därför ett val, "Direkt (medan appen är öppen)", i stället för
de tre, och att egna värden är minst 1 minut. Det ändrar ägarens lista i
#89 och F19, och står som fråga 2 nedan.

## Nya beroenden

**Inga.** Relayn använder bara Gos standardbibliotek, och appen `dart:io`
som i dag. Inget bibliotek för WebSocket eller server-sent events behövs.
Kostnad: uppskattat 300–400 rader Go med tester, och 300 rader Dart.

## Vad kryptoexperten behöver granska

**Ingen kryptografi ändras.** Bygget behöver inte vänta på granskningen.
Men det här ändrar vad servern lär sig, och hör till hotmodellen. Frågor
till `docs/granskning/fragor.md` (G6):

1. I dag binder ratchet-nyckeln (typ 1) och identitetsnyckeln (typ 0) redan
   ihop delar av trafiken (#90). Med samlad hämtning grupperar servern
   dessutom **alla** en användares konversationer och följer dem från dag
   till dag, även efter ett svar. Är det godtagbart i ett läge som
   användaren väljer, när det också gäller kontakterna?
2. Är det värt att fylla ut listan med slumpade brevlåde-ID:n?
3. Ska gårdagens och förrgårdagens brevlådor hållas utanför det väntande
   anropet?
4. Med de längre intervallen: ska varje kontakts tre brevlådor hämtas i
   ordningen äldst först (en ändring i 0004 §9 (b)), så att bitar i 0017
   inte hamnar utanför Olms 40 sparade nycklar?

## Vad servern ser och lär sig

Se avsnitten ovan. Kort: i snabbläget vet servern vilka brevlådor som hör
till samma app, hur många kontakter du har, och kan följa alla dina
konversationer från dag till dag oberoende av IP-adress. Med de längre
intervallen är det som i dag. Markören visar bara när du senast hämtade,
vilket servern redan vet.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting.
- **Integritetspolicyn:** meningen om IP-adress och tid
  (`docs/integritetspolicy.md:35-36`, engelska `:77-78`) får ett tillägg om
  snabbläget: att brevlådorna då hämtas i samma anrop, och att servern ser
  att de hör ihop även när IP-adressen ändras.
- **Butikstexterna:** samma mening (`docs/butikstexter.md:64`, `:99`) och
  intervallen (`:61`, `:96`).
- **README:** meningen om vad servern ser (`README.md:110-112`) skrivs redan
  om i #90. Snabbläget läggs till där.
- **Data safety:** ingen ny sorts data. Raden om brevlåde-ID får samma
  tillägg som policyn.
- **"Teknisk information"** (`lib/ui/technical_info_sheet.dart:115-118`) och
  inställningarnas text (`lib/features/settings/server_settings_page.dart:134-135`)
  skrivs om.
- **`CLAUDE.md`, "Målet", och 0002:** intervallen. PR #89 (G16) finns redan
  för `CLAUDE.md`; bara ägaren mergar den.

## Texter i appen (förslag, ägaren godkänner)

- **Valen:** "Direkt (medan appen är öppen)", "Varje minut", "Var 5:e
  minut", "Var 15:e minut", "Varje timme", "Eget värde". Med ägarens lista i
  stället: "Var 5:e sekund", "Var 10:e sekund", "Var 30:e sekund" före
  "Varje minut".
- **Under det snabba valet:** "Appen håller en fråga öppen hos servern och
  hämtar alla dina brevlådor i samma fråga. Nya meddelanden hämtas så fort
  servern har dem, medan appen är öppen. Servern ser då att brevlådorna hör
  ihop, även om din IP-adress ändras, och det gäller också dina kontakters
  brevlådor till dig."
- **Under de andra:** "Varje brevlåda hämtas för sig, vid en slumpad tid."
- **Som i dag:** "Appen hämtar bara när den är öppen … Inga notiser."

## Så testas det

- **Relayn:**
  - markören växer alltid; `after` ger bara nyare paket; ett nytt
    instansnummer efter omstart;
  - en okänd och en tom brevlåda ger samma svar i `/v2/fetch`;
  - ett väntande anrop svarar inom millisekunder när ett paket lämnas i en
    av dess brevlådor, och tomt när tiden har gått;
  - taken: 256 ID:n, 2 000 väntande, 50 per adress (svar utan väntan över
    taket, med flaggan);
  - ett anrop räknas en gång mot gränsen per IP;
  - avstängningen väcker de väntande;
  - svaret delas vid 8 MiB och appen får resten i nästa anrop;
  - inga brevlåde-ID:n eller adresser i loggen (`logging_test.go`);
  - minnet för 2 000 väntande anrop mäts och skrivs i `relay/README.md`.
  - Mutation: en markör som är en för låg (paketet lämnas ut två gånger)
    får ett test att falla.
- **Appen:**
  - intervallet sparas i sekunder, och gamla värden i minuter läses rätt;
  - snabbläget har ett anrop åt gången, och `pause()` avbryter det;
  - ett tomt svar med flaggan "väntade inte" ger en paus, inte ett nytt
    anrop direkt. Mutation: utan pausen får testet att falla;
  - i snabbläget behandlas äldsta brevlådan först;
  - markörerna sparas i samma skrivning som hasharna, och ett nytt
    instansnummer börjar om från noll;
  - de längre intervallen hämtar som i dag, med markör.
- **Hela kedjan i CI** (som P7): två appinstanser i snabbläget mot en
  riktig relay. Ett meddelande kommer fram inom 2 sekunder.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren nedan fortsätter från
F24, i ägarens ordning a–g, och förs in i färdplanen när underlaget är
beslutat.

- **F25a – Markören**, i relayn och appen. Före bilden i 0015 (F24b).
- **F25b – Samlad hämtning med väntan** i relayn, med nginx-exemplet och
  `relay/DRIFT.md`.
- **F25c – Snabbläget och de nya intervallen** i appen, med texter,
  integritetspolicyn, butikstexterna och README. Ersätter F19, eller bygger
  om den om F19 redan är byggd.
- **G16 (#89):** finns redan för `CLAUDE.md`. 0002 behöver samma ändring.
- **"Före första utdelning":** snabbläget och krav 4 i 0004 §3.
- Hotmodellen: redan i #90.

## Ägaren beslutar

1. Vilket alternativ: **(B1)**, **(B2)**, **(B3)**, **(B4)** eller
   **(B5)**? Rekommenderas: (B4).
2. Ska 5 s, 10 s och 30 s, som beter sig likadant med väntande anrop,
   ersättas av ett val "Direkt (medan appen är öppen)", med egna värden från
   1 minut? Ja eller nej. Rekommenderas: ja. Det ändrar #89 och F19.
3. Ska F19 vänta på beslutet om det här underlaget? Ja, eller nej (byggs
   som det står, med dagens hämtning och varningen). Rekommenderas: ja.
4. Ska standarden vara kvar på 5 minuter? Ja eller nej. Rekommenderas: ja.
5. Ska listan fyllas ut med slumpade brevlåde-ID:n? Ja eller nej.
   Rekommenderas: nej nu, frågan går till kryptoexperten.
6. Ska gårdagens och förrgårdagens brevlådor hämtas utanför det väntande
   anropet? Ja eller nej. Rekommenderas: nej.
7. Godkänns taken: väntan 25 s, 256 brevlådor per anrop, 2 000 väntande
   anrop och 50 per adress, och pausen på 30 s? Ja eller nej.
8. Ryms en hämtning som väntar i "bara lämna och hämta" (0002)? Ja eller
   nej.
9. Ska snabbläget stå under "Före första utdelning", som en punkt för
   kryptoexperten? Ja eller nej. Rekommenderas: ja.
10. Med de längre intervallen: ska varje kontakts tre brevlådor hämtas äldst
    först (ändring i 0004 §9 (b)), eller räcker Olms marginal? Svar:
    **ordning** eller **marginal**. Rekommenderas: ordning, om
    kryptoexperten inte invänder.
11. Godkänns texterna i appen ovan? Ja eller nej.
