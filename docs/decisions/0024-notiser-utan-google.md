# 0024 – Notiser utan Google (G22)

Status: **Borttaget av ägaren 2026-12-23** (se "Ändring 2026-12-23"
nedan). Tidigare beslutat 2026-12-03: (N1), med alla rekommendationer.

## Ändring 2026-12-23

Ägaren skrev i projektet 2026-12-23: "Appen ska ha två läge antingen
hämtas det när den är öppen bara, eller så kör appen i bakgrunden osv..."
och sedan: "Vi tar bort ntfy iden nu."

Det som byggdes i F35 (PR #169, före G2) är borttaget igen: ingen ntfy,
inga anrop under `/v2/push/` i relayn och ingen UnifiedPush i appen.
Hämtning i bakgrunden utreds i ett eget underlag (0030). Koden från F35
finns kvar i historiken (commit 762a2bb) om något av den behövs där.
Resten av underlaget nedan står kvar som bakgrund, som det var skrivet.

## Underlaget (2026-12-01)

Skrivet 2026-12-01, efter ägarens beställning samma dag. Följer på
[0023](0023-notiser.md), där ägaren valde (D) vänta och bad om ett eget
underlag om notiser utan Google. Inget är byggt. Det byggs först efter
G2, när relayn kör på en riktig server (paket F35 i
[`docs/ROADMAP.md`](../ROADMAP.md)).

**Kort:** det går att få notiser utan Google, men servern får då veta mer
än i dag. Den som driver servern kan se vilka brevlådor som hör till
samma telefon, följa telefonen från dag till dag, och se telefonens
IP-adress dygnet runt. Det märks också för kontakterna, när de skriver
till den telefonen. Det är en fråga för kryptoexperten (G6) och står
under "Frågor till kryptoexperten" nedan. Notiserna byggs först efter
G2, och ingen annan än ägaren får dem förrän kryptoexperten har svarat.

## Ägarens beslut (2026-12-03)

Ägaren skrev i projektet 2026-12-03, kl. 09:54 UTC:

> Ja till 0026, ja till 0025 och ja till 0024, med alla rekommendationer.
> Jag mergar PR:en som ändrar "Målet" för notiser när du säger till.

Och kl. 09:56 UTC, om vem som mergar:

> Nej du har alltid tillit att merga själv

Svaren på frågorna under "Ägaren beslutar" blir då:

1. **(N1)** UnifiedPush med ntfy på samma VPS som relayn.
2. **(R1)** Telefonen anmäler sina brevlådor.
3. **Ja.** Krav 4 i 0004 §3 släpps mot servern för den som slår på
   notiser. Det står under "Före första utdelning" tills kryptoexperten
   har svarat på frågorna 32–39.
4. **3 dygn** framåt, utöver dagens.
5. **Ja.** Bara notisen "Nytt meddelande", inga val för namn eller text,
   och ingen hämtning i bakgrunden.
6. **Ingenting** från SHA på låsskärmen.
7. **(B1)** egen Kotlin-kod utan nya beroenden. Rekommendationen gäller
   om standarden går att läsa i original före bygget. Går det inte
   stannar Claude och frågar ägaren innan något beroende läggs till.
8. **Ja** till behörigheten `POST_NOTIFICATIONS`.
9. **Ja** till ntfy som ett eget program på VPS:en, med inställningarna
   under "Inställningar på servern". Ägaren installerar, och Claude
   hjälper steg för steg.
10. **Ja** till meningen i "Målet". Den är inskriven i `CLAUDE.md` och
    i samma PR som de här besluten, ordagrant som förslaget under
    rubriken om "Målet" nedan. 0002 har samma ändring, med datum.
11. **Ja** till texterna i appen.
12. **Efter G2**, för ägarens egna telefoner, märkt `OGRANSKAT (0024)`.

Inget av detta är byggt eller provat än. Allt under "Ej verifierat"
gäller fortfarande och provas när det byggs.

Resten av underlaget står kvar som det skrevs 2026-12-01, före beslutet.
Där det står "förslag", "ägaren beslutar" eller att "Målet" säger "ingen
push" beskriver texten läget då.

## Ägarens beställning (2026-12-01)

> Ja, skriv underlaget om notiser utan Google nu, men bygg inget. Ta med:
> - UnifiedPush med ntfy på samma VPS som relayn, och andra alternativ.
> - Vad servern och push-tjänsten då ser (tider, vilken telefon).
> - Att notisen aldrig innehåller text eller namn, bara "Nytt meddelande".
> - Frågorna till kryptoexperten.

Ägaren har provat appen på telefon. Allt fungerar, men det kommer inga
notiser. Det är väntat: appen hämtar bara när den är öppen (0002), och
relayn skickar inget till telefonen.

## Varför ett beslut behövs

- **"Målet" i `CLAUDE.md` säger "ingen push"** (`CLAUDE.md:34`). Relayn gör
  i dag bara två saker: tar emot och lämnar ut paket. Med push måste den
  också själv höra av sig när ett paket kommer.
- **Ny metadata.** Se "Vad servern och push-tjänsten ser". Det ändrar vad
  appen kan lova, och släpper krav 4 i 0004 §3 mot servern på samma sätt
  som snabbläget i 0016.
- **En app till på telefonen.** UnifiedPush behöver en "distributör", en
  egen app som håller en anslutning öppen. Här: ntfy.
- **En tjänst till på servern** (ntfy), som måste ställas in så att den
  inte sparar något.
- **En ny behörighet** (`POST_NOTIFICATIONS`) och en ny del i appen som
  andra appar på telefonen kan skicka till.

## Så fungerar UnifiedPush

UnifiedPush är en öppen standard för push utan Google. Fyra delar:

1. **Distributören:** en app på telefonen, här ntfy från F-Droid. Den
   håller en anslutning öppen till en push-server, dygnet runt.
2. **Push-servern:** här ntfy-servern, på samma VPS som relayn.
3. **Adressen (endpoint):** när SHA anmäler sig hos distributören får SHA
   en adress, till exempel `https://push.exempel.se/upAbc123…`. Den som
   skickar något till den adressen väcker SHA på just den telefonen.
4. **Den som skickar:** här relayn. När ett paket kommer till en brevlåda
   skickar relayn en tom signal till adressen.

Flödet, med förslaget (N1) nedan:

```
Avsändaren ──paket──▶ relayn ──"något nytt"──▶ ntfy-servern (samma VPS)
                                                   │ öppen anslutning
                                                   ▼
                                         ntfy-appen på telefonen
                                                   │ väcker SHA
                                                   ▼
                                    SHA visar "Nytt meddelande"
```

SHA hämtar och dekrypterar ingenting i det läget. Meddelandet hämtas som
vanligt när användaren öppnar appen.

## Fakta

### Läst i repot (2026-12-01, `main` efter #140)

- Relayn har fyra anrop: lämna, hämta, hämta efter en markör och
  `POST /v2/fetch` (`relay/README.md:55-58`). Den gör inga egna anrop utåt.
- Brevlåde-ID:t är 16 byte och byts varje dygn, per kontakt och riktning
  (0004 §3). Appen hämtar dagens, gårdagens och förrgårdagens
  (`lib/features/chat/messaging_service.dart:220-232`).
- Den som har en brevlådas ID kan redan hämta paketen och se när de kom
  (`relay/README.md`, "Vad markören visar").
- nginx står framför relayn, utan loggar (`relay/DRIFT.md`, avsnitt 3).
- Valvet går inte att använda medan telefonen är låst på Android 12 och
  senare (0023, "Fakta"). SHA kan alltså inte ta emot ett meddelande då,
  men det kan visa en fast notis.
- Appen har i dag `CAMERA`, `INTERNET`, `USE_BIOMETRIC` och `RECORD_AUDIO`
  (`android/app/src/main/AndroidManifest.xml`), och CI stoppar andra
  (`.github/scripts/check-manifest.py`).
- Texten "skickar inga notiser" om servern står i
  `lib/l10n/technical_sv.dart:73`. Övriga texter som säger att det inte
  finns notiser listas i 0023, "Fakta".

### Läst på nätet (2026-12-01)

- **Flutter-paketet `unifiedpush`** 6.2.1 (pub.dev, 2026-11-25),
  Apache-2.0. Det drar in `unifiedpush_android` 3.5.1,
  `unifiedpush_linux`, `unifiedpush_platform_interface` 4.1.0 och
  `unifiedpush_storage_interface`.
- **`unifiedpush_android` 3.5.1** (paketarkivet): `compileSdk` 36,
  `minSdk` 16, och Android-biblioteket
  `org.unifiedpush.android:connector:3.3.6` samt
  `androidx.lifecycle:lifecycle-runtime-ktx:2.6.1`. Manifestet lägger till
  `INTERNET` och en tjänst som inte är exporterad.
- **`connector` 3.3.6** (Maven Central, pom och källkod):
  - beror på `kotlin-stdlib` 2.2.10 och **`com.google.crypto.tink:tink`
    1.24.0** (Googles kryptobibliotek, för kryptering av push enligt
    Web Push);
  - ett push-meddelande har fälten `content` och `decrypted`, så ett
    okrypterat meddelande går också fram. VAPID-nyckeln är valfri;
  - sparar adressen och sina nycklar i en egen SQLite-databas
    (`unifiedpush-connector`), utanför SHA:s valv;
  - har 32 anrop till `Log`. Vad de skriver är **ej läst** rad för rad.
- **ntfy-servern** 2.38.3 (GitHub, `docs/config.md`,
  `docs/subscribe/phone.md`, `LICENSE`):
  - licens Apache-2.0 eller GPLv2. Den körs som ett eget program på
    servern och följer inte med i APK:n;
  - sparar som standard meddelanden **i minnet i 12 timmar**. Med
    `cache-duration: 0` sparas inget, och ett meddelande går bara till den
    som är ansluten just då. `cache-file` skriver till disk och ska inte
    sättas;
  - UnifiedPush-ämnen börjar med `up`, och den som skickar behöver få
    skriva till dem utan konto;
  - loggar på nivån `info` som standard. Loggen har ett fält `visitor_ip`,
    och raden "Connection closed with HTTP …" skrivs på `info`
    (`server/server.go`, `server/visitor.go`). **ntfy skriver alltså
    IP-adresser i loggen** om man inte stänger av det;
  - håller IP-adresser i minnet för sina spamgränser, som relayn;
  - ntfy-appen från F-Droid har ingen Firebase och håller alltid en egen
    anslutning öppen, med en fast notis från ntfy.

### Ej verifierat

- Inget av detta är provat, varken på en telefon eller på en server.
- UnifiedPush-standarden på unifiedpush.org och ntfy:s sidor på
  docs.ntfy.sh är spärrade i molnmiljön. Standarden är läst bara genom
  källkoden till `connector` 3.3.6, och ntfy genom filerna på GitHub.
- Att ntfy-appen använder den server som står som "standardserver" i
  appen när SHA anmäler sig (från minnet).
- Att ntfy går att köra utan att någon IP-adress hamnar på disk. Det måste
  provas, med ett test som det relayn har (`relay/logging_test.go`), innan
  något lovas.
- Att `cache-duration: 0` fungerar med ntfy-appen, och vad som händer med
  en signal som kommer medan telefonen saknar nät.
- Batteriet med ntfy-appen igång: **ej mätt**. Tillverkarnas
  batterisparlägen (Samsung, Xiaomi) kan stoppa ntfy.
- Hur ntfy-appen själv hanterar sin anslutning när telefonen byter nät.
- Att vem som helst som kan ämnets namn kan läsa det i ntfy (från minnet).
- Att notisen kommer fram med låst telefon och stängd app. Förslaget
  bygger på det, men tillverkarnas batterisparlägen kan stoppa också
  SHA:s mottagare, inte bara ntfy.
- Från minnet: byter användaren standardserver i ntfy-appen till SHA:s
  server anmäler sig också användarens andra appar med UnifiedPush där.
  Servern ser då dem, och de slutar få notiser, eftersom bara relayn får
  skicka. Måste provas, och annars stå i texten i appen.

## Alternativ

- **(N0) Vänta vidare.** Inga notiser. Inget ändras.
- **(N1) UnifiedPush med ntfy på samma VPS som relayn.** Rekommenderas.
  - Ägaren driver båda. Ingen ny tredje part kommer till. Den som hyr ut
    VPS:en ser redan trafiken till servern (hotmodellen), och ser då också
    anslutningen dygnet runt.
  - Relayn skickar bara till den egna ntfy-servern, på `127.0.0.1`. Den
    behöver aldrig ringa upp en adress som någon annan har valt.
  - Användaren måste installera ntfy-appen (F-Droid eller GitHub) och
    skriva in serverns adress i den.
  - Kräver G2 (servern), mer drift (ett program till att uppdatera) och
    mer minne på VPS:en.
- **(N2) UnifiedPush med vilken distributör och server som helst**, till
  exempel ntfy.sh eller användarens egen.
  - Enklare för den som redan har ntfy.
  - Men en tredje part ser då telefonens IP-adress och när det kommer
    meddelanden. Och relayn måste ringa upp adresser som telefonen har
    skickat in, vilket kan missbrukas för att få relayn att anropa andra
    servrar.
  - Rekommenderas inte nu. Kan läggas till senare för den som vet vad den
    gör.
- **(N3) Ingen push-tjänst: SHA håller själv en anslutning öppen** med en
  förgrundstjänst. Det liknar (C) i 0023, som ägaren valde att vänta med.
  ((C) föreslog minst 1 minut mellan hämtningarna i bakgrunden och paus
  när telefonen är låst.)
  - Ingen extra app och ingen ny tjänst på servern.
  - Men en fast notis från SHA, stopp efter 6 timmar på Android 15 och
    senare, och inga notiser medan telefonen är låst på Android 12 och
    senare.
  - Servern ser när telefonen används och dess IP-adress under den tiden
    (0023, "Vad servern ser med (C)"), men inte dygnet runt.
- **(N4) Hämta då och då i bakgrunden** (WorkManager, tidigast var 15:e
  minut).
  - Ett nytt beroende, sena notiser, och fungerar inte med låst telefon på
    Android 12 och senare (valvet).
  - Rekommenderas inte.
- **(N5) Googles push (FCM).** Avvisat i "Målet" och i 0002. Tas inte upp.

| | Extra app | Tredje part | Fungerar med låst telefon | Fast notis | Nytt på servern |
| --- | --- | --- | --- | --- | --- |
| (N1) | ntfy | Nej | Ja (ej provat) | Från ntfy | ntfy + push i relayn |
| (N2) | Valfri | Ja | Ja (ej provat) | Från distributören | Push i relayn, utåt |
| (N3) | Nej | Nej | Nej (Android 12+) | Från SHA | Inget |
| (N4) | Nej | Nej | Nej (Android 12+) | Nej | Inget |

## Förslaget i detalj (N1)

### Hur relayn vet vart signalen ska

Relayn måste veta vilken adress som hör till vilken brevlåda. Två sätt:

- **(R1) Telefonen anmäler sina brevlådor.** Rekommenderas. När SHA är
  öppet skickar det sina inkommande brevlådor för de närmaste dygnen
  tillsammans med adressen. Relayn håller listan i minnet, aldrig på
  disk. En anmälan glöms 48 timmar efter att brevlådans dygn är slut,
  alltså när inga paket kan ligga kvar i den.
- **(R2) Avsändaren skickar med mottagarens adress.** Då måste varje
  kontakt få veta din push-adress, och den är densamma hos alla dina
  kontakter. Två kontakter kan då se att de pratar med samma person.
  Rekommenderas inte.

Med (R1):

- Appen anmäler bara när den är öppen: dagens brevlådor och de för
  kommande dygn. Förslag: **dagens och 3 dygn framåt** (fråga 4). Öppnas
  SHA inte på så länge tar de anmälda brevlådorna slut, och notiserna
  slutar tills appen öppnas igen. Fler dygn ger notiser längre, men
  servern får då veta mer i förväg.
- Blockerade och borttagna kontakters brevlådor anmäls inte.
- Relayn tar bara emot adresser på den egna push-servern. Allt annat
  avvisas.
- **Vem som får anmäla.** Den som kan en brevlådas ID kan anmäla en egen
  adress till den, till exempel kontakten, som kan räkna ut ID:t också
  för kommande dygn. Att läsa tiderna på det sättet ger inget nytt: samma
  person kan redan hämta brevlådan. Men anmälan får inte gå att förstöra.
  Förslag (fråga 39 till kryptoexperten):
  - en brevlåda kan ha några få adresser (förslag: högst 4), och en ny
    anmälan ersätter aldrig en annan;
  - en avanmälan måste innehålla adressen själv, som bara telefonen och
    servern kan;
  - är platserna fulla avvisas nya anmälningar. En kontakt kan då fylla
    platserna i förväg och på så sätt stänga av notiserna för sin egen
    chatt. Det går inte att hindra utan konton, och meddelandena kommer
    ändå fram när appen öppnas.
- **Högst en signal per telefon och minut** (förslag). Då ser nätet och
  ntfy-appen inte hur många paket som kom, till exempel de upp till 20
  bitarna i en bild. Relayn ser alla paket ändå.
- Signalen är tom. Den bär inget brevlåde-ID, inget antal och ingen tid.

### Vad SHA gör när signalen kommer

- Visar notisen **"Nytt meddelande"**. Inget annat.
- Hämtar inte, dekrypterar inte och rör inte valvet. "Appen hämtar
  själv, bara när den är öppen" i "Målet" stämmer fortfarande. Men det är
  nytt att en liten del av SHA körs medan appen är stängd, när ntfy-appen
  väcker den.
- Därför bör det också fungera med låst telefon, på alla
  Android-versioner (ej provat).
- Därför vet SHA inte heller vem som skrev eller om paketet går att
  läsa. En notis kan i sällsynta fall komma utan att det finns något nytt
  att visa (ett trasigt eller upprepat paket).

### Vad notisen visar

Samma regler som "Visa inte innehåll" i 0023, men här är det det enda
läget:

- Bara texten **"Nytt meddelande"**. Aldrig namn, text, antal eller
  kontaktens id. SHA har dem inte ens när notisen visas, eftersom inget
  har hämtats.
- Samma notis uppdateras, i stället för en ny varje gång.
- Inget på låsskärmen (`VISIBILITY_SECRET`), som i 0023 (fråga 6 nedan).
- Ett tryck öppnar SHA, och app-låset frågar som vanligt. Chattlistan
  visas.
- Notisen tas bort när SHA öppnas, när notiser stängs av, vid "Radera alla
  chattar" och när identiteten återställs.
- Valen "Visa namn" och "Visa namn och text" finns inte. De skulle kräva
  att SHA hämtar och dekrypterar i bakgrunden.

### Av från början

- Notiser är avstängda tills användaren slår på dem under Inställningar.
- När de slås på förklarar SHA vad servern då får veta (se texterna), och
  ber om `POST_NOTIFICATIONS` på Android 13 och senare.
- När de stängs av avanmäler SHA sig hos ntfy-appen och hos relayn.
- När identiteten återställs avanmäler SHA sig också, och notiser är
  avstängda igen. Slås de på efteråt får SHA en ny push-adress. Men
  ntfy-servern ser samma ntfy-app och ofta samma IP-adress, och kan
  koppla ihop den gamla och den nya identiteten (fråga 32).

## Vad servern och push-tjänsten ser

Med (N1) är relayn och ntfy-servern samma maskin och samma ägare. Det
som den ena ser kan den andra också se.

| Vem | Ser i dag | Ser dessutom med (N1) |
| --- | --- | --- |
| **Relayn** | Brevlåde-ID, paketets storlek, när det kom, IP-adressen hos den som lämnar eller hämtar | Vilka brevlådor som hör till samma push-adress, alltså **samma telefon**. Också brevlådor för kommande dygn. När en **kontakt** lämnar ett paket: att kontaktens IP-adress skriver till just den telefonen |
| **ntfy-servern** | – | **Telefonens IP-adress dygnet runt**, också när SHA är stängt, och varje gång den byter nät. När varje signal skickas, alltså **när telefonen får meddelanden** (högst en per minut). Att telefonen har ntfy och vilka ämnen den lyssnar på |
| **Den som driver servern** (båda tillsammans) | Det relayn ser | Kan **följa en telefon från dag till dag**, fast brevlådorna byts varje dygn, och koppla den till en IP-adress hela tiden. Kan räkna telefonens kontakter (en inkommande brevlåda per kontakt och dygn) |
| **Någon på nätet** (operatören, wifi, den som hyr ut VPS:en) | Att telefonen pratar med servern när SHA är öppet | Att telefonen har en anslutning till servern hela tiden, och när det kommer något på den. Den som ser båda telefonernas nät kan para ihop avsändarens uppladdning med mottagarens signal, också när mottagarens app är stängd |
| **Andra appar på telefonen** | – | ntfy-appen ser att SHA är anmält och när signalerna kommer. Appar med tillgång till notiser ser "Nytt meddelande" från SHA |

Ingen av dem ser **vad som står** i meddelandena eller kontakternas namn.
**Vem** som skrev ser servern inte utöver IP-adress och tid, på samma
sätt som i dag (hotmodellen). Signalen är tom, och notisens text skapas i
telefonen.

Det som blir sämre, sagt rakt:

- **Krav 4 i 0004 §3 gäller inte längre mot servern** för den som har
  notiser på. Brevlådorna byts varje dygn för att servern inte ska kunna
  koppla ihop dem. Push-adressen är densamma dag efter dag och kopplar
  ihop dem ändå. Snabbläget (0016) släpper redan samma krav, och
  hotmodellen säger att servern kan följa en konversation genom det Olm
  lämnar i klartext. Men här blir det säkert och enkelt för servern.
- **IP-adressen dygnet runt.** I dag ser servern den bara när SHA är
  öppet. En VPN döljer adressen men inte mönstret. Tor via Orbot (0019)
  gäller SHA:s egna anrop, inte ntfy-appens.
- **Det gäller också dina kontakter,** som inte själva har valt notiser
  (samma sak som i 0016). Deras brevlådor till dig hör till den telefon
  servern känner igen. När de skriver till dig ser servern deras
  IP-adress lämna ett paket till en telefon som den kan följa och har
  IP-adressen till dygnet runt. Har båda notiser på kan servern följa
  båda telefonerna och se att de skriver till varandra.
- **Nästan ett konto.** En fast push-adress med en lista brevlådor
  fungerar som ett namnlöst konto hos servern, fast "Målet" säger "inga
  konton". Det finns inget lösenord och inget namn, och det försvinner
  när notiser stängs av, men servern kan känna igen telefonen.
- **Mer att lita på.** ntfy är ett stort program som SHA inte har
  granskat. Ett fel där kan avslöja tider och IP-adresser, men inte
  innehåll.
- **Mer i RAM på servern:** listan över brevlådor per push-adress. Den som
  kommer åt serverns minne får den.

Det som inte ändras: kryptot, vad som finns i paketen, och att servern
inte kan läsa något. Den som inte slår på notiser får ingen push-adress
och ingen anslutning dygnet runt, men påverkas ändå när den skriver till
någon som har notiser på (se ovan).

## Inställningar på servern (förslag, för `relay/DRIFT.md`)

Inget av detta är provat.

- ntfy bakom samma nginx som relayn, på ett eget namn, utan loggar.
- `cache-duration: 0`, eller några minuter om 0 inte fungerar. Ingen
  `cache-file`, inga bilagor, ingen e-post, ingen `upstream-base-url`
  (den skulle skicka vidare till ntfy.sh), ingen Firebase.
- Loggen avstängd eller till `/dev/null`, och ett prov som visar att ingen
  IP-adress hamnar på disk eller i journald.
- Utifrån får telefonen bara lyssna. Bara relayn får skicka, på
  `127.0.0.1`. Då kan ingen annan skicka falska signaler.
- Ingen swap, som för relayn (`relay/DRIFT.md`, avsnitt 1).

## Det här skulle ändras (när det byggs)

- **Relayn:** ett anrop för att anmäla och avanmäla brevlådor, en lista i
  minnet, och ett eget anrop till ntfy på `127.0.0.1`. Bara Go:s
  standardbibliotek. Tester för att inget hamnar i loggen, att bara den
  egna push-servern godtas, och spamgränser.
- **Appen:** en mottagare i Kotlin för UnifiedPush, en notiskanal, och
  sidan under Inställningar. Mottagaren måste vara exporterad så att
  ntfy-appen når den, och ska bara godta signaler med rätt hemlig kod
  (token) från anmälan.
- **Manifestet och `check-manifest.py`:** `POST_NOTIFICATIONS`.
- **Dokument:** "Målet" i `CLAUDE.md`, 0002, hotmodellen, `relay/README.md`,
  `relay/DRIFT.md`, integritetspolicyn, `docs/data-safety.md`,
  butikstexterna, README, ändringsloggen, testprotokollet och
  "Teknisk information" i appen.

### "Målet" i `CLAUDE.md` (förslag, ägaren beslutar)

I dag: "Relay v1: bara lämna och hämta, inga konton, ingen push, ingen
FCM."

Förslag: "Relay v1: bara lämna och hämta, inga konton, ingen FCM. Push
bara för den som själv slår på notiser, och bara som en tom signal genom
ägarens egen ntfy-server (0024)."

Meningen "bara lämna och hämta" stämmer då inte helt: relayn tar också
emot anmälningar och gör ett eget anrop till ntfy. Ägaren kan vilja skriva
det rakare. Ägaren godkände meningen som den står 2026-12-03, och den
skrevs in i `CLAUDE.md` samma dag.

## Nya beroenden

Tre vägar för appen:

| Väg | Nya beroenden | För | Emot |
| --- | --- | --- | --- |
| **(B1) Egen Kotlin-kod efter standarden** | Inga | Samma linje som valvet, låset och 0023. Ingen Tink, ingen extra loggning | Claude skriver och underhåller protokollet själv. Standarden är inte läst i original än |
| **(B2) `org.unifiedpush.android:connector` 3.3.6** i egen Kotlin | `connector` 3.3.6, `tink` 1.24.0 (Apache-2.0) | Skrivet av dem som äger standarden | Googles kryptobibliotek i APK:n fast det inte används, en databas utanför valvet, 32 loggrader att läsa |
| **(B3) Flutter-paketet `unifiedpush` 6.2.1** | Som (B2) plus fyra Dart-paket och `lifecycle-runtime-ktx` 2.6.1 | Minst egen kod | Mest ny kod i APK:n. Startar Dart i bakgrunden, vilket förslaget inte behöver |

Rekommenderas: **(B1)**, om standarden går att läsa i original innan
bygget. Annars (B2). Push-signalen är tom, så Web Push-krypteringen och
Tink behövs inte (fråga 37 till kryptoexperten).

Alla tre är Apache-2.0, som går att dela ut under AGPL-3.0 (0012).
ntfy-appen är en egen app som användaren installerar själv. Den följer
inte med SHA.

På servern: ntfy som eget program. Relayn får inga nya Go-paket.

## Texter i appen (förslag, ägaren godkänner)

- Rubrik: **Notiser**
- Reglage: **Visa en notis när det kommer något nytt**
- Förklaring: "Notisen säger bara 'Nytt meddelande'. Den visar aldrig
  namn eller text."
- Innan de slås på: "För notiser behövs appen ntfy. Den håller en
  anslutning öppen till servern hela tiden, också när SHA är stängt.
  Servern ser då telefonens IP-adress dygnet runt och när du får
  meddelanden. Den kan också se vilka brevlådor som är dina, och känna
  igen din telefon när någon skriver till dig. Den kan fortfarande inte
  läsa något."
- Knappar: **Slå på** och **Avbryt**
- Utan ntfy: "Installera appen ntfy och skriv in serverns adress där.
  Kom sedan tillbaka hit."
- Fel server i ntfy: "ntfy är inställd på en annan server. SHA skickar
  bara notiser genom sin egen server."
- Notisen: **Nytt meddelande**

## Testa (när det byggs)

- Relayn: enhetstester, och ett lasttest med många anmälda brevlådor.
- Appen: tester för mottagaren (fel token avvisas, notisen har bara den
  fasta texten) och en mutation per ny regel.
- På riktigt, bara ägaren: två telefoner och den riktiga servern. Låst
  telefon, stängd app, byte mellan wifi och mobilnät, omstart, en natt
  med batterisparläge. Nya steg i `docs/testprotokoll.md`.

## Rekommendation

1. **(N1)** med **(R1)**, **(B1)** och bara notisen "Nytt meddelande".
2. **Bygg först efter G2**, när relayn kör på en riktig VPS. Utan server
   finns inget att prova mot.
3. **Kryptoexperten först för alla andra än ägaren.** Bygget får göras för
   ägarens egna telefoner (intern prototyp), märkt `OGRANSKAT (0024)`.
   Punkten ställs under "Före första utdelning": ingen annan får notiser
   förrän kryptoexperten har svarat på frågorna nedan.
4. Avstängt från början, med en tydlig text om vad servern får veta.

Vill ägaren inte ändra "Målet" eller inte släppa krav 4 mot servern är
(N0) rätt val.

## Frågor till kryptoexperten (G6)

**Kräver granskning av kryptoexpert.** Ingen kryptografi ändras och inget
i `lib/crypto/`, men metadata ändras. Frågorna står också i
`docs/granskning/fragor.md`, 32–39.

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

## Ägaren beslutar

Besvarade 2026-12-03, se "Ägarens beslut" överst. Frågorna står kvar som
de ställdes.

1. **Alternativ:**
   - [ ] (N0) vänta vidare;
   - [ ] (N1) UnifiedPush med ntfy på samma VPS (rekommenderas);
   - [ ] (N2) UnifiedPush med valfri server;
   - [ ] (N3) egen anslutning i SHA (0023 (C));
   - [ ] (N4) hämtning i bakgrunden.
2. Hur relayn får adressen: (R1) telefonen anmäler sina brevlådor
   (rekommenderas), eller (R2) avsändaren skickar med den?
3. Godkänns att krav 4 i 0004 §3 släpps mot servern för den som slår på
   notiser, och att det står under "Före första utdelning" tills
   kryptoexperten har svarat? Ja eller nej.
4. Hur många dygn framåt anmäls brevlådorna, utöver dagens? Förslag: 3.
5. Bara notisen "Nytt meddelande", utan val för namn eller text, och
   ingen hämtning i bakgrunden? Ja eller nej. Rekommenderas: ja.
6. Låsskärmen: ingenting från SHA, eller "Nytt meddelande"?
   Rekommenderas: ingenting. (Då syns notisen först när telefonen låses
   upp. Att den ändå låter eller vibrerar är ej provat.)
7. Väg för appen: (B1) egen Kotlin utan beroenden (rekommenderas), (B2)
   `connector` 3.3.6 med `tink` 1.24.0, eller (B3) `unifiedpush` 6.2.1?
8. Godkänns behörigheten `POST_NOTIFICATIONS`? Ja eller nej.
9. Godkänns ntfy som ett eget program på VPS:en, med inställningarna
   ovan? Ja eller nej. (Ägaren installerar, Claude hjälper steg för steg.)
10. Godkänns meningen i "Målet" ovan? Ja eller nej, eller en egen
    formulering.
11. Godkänns texterna i appen ovan? Ja eller nej.
12. När byggs det: efter G2 för ägarens egna telefoner, märkt
    `OGRANSKAT (0024)` (rekommenderas), eller först efter kryptoexpertens
    svar?

## Källor (lästa 2026-12-01)

- pub.dev: https://pub.dev/api/packages/unifiedpush,
  https://pub.dev/api/packages/unifiedpush_android och
  https://pub.dev/api/packages/unifiedpush_platform_interface, med `/score`
  för licenserna, och paketarkivet för `unifiedpush_android` 3.5.1
  (`android/build.gradle.kts`, manifestet).
- Maven Central:
  https://repo1.maven.org/maven2/org/unifiedpush/android/connector/3.3.6/
  (`connector-3.3.6.pom` och `connector-3.3.6-sources.jar`).
- ntfy på GitHub (grenen `main`, server 2.38.3):
  - https://raw.githubusercontent.com/binwiederhier/ntfy/main/docs/config.md
  - https://raw.githubusercontent.com/binwiederhier/ntfy/main/docs/subscribe/phone.md
  - https://raw.githubusercontent.com/binwiederhier/ntfy/main/server/server.go
  - https://raw.githubusercontent.com/binwiederhier/ntfy/main/server/visitor.go
  - https://raw.githubusercontent.com/binwiederhier/ntfy/main/LICENSE
- Spärrade i molnmiljön, **ej lästa**: unifiedpush.org (standarden),
  docs.ntfy.sh, codeberg.org (UnifiedPush källkod) och f-droid.org.
