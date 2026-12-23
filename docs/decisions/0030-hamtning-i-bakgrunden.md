# 0030 – Hämtning i bakgrunden med eget intervall (G27)

Status: **Beslutat av ägaren 2026-12-23: ja, med alla
rekommendationer** (se "Ägarens beslut" nedan). Steg ett, (M1), är byggt
samma dag i F37, märkt `OGRANSKAT (0030)` och inte provat på telefon.
Skrivet 2026-12-23, efter ägarens beställning samma dag. Följer på
[0023](0023-notiser.md) och [0024](0024-notiser-utan-google.md).
Förslaget ändrar inget i `lib/crypto/`. Push genom ntfy (F35) tas bort
enligt ägarens beslut samma dag, i en egen PR (se "Push tas bort").

**Kort:** det går att låta telefonen själv fråga servern med ett intervall
som användaren väljer, och visa en notis när något nytt har kommit. För
att det ska fungera med låst telefon får bakgrunden bara **kolla**, inte
ta emot: den frågar om det finns något nytt och visar "Nytt meddelande".
Meddelandet hämtas och dekrypteras som vanligt när appen öppnas. Servern
får då ingen lista över telefonens brevlådor, som den fick med push. Men
den ser telefonens IP-adress vid varje fråga, dygnet runt, och kan utan
Tor räkna ut vilka brevlådor som hör ihop och följa telefonen från dag
till dag. Android bestämmer delvis över intervallet: under 15 minuter
krävs en notis som syns hela tiden.

## Ägarens beslut (2026-12-23)

Projektets samordnare (en annan Claude) frågade ägaren i projektet kl.
07:01 UTC, med länk till det här underlaget: "Vill du köra på det här?
Ett ja godkänner alla nio punkterna sist i underlaget, även
behörigheterna och texterna i appen." Kl. 08:40 och 08:56 UTC gick
samordnaren igenom rekommendationerna igen och frågade: "Om det stämmer
med vad du vill ha, ska jag börja bygga?" Ägaren svarade i projektet kl.
08:56 UTC:

> Ja

Svaren på frågorna under "Ägaren beslutar" blir då, med
rekommendationerna:

1. **Ja.** Läget finns, som "kolla, inte hämta", avstängt från början.
2. **(M1) först**, med minst 15 minuter. (M2), 1 till 14 minuter med fast
   notis, är steg två, när (M1) är provat på telefon.
3. **Ja**, brevlådor för de närmaste dygnen, egna markörer,
   serveradressen och inställningen för Tor sparas utanför valvet.
   **3 dygn** framåt.
4. **Ja.** Krav 4 i 0004 §3 släpps mot servern för den som slår på
   läget. Det står under "Före första utdelning" tills kryptoexperten
   har svarat på frågorna 74–78.
5. **(K1)** Dart i bakgrunden.
6. **Ja** till behörigheterna, också `RECEIVE_BOOT_COMPLETED`.
7. **Ja** till meningen i "Målet". Den är inskriven i `CLAUDE.md` i
   samma PR som bygget, ordagrant som förslaget nedan.
8. **Ja** till texterna i appen.
9. **Nu**, för ägarens egna telefoner, märkt `OGRANSKAT (0030)`.

### Så blev det byggt (F37, steg ett)

Det mesta är som förslaget. Det här är preciserat eller annorlunda:

- **(K1) är byggt utan provet på telefon.** Underlaget sa "om ett prov
  visar att det går". Molnmiljön kan inte bygga för Android, så provet
  är ägarens, på telefonerna (`docs/testprotokoll.md`, 5e). Kotlin-delen
  kompileras i CI. Håller det inte på telefon stannar Claude och frågar
  om (K2).
- **Markörerna går åt ett håll.** Appen kopierar sina egna markörer ut
  till bakgrunden varje gång den skriver om listan (när den öppnas, när
  den har tagit emot något, och när kontakter eller inställningar
  ändras). Då ger det appen redan har tagit emot ingen notis. Inget
  kommer tillbaka från bakgrunden: appens kanal till telefonen har inget
  anrop som läser listan (`test/security/background_test.dart`).
- **Öppnas appen utan att hinna hämta** (utan nät, eller bara en kort
  stund) skrivs bakgrundens markör över med appens äldre, och ett paket
  som redan har gett en notis ger en till vid nästa kontroll.
  Meddelandet är fortfarande oläst då. Efter en omstart av relayn kan
  det också komma en notis utan något nytt.
- **"Öppna SHA för att fortsätta få notiser" visas en gång**, det första
  dygn som ingen sparad brevlåda gäller för, alltså det fjärde dygnet
  utan att appen har öppnats. Äldre brevlådor frågas fortfarande tills
  de har gått ut. Den som inte har några kontakter får ingen sådan
  notis.
- **Ändringar skrivs direkt.** En blockerad eller borttagen kontakt, en
  annan server eller ett ändrat Tor-val skrivs till listan genast. Går
  det inte stängs läget av. När identiteten återställs stängs läget av
  och listan raderas.
- **Försvinner jobbet** (Android tar bort det när appen tvångsstoppas)
  läggs det tillbaka nästa gång appen öppnas.
- **`ACCESS_NETWORK_STATE` behövs** för jobbets villkor "något nät"
  (från minnet, inte läst i dag; underlaget sa "troligen"). Appens
  manifest tog förut bort den behörigheten, som media3 lägger till. Nu
  har appen den.
- **Ingen mottagare för omstart.** `RECEIVE_BOOT_COMPLETED` behövs bara
  för att Android ska behålla jobbet över en omstart.
- **Jobbet är inte exporterat** och skyddas av `BIND_JOB_SERVICE`. Att
  Androids schemaläggare ändå når det är från minnet och provas på
  telefon.
- **Ingen kontroll medan SHA syns på skärmen.** Då hämtar appen själv.
- **Högst 100 anrop i minuten och högst 7 minuter per kontroll.** Med
  fler brevlådor än så hinner en kontroll inte alla. Ordningen är
  slumpad varje gång, så resten kommer med nästa gång.
- **Eget värde är 15 minuter till ett dygn.**
- **Notisens språk** sparas också utanför valvet, som i F35.
- **Vid `429`** från servern avbryts kontrollen. Andra fel hoppar över
  den brevlådan.

Inget av detta är provat på telefon. Allt under "Ej verifierat" gäller
fortfarande.

Resten av underlaget står kvar som det skrevs före beslutet. Där det
står "förslag" eller "ägaren beslutar" beskriver texten läget då.

## Ägarens beställning (2026-12-23)

Ägaren skrev i projektet 2026-12-23, kl. 06:46 UTC:

> Ta reda på [...] om det går att ha en extra inställning, där användaren
> kan tillåta att appen kör i bakgrunden för att hämta meddelanden o
> därmed får notiser utan att snåla på säkerheten. Vilket innebär att i x
> intervaller hämtar mobilen nya medelande o skapar notiser när nya dycker
> upp. Men x bestämmer användaren

Kl. 06:47 UTC:

> På så sätt så behöver inte servern veta vem som e vem och vi kan få
> notiser att funka om man vill

Och kl. 06:53 UTC, på frågan om regeln "bara när appen är öppen" ska
ändras:

> Appen ska ha två läge antingen hämtas det när den är öppen bara, eller
> så kör appen i bakgrunden osv...

Och kl. 06:57 UTC:

> Vi tar bort ntfy iden nu.

Push (F35, 0024) tas alltså bort. Kvar blir två lägen: bara när appen är
öppen, eller också i bakgrunden.

## Varför ett beslut behövs

- **"Målet" i `CLAUDE.md` säger** "Appen hämtar själv, bara när den är
  öppen". 0002 och 0004 §9 säger samma sak. I 0024 svarade ägaren ja på
  "ingen hämtning i bakgrunden" (punkt 5).
- **Samma idé har funnits två gånger utan att väljas:** (C) i 0023, där
  ägaren valde att vänta, och (N3) och (N4) i 0024, som inte
  rekommenderades. Skälet var mest att valvet inte går att använda medan
  telefonen är låst. Förslaget här går runt det genom att inte röra
  valvet.
- **Ny metadata** till servern, och **nya uppgifter utanför valvet** på
  telefonen.
- **Nya behörigheter** i manifestet, som CI stoppar i dag
  (`.github/scripts/check-manifest.py`).

## Fakta

### Läst i repot (2026-12-23, `main` vid 4184cec)

- **Transporten stoppar när appen inte är framme**
  (`lib/features/transport/transport.dart`, "Nothing in the background").
- **Valvet kräver upplåst telefon:** `setUnlockedDeviceRequired(true)`
  (`android/app/src/main/kotlin/se/sha/sha/keystore/KeystoreVault.kt:225`).
  Med låst telefon går det inte att läsa ur valvet, och på Android 12
  och senare inte heller att spara i det (0023, "Fakta").
- **Hämtning raderar inget hos relayn** (`relay/README.md`, "API").
  Paketen ligger kvar i 48 timmar (samma fil, tabellen över gränser). Den
  som frågar två gånger får samma paket. Svaret på en hämtning fylls inte
  ut: inget nytt ger en tom kropp.
- **Markören:** `GET /v1/mailbox/{id}?after={markör}&instance={instans}`
  lämnar bara paket som kom efter markören. Okänd och tom brevlåda ger
  samma svar (`relay/README.md`).
- **Brevlådorna** är 16 byte, byts varje dygn, och räknas per kontakt
  och riktning. Appen hämtar dagens, gårdagens och förrgårdagens
  (`MessagingService.inboxMailboxes` i `lib/features/chat/`). Kontakter
  med mötets nyckel (0029) har i stället brevlådor ur mötets hemlighet,
  tre dygn per mötesnyckel (`meetingInbox`). Appen kan räkna ut kommande
  dygns brevlådor i förväg: F35 gjorde det för dagens och 3 dygn framåt
  (`MessagingService.pushMailboxes`).
- **Markörerna ligger i valvet** (`saveRelayCursor` i
  `lib/features/transport/transport.dart`). Brevlådorna räknas ur nycklar
  som också ligger där. Serveradressen och inställningen för Tor ligger
  också i valvet (`lib/features/transport/transport_settings.dart`).
- **Alla paket ser likadana ut utifrån.** Bekräftelsen i 0029, som
  skickas en gång per dygn medan den väntas, dubbletter och skräp går
  inte att skilja från ett meddelande utan att dekryptera.
- **Notisen fanns i F35:** `PushNotice.kt` visar "Nytt meddelande",
  inget på låsskärmen, och `POST_NOTIFICATIONS` står i manifestet.
  Push-token och notisens språk låg i appens egen lagring utanför valvet
  (`PushStore.kt`). Koden finns kvar i historiken (commit 762a2bb) när
  push tas bort.
- **Tor via Orbot** (0019) ger varje anrop en egen väg genom Tor
  (`TorProxy` i `lib/features/transport/relay_client.dart`).
- **Hybrid-TLS** (F32) kommer från Darts egen TLS, inte från Android.
- minSdk 28. targetSdk är Flutters standard, 36 enligt 0023 (läst för
  Flutter 3.47.7, inte kontrollerat igen för 3.47.9).

### Läst i Androids dokumentation (developer.android.com, 2026-12-23)

- **Schemalagda jobb** ("Power management resource limits"): hur mycket
  en app får köra beror på hur ofta den används. En app som används ofta
  får köra jobb upp till 10 minuter per 4 timmar, en som används ibland
  10 minuter per 12 timmar, och en som sällan används 10 minuter per
  dygn **utan nät**. Siffrorna är ungefärliga enligt sidan.
- **Doze** (telefonen ligger stilla med släckt skärm): jobb och vanliga
  alarm skjuts till Androids underhållsfönster, och nätet är stängt
  däremellan. Alarm som får gå i Doze är begränsade till 7 per timme.
- **Användaren kan undanta appen** från batterioptimering. Då gäller
  inga gränser för alarm och nätet är öppet (utom med datasparläge).
- **Periodiskt arbete** ("Define work requests"): intervallet är "the
  minimum time between repetitions", och när jobbet verkligen körs
  bestämmer Android. Det kortaste intervallet är 15 minuter (0023,
  "Fakta"; siffran står inte på sidan som lästes i dag).
- **Android 16** ("Behavior changes: all apps"): jobb som körs medan en
  förgrundstjänst är igång räknas nu mot jobbkvoten.
- **Förgrundstjänster** ("Foreground service timeouts"): typen `dataSync`
  får köra 6 timmar per dygn med targetSdk 35 eller högre. Sidan säger
  att gränsen bara gäller `dataSync` och `mediaProcessing`. `specialUse`
  nämns inte där (0023: ingen tidsgräns nämnd, och en förklaring i
  manifestet som Google granskar för appar på Google Play).

### Ej verifierat

- Inget av detta är provat, varken på telefon eller i emulatorn.
- Hur sent en kontroll kommer i praktiken när telefonen ligger stilla en
  natt. Dokumentationen ger inga tider för underhållsfönstren.
- Hur Samsungs, Xiaomis och andra tillverkares batterisparlägen
  behandlar jobben och tjänsten.
- Batteriet: **ej mätt**.
- Att Dart-kod går att starta i bakgrunden för en kort kontroll, utan
  att appens fönster finns, och att det ryms i den tid Android ger ett
  jobb.
- Från minnet: ett jobb med nätkrav kräver behörigheten
  `ACCESS_NETWORK_STATE` med targetSdk 34 eller högre. Manifestet tar i
  dag bort den. Kontrolleras före bygget.
- Från minnet: en tjänst av typen `specialUse` får startas efter
  omstart av telefonen. `dataSync` får det inte (0023).
- Att Orbot är igång och svarar när en kontroll körs i bakgrunden.

## Förslaget: kolla, inte hämta

1. **Medan appen är öppen** räknar den ut de inkommande brevlådorna för
   de närmaste dygnen och sparar dem i appens egen lagring utanför
   valvet, tillsammans med det kontrollen behöver: serveradressen,
   inställningen för Tor med port, notisens språk och egna markörer.
   Blockerade och borttagna kontakter tas inte med.
2. **I bakgrunden**, vid varje intervall, frågar appen relayn efter
   varje brevlåda, med markören. Anropen sprids slumpvis över en stund
   och går ett i taget med egen anslutning, som i dag
   (`planRound`). Aldrig snabbläget i 0016.
3. **Kom något nytt** visar appen notisen "Nytt meddelande" och kommer
   ihåg markören, så att samma paket inte ger en notis till. Svaret
   kastas. Inget dekrypteras, inget sparas, och valvet rörs inte.
4. **När appen öppnas** hämtar den som vanligt, tar emot meddelandena
   och uppdaterar de sparade brevlådorna.

Regler som följer av det:

- **Egna markörer.** Bakgrundens markörer skrivs aldrig in i valvet och
  används aldrig av den vanliga hämtningen. Annars hoppar den vanliga
  hämtningen över ett paket som bakgrunden bara har sett, och meddelandet
  tappas tyst. Det får ett eget test med mutation.
- **Tor gäller också i bakgrunden.** Har användaren slagit på Tor och
  Orbot inte svarar görs ingen kontroll. Appen går aldrig direkt till
  servern i stället.
- **Samma notisregler som i 0024:** bara "Nytt meddelande", aldrig namn
  eller text, samma notis uppdateras, inget på låsskärmen, och ett tryck
  öppnar SHA bakom app-låset. Ingen notis medan SHA syns på skärmen.

Det fungerar därför också med låst telefon, på alla Android-versioner
(ej provat). Ett undantag: efter en omstart är appens lagring krypterad
tills telefonen har låsts upp en gång, och kontrollen kan inte gå före
det.

**En notis kan komma utan något nytt att läsa.** Kontrollen ser bara att
ett paket har kommit, inte vad det är. Bekräftelsen i 0029, en dubblett
eller skräp som någon har lämnat i brevlådan ger också "Nytt
meddelande". Det gällde push också.

Öppnas SHA inte på så många dygn som brevlådorna är sparade för, tar de
slut och kontrollerna slutar. Förslag: appen visar då en sista notis,
"Öppna SHA för att fortsätta få notiser".

### Två sätt att hålla intervallet

| | (M1) Androids schemaläggare | (M2) Förgrundstjänst |
| --- | --- | --- |
| Kortaste intervall | 15 minuter | 1 minut (förslag) |
| Fast notis | Nej | Ja: "SHA kollar efter meddelanden" |
| Hur exakt | Ungefärligt. Android väljer tiden | Nära intervallet medan telefonen är vaken |
| Telefonen stilla med släckt skärm | Skjuts till underhållsfönstren | Nätet stängs, om inte användaren undantar SHA från batterioptimering |
| Efter omstart | Fortsätter, med en ny behörighet, när telefonen har låsts upp en gång | Kan startas igen (ej verifierat) |
| Batteri | Lågt (ej mätt) | Högre (ej mätt) |
| Nya behörigheter | `RECEIVE_BOOT_COMPLETED`, troligen `ACCESS_NETWORK_STATE` | `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE`, `RECEIVE_BOOT_COMPLETED` |

Båda byggs med Androids egna klasser (`JobScheduler`, `Service`). Inga
nya beroenden.

Ett tredje sätt, alarm som får gå i Doze, ger högst 7 per timme och är
inte heller exakt. Det föreslås inte.

**Rakt ut:** inget av sätten kan lova att notisen kommer inom x minuter.
x är det tätaste appen försöker. Android och tillverkarens batterisparläge
kan alltid göra det glesare.

### Var koden körs

- **(K1) Dart i bakgrunden.** Samma `RelayClient` som i dag: samma TLS
  (F32), samma Tor-väg (0019), samma gränser. Mindre ny kod som rör
  nätet. Tyngre att starta, och ej provat.
- **(K2) Egen Kotlin.** Lättare och säkert möjligt. Men nätkoden, Tor och
  serveradressen byggs en gång till, och Androids egen TLS ger inte
  säkert hybrid-TLS (F32).

Rekommenderas: **(K1)**, om ett prov visar att det går. Annars stannar
Claude och frågar.

## Vad servern ser, jämfört med push

Push tas bort, men står kvar i tabellen som jämförelse.

| | Utan notiser | Push (F35, tas bort) | Kontroll i bakgrunden |
| --- | --- | --- | --- |
| Lista över telefonens brevlådor | Nej, utom i snabbläget (0016) medan appen är öppen | **Ja**, telefonen lämnade den, också för kommande dygn | Nej från kontrollen |
| Något som är samma dag efter dag | Brevlådorna, de dygn appen öppnas | **Ja**, push-adressen | **Ja, utan Tor:** brevlådorna (se nedan) |
| Kan koppla ihop brevlådorna | Genom IP och tid, medan appen är öppen | Ja, direkt | Genom IP och tid, **dygnet runt** |
| Telefonens IP-adress | Medan appen är öppen | Dygnet runt (ntfy) | Vid varje kontroll, dygnet runt, och efter varje nätbyte |
| Ser när SHA är öppen | Ja | Ja | Ja, som i dag: då hämtar appen som vanligt |
| Ser när telefonen är på och har nät | Nej | Ja | Ja: kontrollerna uteblir när den är avstängd eller i flygläge |
| Någon på nätet ser | Trafik när SHA är öppen | En ständig anslutning, och när en signal kom | Jämna anrop. Svarets storlek visar när något nytt kom, och ungefär hur mycket (fråga 77) |
| Kontakterna påverkas | Nej | Ja | Ja, utan Tor (se nedan) |

Sagt rakt:

- **Ägarens poäng stämmer så här långt:** servern får ingen lista och
  ingen fast adress från telefonen, relayn behöver aldrig höra av sig
  själv, och inget ligger kvar hos servern när läget stängs av.
- **Men utan Tor kan servern räkna ut det själv.** Samma IP-adress
  frågar efter samma grupp brevlådor, runda efter runda, också medan SHA
  är stängt. Varje dygns brevlåda frågas i tre dygn, så grupperna
  överlappar från dag till dag, och efter ett nätbyte kommer samma
  brevlådor från den nya adressen. Gruppen fungerar då som ett namnlöst
  kännetecken för telefonen, dygn efter dygn. Det liknar det
  nästan-konto som push gav (0024, "Nästan ett konto"). Skillnaden är
  att servern måste räkna ut det, i stället för att få det.
- **Krav 4 i 0004 §3 släpps alltså mot servern** för den som slår på
  läget.
- **Kontakterna påverkas,** fast de inte har valt läget, som i 0024: när
  de skriver ser servern deras IP-adress lämna ett paket till en telefon
  som den kan följa dygnet runt.
- **VPN** byter IP-adressen mot VPN-tjänstens. Servern ser fortfarande
  samma brevlådor komma tillbaka.
- **Tor via Orbot** ger varje anrop en egen väg. Då har servern bara
  tiderna att gå på. Det är det starkaste läget, men Orbot måste vara
  igång i bakgrunden, och det drar mer batteri.
- **Intervallet syns.** Servern ser hur ofta telefonen frågar.
- **Fler anrop.** Upp till tre brevlådor per kontakt och mötesnyckel,
  varje runda, dygnet runt.

## Vad som är nytt på telefonen

- **Brevlådor, markörer och serveradressen utanför valvet.** Den som
  kommer åt appens lagring på en upplåst telefon (root, eller en
  undersökning av telefonen) kan med dem:
  - hämta de krypterade paketen för de dygnen, se när de kom (markören
    visar tiden på mikrosekunden) och räkna kontakterna;
  - bevaka brevlådorna på avstånd under de dygnen;
  - lämna skräp i dem, som ger falska notiser och kan fylla brevlådan;
  - se vilken server telefonen använder, och tillsammans med servern
    knyta telefonen till trafiken.

  Innehållet går inte att läsa, och inga nycklar ligger där. Före den
  första upplåsningen efter en omstart är också den lagringen krypterad
  av Android.
- **En del av SHA körs medan appen är stängd.**
- **Ingen exporterad mottagare behövs.** Push krävde en del i appen som
  andra appar kunde skicka till. Kontrollen startas bara av Android.

## Push tas bort

Ägaren beslutade 2026-12-23 att ntfy-idén tas bort (se "Ägarens
beställning"). Borttagningen görs i en egen PR, som tar `main` tillbaka
till läget före F35 (#169). Den här PR:en tar inte bort något.

- **Det som går förlorat:** notiser inom några sekunder, och notiser som
  inte beror på Androids schemaläggning.
- **Det som vinns:** relayn gör åter bara två saker, lämna och hämta.
  Ingen lista i serverns minne, ingen ntfy att driva och lita på, ingen
  extra app, och ingen exporterad mottagare i appen. Frågorna 32–39 till
  kryptoexperten faller bort.
- **Det här läget återanvänder ur F35** (commit 762a2bb), om ägaren
  säger ja: notisen i `PushNotice.kt` med sin kanal, frågan om
  `POST_NOTIFICATIONS` i `PushChannel.kt`, behörigheten i manifestet och
  i `check-manifest.py`, `MessagingService.pushMailboxes` för brevlådorna
  framåt, och texterna för notisen.
- Tills det här läget är byggt och provat finns inga notiser när appen
  är stängd.

## Det här skulle ändras (när det byggs)

- **Appen:** en liten lagring utanför valvet för brevlådor och markörer,
  kontrollen i bakgrunden, ett jobb (M1) och senare en tjänst (M2), och
  valet under Inställningar.
- **Manifestet och `check-manifest.py`:** behörigheterna i tabellen.
- **Relayn:** inget för det nya läget.
- **Dokument:** "Målet" i `CLAUDE.md`, 0002, 0004 §9, hotmodellen,
  integritetspolicyn, `docs/data-safety.md`, butikstexterna, README,
  testprotokollet och "Teknisk information" i appen.

### "Målet" i `CLAUDE.md` (förslag, ägaren beslutar)

I dag: "Appen hämtar själv, bara när den är öppen: 'Direkt' [...], eller
med 1, 5, 15 eller 60 minuter, eller ett eget värde på minst 1 minut".

Förslag: "Appen hämtar själv. Från början bara när den är öppen: 'Direkt'
[...], eller med 1, 5, 15 eller 60 minuter, eller ett eget värde på minst
1 minut. Den som själv slår på det får också en kontroll i bakgrunden
med ett eget intervall: appen frågar då servern om det finns något nytt
och visar bara notisen 'Nytt meddelande', utan att ta emot eller
dekryptera något (0030)."

Meningen om push i "Målet" ändras i PR:en som tar bort push, inte här.

## Texter i appen (förslag, ägaren godkänner)

- Rubrik: **Hämtning**
- Val 1: **Bara när SHA är öppen** (från början)
- Val 2: **Också i bakgrunden**
- Under val 2: **Kolla var** 15 minuter, 30 minuter, 1 timme, eller eget
  värde.
- Innan det slås på: "SHA frågar då servern med jämna mellanrum om det
  har kommit något, också när appen är stängd, och visar notisen 'Nytt
  meddelande'. Meddelandet hämtas först när du öppnar SHA. Servern ser
  telefonens IP-adress vid varje fråga, dygnet runt, och kan räkna ut
  vilka brevlådor som är dina och känna igen din telefon från dag till
  dag. Med Tor via Orbot ser den mindre. Den kan fortfarande inte läsa
  något. Android kan fördröja notiserna för att spara batteri."
- Under 15 minuter (steg 2): "Kortare än 15 minuter kräver en notis som
  syns hela tiden och drar mer batteri."
- Notisen: **Nytt meddelande**
- När brevlådorna tar slut: **Öppna SHA för att fortsätta få notiser**

## Testa (när det byggs)

- Enhetstester för lagringen, för att kontrollen aldrig når
  `CryptoService`, för att bakgrundens markörer aldrig används av den
  vanliga hämtningen, för att ingen kontroll görs utan Orbot när Tor är
  på, och för att notisen bara har den fasta texten. En mutation per ny
  regel.
- På riktigt, bara ägaren: två telefoner. Låst telefon, stängd app, en
  natt stilla, byte mellan wifi och mobilnät, omstart, batterisparläge,
  med och utan Orbot. Mät hur sent notiserna kommer och vad batteriet
  säger. Nya steg i `docs/testprotokoll.md`.

## Rekommendation

1. **Ja till läget**, som "kolla, inte hämta", avstängt från början.
2. **(M1) först:** 15 minuter, 30 minuter, 1 timme eller eget värde på
   minst 15 minuter, utan fast notis. **(M2) som steg två**, för 1 till
   14 minuter med fast notis, när (M1) är provat på telefon.
3. **(K1)** Dart i bakgrunden, om provet håller.
4. **3 dygn** sparade brevlådor framåt, som i 0024.
5. **Kryptoexperten först för alla andra än ägaren.** Bygget får göras
   för ägarens egna telefoner, märkt `OGRANSKAT (0030)`, och punkten
   ställs under "Före första utdelning".

Vill ägaren inte ha brevlådor utanför valvet, eller inte släppa krav 4
mot servern för det här läget, är svaret nej. Då finns inga notiser när
appen är stängd.

## Frågor till kryptoexperten (G6)

**Kräver granskning av kryptoexpert.** Ingen kryptografi ändras, men
metadata och lagring ändras. Frågorna står också i
`docs/granskning/fragor.md`, 74–78.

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

## Ägaren beslutar

Besvarade 2026-12-23, se "Ägarens beslut" överst. Frågorna står kvar som
de ställdes.

1. Ska läget finnas, som "kolla, inte hämta"? Ja eller nej.
   Rekommenderas: ja.
2. Intervall: (M1) först med minst 15 minuter, och (M2) som steg två
   för 1 till 14 minuter med fast notis? Eller båda på en gång, eller
   bara (M1)? Rekommenderas: (M1) först.
3. Godkänns att brevlådor för de närmaste dygnen, egna markörer,
   serveradressen och inställningen för Tor sparas utanför valvet? Ja
   eller nej. Hur många dygn framåt? Förslag: 3.
4. Godkänns att krav 4 i 0004 §3 släpps mot servern för den som slår på
   läget, och att det står under "Före första utdelning" tills
   kryptoexperten har svarat? Ja eller nej.
5. Var koden körs: (K1) Dart i bakgrunden (rekommenderas) eller (K2)
   egen Kotlin?
6. Ja till de nya behörigheterna i tabellen, också
   `RECEIVE_BOOT_COMPLETED` så att kontrollerna fortsätter efter en
   omstart?
7. Ja till den nya meningen i "Målet"?
8. Ja till texterna i appen?
9. Byggs det nu, för ägarens egna telefoner och märkt
   `OGRANSKAT (0030)`, eller efter kryptoexpertens svar?
