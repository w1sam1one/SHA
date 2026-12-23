# Ändringslogg

Nyast först. Rubriken för varje version är raden `version:` i
`pubspec.yaml`: versionsnamnet, ett plustecken och versionCode, och sedan
"inte släppt" eller datumet då versionen släpptes. versionCode måste öka
för varje version som delas ut, annars installerar Android den inte som en
uppdatering. `test/release/changelog_test.dart` kontrollerar det, och att
texten följer 0002, "Formuleringar i appen". Texten under en version kan
användas i releasen.

## 1.0.0+1 – inte släppt

Den första versionen. Den delas inte ut till någon annan än ägaren förrän
en kryptoexpert har granskat kryptot (G6) och koden har licensen AGPL-3.0
(G8). Den delas ut som APK på hemsidan och i GitHub Releases (0014).

### Det här finns med

- Ni blir kontakter genom att skanna varandras QR-koder när ni träffas.
  Det behövs inget telefonnummer och inget konto.
- Meddelandena krypteras på telefonen och går via en server vars adress du
  anger. Servern kan inte läsa dem.
- Vill du ha en notis när appen är stängd kan du slå på "Också i
  bakgrunden" under Inställningar › Hämtning. Appen frågar då servern om
  något har kommit, var 15:e minut eller glesare, och visar notisen "Nytt
  meddelande". Det är avstängt från början, och servern ser då mer om när
  telefonen är igång.
- Appen hämtar nya meddelanden bara när den är öppen: direkt, varje
  minut, var 5:e eller 15:e minut, varje timme, eller så ofta du själv
  väljer (minst varje minut). Har du för många kontakter
  för det valda intervallet säger appen det och hämtar mer sällan.
- När det kommer ett meddelande medan appen är öppen syns det i appen:
  chattlistan visar en prick och hur många som är nya, och i andra vyer
  kommer en kort ruta upptill med vem som skrev. Texten i meddelandet
  visas bara i chatten. Rutan kommer inte när du visar Min QR, skannar
  eller möts med NFC. Under Inställningar › Notiser i appen kan du
  stänga av rutan, dölja vem som skrev eller låta telefonen vibrera
  kort.
- Vid varje meddelande du har skickat står en ring när servern har tagit
  emot det. Slår både du och din kontakt på läskvitton (Inställningar ›
  Integritet, av från början) blir det två ringar när kontakten har läst
  det. Kvittot skickas krypterat, som ett vanligt meddelande. Appen
  visar inte om ett meddelande har hämtats men inte lästs, och inte när
  någon senast var inne.
- Du kan skicka bilder i en chatt. Appen gör om bilden innan den skickas:
  den blir mindre, och platsuppgifter och annan information i bildfilen
  följer inte med. Bilder kan inte sparas till telefonens galleri.
- Du kan skicka röstmeddelanden: håll in mikrofonknappen medan du talar,
  och välj sedan om det ska skickas. Appen frågar om mikrofonen första
  gången. Ett röstmeddelande kan bli knappt fyra minuter. Går appen i
  bakgrunden medan du spelar in slängs inspelningen.
- Du kan låta appens trafik till servern gå genom Tor med appen Orbot
  (Inställningar › Server och hämtning). Det är av från början. Servern
  ser då en adress i Tor-nätet i stället för din IP-adress. Är Orbot inte
  igång skickar och hämtar appen ingenting.
- Historiken sparas i 30 dagar om du inte väljer något annat: Spara inte,
  7 dagar, 30 dagar, 1 år eller För alltid, tills du raderar den själv.
- Du kan radera alla chattar under Inställningar › Chattar. Kontakterna
  finns kvar. Meddelanden som inte har skickats än skickas som vanligt
  och sparas sedan som du har valt.
- Du kan blockera en kontakt under Inställningar › Chattar. Appen hämtar
  då inga meddelanden från kontakten och skickar inga till den.
- Har telefonen ett skärmlås, låses appen med det när den öppnas och när
  den har varit i bakgrunden så länge du väljer: direkt, efter 1, 5 eller
  15 minuter. Från början är det 5 minuter.
- Appen ber tangentbordet att inte lära sig av det du skriver
  (inkognitotangentbord). Det är på från början.
- Om SHA visar versionen, appens fingeravtryck och licenserna.
- Ljust eller mörkt tema, eller som telefonen (från början), och fyra
  textstorlekar utöver telefonens egen, under Inställningar › Utseende.
- Varje chatt kan visas i sitt eget tema: Standard eller Svartvitt (mörkare),
  i chattens meny.
- QR-koden läses på telefonen, utan Googles ML Kit.
- Appens ikon är loggan "Länkade ringar": en sköld med två ringar som
  griper i varandra, också som temaikon på Android 13 och senare.
- Appen kräver Android 9 eller senare.
- Skärmdumpar är avstängda i appen.
- "Teknisk information" beskriver vad servern ser, och en licenssida visar
  alla bibliotek i appen och deras licenser.

### Det här finns inte med

- Hämtning i bakgrunden. Slår du på "Också i bakgrunden" frågar appen
  bara om något har kommit; meddelandet hämtas när du öppnar appen.
- Säkerhetskopia. Tappar du telefonen måste ni träffas och skanna
  varandras QR-koder igen.
- Grupper, iOS och flera servrar.
