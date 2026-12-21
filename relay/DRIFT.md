# Relayn i drift (F7)

Hur relayn körs på en riktig VPS: härdning, TLS, uppdateringar,
övervakning utan IP-adresser och hur mycket en liten VPS klarar (avsnitt 8).
Att sätta upp den första gången står i
[`docs/prototyp.md`](../docs/prototyp.md) och i [README.md](README.md).
Claude hyr ingen server och hanterar inga lösenord eller nycklar
(`CLAUDE.md`, "Aldrig"): stegen görs av ägaren.

Inget här är provat på en riktig server (G2). Kommandona gäller **Debian
13** och är **ej verifierade** där. Välj Debian 13 och inte Ubuntu 24.04:
Ubuntu 24.04 har OpenSSL 3.0, som inte klarar hybrid-TLS (X25519MLKEM768,
ägarens beslut 2026-12-03 i
[0025](../docs/decisions/0025-kvantresistens.md)). Kommandona på servern körs
som root: skriv `sudo -i` först när du har loggat in som din vanliga
användare.

## 1. Servern

1. **En vanlig användare med SSH-nyckel först.** Skapa en användare med
   `sudo`, lägg din publika nyckel i dess `~/.ssh/authorized_keys` och logga
   in med den i ett nytt fönster innan du stänger av något. Annars kan du
   låsa ute dig själv.
2. **Inloggning bara med SSH-nyckel.** Skriv `PasswordAuthentication no` och
   `PermitRootLogin no` i en egen fil, `/etc/ssh/sshd_config.d/10-sha.conf`:
   filerna där läses före `sshd_config`, och molnavbilder har ofta en egen
   (till exempel `50-cloud-init.conf`) som annars vinner. Kontrollera med
   `sshd -T | grep -E "passwordauthentication|permitrootlogin"` och starta
   om `ssh`.
3. **Brandvägg:** bara 22 (SSH) in tills vidare. 80 (certifikatet) och 443
   (HTTPS) öppnas i avsnitt 3, steg 2, när nginx är inställt utan loggar.
   Öppnas de före det, loggar nginx standardsida adresserna till alla som
   söker igenom nätet, och `rm` skriver inte över det som redan ligger på
   disken.
   ```sh
   apt install ufw
   ufw default deny incoming
   ufw allow 22/tcp
   ufw logging off
   ufw enable
   ```
4. **Säkerhetsuppdateringar automatiskt:** `apt install unattended-upgrades`
   och `dpkg-reconfigure unattended-upgrades`.
5. **Klockan:** `timedatectl` ska visa `System clock synchronized: yes`. Den
   behövs för TLS-certifikatet och för tiderna i loggarna. Relayn räknar
   själv ut när paket går ut med en klocka som inte påverkas av ändringar.
   Står det `no`: `apt install systemd-timesyncd` och
   `timedatectl set-ntp true` (minimala avbildningar kan sakna tjänsten).
6. **Loggar som kan innehålla IP-adresser:** SSH loggar inloggningar med
   adress i journald (`journalctl -u ssh`), och på leverantörers
   avbildningar som har rsyslog även i
   `/var/log/auth.log` (kontrollera med `ls /var/log/auth.log
   /var/log/syslog`). Där finns din egen adress, men också adresser från
   okända som försöker logga in. De som använder appen syns inte där.
   Kontrollera också brandväggens logg (avstängd ovan) och leverantörens
   nätloggar.
7. **Ingen swap.** Har servern swap kan kärnan skriva relayns minne, med
   spamgränsens tabell över IP-adresser, och nginx minne till disk. Det
   bryter löftet att IP-adresser aldrig sparas på disk (0002).
   `swapon --show` ska inte skriva ut något. Gör den det: `swapoff -a`, ta
   bort raden för swap i `/etc/fstab`, och kontrollera att ingen
   systemd-enhet slår på den igen (`systemctl list-units --type=swap`; en
   sådan enhet stängs av med `systemctl mask <enhet>`). Tjänsten nedan har
   dessutom `MemorySwapMax=0`; nginx får samma i avsnitt 3, steg 1. Ej
   provat på Debian 13.

## 2. Relayn som tjänst

Bygg på din dator, med samma Go som i CI (1.27.4, `ci.yml`; `relay/go.mod`
kräver minst 1.26), för serverns processor (`amd64` för de flesta VPS:er,
`arm64` för ARM) och utan C-bibliotek, så att filen fungerar på servern
oavsett din dator. Har servern ARM: byt `GOARCH=amd64` mot `GOARCH=arm64`.
Debian 13:s eget Go (1.24, och 1.25 i backports) räcker inte, så bygg inte
på servern.

```sh
cd relay && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOTOOLCHAIN=local \
  go build -trimpath -o relay . && go version -m relay
```

Kopiera filen till servern som din vanliga användare, och lägg den på plats
som root (root kan inte logga in med SSH, avsnitt 1):

```sh
scp relay användare@relay.example.se:
```
```sh
install -m 0755 /home/användare/relay /usr/local/bin/sha-relay
```

Skapa `/etc/systemd/system/sha-relay.service`:

```ini
[Unit]
Description=SHA relay
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=/usr/local/bin/sha-relay -addr 127.0.0.1:8080 -trusted-proxies 127.0.0.1 -max-total-mib 192
# Go:s skräpsamlare låter minnet växa till ungefär det dubbla av det som
# används. Gränsen här får Go att städa i tid, långt under MemoryMax, så att
# relayn svarar 507 i stället för att stoppas av kärnan (ej mätt).
Environment=GOMEMLIMIT=400MiB
Restart=on-failure
# Relayn nås bara av nginx på samma maskin. Då kan ingen utifrån nå den
# direkt med en påhittad X-Forwarded-For (relay/README.md).
IPAddressDeny=any
IPAddressAllow=localhost
# Inget av relayns minne på disk: ingen swap, ingen kärndump.
MemorySwapMax=0
LimitCORE=0
DynamicUser=yes
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6
RestrictNamespaces=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
# Ett väntande anrop är en öppen anslutning. Go höjer själv sin gräns till
# den hårda, men den sätts här så att den inte beror på systemets standard.
LimitNOFILE=16384
SystemCallArchitectures=native
# Paketen ligger i RAM (-max-total-mib 192 ovan). Lämna marginal uppåt:
# förfrågningar som pågår, spamgränsens tabell och Go:s eget minne kommer
# utöver (relay/README.md). På en server med 1 GB måste också kärnan, nginx,
# sshd, journald, apt och certbot få plats, så 900M vore för mycket.
# MemoryHigh bromsar bara (kärnan återtar minne); MemoryMax dödar tjänsten.
# Väntande hämtningar (/v2/fetch) tar upp till cirka 67 MiB i relayn med
# 2 000 väntande som frågar efter 256 brevlådor var (mätt, relay/README.md).
# Sänk -max-waiting om minnet inte räcker.
# Siffrorna är inte mätta på en VPS: läs av `systemctl status sha-relay`
# efter en vecka och justera.
MemoryHigh=500M
MemoryMax=600M

[Install]
WantedBy=multi-user.target
```

```sh
systemctl daemon-reload
systemctl enable --now sha-relay
systemctl status sha-relay
```

Relayn skriver inga filer. Dess loggrader (start, räknare var 15:e minut)
innehåller varken adresser eller brevlåde-ID (`relay/README.md`,
"Loggning") och hamnar i journald: `journalctl -u sha-relay`.

## 3. TLS

Certifikatet måste komma från en publik CA: appen litar bara på
telefonens egna CA:er.

certbot behöver port 80 för sin utmaning, och nginx-exemplet i
`relay/README.md` pekar på certifikatfiler som inte finns förrän det första
certifikatet är hämtat. Gör därför så här:

Domänen måste peka på servern innan certbot kan hämta certifikatet: en
A-post (och en AAAA-post om servern har IPv6) hos den som sköter din domän.
Kontrollera med `getent hosts relay.example.se` från din dator.

1. Installera och stäng av nginx standardsida och åtkomstloggen för allt.
   Port 80 och 443 är fortfarande stängda i brandväggen (avsnitt 1), så
   standardsidan hinner inte logga några adresser.
   ```sh
   apt install nginx certbot
   rm /etc/nginx/sites-enabled/default
   ```
   Ingen swap för nginx heller (avsnitt 1, steg 7): `systemctl edit nginx`,
   skriv `[Service]` och `MemorySwapMax=0`, spara, och
   `systemctl restart nginx`.
   Väntande hämtningar (`/v2/fetch`) håller två anslutningar var i nginx.
   I `/etc/nginx/nginx.conf`: sätt `worker_rlimit_nofile 16384;` högst upp
   och `worker_connections 8192;` i `events { … }` (`relay/README.md`,
   nginx-exemplet). Ej provat.
   I samma fil: byt `error_log …;` högst upp i filen
   (utanför `http { … }`) mot `error_log /dev/null crit;`. Inuti
   `http { … }`: byt `access_log …;` mot `access_log off;`, och ett
   `error_log …;` där, om det finns, mot `error_log /dev/null crit;`.
2. Lägg till ett block för port 80 som bara svarar på certbots utmaning, i
   `/etc/nginx/sites-enabled/acme.conf`:
   ```nginx
   server {
       listen 80;
       listen [::]:80;
       access_log off;
       error_log /dev/null crit;
       location /.well-known/acme-challenge/ { root /var/www/acme; }
       location / { return 444; }
   }
   ```
   `mkdir -p /var/www/acme && nginx -t && systemctl reload nginx`

   Öppna nu 80 och 443, när nginx inte längre loggar:
   ```sh
   ufw allow 80/tcp
   ufw allow 443/tcp
   ```
   Var nginx redan installerat när portarna öppnades, radera loggarna
   (`rm -f /var/log/nginx/*`) och räkna med att blocken kan ligga kvar på
   disken.
3. Hämta certifikatet utan att certbot ändrar nginx:
   ```sh
   certbot certonly --webroot -w /var/www/acme -d relay.example.se \
     --key-type ecdsa --elliptic-curve secp384r1
   ```
   Nyckeln blir då P-384. Utan de två flaggorna väljer certbot P-256, en
   256-bitars kurva (se "Efter NSA:s varning" i 0025). Kontrollera med
   `openssl x509 -in /etc/letsencrypt/live/relay.example.se/cert.pem -noout -text | grep -E 'ASN1 OID|NIST CURVE'`,
   som ska nämna `secp384r1` och `P-384`. Kommandot är provat på ett eget
   P-384-certifikat, certbot-flaggorna är inte provade.
4. Lägg nu in blocket för port 443 från `relay/README.md` (med din domän) i
   `/etc/nginx/sites-enabled/relay.conf`, och kör
   `nginx -t && systemctl reload nginx`.
   Kontrollera sedan att hybrid-TLS fungerar (0025):
   ```sh
   openssl version
   openssl s_client -groups X25519MLKEM768 -tls1_3 -connect relay.example.se:443 </dev/null 2>&1 | grep -i group
   ```
   `openssl version` ska vara 3.5 eller senare, och den andra raden ska
   nämna X25519MLKEM768. Prova också reserven, som ska nämna secp384r1,
   och att X25519 ensam nekas:
   ```sh
   openssl s_client -groups secp384r1 -tls1_3 -connect relay.example.se:443 </dev/null 2>&1 | grep -i -E 'group|temp key'
   openssl s_client -groups X25519 -tls1_3 -connect relay.example.se:443 </dev/null 2>&1 | grep -i -E 'group|alert'
   ```
   Klagar `nginx -t` på `ssl_ecdh_curve`, är nginx
   byggt mot en äldre OpenSSL: säg till innan du tar bort raden. Ej provat.
5. Förnyelsen: certbot lägger själv in en timer. Låt certbot ladda om nginx
   efter en förnyelse, och prova med brandväggen som den är:
   ```sh
   echo 'deploy-hook = systemctl reload nginx' >> /etc/letsencrypt/cli.ini
   systemctl list-timers | grep certbot
   certbot renew --dry-run --run-deploy-hooks
   ```
   `--run-deploy-hooks` gör att provet också laddar om nginx. Utan den
   flaggan hoppar `--dry-run` över omladdningen.

Går förnyelsen inte igenom slutar certifikatet att gälla efter 90 dagar, och
då når appen inte relayn: appen litar bara på publika CA:er.

## 4. Uppdateringar

- **Relayn:** bygg en ny fil (avsnitt 2), kopiera den och kör
  `systemctl restart sha-relay`. **En omstart raderar alla paket som inte
  har hämtats** (0002, fråga f): avsändarens app har redan visat dem som
  skickade. Gör det när få skriver, och säg till de som provar.
- **Go:** följ Gos säkerhetsutgåvor och bygg om. Dependabot följer inte Go
  själv.
- **nginx och systemet:** kommer med `unattended-upgrades`. Ett undantag:
  eftersom `nginx.conf` är ändrad (avsnitt 3) kan en nginx-uppdatering som
  också ändrar den filen hoppas över ("conffile prompt"). Titta ibland i
  `/var/log/unattended-upgrades/` och gör en sådan uppdatering för hand.

## 5. Övervakning utan IP-adresser

- **Är den uppe?** Från din dator eller en tjänst som bara anropar
  `https://relay.example.se/healthz` och väntar sig `ok`. Tjänsten ser bara
  serverns adress, inte användarnas.
- **Hur mår den?** Räknarraden var 15:e minut i `journalctl -u sha-relay`:
  sparade (`stored`) och hämtade (`fetched`) paket och avvisade anrop per
  orsak (`rejected_rate` för spamgränsen, `rejected_full` för fulla
  brevlådor). Många `rejected_rate` tyder på delade IP-adresser (0002,
  fråga e).
- **Minne:** `systemctl status sha-relay` visar minnet. Når det `MemoryMax`
  stoppas tjänsten och startas om, och alla paket som inte har hämtats
  försvinner. Med `GOMEMLIMIT` och `-max-total-mib 192` ska relayn i stället
  svara 507 när den är full; det är **ej mätt**. Räknarna visar
  `rejected_full` när det händer.
- **Inga IP-adresser** i något av detta. Lägg inte till verktyg som läser
  nginx- eller brandväggsloggar.

## 6. Säkerhetskopior

Inga: relayn har inget tillstånd att spara. Spara bara
`/etc/systemd/system/sha-relay.service` och nginx-konfigurationen.

## 7. De öppna frågorna i 0002

Svaren och förslagen för version 1 står i
[0008](../docs/decisions/0008-oppna-fragor-i-0002.md).

## 8. Lasttest (F22)

Hur mycket relayn klarar, mätt med Go:s egna verktyg (ägarens beställning
2026-11-30). Varje siffra är märkt **mätt**, **räknat** (från mätta
siffror) eller **uppskattat**. Inget är mätt på en riktig VPS, med nginx framför eller med appen som klient: det
som står om en VPS är uppskattat utifrån mätningarna här.

### Så körs testet

Testet ligger i [`load_test.go`](load_test.go) och använder bara Go:s
standardbibliotek. Det körs bara med `-bench`, inte i vanliga `go test`,
på Linux och macOS (antalet TCP-segment bara på Linux), och tar ungefär
13 minuter:

```sh
cd relay
go test -run '^$' -bench . -benchtime 3s -count 3 -cpu 1,2,4 -timeout 30m
```

- **Relayns riktiga kod:** hanteraren, serverinställningarna
  (`newHTTPServer`: tidsgränser, högst 8 KiB huvuden, felloggen) och
  standardgränserna.
- **Spamgränsen** är det enda som är ändrat. Alla anrop i testet kommer
  från 127.0.0.1, så 120 anrop per minut skulle stoppa testet direkt.
  Testet sätter gränsen till 2^30 anrop per minut. Räkningen görs ändå för
  varje anrop, som i drift; den säger bara aldrig nej. Testet kontrollerar
  att inget anrop fick `429` och att relayn inte loggade något fel.
- **TLS 1.3 i Go**, i samma program som relayn. I drift sköter nginx TLS
  (avsnitt 3). Certifikatkedjan är byggd som Let's Encrypts kedja för
  ECDSA: ett P-256-certifikat för `relay.example.se` och ett
  mellancertifikat, 891 byte tillsammans. Klienten litar bara på roten och
  kontrollerar alltså två signaturer, som en telefon.
- **Klienten gör som appen** (`relay_client.dart`): ingen `User-Agent`,
  ingen `Accept-Encoding`, och **en ny anslutning för varje anrop** (0004
  §9 (b)). Den tar emot en sessionsbiljett men återupptar aldrig en
  session, så varje anslutning är en hel handskakning. Återanvända
  anslutningar (keep-alive) mäts bara som jämförelse; appen gör inte så.
- **Ett typiskt paket** är 322 byte: ett kort meddelande i paketformat 3
  (huvudet 18 byte och ett vanligt Olm-meddelande i hinken 256).

| Test | Vad det mäter |
| --- | --- |
| `BenchmarkRelayProcess` | Relayn i ett eget program med en kärna (`GOMAXPROCS=1`). Testet läser programmets CPU-tid före och efter: CPU-tid per anrop, och hur många anrop en helt upptagen kärna hinner med. `-cpu` gäller bara klienten. |
| `BenchmarkLoad` | Klienten och relayn i samma program: anrop per sekund. Med `-cpu 1` delar de på en kärna. |
| `BenchmarkWireBytes` | Byte per tom hämtning i båda riktningarna, på TCP-anslutningen (TLS) och inuti TLS (HTTP), och antal TCP-segment. |
| `BenchmarkMemory` | Minne per sparat paket, och per klient i spamgränsens tabell. |

Fallen i de två första:

| Fall | Vad |
| --- | --- |
| `empty/tls-newconn` | Tom hämtning (`GET` mot en tom brevlåda: `200` och tom kropp), ny TLS-anslutning med X25519. Så hämtade appen till och med Flutter 3.47.7. |
| `empty/tls-newconn-mlkem` | Samma med X25519MLKEM768, Go:s standard (större nycklar). **Så hämtar appen** sedan Flutter 3.47.9. |
| `empty/tls-keepalive` | Tom hämtning på en återanvänd anslutning. |
| `empty/http-newconn` | Tom hämtning i vanlig HTTP med en ny anslutning per anrop: det relayn själv gör bakom nginx. Körs utan `-trusted-proxies` och utan `X-Forwarded-For`; i drift läser relayn också den rubriken, vilket bör kosta försumbart (uppskattat). |
| `drop-fetch/…` | Lämna ett paket på 322 byte i en ny brevlåda och hämta det: två anrop. |

### Maskinen

Mätt 2026-11-30 i Claudes molnmaskin: Intel Xeon Processor @ 2,30 GHz
(familj 6, modell 173), 4 virtuella kärnor under KVM, 16 GB RAM, Linux
6.18, Go 1.27.4 (samma som CI). Klienten och relayn på samma maskin, via
loopback.

En annan session körde Flutter-tester på samma maskin under mätningen,
ungefär halva tiden. Byte och minne påverkas inte av det, men anrop per
sekund gör det. Därför kördes testerna för anrop per sekund en gång till,
ett fall i taget, och varje fall startade först när maskinen var ledig.
Andra program använde ändå 0–1,0 kärnor i snitt under ett fall, och 1,7
under det viktigaste, `empty/tls-newconn` med relayn i eget program. Det
fallet kördes därför en tredje gång. Första försöket stördes (0,24
kärnor) och är inte med i tabellerna; det gav 228–331 µs, alltså lägre
CPU-tid än spannet nedan. Andra försöket hade 0,00 kärnor för andra
program: relayn använde då 255–333 µs CPU-tid per hämtning, och relayn
med en kärna svarade på upp till 3 650 hämtningar per sekund. CPU-tid per
anrop påverkas mindre än anrop per sekund, eftersom den bara räknar
relayns egen tid. Rådata ligger inte i repot.

Siffrorna är mätta med en tidigare version av testet, där en relayprocess
tjänade alla fall i en körning. Nu får varje körning en ny process, så
att paketen från `drop-fetch` inte fyller relayns tak. En kort kontroll
efteråt (1 s per fall, `-cpu 2`, ledig maskin) gav värden inom eller
under spannen nedan.

### Resultat

**Relayns CPU-tid per anrop (mätt),** relayn i eget program. Spannet är
medianerna för klientens `-cpu 1`, `2` och `4` i alla körningar, utom det
störda första försöket ovan. Den lägre
siffran är när relayn hade mest att göra och ligger närmast en fullt
lastad server. Anrop per sekund och kärna är 1 000 000 µs delat med
CPU-tiden.

| Fall | CPU-tid per anrop | Anrop per sekund och kärna |
| --- | --- | --- |
| `empty/tls-newconn` (som appen) | 270–390 µs | 2 500–3 800 |
| `empty/tls-newconn-mlkem` | 330–450 µs | 2 200–3 000 |
| `empty/tls-keepalive` | 13–17 µs | 57 000–76 000 |
| `empty/http-newconn` (bakom nginx) | 32–50 µs | 20 000–32 000 |
| `drop-fetch/tls-newconn` | 270–420 µs | 2 400–3 700 |
| `drop-fetch/tls-keepalive` | 20–23 µs | 44 000–50 000 |

**Klienten och relayn i samma program (mätt),** anrop per sekund, median av
tre. Med `-cpu 1` delar de på en kärna. Klientens del av en handskakning
(bland annat två signaturer att kontrollera) kostar ungefär lika mycket som
relayns, så relayn ensam hinner ungefär dubbelt så många; det stämmer med
tabellen ovan. Siffrorna med 2 och 4 kärnor är mer störda av de andra
programmen och av att 4 virtuella kärnor inte är 4 riktiga.

| Fall | `-cpu 1` | `-cpu 2` | `-cpu 4` |
| --- | --- | --- | --- |
| `empty/tls-newconn` | 1 480 | 2 590 | 4 120 |
| `empty/tls-newconn-mlkem` | 1 090 | 1 930 | 1 720 |
| `empty/tls-keepalive` | 50 100 | 53 600 | 69 400 |
| `empty/http-newconn` | 17 300 | 19 600 | 27 100 |
| `drop-fetch/tls-newconn` | 1 490 | 2 570 | 4 270 |
| `drop-fetch/tls-keepalive` | 38 000 | 45 800 | 80 900 |

**Byte per tom hämtning (mätt).** "Upp" är från telefonen till relayn. HTTP
är huvuden och kropp inuti TLS; TLS är det TCP bär, utan TCP- och
IP-huvuden. Siffrorna är desamma i alla körningar (certifikaten skapas på
nytt varje gång, så de kan skilja ett par byte).

| | Upp | Ner | Totalt |
| --- | --- | --- | --- |
| HTTP, ny anslutning | 123 | 192 | 315 |
| TLS, ny anslutning, X25519 | 501 | 1 637 | 2 138 |
| – varav sessionsbiljetten | | 144 | 144 |
| TLS, ny anslutning, X25519MLKEM768 | 1 733 | 2 725 | 4 458 |
| HTTP, befintlig anslutning | 104 | 173 | 277 |
| TLS, befintlig anslutning | 126 | 195 | 321 |

- **HTTP:** anropet är raden `GET /v1/mailbox/<32 hextecken> HTTP/1.1` och
  `host`, `connection: close` och `content-length: 0`. Att dart:io skickar
  just `content-length: 0` på `GET` är inte kontrollerat mot appen.
  Svaret är statusraden, `Cache-Control`, `Content-Length`,
  `Content-Type`, `Date`, `X-Content-Type-Options` och
  `Connection: close`.
- **TLS** lägger till 22 byte per post. En ny anslutning lägger dessutom
  till handskakningen: klientens hälsning, relayns svar med
  certifikatkedjan (891 byte), signaturen, avslutningen och en
  sessionsbiljett.
- **TCP-segment (mätt):** 16 för en ny anslutning, båda riktningarna, och
  2 för ett anrop på en befintlig. Med 52 byte TCP- och IP-huvud per
  segment (IPv4 med tidsstämplar; IPv6: 72 byte) blir det 832 byte
  (IPv6: 1 152) för en ny anslutning (räknat).
- **Sammanlagt per tom hämtning med ny anslutning (räknat):** cirka
  **3 000 byte med IPv4** (2 138 + 832) och 3 300 med IPv6. Med
  X25519MLKEM768 cirka 5 300 byte. I drift blir det mer, se nedan.

**Minne (mätt),** heap efter skräpsamling, för paket på 322 byte:

| | Heap per paket | Det relayn räknar mot `-max-total-mib` |
| --- | --- | --- |
| 1 paket per brevlåda | 467 byte | 514 byte |
| 10 paket per brevlåda | 449 byte | 399 byte |
| Spamgränsens tabell | 95 byte per klient | räknas inte |

Med 10 paket per brevlåda är heapen alltså ungefär 13 % större än det
relayn räknar: Go rundar paketet uppåt (322 till 352 byte), och listan med
paket växer i steg. README:s uppskattning för spamgränsen, ungefär 100
byte per klient, stämmer.

### Vad en liten VPS (1 kärna, 1 GB RAM) klarar

**Processorn sätter gränsen, inte minnet.** Det dyra är TLS-handskakningen,
som appen gör för varje anrop. En tom hämtning på en befintlig anslutning
kostar ungefär en tjugondel så mycket.

**Anrop per sekund (uppskattat):**

1. Relayn med Go:s TLS hinner 2 500–3 800 tomma hämtningar per sekund på
   en kärna i den här maskinen (mätt CPU-tid), och svarade på cirka 3 500
   per sekund med en kärna i den ostörda körningen (mätt).
2. I drift sköter nginx TLS. Relayns egen del bakom nginx är mätt: 32–50
   µs per anrop. nginx del är inte mätt; antag att den kostar ungefär som
   Go:s TLS. Då blir det cirka 300–450 µs per hämtning, alltså 2 200–3 300
   per sekund och kärna (uppskattat).
3. En billig VPS-kärna kan vara långsammare eller delad med andra kunder.
   Räkna med hälften till lika mycket: 1 100–3 300 per sekund
   (uppskattat).
4. Lämna hälften ledigt för toppar, kärnans nätverksarbete, sshd och
   journald.

**Planeringssiffra: cirka 1 000 tomma hämtningar per sekund** på 1 kärna
(uppskattat; det kan vara hälften eller dubbelt så mycket). Siffran är ett
riktvärde: mät på den riktiga servern innan den används för beslut.

**Antal användare (uppskattat).** Bara appar som är öppna hämtar (0002), så
siffrorna gäller **samtidigt öppna appar**. Appen hämtar 3 brevlådor per
kontakt varje runda, och högst 100 anrop i minuten
(`fetch_plan.dart`); med många kontakter blir rundan längre i stället.
Relayn tillåter 120 per minut och IP-adress. Med valet "Direkt" (F25c) gör
appen i stället ett anrop åt gången till `/v2/fetch`. Vid 1 000 anrop
per sekund:

| Intervall | 5 kontakter (15 brevlådor) | 20 kontakter (60 brevlådor) |
| --- | --- | --- |
| 5 s | 600 | 600 |
| 10 s | 670 | 600 |
| 30 s | 2 000 | 600 |
| 1 min | 4 000 | 1 000 |
| 5 min | 20 000 | 5 000 |
| 15 min | 60 000 | 15 000 |
| 60 min | 240 000 | 60 000 |

- En app hämtar högst 100 gånger i minuten, alltså 1,7 per sekund. **Minst
  600 öppna appar samtidigt** fungerar därför oavsett intervall och antal
  kontakter (uppskattat).
- Att skicka lägger till ett anrop per meddelande. Rundan när appen
  öppnas hämtar varje brevlåda en gång inom 5 sekunder, eller 0,6 sekunder
  per brevlåda när de är fler än 8 (appens tak på 100 per minut): 9
  sekunder med 5 kontakter. Många som öppnar appen samtidigt ger toppar.
- Flera telefoner bakom samma IP-adress (VPN, operatörens NAT) delar
  relayns gräns på 120 per minut (0002, fråga e).

**Trafik (uppskattat, utom där det står mätt):**

- **Per tom hämtning i drift:** cirka 3 000 byte här (2 138 byte TLS mätt
  och 832 byte TCP- och IP-huvud räknat), men en riktig certifikatkedja från Let's Encrypt är större än testets 891 byte
  (uppskattat 2 000–3 500 byte, ej mätt), och nginx (OpenSSL) skickar
  normalt två sessionsbiljetter i stället för en. Räkna med **4 000–6 000
  byte** (uppskattat), och cirka 2 300 byte mer om telefonen använder
  X25519MLKEM768. Handskakningens storlek går att se på den riktiga
  servern med
  `openssl s_client -connect relay.example.se:443 </dev/null | grep "handshake has read"`
  (provat lokalt mot OpenSSL 3.0, inte mot en riktig relay).
- **För relayn** vid 1 000 hämtningar per sekund och 4 000–6 000 byte per
  hämtning: 4–6 MB/s, alltså 32–48 Mbit/s (3 MB/s med testets 3 000
  byte). Pågår det dygnet runt blir det 10–16 TB på 30 dagar. Kontrollera
  hur mycket trafik VPS:en har med i priset.
- **För en telefon** med appen öppen, räknat med 3 000 byte per hämtning
  (i drift troligen upp till dubbelt så mycket, se ovan):

| Hämtningar | Per sekund | Per timme med appen öppen |
| --- | --- | --- |
| Appens tak, 100 per minut (t.ex. 5 s med 5 kontakter) | 1,7 | cirka 18 MB |
| 5 kontakter, 1 min | 0,25 | cirka 2,7 MB |
| 5 kontakter, 5 min | 0,05 | cirka 0,5 MB |

**Minne (räknat från mätta värden, utom där det står uppskattat):**

- Med `-max-total-mib 192` (avsnitt 2) får 390 000–500 000 korta paket
  plats. Med 10 paket per brevlåda blir heapen då cirka 220 MiB (192 MiB
  plus 13 %), under `GOMEMLIMIT=400MiB`.
- Spamgränsens tabell: 100 000 olika adresser på 90 sekunder tar cirka
  10 MB.
- Anslutningar (uppskattat): vid 1 000 anrop per sekund och 0,1–0,3
  sekunder per anrop över mobilnätet är 100–300 anslutningar öppna
  samtidigt. Minnet per anslutning är inte mätt; några tiotal KB i Go,
  alltså några MB sammanlagt.
- 1 GB räcker alltså för relayn vid den här lasten, med inställningarna i
  avsnitt 2 (uppskattat).

### Varför uppskattningarna kan slå fel

- **Molnmaskinen är inte en VPS.** Processorn här är en ny Xeon (2,30 GHz,
  med AES-, SHA- och AVX-512-instruktioner). En billig VPS kan ha en äldre
  processor, och kärnan kan delas med andra kunder ("steal").
- **nginx eller Caddy framför relayn** gör TLS med en annan
  implementation än Go:s, och anropet går ett extra steg över en lokal
  anslutning (relayns del är mätt, nginx del inte).
- **Nätet:** här gick allt över loopback, utan fördröjning och utan
  förlorade paket. På mobilnätet tar varje anslutning längre tid, så fler
  är öppna samtidigt, och nätkortets och brandväggens arbete i kärnan
  syns inte i relayns CPU-tid. Med MTU 1 500 kan det bli något fler
  segment.
- **Klienten är Go, inte appen.** dart:io (BoringSSL) skickar en annan
  hälsning än Go. Med Dart 3.13.5 erbjöd den bara X25519, P-256 och P-384
  (provat 2026-12-03, 0025). Sedan Dart 3.13.7 (Flutter 3.47.9) erbjuder
  den X25519MLKEM768 först (provat 2026-12-18 på Linux och låst i
  `test/chain/tls_resumption_test.dart`). Appen kostar alltså inte längre
  som `empty/tls-newconn`, utan
  cirka 2 300 byte mer (mätt) och 1–30 % mer CPU i relayn (räknat körning
  för körning från mätta medianer). Att den inte återupptar sessioner med
  biljetter är prövat i samma testfil (dart:io på datorn, inte på en
  telefon).
- **Certifikatet:** en riktig kedja är större än testets.
- **Andra program** körde på maskinen under mätningen (se "Maskinen").
- **Lasten är inte jämn:** många som öppnar appen på morgonen ger toppar.

### Inte mätt

- **Long polling och samlad hämtning**
  ([0016](../docs/decisions/0016-long-polling-och-samlad-hamtning.md)):
  många anslutningar som står öppna samtidigt, och minnet per anslutning.
- nginx eller Caddy framför relayn, en riktig VPS, ett riktigt
  certifikat, IPv6 och ett riktigt nät.
- Appens egen TLS-klient: vilka nyckelutbyten den erbjuder och dess
  exakta huvuden. Att den aldrig återupptar en session prövas sedan
  2026-11-30 av `test/chain/tls_resumption_test.dart` mot
  `relay/tlsprobe` (dart:io på datorn, inte på en telefon).
- Vad som händer över gränsen: svarstider, appens tidsgräns på 30
  sekunder och `429`.
- Städningen var 30:e sekund när relayn har hundratusentals brevlådor (den
  går igenom alla under samma lås som anropen).
- Stora paket (upp till 65 740 byte) och fulla brevlådor (svar på 8 MiB):
  testet använder bara paket på 322 byte.
- Batteriet i telefonen.

## 9. Notiser med ntfy (F35, 0024)

Bara om ägaren vill ha notiser när appen är stängd. ntfy körs som ett eget
program på samma maskin som relayn, bakom samma nginx, på ett eget namn
(här `push.example.se`). Relayn skickar bara till ntfy på `127.0.0.1`, och
utifrån får telefonerna bara lyssna. `OGRANSKAT (0024)`. Provat först på
test-Pi:n i hemnätet (se `docs/testprotokoll.md`, 5e).

1. **Installera ntfy** från GitHub-releaserna, med kontrollsumman jämförd
   mot `checksums.txt` i samma release. Ingen apt-källa och ingen Docker.
   Arkivet heter `ntfy_<version>_linux_amd64.tar.gz` (VPS) eller
   `…_linux_armv7.tar.gz` (Raspberry Pi med 32-bitars system). Lägg
   `ntfy` i `/usr/local/bin/`, och skapa användaren:
   `useradd --system --home /var/lib/ntfy --create-home --shell /usr/sbin/nologin ntfy`.
2. **`/etc/ntfy/server.yml`:**

   ```yaml
   base-url: "https://push.example.se"
   listen-http: "127.0.0.1:2586"
   behind-proxy: true
   # Inget sparas: en signal går bara till den som är ansluten just då.
   cache-duration: "0"
   # Användare och åtkomst (inga meddelanden, inga IP-adresser).
   auth-file: "/var/lib/ntfy/user.db"
   auth-default-access: "deny-all"
   # Raderna med visitor_ip skrivs på nivån info: de ska aldrig skrivas.
   log-level: "error"
   visitor-request-limit-exempt-hosts: "127.0.0.1"
   web-root: "disable"
   enable-signup: false
   enable-login: false
   ```

   Ingen `cache-file`, ingen `attachment-cache-dir`, ingen e-post, ingen
   `upstream-base-url` (den skulle skicka vidare till ntfy.sh) och ingen
   Firebase. ntfy har en egen spamgräns per avsändare (ungefär 12 i
   minuten efter de första 60). Relayn skickar från 127.0.0.1 och är
   därför undantagen med `visitor-request-limit-exempt-hosts`, annars
   tappas signaler när många telefoner får meddelanden samtidigt.
3. **Åtkomst:** relayn får skriva till ämnen som börjar med `up`, alla får
   läsa dem (telefonerna har inget konto), och inget annat:

   ```sh
   sudo -u ntfy ntfy user add --role=user sharelay
   sudo -u ntfy ntfy access sharelay 'up*' write-only
   sudo -u ntfy ntfy access everyone 'up*' read-only
   sudo -u ntfy ntfy token add sharelay
   ```

   Lösenordet behövs aldrig mer. Lägg den token som skrivs ut i
   `/etc/sha-relay/ntfy-token` (`chmod 600`, ägd av root).
4. **systemd, `/etc/systemd/system/ntfy.service`:**

   ```ini
   [Unit]
   Description=ntfy for SHA (0024)
   After=network.target

   [Service]
   User=ntfy
   Group=ntfy
   ExecStart=/usr/local/bin/ntfy serve --no-log-dates
   Restart=on-failure
   # Inget på disk från ntfy:s utskrifter, och inget minne i swap.
   StandardOutput=null
   StandardError=null
   MemoryMax=100M
   MemorySwapMax=0
   LimitCORE=0
   IPAddressDeny=any
   IPAddressAllow=localhost
   NoNewPrivileges=yes
   ProtectSystem=strict
   ReadWritePaths=/var/lib/ntfy
   ProtectHome=yes
   PrivateTmp=yes
   PrivateDevices=yes

   [Install]
   WantedBy=multi-user.target
   ```

   `IPAddressAllow=localhost` räcker: telefonerna når ntfy genom nginx på
   samma maskin.
5. **Relayn:** i `sha-relay.service`, lägg till
   `LoadCredential=ntfy-token:/etc/sha-relay/ntfy-token` och flaggorna
   `-push-base https://push.example.se/ -push-token-file %d/ntfy-token` i
   `ExecStart`. Lägg till blocket för `/v2/push/` i relayns nginx
   (`README.md`, "TLS-proxy").
6. **nginx** för `push.example.se`, med samma TLS och samma avstängda
   loggar som relayn. Utifrån bara `GET` (att lyssna); `POST` och `PUT`
   avvisas redan här. ntfy-appen håller anslutningen öppen länge, så
   nginx får inte stänga den efter 60 sekunder:

   ```nginx
   server {
       listen 443 ssl;
       listen [::]:443 ssl;
       server_name push.example.se;
       ssl_certificate     /etc/letsencrypt/live/push.example.se/fullchain.pem;
       ssl_certificate_key /etc/letsencrypt/live/push.example.se/privkey.pem;
       ssl_protocols TLSv1.2 TLSv1.3;
       ssl_ecdh_curve X25519MLKEM768:secp384r1;
       ssl_session_tickets off;
       ssl_session_cache   off;
       access_log off;
       error_log /dev/null crit;
       client_max_body_size 1k;
       proxy_max_temp_file_size 0;

       location / {
           limit_except GET { deny all; }
           proxy_pass http://127.0.0.1:2586;
           proxy_http_version 1.1;
           proxy_set_header Host $host;
           proxy_set_header X-Forwarded-For $remote_addr;
           proxy_set_header Upgrade $http_upgrade;
           proxy_set_header Connection $connection_upgrade;
           proxy_buffering off;
           proxy_read_timeout 3h;
       }
   }
   ```

   `$connection_upgrade` kräver en `map` i `http { … }` om den inte redan
   finns: `map $http_upgrade $connection_upgrade { default upgrade; '' close; }`.
7. **Prov:** starta om båda, slå på notiser i appen och skicka ett
   meddelande från den andra telefonen. Kontrollera sedan att ingen
   IP-adress hamnat någonstans: `journalctl -u ntfy -u sha-relay --since today`
   ska bara visa relayns räknare, och
   `sudo grep -rIl '<telefonens IP-adress>' /var/lib/ntfy /var/log`
   ska inte hitta något.

**Ej provat** när det här skrevs: hela kedjan med en riktig ntfy och
ntfy-appen, `cache-duration: "0"` mot appen, att nginx håller
anslutningen, och minnet på en Pi med 512 MB.
