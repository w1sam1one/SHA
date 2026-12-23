# 0030 – Hämtning i bakgrunden med eget intervall (G27)

Status: **Proposed – owner decides.**
Skrivet 2026-12-23, efter ägarens beställning samma dag. Följer på
[0023](0023-notiser.md) och [0024](0024-notiser-utan-google.md). Inget är
byggt, och inget tas bort, förrän ägaren har läst underlaget och svarat på
frågorna sist. Förslaget ändrar inget i `lib/crypto/`.

**Kort:** det går att låta telefonen själv fråga servern med ett intervall
som användaren väljer, och visa en notis när något nytt har kommit. För
att det ska fungera med låst telefon får bakgrunden bara **kolla**, inte
ta emot: den frågar om det finns något nytt och visar "Nytt meddelande".
Meddelandet hämtas och dekrypteras som vanligt när appen öppnas. Servern
får då ingen lista över telefonens brevlådor, som den får med push. Men
den ser telefonens IP-adress vid varje fråga, dygnet runt, och kan gissa
vilka brevlådor som hör ihop. Android bestämmer delvis över intervallet:
under 15 minuter krävs en notis som syns hela tiden.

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

**En tolkning:** orden säger två lägen för hämtningen. De säger inte
rakt ut att push (F35) ska bort. Det är därför en egen fråga till ägaren
(fråga 2 sist), och "Vad som händer med push" nedan visar vad varje svar
betyder.

## Varför ett beslut behövs

- **"Målet" i `CLAUDE.md` säger** "Appen hämtar själv, bara när den är
  öppen". 0002 och 0004 §9 säger samma sak. I 0024 svarade ägaren ja på
  "ingen hämtning i bakgrunden" (punkt 5).
- **Samma idé har valts bort två gånger:** (C) i 0023 och (N3) och (N4) i
  0024. Skälet var mest att valvet inte går att öppna medan telefonen är
  låst. Förslaget här går runt det genom att inte röra valvet.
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
  På Android 12 och senare kan appen alltså varken spara eller läsa i
  valvet medan telefonen är låst (0023, "Fakta").
- **Hämtning raderar inget hos relayn.** Paketen ligger kvar i 48 timmar
  (`relay/README.md`, "API"). Den som frågar två gånger får samma paket.
- **Markören:** `GET /v1/mailbox/{id}?after={markör}&instance={instans}`
  lämnar bara paket som kom efter markören. Okänd och tom brevlåda ger
  samma svar (`relay/README.md`).
- **Brevlådorna** är 16 byte, byts varje dygn, och räknas per kontakt
  och riktning. Appen hämtar dagens, gårdagens och förrgårdagens
  (`MessagingService.inboxMailboxes`). Den kan räkna ut kommande dygns i
  förväg: F35 gör det för dagens och 3 dygn framåt
  (`MessagingService.pushMailboxes`).
- **Markörerna ligger i valvet** (`saveRelayCursor` i
  `lib/features/transport/transport.dart`). Brevlådorna räknas ur nycklar
  som också ligger där.
- **Notisen finns redan** (F35): `PushNotice.kt` visar "Nytt meddelande",
  inget på låsskärmen, och `POST_NOTIFICATIONS` står i manifestet.
  Push-token ligger i appens egen lagring utanför valvet (`PushStore.kt`).
- **Tor via Orbot** (0019) ger varje anrop en egen väg genom Tor
  (`TorProxy` i `lib/features/transport/relay_client.dart`).
- **Hybrid-TLS** (F32) kommer från Darts egen TLS, inte från Android.
- minSdk 28, targetSdk 36 (0023, "Fakta").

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
   de närmaste dygnen och sparar dem, tillsammans med markörerna, i
   appens egen lagring utanför valvet. Blockerade och borttagna
   kontakter tas inte med.
2. **I bakgrunden**, vid varje intervall, frågar appen relayn efter
   varje brevlåda, med markören. Anropen sprids slumpvis över en stund
   och går ett i taget med egen anslutning, som i dag
   (`planRound`). Aldrig snabbläget i 0016.
3. **Kom något nytt** visar appen notisen "Nytt meddelande" och kommer
   ihåg markören, så att samma paket inte ger en notis till. Svaret
   kastas. Inget dekrypteras, inget sparas, och valvet rörs inte.
4. **När appen öppnas** hämtar den som vanligt, tar emot meddelandena
   och uppdaterar de sparade brevlådorna och markörerna.

Det fungerar därför också med låst telefon, på alla Android-versioner
(ej provat). Notisen följer samma regler som i 0024: bara "Nytt
meddelande", aldrig namn eller text, samma notis uppdateras, inget på
låsskärmen, och ett tryck öppnar SHA bakom app-låset.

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
| Efter omstart | Fortsätter, med en ny behörighet | Kan startas igen (ej verifierat) |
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

| | I dag, utan notiser | Push (F35, 0024) | Kontroll i bakgrunden |
| --- | --- | --- | --- |
| Lista över telefonens brevlådor | Nej | **Ja**, telefonen lämnar den, också för kommande dygn | Nej |
| Något som är samma dag efter dag | Nej | **Ja**, push-adressen | Nej, om IP-adressen byts |
| Kan koppla ihop brevlådorna ändå | Genom IP och tid, medan appen är öppen | Ja, direkt | Genom IP och tid, **dygnet runt**: samma adress frågar efter samma brevlådor varje runda |
| Telefonens IP-adress | Medan appen är öppen | Dygnet runt (ntfy) | Vid varje kontroll, dygnet runt, och efter varje nätbyte |
| Ser när telefonen används | Ja, när SHA är öppen | Nej | Nej. Kontrollerna går lika oavsett |
| Någon på nätet ser | Trafik när SHA är öppen | En ständig anslutning, och när en signal kommer | Jämna anrop, men inte när något nytt kom |
| Kontakterna påverkas | Nej | Ja: de skriver till en telefon servern känner igen | Bara så långt servern lyckas gissa genom IP |

Sagt rakt:

- **Ägarens poäng stämmer till stor del.** Servern får ingen lista och
  ingen fast adress, och relayn behöver aldrig höra av sig själv. Det
  nästan-konto som push ger (0024, "Nästan ett konto") finns inte här.
- **Men servern kan gissa.** Samma IP-adress frågar efter samma grupp
  brevlådor, runda efter runda, också medan SHA är stängt. Det räcker
  för att koppla ihop dem och följa telefonen under dagen. Krav 4 i 0004
  §3 släpps alltså mot servern också här, för den som slår på läget, men
  genom gissning i stället för genom en lista.
- **VPN** byter IP-adressen mot VPN-tjänstens. Servern ser fortfarande
  att en och samma adress frågar efter gruppen.
- **Tor via Orbot** ger varje anrop en egen väg. Då har servern bara
  tiderna att gå på. Det är det starkaste läget, men Orbot måste vara
  igång i bakgrunden, och det drar mer batteri.
- **Intervallet syns.** Servern ser hur ofta telefonen frågar.
- **Fler anrop.** Tre brevlådor per kontakt och runda, dygnet runt.

## Vad som är nytt på telefonen

- **Brevlådor och markörer utanför valvet**, för de närmaste dygnen.
  Den som kommer åt appens lagring på en upplåst telefon (root, eller en
  undersökning av telefonen) kan med dem hämta de krypterade paketen för
  de dygnen, se när de kom och räkna kontakterna. Innehållet går inte
  att läsa, och inga nycklar ligger där. Före den första upplåsningen
  efter en omstart är också den lagringen krypterad av Android.
- **En del av SHA körs medan appen är stängd.** Med push gör den redan
  det, när ntfy väcker den.
- **Ingen exporterad mottagare behövs.** Push kräver en del i appen som
  andra appar kan skicka till. Kontrollen startas bara av Android.

## Vad som händer med push (F35)

F35 mergades 2026-12-21 och är inte provat på telefon.

- **(P1) Behåll push som ett tredje val.** Inget tas bort. Den som vill
  ha notiser inom några sekunder, och litar på servern, kan välja det.
  Kostar: två vägar att underhålla och förklara, och frågorna 32–39 till
  kryptoexperten står kvar.
- **(P2) Ta bort push.** Två lägen, som i ägarens ord. Då tas det här
  bort:
  - **Appen:** `lib/features/push/`, sidan
    `lib/features/settings/push_settings_page.dart`,
    `PushReceiver.kt`, `PushRaiseService.kt`, `PushChannel.kt` och
    `PushStore.kt`, mottagaren och tjänsten i manifestet och i
    `check-manifest.py`, och texterna. `PushNotice.kt` (själva notisen)
    och `POST_NOTIFICATIONS` behålls och används av det nya läget.
  - **Relayn:** `relay/push.go` med tester, anropen under `/v2/push/`
    och flaggorna `-push-base`, `-push-local` och `-push-token-file`.
  - **Tester:** `push_service_test.dart`, `push_settings_test.dart` och
    `push_chain_test.dart`. Tillsammans med koden ovan omkring 2 500
    rader.
  - **Dokument:** meningen om push i "Målet" går tillbaka till "ingen
    push", 0024 märks som ersatt, frågorna 32–39 dras tillbaka,
    `relay/DRIFT.md` avsnitt 9 och `docs/testprotokoll.md` 5e tas bort.
  - **Ägaren på Pi:n:** ntfy, `push.conf` i nginx, certifikatet och
    DNS-namnet `push-lab`, och ntfy-appen på telefonerna, om de sattes
    upp.
  - **Det som går förlorat:** notiser inom några sekunder, och notiser
    som inte beror på Androids schemaläggning.
  - **Det som vinns:** relayn gör åter bara två saker, lämna och hämta.
    Ingen lista i serverns minne, inget tak på 20 000 brevlådor att
    fylla (kvar till G2 i dag), ingen ntfy att driva och lita på, ingen
    extra app, och ingen exporterad mottagare i appen.
- **(P3) Ta bort push, men först när det nya läget är provat** på två
  telefoner. Samma som (P2), i en bestämd ordning, så att det finns
  notiser att prova med under tiden.

Rekommenderas: **(P3)**. Det ger ägarens två lägen och det enklaste
löftet om servern, utan att stå helt utan notiser om det nya läget
visar sig för sent eller för opålitligt på riktiga telefoner.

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

Med (P2) eller (P3) dessutom, när push tas bort: "Relay v1: bara lämna
och hämta, inga konton, ingen push, ingen FCM."

## Texter i appen (förslag, ägaren godkänner)

- Rubrik: **Hämtning**
- Val 1: **Bara när SHA är öppen** (från början)
- Val 2: **Också i bakgrunden**
- Under val 2: **Kolla var** 15 minuter, 30 minuter, 1 timme, eller eget
  värde.
- Innan det slås på: "SHA frågar då servern med jämna mellanrum om det
  har kommit något, också när appen är stängd, och visar notisen 'Nytt
  meddelande'. Meddelandet hämtas först när du öppnar SHA. Servern ser
  telefonens IP-adress vid varje fråga, dygnet runt, och kan gissa vilka
  brevlådor som är dina. Den kan fortfarande inte läsa något. Android
  kan fördröja notiserna för att spara batteri."
- Under 15 minuter (steg 2): "Kortare än 15 minuter kräver en notis som
  syns hela tiden och drar mer batteri."
- Notisen: **Nytt meddelande**
- När brevlådorna tar slut: **Öppna SHA för att fortsätta få notiser**

## Testa (när det byggs)

- Enhetstester för lagringen, för att kontrollen aldrig når
  `CryptoService`, och för att notisen bara har den fasta texten. En
  mutation per ny regel.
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
5. **(P3)** för push.
6. **Kryptoexperten först för alla andra än ägaren.** Bygget får göras
   för ägarens egna telefoner, märkt `OGRANSKAT (0030)`, och punkten
   ställs under "Före första utdelning".

Vill ägaren inte ha brevlådor utanför valvet, eller inte släppa krav 4
mot servern för det här läget, är svaret nej, och då gäller 0024 som i
dag.

## Frågor till kryptoexperten (G6)

**Kräver granskning av kryptoexpert.** Ingen kryptografi ändras, men
metadata och lagring ändras. Frågorna står också i
`docs/granskning/fragor.md`, 74–79.

74. **Kontroller dygnet runt.** Är det godtagbart att servern, för den
    som slår på läget, ser samma IP-adress fråga efter samma brevlådor
    varje runda, också när appen är stängd, och därmed kan koppla ihop
    dem (krav 4 i 0004 §3)? Är det bättre eller sämre än push i 0024,
    där servern får listan direkt?
75. **Brevlådor utanför valvet.** Brevlåde-ID för några dygn framåt och
    markörerna sparas i appens egen lagring, så att kontrollen fungerar
    med låst telefon. Är det godtagbart, och hur många dygn är rimligt?
76. **Jämna anrop.** Kontrollerna sprids slumpvis inom rundan. Behövs
    mer, till exempel ett slumpat intervall eller falska brevlådor, för
    att mönstret inte ska peka ut telefonen?
77. **VPN eller Tor.** Ska appen kräva, eller bara rekommendera, VPN
    eller Tor via Orbot för den som slår på läget?
78. **Svaret kastas.** Kontrollen får hela paketen i svaret och kastar
    dem. Bör relayn i stället få ett anrop som bara svarar ja eller nej,
    eller ger det servern något nytt?
79. **Push eller kontroll.** Om bara ett av sätten ska finnas, vilket
    läcker minst mot en server som inte går att lita på?

## Ägaren beslutar

1. Ska läget finnas, som "kolla, inte hämta"? Ja eller nej.
   Rekommenderas: ja.
2. Push (F35):
   - [ ] (P1) behåll som ett tredje val;
   - [ ] (P2) ta bort nu;
   - [ ] (P3) ta bort när det nya läget är provat på två telefoner
     (rekommenderas).
3. Intervall: (M1) först med minst 15 minuter, och (M2) som steg två
   för 1 till 14 minuter med fast notis? Eller båda på en gång, eller
   bara (M1)? Rekommenderas: (M1) först.
4. Godkänns att brevlådor och markörer för de närmaste dygnen sparas
   utanför valvet? Ja eller nej. Hur många dygn framåt? Förslag: 3.
5. Godkänns att krav 4 i 0004 §3 släpps mot servern för den som slår på
   läget, och att det står under "Före första utdelning" tills
   kryptoexperten har svarat? Ja eller nej.
6. Var koden körs: (K1) Dart i bakgrunden (rekommenderas) eller (K2)
   egen Kotlin?
7. Ja till de nya behörigheterna i tabellen, också
   `RECEIVE_BOOT_COMPLETED` så att kontrollerna fortsätter efter en
   omstart?
8. Ja till den nya meningen i "Målet", och med (P2) eller (P3) till att
   meningen om push går tillbaka?
9. Ja till texterna i appen?
10. Byggs det nu, för ägarens egna telefoner och märkt
    `OGRANSKAT (0030)`, eller efter kryptoexpertens svar?
