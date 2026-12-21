# SHA relay v1

En liten server som tar emot krypterade paket och lämnar ut dem igen.
Den gör bara två saker: **lämna** ett paket i en brevlåda och **hämta**
brevlådans paket. Beslutet bakom den finns i
[docs/decisions/0002-transport-v1.md](../docs/decisions/0002-transport-v1.md).

> **Inte driftsatt.** Ingen server är hyrd och inget är publicerat (G2 i
> [`docs/ROADMAP.md`](../docs/ROADMAP.md)). Appen skickar och hämtar via
> relayn sedan P6; hur ägaren sätter upp den står i
> [`docs/prototyp.md`](../docs/prototyp.md).

- Bara Gos standardbibliotek, inga andra beroenden.
- Paket ligger bara i RAM. Relayn skriver inga filer; loggraderna (utan
  identifierare) går till stderr och hamnar där driften skickar den.
- Servern dekrypterar ingenting och läser inte paketen, bara deras längd.

## Köra lokalt

Kräver Go 1.26 eller senare (`go.mod`). CI kör Go 1.27.4.

```sh
cd relay
go run .                       # lyssnar på 127.0.0.1:8080
go vet ./... && go test -race ./...
```

Prova med curl:

```sh
ID=00112233445566778899aabbccddeeff
head -c 322 /dev/urandom > paket.bin
curl -i --data-binary @paket.bin http://127.0.0.1:8080/v1/mailbox/$ID   # 204
curl -s http://127.0.0.1:8080/v1/mailbox/$ID | wc -c                    # 326 (4 + 322)
curl http://127.0.0.1:8080/healthz                                      # ok
```

Flaggor (`go run . -h`):

| Flagga | Standard | Betyder |
| --- | --- | --- |
| `-addr` | `127.0.0.1:8080` | Adress att lyssna på. Låt den vara lokal och lägg en TLS-proxy framför. |
| `-trusted-proxies` | tomt | Proxyadresser (IP eller CIDR, kommaseparerade) vars `X-Forwarded-For` används. Tomt = aldrig. |
| `-rate-limit` | `120` | Anrop per klient och minut. |
| `-max-waiting` | `2000` | Hämtningar som får vänta samtidigt (`/v2/fetch`). `0` = ingen väntar. |
| `-max-waiting-per-client` | `50` | Hämtningar som får vänta samtidigt per klient. |
| `-max-packets-per-mailbox` | `1000` | Paket per brevlåda, högst 65 535. |
| `-max-mailbox-mib` | `8` | MiB per brevlåda. |
| `-max-total-mib` | `512` | MiB för alla paket tillsammans. |
| `-push-base` | tomt | Notiser (F35, 0024): den egna ntfy-serverns publika adress, `https://…/`. Tomt = inga notiser, och anropen under `/v2/push/` finns inte. |
| `-push-local` | `http://127.0.0.1:2586` | Där relayn når samma ntfy-server. Bara en adress på maskinen själv godtas. |
| `-push-token-file` | tomt | Fil med den token relayn skickar till ntfy med (`Authorization: Bearer`). |

## API

| Anrop | Svar |
| --- | --- |
| `POST /v1/mailbox/{id}` med paketet som råa byte i kroppen | `204` sparat · `400` fel ID eller tom kropp · `413` för stort · `429` spamgräns · `507` fullt |
| `GET /v1/mailbox/{id}` | `200` med alla paket, äldst först · `400` fel ID · `429` spamgräns |
| `GET /v1/mailbox/{id}?after={markör}&instance={instans}` | `200` med paketen efter markören · `400` fel ID, markör eller instans · `429` spamgräns |
| `POST /v2/fetch` med flera brevlådor i kroppen (se nedan) | `200` med de nya paketen, direkt eller efter en väntan · `400` fel i kroppen · `413` för stor kropp · `429` spamgräns |
| `GET /healthz` | `200` och `ok` |
| `POST /v2/push/register` (bara med `-push-base`, se nedan) | `200` med antal godtagna och avvisade · `400` fel i kroppen · `403` adressen är inte på den egna push-servern · `413` för stor · `429` spamgräns |
| `POST /v2/push/unregister` (bara med `-push-base`) | `204` · `400` · `403` · `429` |

Allt annat ger `404`, eller `405` för fel metod på en känd sökväg, även
`HEAD`.

- **`{id}`** är brevlåde-ID:t som hex: exakt 32 tecken (16 byte, se
  `lib/crypto/src/olm_wire_format.dart`). Stora och små bokstäver betyder samma
  brevlåda.
- **Svarsformat för `GET`** (`application/octet-stream`): för varje paket
  4 byte längd (big-endian), sedan paketets byte. Inga paket ger en tom kropp.
- **Okänd och tom brevlåda ger samma svar:** `200`, samma huvuden och tom
  kropp, så att ingen kan se om ett ID har använts.
- **Hämtning raderar inget.** Paketen ligger kvar tills de går ut, så appen
  måste själv känna igen dubbletter. Det gör den redan: `MessageStore.add`
  tar bara emot samma meddelande-ID en gång.
- **Markören** (0016, F25a): varje paket får vid ankomsten en markör, tiden
  sedan relayn startade i mikrosekunder, alltid större än förra paketets i
  hela relayn. Relayn har också en slumpad **instans** (8 byte) som byts vid
  varje start. Varje `200` på `GET` har `Sha-Cursor` (markören att fråga
  med nästa gång: det sista paketets, eller `after` om inget kom, 0 vid en
  annan instans) och
  `Sha-Instance`, båda som 16 hex-tecken. Med `after` och `instance` (båda
  eller ingen) lämnas bara paket efter markören ut. Är instansen en annan
  än den här starten lämnas allt ut, eftersom paketen ändå försvann vid
  omstarten. Utan dem är svaret som förut. En okänd och en tom brevlåda ger
  samma svar också med markör.
- **Vad markören visar:** den som har brevlådans ID ser när varje paket
  kom fram, på mikrosekunden, och hur länge relayn har varit igång.
  Instansen visar att relayn har startat om. Instansen är densamma för
  alla klienter och kopplar inte ihop dem.
- **Alla svar** har `Cache-Control: no-store`.

### Samlad hämtning med väntan: `POST /v2/fetch` (0016 (B4), F25b)

Flera brevlådor i ett anrop, och relayn kan hålla svaret tills ett paket
kommer. Det är fortfarande bara att hämta: relayn kontaktar aldrig appen,
den svarar bara senare. Inga konton, ingen push.

Kroppen i anropet (`application/octet-stream`, heltal big-endian):

| Fält | Byte | |
| --- | --- | --- |
| version | 1 | `1` |
| väntan | 1 | sekunder att vänta om inget är nytt, 0–25 |
| antal | 2 | brevlådor, 1–256 |
| instans | 8 | instansen markörerna kommer från (0 första gången) |
| per brevlåda | 16 + 8 | brevlåde-ID och markör (0 = allt) |

Svaret:

| Fält | Byte | |
| --- | --- | --- |
| instans | 8 | den här startens |
| väntade | 1 | `1` normalt, `0` om appen bad om väntan men relayn svarade direkt ändå |
| per brevlåda med nya paket | 16 + 8 + 2 | brevlåde-ID, ny markör, antal paket |
| per paket | 4 + n | längd och paketet, som i `GET` |

- **Brevlåde-ID:na står i kroppen,** inte i adressen. En proxy som loggar
  adresser får dem alltså inte, men relayn ser dem tillsammans (se "Vad
  servern ser").
- **Finns det något nytt** i någon av brevlådorna svarar relayn direkt.
  Annars väntar den tills ett paket lämnas i någon av dem, eller tills
  väntetiden har gått, och svarar då utan brevlådor.
- **Okänd och tom brevlåda ger samma svar:** ingenting. De ser likadana ut
  också medan anropet väntar.
- **Instansen står också i anropet.** 0016 hade den bara i svaret, men då
  skulle markörer från före en omstart dölja nya paket tills appen fått
  ett svar. Är instansen en annan än den här starten räknas alla markörer
  som 0, som i `GET`.
- **Samma brevlåda två gånger** i ett anrop ger `400`.
- **Högst 8 MiB per svar.** Finns det mer slutar svaret mellan två paket,
  och markören för den brevlådan är det sista paketets som kom med. Appen
  frågar igen med de nya markörerna och får resten direkt.
- **Tak för väntande anrop:** 2 000 totalt och 50 per klient (samma
  indelning som spamgränsen). Över taket, och under avstängning, svarar
  relayn direkt med det som finns och `väntade = 0`, inte med `429`: annars
  skulle alla bakom en delad adress stängas ute. Appen ska pausa (30
  sekunder, 0016) efter ett tomt svar med `väntade = 0`, så att det inte
  blir en tät slinga.
- **Spamgränsen** räknar anropet en gång, när det kommer, hur länge det än
  väntar.
- **Avstängning** väcker alla väntande anrop, eftersom väntan (25 s) är
  längre än avstängningens 10 s.
- **Går appen** (anslutningen stängs) släpps platsen direkt.
- **Minne, mätt** (`TestMemoryOfHeldRequests`, Go 1.26, amd64): 2 000
  väntande anrop med 256 brevlådor var tar cirka 67 MiB i relayn, alltså
  cirka 34 KiB per anrop i värsta fall. Med 30 brevlådor per anrop (10
  kontakter) är det betydligt mindre (ej mätt). Anslutningarna och deras
  buffertar i Go:s HTTP-server och i nginx kommer utöver och är inte mätta.
- **Stackarna** för de väntande anropens goroutiner (minst 8 KiB var i en
  riktig server) ingår inte i mätningen, som bara läser heapen.
- **Kända begränsningar:** den som har 40 adresser (eller 40 IPv6-nät) kan
  hålla alla 2 000 platser; då får alla andra svar direkt och pausar. Ett
  anrop utan väntan med 256 brevlådor kostar mer än ett `GET` men räknas
  som ett anrop mot spamgränsen (mätt: låset hålls i upp till cirka 12 ms
  med 1 000 små paket i varje brevlåda).
- **Vad den som frågar får veta:** samma som med `GET` och markör, för de
  brevlådor den kan ID:t till, och dessutom i samma ögonblick som ett paket
  kommer.

## Gränser och varför

| Gräns | Värde | Varför |
| --- | --- | --- |
| Brevlåde-ID | 32 hextecken | `PacketV3.mailboxIdLength = 16` byte. |
| Största paket | 65 740 byte | Paketformat 4 (0029): paketformat 3:s största paket, 65 712 byte, plus det yttre låsets nonce och tagg, 28 byte. Format 3 (0004 §5): huvud 1 + 16 + 1 och det största Olm-meddelandet, 65 694 byte (hinken 65 536, typ 0 och ett kedjeindex på upp till 3 byte). Storleken beror på hinken, Olm-typen och kedjeindex (0004 §4), men relayn kontrollerar bara största längd. Härledningen står i `limits.go`. |
| Tom kropp | avvisas | Ett paket är aldrig tomt. |
| Livslängd | 48 timmar | Appen hämtar dagens, gårdagens och förrgårdagens brevlåda (`inboxMailboxes`), så ett paket hämtas tills det går ut. Paketen raderas automatiskt; städningen körs var 30:e sekund, och utgångna paket lämnas aldrig ut. |
| Paket per brevlåda | 1 000 | En brevlåda är en riktning i en konversation under ett dygn. |
| Byte per brevlåda | 8 MiB | Begränsar storleken på ett `GET`-svar. |
| Totalt minne | 512 MiB | Paketens byte plus en uppskattad kostnad per paket och brevlåda. Varje sparat paket är en kopia av exakt sin egen längd, så det som räknas ligger nära det som faktiskt ligger i minnet (Go rundar varje allokering uppåt till en storleksklass). Taket gäller lagrade paket. Förfrågningar som pågår, spamgränsens tabell och Go-runtimens eget minne kommer utöver; räkna med mer RAM än taket. |
| När ett tak nås | `507`, det nya paketet avvisas | De sparade paketen behålls. Att i stället kasta de äldsta skulle tyst tappa meddelanden; ett avvisat paket kan avsändaren försöka skicka igen. Nackdel: den som kan ett brevlåde-ID kan fylla brevlådan (0002, fråga c). |
| Spamgräns | 120 anrop per minut och klient | Räknas per IPv4-adress och per IPv6-/64 (ett nät får oftast hela /64). `429` med `Retry-After`. Gäller `POST` och `GET` på brevlådor och `/v2/fetch` (inte `/healthz`) och kontrolleras innan något annat läses. |
| Samlad hämtning | 256 brevlådor, väntan högst 25 s, svar högst 8 MiB | 0016, ägarens beslut 2026-11-30 (fråga 7). 256 brevlådor räcker till 85 kontakter med tre brevlådor var. |
| Väntande anrop | 2 000 totalt, 50 per klient | Begränsar minnet och antalet öppna anslutningar. Över taket svarar relayn direkt, utan `429`. |
| HTTP | huvuden 5 s, läsning 30 s, skrivning 2 min, inaktiv 60 s, huvuden högst 8 KiB | Mot långsamma eller hängande anslutningar. Skrivtiden räcker för ett fullt `GET`-svar på 8 MiB om klienten tar emot minst cirka 0,6 Mbit/s. |

### Spamgränsen och IP-adresser

- IP-adressen finns bara i RAM, som nyckel i spamgränsen och i räknaren
  för väntande anrop. I räknaren finns den bara medan klienten har ett
  anrop som väntar (högst 25 sekunder per anrop) och tas bort med det
  sista.
- Varje klients räkneverk gäller en minut. Det raderas vid nästa städning
  efter att minuten har gått, alltså **högst 90 sekunder** efter klientens
  första anrop i fönstret. Ett anrop efter minuten startar ett nytt fönster
  under samma adress, så en adress som anropar minst en gång i minuten finns
  kvar hela tiden, även när anropen kommer från olika telefoner bakom samma
  adress. Adressen är borta senast 90 sekunder efter det sista anropet från
  den.
- Go frigör minnet vid skräpsamling men skriver inte över det.
- Många användare bakom samma VPN-utgång eller operatörs-NAT delar en gräns
  (0002, fråga e).
- Tabellen växer med antalet olika klienter per minut (ungefär 100 byte per
  klient, uppskattat). Den som förfogar över många IPv6-nät kan därför få
  den att växa. Antalet samtidiga anslutningar har inget eget tak i v1.

## IP-adressen bakom en omvänd proxy

Utan `-trusted-proxies` använder relayn TCP-motpartens adress och bryr sig
inte om `X-Forwarded-For`. Bakom en proxy är motparten proxyn själv, så alla
klienter skulle dela en gräns.

Med `-trusted-proxies 127.0.0.1` gäller:
- Kommer anropet från en betrodd proxy läser relayn `X-Forwarded-For` från
  höger till vänster och tar första adressen som inte är en betrodd proxy.
- Allt till vänster om det din egen proxy lade till har klienten själv
  kunnat skriva, och används aldrig.

**Risk:** om relayn går att nå utan att gå via proxyn, eller om en betrodd
adress kan användas av någon annan, kan vem som helst skicka ett falskt
`X-Forwarded-For`. Då kan de välja vilken klient de räknas som: de slipper
sin egen gräns, eller fyller någon annans. Därför:
- Lyssna bara på `127.0.0.1` (standard) eller ett privat nät som bara proxyn
  når.
- Låt proxyn **skriva över** `X-Forwarded-For` med klientens adress, inte
  lägga till. Se nginx-exemplet.
- Ange så smala adresser som möjligt i `-trusted-proxies`.

## Vad servern ser, sparar och inte ser

| | |
| --- | --- |
| **Ser** | Avsändarens och hämtarens IP-adress (eller proxyns), brevlåde-ID, paketets storlek, tidpunkt. Med `/v2/fetch`: alla brevlådor en app hämtar, tillsammans i ett anrop, alltså hur många kontakter appen har och vilka brevlådor som hör till samma telefon (0016, "Vad servern lär sig när brevlådorna hämtas tillsammans"). Det Olm lämnar i klartext: i ett första meddelande (typ 0, tills sessionen har läst ett svar) avsändarens Olm-identitetsnyckel, basnyckeln och mottagarens engångsnyckel; i vanliga meddelanden (typ 1) avsändarens ratchet-nyckel och kedjeindex (`docs/granskning/hotmodell.md`). |
| **Sparar i RAM** | Paketets byte och när det går ut, per brevlåde-ID, i högst 48 timmar. Klientens adress i spamgränsen medan den anropar, och högst 90 sekunder efter dess sista anrop, och i räknaren för väntande anrop medan ett anrop väntar. Vilka brevlådor ett väntande anrop gäller, medan det väntar. Räknare utan identifierare. |
| **Sparar aldrig** | IP-adresser på disk eller i loggar. Brevlåde-ID:n eller paket i loggar. Paket på disk. |
| **Ser inte** | Innehållet: paketen är krypterade, och relayn har inga nycklar. Vem som pratar med vem, utom genom IP och tid, och genom nycklarna ovan: identitetsnyckeln i typ 0 är densamma till alla kontakter och står i QR-koden, och samma ratchet-nyckel i typ 1 binder ihop en konversations brevlådor mellan dygn tills svaret har lästs. |

Vad servern ändå kan lära sig, och vad leverantören och proxyn ser, står i
0002 under "Öppna frågor". **Servern ser IP-adressen.** Den sparar den bara
inte.

## Loggning

Relayn skriver bara till stderr:
- en rad vid start (port, inte adress, och gränserna);
- fel med fasta texter, utan identifierare;
- räknare var 15:e minut och vid avstängning (t.ex. `stored=`,
  `rejected_rate=`, `held=`, `wait_refused=`, antal brevlådor och byte).
  `waiting=` är hur många anrop som väntar just då.

Inga IP-adresser, brevlåde-ID:n eller paket skrivs ut:
- **net/http:s egen fellogg** kan innehålla klientens adress, t.ex. `http:
  panic serving <adress>`. Den är ersatt med en fast text.
- **Panik i en hanterare** fångas utan att värdet loggas.
- **Fel från `net.Listen`** innehåller lyssningsadressen och ersätts också.

Testet `TestLogsHoldNoAddressesOrMailboxIDs` kör hela programmet. Det
gör anrop av alla slag, får net/http att logga ett fel som nämner klienten,
och kontrollerar att varken adresser eller brevlåde-ID:t finns i loggen.

## Exempel: nginx med TLS och utan åtkomstlogg

**Exempel, inte driftsatt.** Byt `relay.example.se` och certifikatsökvägarna.
Starta relayn med `-trusted-proxies 127.0.0.1`.

```nginx
server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name relay.example.se;

    ssl_certificate     /etc/letsencrypt/live/relay.example.se/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/relay.example.se/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    # Hybrid-TLS (0025). Appen väljer X25519MLKEM768 sedan Flutter 3.47.9.
    # Reserven är P-384 och inte X25519, så att ingen anslutning vilar på
    # bara en 256-bitars kurva (0025, "Efter NSA:s varning"). Kräver nginx
    # byggt mot OpenSSL 3.5 eller senare (Debian 13). Ej provat med nginx.
    ssl_ecdh_curve X25519MLKEM768:secp384r1;
    # Inga återupptagna TLS-sessioner: en biljett eller ett sessions-ID
    # skulle låta servern koppla ihop två anrop från samma app, även när
    # IP-adressen har bytts. Appen återupptar aldrig
    # (test/chain/tls_resumption_test.dart), det här gäller andra klienter.
    ssl_session_tickets off;
    ssl_session_cache   off;

    # Ingen åtkomstlogg: varje rad skulle innehålla IP-adress och brevlåde-ID.
    access_log off;
    # nginx fellogg tar med "client: <IP>" även på nivån crit. /dev/null
    # stänger av den helt; skriv en fil i stället om du behöver felsöka.
    error_log /dev/null crit;

    # Största paket, se relay/limits.go. Bufferten lika stor, så att nginx
    # håller kroppen i minnet i stället för att skriva den till en temporär fil.
    client_max_body_size    65740;
    client_body_buffer_size 65740;
    # Skriv inte heller svar till temporära filer på disk.
    proxy_max_temp_file_size 0;

    location /v1/mailbox/ {
        proxy_pass http://127.0.0.1:8080;
        # Skriv över, lägg inte till: klientens egen rubrik ska inte följa med.
        proxy_set_header X-Forwarded-For $remote_addr;
    }
    # Samlad hämtning med väntan (0016, F25b). Relayn håller svaret i
    # högst 25 sekunder, så nginx måste vänta längre än så på relayn (60 s
    # är också nginx standard). Kroppen är högst 6 156 byte.
    location = /v2/fetch {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_read_timeout 60s;
        client_max_body_size 6156;
    }
    location = /healthz {
        proxy_pass http://127.0.0.1:8080;
    }
    # Notiser (F35, 0024), bara om relayn startas med -push-base. Kroppen
    # är högst 9 709 byte (relay/push.go).
    location ~ ^/v2/push/(register|unregister)$ {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header X-Forwarded-For $remote_addr;
        client_max_body_size 9709;
    }
    location / {
        return 404;
    }
}
```

Varje väntande anrop håller två anslutningar öppna i nginx: en till
telefonen och en till relayn. För 2 000 väntande anrop behövs alltså drygt
4 000 anslutningar. Höj därför i `/etc/nginx/nginx.conf` (utanför
`server { … }`), annars tar nginx slut före relayn:

```nginx
worker_rlimit_nofile 16384;
events {
    worker_connections 8192;
}
```

Blocket för `/v2/fetch` och de höjda gränserna är **inte provade** med
nginx (inget nginx fanns där koden skrevs). De ska provas före G2
(`DRIFT.md`, avsnitt 3 och 8).

Även med avstängda loggar ser serverleverantören och proxyn trafiken (0002,
fråga b). Kontrollera också att inget annat på servern loggar
anslutningar: brandvägg, lastbalanserare, leverantörens nätloggar.

### Vad som är provat lokalt

Exemplet ovan provades 2026-11-13 med nginx 1.24 och ett självsignerat
certifikat på samma maskin, då med gränsen 65 581 byte (paketformat 2).
Ändringarna var lokala portar och sökvägar, och fellogg till en fil på nivå
`crit` för att kunna läsa den. Resultat:
- TLS, `POST`, `GET` (även 2 × 65 581 byte), `/healthz` och `404` för okänd
  sökväg fungerade.
- `413` för 65 582 byte stoppades redan i nginx.
- Spamgränsen räknades per klientadress via `X-Forwarded-For`. Ett falskt
  `X-Forwarded-For` från klienten skrevs över och hjälpte inte.
- Båda nginx-loggarna var tomma (0 byte). Relayns logg innehöll varken
  adresser eller brevlåde-ID.
- **Kroppen hålls i minnet:** utan `client_body_buffer_size` lika stor som
  gränsen försökte nginx skriva paketet till en temporär fil på disk. Det
  syntes i felloggen, och raden innehöll klientens adress trots nivån
  `crit`.
- **`proxy_max_temp_file_size 0` är ej verifierat:** testet kunde inte visa
  någon skillnad med eller utan inställningen. Den är kvar enligt nginx
  dokumentation.

**Gränsen 65 740 byte** (paketformat 4, 0029) är inte provad med nginx:
bara relayns egna tester och appens kedjetester har kört den. Provet nedan
gjordes med den förra gränsen.

**Gränsen 65 712 byte** (paketformat 3) provades 2026-11-16 på samma
sätt, med nginx 1.24 och exemplet ovan. Spamgränsen provades inte om.
- Två `POST` med 65 712 byte gav `204`. `GET` gav 131 432 byte
  (2 × (4 + 65 712)), lika med de två paketen.
- `413` för 65 713 byte stoppades redan i nginx: relayn såg inte anropet.
- `/healthz` och `404` fungerade.
- Båda nginx-loggarna var tomma (0 byte), och nginx skrev inga temporära
  filer.

**Inte provat:**
- en riktig server, ett riktigt certifikat och IPv6 utifrån;
- belastning och många samtidiga klienter i drift;
- leverantörens och operativsystemets loggar;
- andra proxyer än nginx.
- `ssl_session_tickets off` och `ssl_session_cache off` (tillagda
  2026-11-30): nginx fanns inte i molnsessionen. Prova med
  `openssl s_client -reconnect` att ingen anslutning säger "Reused".

## Notiser (F35, 0024)

Av från början. Med `-push-base` tar relayn emot anmälningar från appen
och skickar en tom signal till ägarens egen ntfy-server när ett paket kommer
till en anmäld brevlåda. Beslutet och vad servern då får veta står i
[0024](../docs/decisions/0024-notiser-utan-google.md). Hur ntfy sätts upp
står i [`DRIFT.md`](DRIFT.md), avsnitt 9. `OGRANSKAT (0024)`.

- **Anmälan** (`POST /v2/push/register`), alla tal big-endian: version (1
  byte, `1`), längd (2 byte) och push-adressen (UTF-8, högst 1 000 byte),
  antal (2 byte, 1–512) och för varje brevlåda dess ID (16 byte) och hur
  många dygn fram dess dygn är (1 byte, 0–3). Svar `200` med antal
  godtagna (2 byte) och avvisade (2 byte).
- **Bara den egna push-servern:** adressen måste börja med `-push-base`,
  följt av `up` och 12–62 bokstäver, siffror, `-` eller `_`, och kan sluta
  med `?up=1` (ntfy:s UnifiedPush-adresser). Annars `403`. Relayn skickar
  aldrig till adressen själv, bara till ämnet på `-push-local`.
- **Gränser:** högst 4 adresser per brevlåda, 512 brevlådor per adress och
  20 000 par totalt. Vem som helst kan fylla de 20 000 med påhittade
  adresser i upp till 6 dygn; det godtas för testet, och tas upp igen före
  G2. En ny
  anmälan ersätter aldrig en annan, den avvisas. Samma adress igen flyttar
  bara fram tiden.
- **Glöms:** en brevlåda glöms 48 timmar efter att dess dygn är slut, räknat
  från anmälan (dygn 0: efter högst 3 dygn, dygn 3: efter högst 6). Allt
  ligger bara i RAM.
- **Avanmälan** (`POST /v2/push/unregister`): version, längd och adressen.
  Adressen glöms för alla brevlådor. `204` också för en okänd adress.
- **Signalen:** en tom `POST` till `-push-local`/ämnet, med `Cache: no` och
  `Firebase: no`, högst en per adress och minut. Kommer fler paket inom
  minuten blir de en signal när minuten har gått. Den bär inget
  brevlåde-ID, inget antal och ingen tid (ntfy byter den tomma texten mot
  sitt eget "triggered").
- **Loggen** har bara antal (`push_registered`, `push_sent` och så vidare),
  aldrig adress, ämne, token eller brevlåde-ID (`push_test.go`).
