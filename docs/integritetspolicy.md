# Integritetspolicy – utkast (F10)

**Utkast.** Granskas av ägaren innan det publiceras (G10). Det beskriver bara
det koden gör i dag; källorna står i [`docs/data-safety.md`](data-safety.md).
Ord som "anonym" och "inga loggar" används inte (0002, "Formuleringar i
appen").

Innan det publiceras:

- Vad Googles kamerabibliotek (CameraX, och media3 som följer med det) gör
  med bilden och nätet är inte kontrollerat. Texten om kameran nedan gäller
  appens egen kod.
- Delarna som en integritetspolicy brukar ha enligt GDPR saknas: vem som
  är personuppgiftsansvarig, den rättsliga grunden, hur länge IP-adressen
  finns, användarens rättigheter och rätten att klaga hos IMY. De tas fram i
  G10, när policyn publiceras (Play och F9 är uppskjutna, 0014).
- Meningarna om servern gäller SHA:s eget serverprogram (`relay/`). Driver
  ägaren en server för appen ska dess adress stå här.

## Svenska

**Vem:** SHA utvecklas av Wisam Husein. Kontakt: sha@wsam.se.

**Inga konton.** SHA har inga konton, inget telefonnummer och ingen e-post.
Din identitet skapas på din telefon.

**Dina meddelanden** krypteras på din telefon och kan bara läsas av den du
skriver till. De skickas via en server som du själv anger under
Inställningar. Servern kan inte läsa dem. SHA:s serverprogram tar bara emot
och lämnar ut krypterade paket, och raderar ett paket efter högst 48 timmar.
En server med ett annat program kan spara mer.

**Vad servern ser:** ett brevlåde-ID per kontakt och riktning, som byts
varje dygn, paketets storlek,
när det kom, när du hämtar och din IP-adress. Brevlådor som hämtas från
samma IP-adress vid ungefär samma tid kan kopplas ihop. Väljer du att hämta
"Direkt" hämtas alla dina brevlådor i samma fråga, och servern ser då att de
hör ihop även om din IP-adress ändras. I de första
meddelandena till en kontakt, och efter en ny skanning, tills kontakten har
svarat, ser servern också en offentlig nyckel som hör till dig och står i din
QR-kod. De meddelandena kan då kopplas ihop med varandra, också mellan dygn,
och med dig om servern har sett din QR-kod. SHA:s serverprogram
sparar inte din IP-adress på disk eller i loggar; för spamgränsen finns den
i serverns minne så länge det kommer anrop från den, även från andra på
samma nät, och tas bort senast 90 sekunder efter det senaste. Den som
driver servern och leverantören av den kan ändå se och spara trafiken.

**Tor är frivilligt** (Inställningar › Server och hämtning, "Använd Tor
(kräver Orbot)"). Orbot är en annan app, som du installerar själv. När
valet är på går appens trafik till servern genom Orbot och Tor-nätet.
Servern ser då en adress i Tor-nätet i stället för din IP-adress. Allt
annat under "Vad servern ser" gäller som förut. Appen kan inte kontrollera
att det är Orbot som svarar på telefonen. Är Orbot inte igång skickar och
hämtar appen ingenting.

**Läskvitton** är frivilliga och av från början (Inställningar ›
Integritet). Slår du på dem får en kontakt som också har slagit på dem veta
att du har läst ett meddelande, och ungefär när. Kvittot skickas krypterat,
som ett meddelande, och servern kan inte läsa det. Servern ser att ett litet
paket går till kontakten en stund efter att du har hämtat, och kan med tiden
gissa att det är ett kvitto. På telefonen sparas bara att ett meddelande är
läst, inte när. Appen berättar aldrig för någon att ett meddelande har
hämtats men inte lästs, eller när du senast hade appen öppen.

**Notis när appen är stängd är frivillig** (Inställningar › Hämtning,
"Också i bakgrunden", av från början). När valet är på frågar appen
servern med jämna mellanrum om det har kommit något, också när appen är
stängd, och visar notisen "Nytt meddelande". Meddelandet hämtas först när
du öppnar appen. Servern ser då din IP-adress vid varje fråga, dygnet runt,
och kan räkna ut vilka brevlådor som är dina och känna igen din telefon
från dag till dag. Med Tor ser den mindre. För att frågan ska gå att ställa
med låst telefon sparas serverns adress och brevlådornas ID för de närmaste
dygnen på telefonen utanför appens krypterade lagring. Inga nycklar, namn
eller meddelanden sparas där, och allt tas bort när du stänger av valet.

**Ditt eget namn och din egen bild** är frivilliga (Inställningar › Om
dig). De skickas krypterade till dina kontakter, som ett meddelande, och
servern kan inte läsa dem. Servern ser att ett paket går till varje kontakt,
och paketets storlek visar om det finns en bild i det. Appen gör om bilden
på telefonen innan den sparas, så att platsuppgifter och annan information i
bildfilen inte följer med. Tar du bort bilden får dina kontakter veta det,
men den som redan har fått den kan ha sparat den.

**Bilder du skickar i en chatt** görs om på telefonen innan de skickas, så
att platsuppgifter och annan information i bildfilen inte följer med. De
skickas krypterade som meddelanden, i flera paket, och servern kan inte läsa
dem. Servern ser hur många paket som går, och antalet visar ungefär hur stor
bilden är. Bilderna sparas på telefonen lika länge som meddelandena. Delar
av en bild som inte har kommit fram helt tas bort när det har gått 72
timmar och appen nästa gång hämtar meddelanden. Den som
har fått en bild kan ha sparat den, till exempel genom att fotografera
skärmen.

**På din telefon** sparas din identitet, dina kontakter (namnet du skriver,
när ni träffades, kontaktens nycklar och det namn och den bild kontakten
själv har valt), ditt eget namn och din egen bild om du har valt dem,
inställningarna, meddelanden som
inte har skickats eller visats än, och uppgifter som appen behöver för
krypteringen. Allt är krypterat med en nyckel som telefonen skyddar, och
inget säkerhetskopieras. Hur väl nyckeln skyddas beror på telefonen; appen
visar det under Teknisk information. Meddelanden som har skickats eller
visats sparas så länge du väljer under Inställningar (30 dagar om du inte
väljer något annat) och tas sedan bort ur appen. Väljer du "Spara inte"
sparas de inte. Väljer du "För alltid" sparas de tills du raderar dem
själv, till exempel med "Radera alla chattar".

**Kameran** används bara för att skanna QR-koder, och bara medan skannern
är öppen. Appen läser bilden och sparar den inte. Skannern spelar inte in
något ljud.

**Mikrofonen** används bara medan du spelar in ett röstmeddelande, och appen
frågar om behörigheten första gången du gör det. Går appen i bakgrunden
slängs inspelningen. Ljudet sparas aldrig okrypterat: det görs om i
telefonens minne, sparas krypterat lika länge som meddelandena och skickas
krypterat till kontakten.

**NFC** används bara när du trycker på "Håll ihop telefonerna" vid ett
möte och har låst upp. Det är på högst 60 sekunder, bara medan sidan är
öppen, och stängs av direkt efter bytet. Det som skickas är samma
offentliga nycklar som i QR-koden. Den som är inom någon meter, eller
längre bort med specialutrustning, kan uppfatta dem, men kan inte läsa
dina meddelanden.

**Ingen analys, inga annonser och inga kraschrapporter** i appens egen kod.
QR-koden läses av appen själv och skickas inte vidare.

**Radera allt:** avinstallera appen, så raderas allt den har sparat på
telefonen. Hos SHA:s serverprogram raderas paketen efter högst 48 timmar.

## English

**Who:** SHA is developed by Wisam Husein. Contact: sha@wsam.se.

**No accounts.** SHA has no accounts, no phone number and no e-mail. Your
identity is created on your phone.

**Your messages** are encrypted on your phone and can only be read by the
person you write to. They go through a server that you enter yourself under
Settings. The server cannot read them. SHA's server program only receives
and hands out encrypted packets, and deletes a packet after at most 48
hours. A server running another program may keep more.

**What the server sees:** a mailbox ID per contact and direction, which
changes every day, the packet's
size, when it arrived, when you fetch, and your IP address. Mailboxes
fetched from the same IP address at about the same time can be linked. If
you choose to fetch "Instantly", all your mailboxes are fetched in one
request, and the server then sees that they belong together even if your IP
address changes. In
the first messages to a contact, and after a new scan, until the contact
has replied, the server also sees a public key that belongs to you and is
in your QR code. Those messages can then be linked to each other, also
across days, and to you if the server has seen your QR code.
SHA's server program does not store your IP address on disk or in logs; for
the spam limit it is kept in the server's memory while requests come from
it, also from others on the same network, and removed at most 90 seconds
after the last one. Whoever runs the server, and its provider, can still
see and save the traffic.

**Tor is optional** (Settings › Server and fetching, "Use Tor (requires
Orbot)"). Orbot is another app, which you install yourself. When the
choice is on, the app's traffic to the server goes through Orbot and the
Tor network. The server then sees an address in the Tor network instead of
your IP address. Everything else under "What the server sees" applies as
before. The app cannot check that it is Orbot that answers on the phone.
If Orbot is not running, the app sends and fetches nothing.

**Read receipts** are optional and off from the start (Settings ›
Privacy). If you turn them on, a contact who has turned them on too learns
that you have read a message, and roughly when. The receipt is sent
encrypted, as a message, and the server cannot read it. The server sees
that a small packet goes to the contact a while after you have fetched, and
can over time guess that it is a receipt. On the phone only the fact that a
message has been read is saved, not when. The app never tells anyone that a
message has been fetched but not read, or when you last had the app open.

**Your own name and picture** are optional (Settings › About you). They are
sent encrypted to your contacts, as a message, and the server cannot read
them. The server sees that a packet goes to each contact, and the size of
the packet shows whether there is a picture in it. The app remakes the
picture on the phone before it is saved, so that location and other
information in the picture file do not come along. If you remove the
picture, your contacts learn that, but anyone who already has it may have
saved it.

**Pictures you send in a chat** are remade on the phone before they are
sent, so that location and other information in the picture file do not
come along. They are sent encrypted as messages, in several packets, and the
server cannot read them. The server sees how many packets go, and the number
shows roughly how large the picture is. The pictures are kept on the phone
for as long as the messages. Parts of a picture that has not arrived in full
are removed once 72 hours have passed and the app next fetches messages.
Anyone who has received a picture may have
saved it, for example by photographing the screen.

**On your phone** the app keeps your identity, your contacts (the name you
type, when you met, the contact's keys and the name and picture the contact
has chosen for itself), your own name and picture if you have chosen them,
the settings, messages
not yet sent or shown, and what the app needs for the encryption. All of it is
encrypted with a key the phone protects, and none of it is backed up. How
well the key is protected depends on the phone; the app shows it under
Technical information. Messages that have been sent or shown are kept for
as long as you choose under Settings (30 days unless you choose otherwise)
and are then removed from the app. If you choose "Do not keep", they are
not saved. If you choose "Forever", they are kept until you delete them
yourself, for example with "Delete all chats".

**The camera** is used only to scan QR codes, and only while the scanner is
open. The app reads the picture and does not save it. The scanner records
no sound.

**The microphone** is used only while you record a voice message, and the
app asks for the permission the first time you do. If the app goes to the
background, the recording is thrown away. The sound is never saved
unencrypted: it is encoded in the phone's memory, kept encrypted for as long
as the messages, and sent encrypted to the contact.

**No analytics, no ads and no crash reports** in the app's own code. The QR
code is read by the app itself and is not sent anywhere.

**Delete everything:** uninstall the app, and everything it has stored on
the phone is deleted. On SHA's server program, packets are deleted after at
most 48 hours.
