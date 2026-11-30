# 0019 – Tor via Orbot

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt e). Rättat
samma dag efter en oberoende granskning. Inget är byggt.

## Ägarens beslut (2026-11-30)

1. **(T2)** HTTP CONNECT via `dart:io`, och (T1) beskrivet.
2. **(O0)** ingen .onion-server nu; ett eget underlag efter G2.
3. **(I1)** i snabbläget och **(I2)** med de längre intervallen.
4. Ja, porten går att ändra (standard 8118).
5. Nej, appen ser inte om Orbot är installerat.
6. Ja, Claude föreslår ändringen i 0002 ("Tor eller liknande är
   uppskjutet") och i färdplanen.
7. Texterna i appen godkänner ägaren i varje PR när de byggs; PR:en listar
   dem.

## Ägarens beställning (2026-11-30)

> Stöd för Tor via Orbot.

## Varför ett beslut behövs

- **0002 säger "Tor eller liknande är uppskjutet"**
  (`docs/decisions/0002-transport-v1.md:36`), och färdplanen har Tor under
  "Efter version 1" (`docs/ROADMAP.md:447`). Beställningen flyttar fram det.
- **Det finns flera sätt** att gå genom Orbot, med olika kod, olika skydd och
  olika krav på användaren.
- **En server som .onion-adress** ändrar relayn, TLS och spamgränsen.
- **Gränsen per IP slutar fungera** som tänkt bakom Tor.
- **Texterna** får inte lova mer än Tor ger (0002, "Formuleringar i
  appen").

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **Appen sätter ingen proxy i dag.** `HttpRelayClient` skapar en ny
  `HttpClient` för varje anrop och sätter aldrig `findProxy`
  (`lib/features/transport/relay_client.dart:121-136`). Standardvärdet i
  Dart är då `HttpClient.findProxyFromEnvironment`, som läser
  miljövariablerna `http_proxy`, `https_proxy` och `no_proxy` (se "Dart"
  nedan). På Android är de normalt inte satta, så i praktiken går
  anslutningen direkt (**ej provat på telefon**). Appen följer inte
  telefonens proxyinställning under Wi-Fi.
- **Bara `https`** till servern, utom `http` till telefonen själv i
  debug-byggen (`relay_client.dart:77-91`). `dart:io` följer inte Androids
  `network_security_config.xml`, så kontrollen görs i appen (`:47-49`).
- **Tidsgränsen** för ett anrop är 30 sekunder (`relay_client.dart:55`).
- **Relayns gräns per IP** räknas per IPv4-adress och per IPv6-/64
  (`clientKey`, `relay/ratelimit.go:31-47`). Bakom en proxy på samma
  maskin delar alla en gräns, om inte `-trusted-proxies` och
  `X-Forwarded-For` används
  (`relay/clientip.go`, `relay/README.md:104-124`).
- **VPN-texten** är beslutad: "Vi rekommenderar VPN om du inte vill att
  servern ska se din IP-adress." (0008, 0002).
- **Olm lämnar en del i klartext:** typ 0 bär avsändarens identitetsnyckel
  (vodozemac 0.11.2, `src/olm/messages/pre_key.rs:111-127`), och typ 1
  ratchet-nyckeln, som binder ihop en konversation mellan dygn tills ett svar
  har lästs (`src/olm/messages/message.rs:253-261`). PR #90 skriver in det i
  hotmodellen. Tor ändrar inte det.

### Läst på nätet (2026-11-30)

- **Orbot** (källkoden, `guardianproject/orbot-android`, grenen `master`,
  via raw.githubusercontent.com):
  - standardportar: HTTP-proxy **8118** och SOCKS **9050**
    (`app/src/main/java/org/torproject/android/service/OrbotConstants.kt:13-14`),
    DNS 9053 och transparent proxy 9040 (`:16-17`);
  - HTTP-porten är Tors egen `HTTPTunnelPort`: Orbot läser den ur Tor som
    `net/listeners/httptunnel` (`OrbotService.java:612-620`);
  - Orbots svar med status och portar skickas bara till Orbot själv
    (`setPackage(getPackageName())`, `OrbotService.java:370-381`). En annan
    app kan alltså inte läsa portarna ur svaret i den här versionen (**ej
    provat**);
  - README: Orbot är "a free VPN and proxy app", och VPN-läget bygger på
    `hev-socks5-tunnel`.
- **Tors manual** (tor 0.4.9.11, ur Ubuntus paket, manualen daterad
  2026-06-25):
  - `HTTPTunnelPort`: "Open this port to listen for proxy connections using
    the "HTTP CONNECT" protocol instead of SOCKS." Bara CONNECT, alltså.
  - `IsolateSOCKSAuth`: "For HTTPTunnelPort connections, this option looks at
    the Proxy-Authorization and X-Tor-Stream-Isolation headers. On by
    default". Olika uppgifter i `Proxy-Authorization` ger olika kretsar.
  - För en .onion-tjänst: `HiddenServicePoWDefensesEnabled` (ett pussel mot
    överbelastning) och `HiddenServiceExportCircuitID haproxy` (ett id per
    krets till tjänsten).
- **Dart 3.13.5**, som följer med Flutter 3.47.7 (SDK:ns
  `lib/_http/http.dart` och `http_impl.dart`, lästa 2026-11-30):
  - Standardvärdet för `findProxy` är `HttpClient.findProxyFromEnvironment`
    (`http_impl.dart:2795`; klassens beskrivning, `http.dart:1249-1253`). Den
    läser `no_proxy`, `http_proxy` och `https_proxy` och svarar annars
    `"DIRECT"` (`http_impl.dart:3251-3316`). Kommentaren vid `findProxy`
    säger att det går direkt utan funktion (`http.dart:1559-1561`), men det
    gäller bara om `findProxy` sätts till `null`.
  - `findProxy` tar `"DIRECT"` eller `"PROXY host:port"`, flera med
    semikolon (`http.dart:1559-1583`).
  - För `https` genom en proxy skickar `HttpClient` `CONNECT värd:port`, med
    värdnamnet och inte en IP-adress, och kör sedan TLS mot servern genom
    tunneln (`createProxyTunnel`, `http_impl.dart:2470-2503` och framåt).
    Namnet slås alltså upp av proxyn, inte av telefonen.
  - `PROXY användare:lösenord@värd:port` ger rubriken `Proxy-Authorization`
    (`http_impl.dart:2496-2503`, tolkningen i `_ProxyConfiguration` från
    `:3694`).
  - För `http` (utan TLS) genom en proxy skickas anropet direkt till proxyn,
    inte med CONNECT; tunneln görs bara för `https` (`http_impl.dart:2725`).
    Det fungerar inte med Tors `HTTPTunnelPort`.
  - Ingen SOCKS. Men `connectionFactory` låter appen ge `HttpClient` en egen
    anslutning (`http.dart:1516-1557`).
- **Android:** "there can be only one active VPN interface at the same time"
  (`VpnService.Builder.establish()`,
  https://developer.android.com/reference/android/net/VpnService.Builder).
  Orbots VPN-läge går alltså inte att använda samtidigt som en annan VPN-app.
- **pub.dev:** `socks5_proxy` 2.1.2, MIT, ingen verifierad utgivare,
  publicerad 2026-10-17.

### Ej verifierat

- Att `findProxyFromEnvironment` svarar `"DIRECT"` på en riktig telefon
  (att miljövariablerna inte är satta där).
- Att Orbot skickar `Proxy-Authorization` vidare så att Tor isolerar
  kretsarna (`IsolateSOCKSAuth`). Manualen säger det för Tors egen
  `HTTPTunnelPort`; genom Orbot är det **ej provat**.
- Om Tors `HTTPTunnelPort` tar `CONNECT` till en .onion-adress.
- Hur Orbots VPN-läge hanterar DNS och .onion-adresser.
- Hur lång tid ett anrop tar genom Tor (en ny krets tar några sekunder, från
  minnet).
- Orbots egen licens (Orbot följer inte med i SHA:s APK, så den påverkar
  inte AGPL-frågan).
- Sidor som inte gick att nå från molnmiljön: Tors webbplats och e-postarkiv
  (`lists.torproject.org`, `gitlab.torproject.org`), `manpages.debian.org`
  och `nginx.org`.

## Hur Orbot fungerar, kort

- **Orbot är en egen app** som kör Tor på telefonen. Användaren installerar
  den själv.
- **VPN-läge:** Orbot blir telefonens VPN och skickar trafiken från de appar
  användaren väljer genom Tor. SHA behöver inte göra något. Ingen annan VPN
  kan vara på samtidigt.
- **Proxyläge:** Orbot lyssnar på telefonen, `127.0.0.1`: SOCKS på 9050 och
  HTTP CONNECT på 8118. En app som själv använder proxyn går genom Tor,
  andra appar gör det inte.

## Alternativ

### T. Hur SHA går genom Orbot

- **(T1) Bara VPN-läget**, beskrivet i appen och på hemsidan. Ingen kod.
  - Fungerar i dag.
  - Appen kan inte veta om trafiken går genom Tor, och användaren kan inte
    samtidigt ha sin vanliga VPN.
- **(T2) Ett val i appen: "Använd Tor (Orbot)"**, som sätter `findProxy` till
  `PROXY 127.0.0.1:8118` (porten går att ändra), **aldrig med `DIRECT` som
  reserv**.
  - Inget nytt beroende: `dart:io` gör CONNECT och TLS genom tunneln.
  - Når appen inte proxyn skickas och hämtas ingenting, och appen säger
    det. Den går aldrig direkt i stället.
  - Med slumpade uppgifter i `PROXY` hamnar anropen på olika kretsar
    (`IsolateSOCKSAuth`).
  - Fungerar bara med `https`, alltså inte med en .onion-server utan
    certifikat.
- **(T3) Som (T2), men SOCKS mot 9050**, med en egen liten SOCKS5-klient i
  Dart via `connectionFactory`.
  - Fungerar också med `http` till en .onion-server.
  - Men det är ny protokollkod i appen (cirka 150 rader, ingen kryptografi),
    som måste testas noga.
- **(T4) Som (T3), med `socks5_proxy` 2.1.2.** Mindre egen kod, men ett nytt
  beroende utan verifierad utgivare.
- **(T5) Tor inbyggt i appen** (till exempel `tor-android` eller Arti).
  Ingen Orbot behövs, men ett stort nytt beroende med maskinkod. Version och
  licens är inte lästa här; det kräver ett eget beslutsunderlag.
  Rekommenderas inte.

### O. Servern som .onion-adress

- **(O0) Ingen .onion nu.** Trafiken går ut ur Tor genom en utgång till
  serverns vanliga adress, med TLS som i dag.
- **(O1) Relayn också som .onion-tjänst** på servern.
  - Ingen utgång: trafiken lämnar aldrig Tor, och servern ser aldrig en
    utgångsadress.
  - Men allt kommer från `127.0.0.1` (Tor på servern), så gränsen per IP blir
    en enda gräns för alla som använder .onion. Den måste ersättas, till
    exempel med Tors pussel (`HiddenServicePoWDefensesEnabled`) och en gräns
    per krets (`HiddenServiceExportCircuitID`), och en angripare kan öppna
    nya kretsar.
  - En .onion-adress har inget vanligt certifikat. Appens regel om bara
    `https` måste få ett undantag för .onion med Tor påslaget, och då krävs
    (T3) eller en egen CONNECT-väg.
  - Ägaren måste köra Tor på servern (G2). Kräver ett eget underlag.

### I. Isolering av kretsar

- **(I0) Ingen:** alla anrop på samma krets, tills Tor byter.
- **(I1) Nya slumpade uppgifter vid varje start av appen.** SHA delar inte
  krets med andra appar.
- **(I2) Nya uppgifter för varje anrop** med de längre intervallen (varje
  brevlåda för sig, 0016): servern kan inte koppla ihop brevlådorna genom
  utgångsadressen, bara genom tiden. Med samlad hämtning (0016) hjälper det
  inte, eftersom listan redan kopplar ihop dem.
  - Kostnad: fler kretsar, långsammare första anrop (**ej mätt**) och mer
    last på Tor.

## Rekommendation

**(T2) med (I1) i snabbläget och (I2) med de längre intervallen, och (O0)
nu.** Beskriv dessutom (T1) i "Teknisk information" och på hemsidan för den
som hellre vill det. (T2) behöver inget nytt beroende och kan aldrig av
misstag gå direkt. En .onion-server (O1) tas upp i ett eget underlag när
relayn är i drift (G2).

Tidsgränsen för anrop genom Tor höjs, till exempel till 60 sekunder, och
till väntan plus 20 sekunder för ett väntande anrop (0016).

## Nya beroenden

**Inga med (T2).** `HttpClient.findProxy` finns i `dart:io`. Orbot är en egen
app som användaren installerar; den följer inte med i APK:n.

| Alternativ | Paket | Exakt version | Licens | Går ihop med AGPL-3.0 (0012) |
| --- | --- | --- | --- | --- |
| (T4) | `socks5_proxy` | 2.1.2 | MIT | Ja, men ingen verifierad utgivare |
| (T5) | Tor inbyggt | ej valt, eget underlag | ej läst | Ej läst |

Kostnaden för (T2): ett val i inställningarna, en rad i `HttpRelayClient`
och tester. För (T3) dessutom en egen SOCKS5-klient.

## Vad kryptoexperten behöver granska

**Ingen kryptografi ändras:** TLS och Olm är som förut, Tor ligger utanför.
Bygget behöver inte vänta. Frågor till hotmodellen och
`docs/granskning/fragor.md`:

1. **En falsk proxy.** Är Orbot inte igång kan en annan app lyssna på
   `127.0.0.1:8118`. Den ser serverns namn och när appen hämtar, och kan
   skicka trafiken direkt i stället för genom Tor. Den kan inte läsa eller
   ändra innehållet (TLS mot serverns namn). Appen kan inte kontrollera
   Orbot. Räcker det att texten säger det?
2. **Isolering:** är (I2) värd kostnaden med de längre intervallen?
3. **Det Olm lämnar i klartext** (#90): Tor döljer IP-adressen, men
   servern kan ändå känna igen samma avsändare i första meddelandena
   (identitetsnyckeln i typ 0) och följa en konversation mellan dygn
   (ratchet-nyckeln i typ 1). Ska det påverka vad appen säger om Tor?

## Vad servern ser och lär sig

- **En adress i Tor-nätet** (en utgång) i stället för din IP-adress. Många
  andra använder samma utgång.
- **Allt annat som förut:** brevlåde-ID, storlek, tid, och med samlad
  hämtning vilka brevlådor som hör ihop (0016). Det Olm lämnar i klartext
  (#90).
- **Utgången i Tor** ser serverns namn och storleken på trafiken, men inte
  innehållet (TLS).
- **Din internetleverantör** ser att du använder Tor, om Orbot inte
  använder broar, men inte vart trafiken går.

### Gränsen per IP bakom Tor

- **Många delar samma utgång.** SHA-användare bakom samma utgång delar
  gränsen på 120 anrop per minut. Med dagens sätt att hämta, 5 sekunder och
  3 kontakter tar en användare cirka 100 av de 120; med väntande anrop
  (0016) räcker gränsen till ungefär 50 användare som inte skriver.
- **En angripare** som använder Tor kan byta utgång och slippa gränsen helt.
- Gränsen skyddar alltså sämre åt båda håll. Relayns andra tak, per
  brevlåda och totalt (`relay/limits.go:43-45`), gäller som förut.
- Med (O1) delar alla .onion-användare en enda gräns, om den inte byts ut.
- `rejected_rate` i relayns räknare (`relay/DRIFT.md`, avsnitt 5) visar om
  det blir ett problem.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting med (T2). Om appen ska se om Orbot är installerat
  behövs `<queries>` med Orbots paketnamn (Android 11 och senare); det
  rekommenderas inte i första steget.
- **Integritetspolicyn:** ett stycke om att Tor är frivilligt, att trafiken
  då går genom Orbot och Tor-nätet, att servern ser en adress i Tor-nätet
  och att allt annat i "Vad servern ser" gäller som förut.
- **Data safety:** ingen ny sorts data. Raden om IP-adressen får ett tillägg
  om Tor.
- **0002 och färdplanen:** "Tor eller liknande är uppskjutet" och raden under
  "Efter version 1" ändras. 0002 är ägarens beslut; Claude föreslår
  ändringen.

## Texter i appen (förslag, ägaren godkänner)

Enligt 0002, utan orden i `test/security/wording_test.dart`.

- **Valet:** "Använd Tor (kräver Orbot)".
- **Under valet:** "När det här är på går appens trafik till servern genom
  Orbot och Tor-nätet. Servern ser då en adress i Tor-nätet i stället för
  din IP-adress. Den ser fortfarande när du skickar och hämtar, och hur
  stora paketen är. Är Orbot inte igång skickar och hämtar appen
  ingenting."
- **Om appen inte når Orbot:** "Appen når inte Orbot. Starta Orbot, eller
  stäng av Tor under Inställningar."
- **"Teknisk information":** "Appen kan inte kontrollera att det är Orbot
  som svarar på telefonen. Du kan också använda Orbots VPN-läge i stället
  för det här valet; då kan du inte samtidigt använda en annan VPN-app."

Texterna gäller bara om det verkligen är Orbot som svarar på porten (fråga
1 nedan). Därför står det i "Teknisk information" att appen inte kan
kontrollera det. Den beslutade VPN-texten (0008) står kvar.

## Så testas det

- **CONNECT med namnet:** en låtsasproxy på `127.0.0.1` i ett Dart-test tar
  emot `CONNECT server.example:443` med värdnamnet, inte en IP-adress.
- **Aldrig direkt:** är proxyn nere misslyckas anropet, och en låtsasserver
  får ingen anslutning. Mutation: att lägga till `; DIRECT` får testet att
  falla.
- **Isolering:** med (I2) har två anrop olika `Proxy-Authorization`; med (I1)
  samma inom en start. Att Orbot och Tor då verkligen använder olika kretsar
  provas på en riktig telefon (G3), inte i CI.
- **Valet sparas** och läses rätt, och porten måste vara 1–65535.
- **Tidsgränsen** är längre med Tor påslaget.
- **Texterna** går igenom `wording_test.dart`.
- **På en riktig telefon med Orbot** (G3, en ny punkt i
  `docs/testprotokoll.md`): skicka och hämta med proxyläget och med
  VPN-läget, och med Orbot stoppat.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24, i
ägarens ordning a–g, och förs in i färdplanen när underlaget är beslutat.

- **F28 – Tor via Orbot (T2):** valet, `findProxy`, isolering, texter,
  integritetspolicyn och testprotokollet.
- **Senare:** ett eget underlag om en .onion-server (O1) efter G2.

## Ägaren beslutar

1. Hur appen går genom Orbot: **(T1)** bara VPN-läget, **(T2)** HTTP CONNECT
   via `dart:io`, **(T3)** egen SOCKS5-klient, **(T4)** `socks5_proxy`
   2.1.2, eller **(T5)** Tor inbyggt? Rekommenderas: (T2), och (T1)
   beskrivet.
2. En .onion-server: **(O0)** inte nu, eller **(O1)** nu? Rekommenderas:
   (O0), med ett eget underlag efter G2.
3. Isolering: **(I0)**, **(I1)** eller **(I2)**? Rekommenderas: (I1) i
   snabbläget och (I2) med de längre intervallen.
4. Ska porten gå att ändra (standard 8118)? Ja eller nej. Rekommenderas: ja.
5. Ska appen se om Orbot är installerat (`<queries>` i manifestet)? Ja eller
   nej. Rekommenderas: nej.
6. Ska Claude föreslå ändringen i 0002 ("Tor eller liknande är
   uppskjutet") och i färdplanen? Ja eller nej.
7. Godkänns texterna i appen ovan? Ja eller nej.
