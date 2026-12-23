import 'technical_info.dart';

/// "Teknisk information" in Swedish. The user sees "servern", never
/// "relayn" (0004 §10).
const technicalSv = TechnicalInfo(
  before: [
    TechnicalSection(
      title: 'Identitet',
      lines: [
        'Appen har två nyckelpar: ett Olm-konto för meddelandena och '
            'ett X25519-nyckelpar för brevlådorna till kontakter från en '
            'äldre version av appen. Det som visas som din '
            'identitet är SHA-256 av den offentliga X25519-nyckeln.',
        'Det som sparas krypteras med AES-256-GCM av en nyckel '
            'i Android Keystore – i StrongBox om telefonen har det, '
            'annars i TEE om den finns. Saknas båda skyddas nyckeln bara '
            'av mjukvara, och då varnar appen. Keystore-nyckeln kan inte '
            'exporteras och fungerar bara när telefonen är upplåst.',
        'X25519-nyckelparet skapas från två slumpkällor, Dart och '
            'Android, som blandas med HKDF-SHA256. Olm-kontots nycklar '
            'skapas av Olm-biblioteket (vodozemac).',
      ],
    ),
    TechnicalSection(
      title: 'Kontakter',
      lines: [
        'En kontakt läggs bara till genom att ni skannar varandras '
            'QR-koder. Gör det när ni ses på riktigt. Koden innehåller '
            'Olm-identitetsnyckeln, en ny engångsnyckel och en hemlighet '
            'på 32 slumpade byte som bara gäller det mötet. Koden är '
            'därför hemlig: visa den bara för den du träffar.',
        'Kontrollkoden är 20 siffror som räknas fram med SHA-256 av '
            'era två koder: nycklarna och ett avtryck av hemligheterna.',
        'Ur de två hemligheterna räknas nycklar fram med HKDF-SHA256. '
            'De används till ett extra lås med AES-256-GCM utanpå Olm, '
            'och till brevlådornas id. Låset börjar gälla när båda har '
            'skannat och telefonerna har sett att det fungerar. Efter '
            'ett möte skickar appen därför ett tomt paket till kontakten '
            'inom ungefär en timme, och sedan en gång per dygn tills det '
            'har fungerat. Ingen kryptoexpert har granskat det här '
            'lagret än.',
        'Kontakter som lades till i en äldre version av appen har bara '
            'Olm tills ni ses och skannar varandra igen.',
        'Under Inställningar › Om dig kan du välja ett eget namn och en '
            'egen bild. Bilden görs om på telefonen till 256 × 256 '
            'bildpunkter, utan bildfilens övriga uppgifter. Namnet och '
            'bilden skickas som ett krypterat meddelande till varje '
            'kontakt, vid en egen slumpad tid inom ungefär en timme medan '
            'appen är öppen, och till en ny kontakt efter mötet. Servern '
            'ser då ett paket till varje kontakt, men inte vad det '
            'innehåller. '
            'En kontakts eget namn och bild visas bara i kontaktvyn och '
            'är inte kontrollerade.',
      ],
    ),
    TechnicalSection(
      title: 'Meddelanden',
      lines: [
        'Meddelanden krypteras med Olm (vodozemac), samma protokoll '
            'som Matrix använder. Varje meddelande får en ny nyckel.',
        'Varje meddelande fylls ut till en av fem fasta storlekar '
            'innan det krypteras.',
        'Kontot, sessionerna och kontakterna sparas i en enda post '
            'som krypteras med en nyckel i Android Keystore. Ett '
            'meddelande ligger där tills det har skickats eller '
            'visats.',
        'Historiken sparas i egna poster, krypterade med samma '
            'nyckel, så länge du har valt under Inställningar. Sedan '
            'tas den bort ur appen. Väljer du "För alltid" ligger den '
            'kvar tills du raderar den själv under Inställningar › '
            'Chattar. Kopior kan finnas kvar i '
            'telefonens lagring tills du avinstallerar appen. Väljer '
            'du "Spara inte" sparas inget visat meddelande. Ett '
            'meddelande som inte har visats eller skickats än ligger '
            'krypterat i appens lager tills det har det, och det som '
            'visats finns i arbetsminnet tills appen stängs.',
      ],
    ),
    TechnicalSection(
      title: 'Servern',
      lines: [
        'Meddelanden går via en server som du ställer in. Servern tar '
            'bara emot och lämnar ut paket. Den har inga konton och '
            'skickar inga notiser.',
        'Ett paket är adresserat till ett brevlåde-id som byts varje '
            'dygn och skiljer sig per kontakt och riktning. Servern ser '
            'brevlåde-id, paketets storlek, när paketet kom fram, när '
            'du hämtar och din IP-adress. Brevlådor som hämtas från '
            'samma IP-adress vid ungefär samma tid kan kopplas ihop. Med '
            'valet "Direkt" hämtas alla dina brevlådor i samma fråga, och '
            'servern ser att de hör ihop även om IP-adressen ändras.',
        'I de första meddelandena till en kontakt, och efter varje '
            'ny skanning, tills kontakten har svarat, står din '
            'Olm-identitetsnyckel i Olm-meddelandet (så fungerar Olm). '
            'När det extra låset gäller ligger den innanför låset, och '
            'servern ser den inte. Utan det står den okrypterad i '
            'paketet. Servern kan då se att paketen kommer från samma '
            'person och hör till samma samtal, också i olika brevlådor, '
            'på olika dygn och från olika IP-adresser. Nyckeln är inte '
            'ditt namn, men den står i din QR-kod. Har servern sett '
            'båda era QR-koder kan den se vem som skriver till vem.',
        'SHA:s serverprogram sparar inte din IP-adress på disk eller '
            'i loggar. För spamgränsen finns den i serverns minne så '
            'länge det kommer anrop från den, även från andra på '
            'samma nät, och tas bort senast 90 sekunder efter det '
            'senaste. Den som driver servern, och den som hyr ut den, '
            'kan ändå se och spara trafiken.',
        'Vi rekommenderar VPN om du inte vill att servern ska se din '
            'IP-adress.',
        'Med valet "Använd Tor (kräver Orbot)" ansluter appen bara till '
            'Orbots port på telefonen, och aldrig direkt till servern. '
            'Appen kan inte kontrollera att det är Orbot som svarar '
            'på telefonen. Du kan också använda Orbots VPN-läge i stället '
            'för det här valet; då kan du inte samtidigt använda en annan '
            'VPN-app.',
        'Med valet "Också i bakgrunden" (Inställningar › Hämtning, av '
            'från början) frågar appen servern med jämna mellanrum om '
            'något har kommit, också när den är stängd, och visar notisen '
            '"Nytt meddelande". Inget hämtas in eller dekrypteras då. För '
            'att frågan ska gå att ställa med låst telefon sparas '
            'brevlådornas id för de närmaste dygnen och serverns adress '
            'utanför appens krypterade lagring. Servern ser frågorna '
            'dygnet runt och kan räkna ut vilka brevlådor som hör ihop. '
            'Den här delen är inte granskad av en kryptoexpert.',
        'Appen hämtar bara när den är öppen. Med valet "Direkt" väntar '
            'en fråga hos servern så länge appen är öppen. Med de andra '
            'valen hämtar appen en gång inom några sekunder när du öppnar '
            'den, och sedan varje brevlåda vid en egen slumpad tid i '
            'varje runda. En runda är det intervall du har valt, eller '
            'längre om du har många kontakter.',
      ],
    ),
  ],
  after: [
    TechnicalSection(
      title: 'App-låset',
      lines: [
        'Appen låses när den öppnas och när den har varit i '
            'bakgrunden så länge du har valt under Inställningar › '
            'Integritet, från början 5 minuter. Det som var öppet '
            'stängs då. Du '
            'låser upp med telefonens eget lås, till exempel '
            'fingeravtryck, PIN-kod eller mönster. Har telefonen '
            'inget skärmlås låses appen inte.',
        'Låset döljer skärmen. Nyckeln i Android Keystore kräver '
            'ännu inte att du har låst upp appen.',
      ],
    ),
    TechnicalSection(
      title: 'Finns inte än',
      lines: [
        'Ingen säkerhetskopia. Tappar du telefonen måste ni träffas '
            'och skanna varandras QR-koder på nytt.',
      ],
    ),
  ],
  signatureTitle: 'Appens signatur',
  signatureIntro:
      'Fingeravtrycket för certifikatet som appen är signerad med (SHA-256):',
  signatureNotProof:
      'Jämför det med fingeravtrycket på hemsidan och i README. En falsk app '
      'kan visa vilket värde som helst här, så det ersätter inte kontrollen '
      'med apksigner eller ett verifieringsverktyg innan du installerar appen '
      'eller en ny version. Hur du gör står på hemsidan.',
  signatureDebug:
      'Det här är en utvecklingsversion. Den är signerad med en nyckel för '
      'utveckling, så fingeravtrycket är inte det som står på hemsidan.',
  signatureUnreadable: 'Fingeravtrycket gick inte att läsa.',
  signatureReading: 'Läser fingeravtrycket …',
);
