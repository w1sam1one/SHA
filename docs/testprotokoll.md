# Testprotokoll: två riktiga telefoner (F6)

För grinden G3 och fas 2, "Klart när" punkt 2. Ägaren fyller i kolumnen
**Resultat** (OK, Fel, eller vad som hände). Skriv telefonmodell och
Android-version överst. Fynden blir F8.

- Telefon A: ______________________ Android: ____
- Telefon B: ______________________ Android: ____
- Server: `https://` ______________________ (G2, `docs/prototyp.md`)
- APK: commit ______ (debug, 0007)
- Datum: __________

Förberedelser: `docs/prototyp.md`, steg 1–3. **Steg 7 raderar appens valv
på telefonen; gör det sist.**

## 1. Första start

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 1.1 | Öppna SHA på A | "Din identitet är skapad" visas, med en identitet | |
| 1.2 | Tryck **Fortsätt** | "SHA är låst" och telefonens egen fråga (appen låser direkt när den öppnas, 0011). Lås upp: Kontakter visas, utan kontakter | |
| 1.3 | Titta överst | Ingen varning om skärmlås eller säkerhetshårdvara (finns det en: skriv vilken) | |
| 1.4 | Ta en skärmdump | Det går inte (`FLAG_SECURE`) | |
| 1.5 | Gör samma sak på B | Som ovan | |

## 2. Servern

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 2.1 | **Inställningar › Server och hämtning** innan adressen är satt | Fältet "Serverns adress" är tomt. (Texten "Ingen server är inställd än …" i en chatt provas på B i 3.8.) | |
| 2.2 | **Inställningar › Server och hämtning** › skriv `http://` + din domän › **Spara adressen** | Ett fel: adressen måste börja med `https://` | |
| 2.3 | Skriv din domän utan `https://` › **Spara adressen** | "Adressen är sparad." och `https://` läggs till | |
| 2.4 | Välj **Varje minut** | Valet sitter kvar när sidan öppnas igen | |
| 2.5 | Vänta med B. B sparar sin adress först i 3.9 | – | |

## 3. Mötet

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 3.1 | B: **Skanna**. A: **Min QR**. Skanna A:s kod | B visar en kontrollkod på 20 siffror. Skriv upp den | |
| 3.2 | B: skriv "A" som namn › **Ja, lägg till** | A finns bland B:s kontakter | |
| 3.3 | A: **Skanna**. B: **Min QR**. Skanna B:s kod | A visar **samma** 20 siffror som i 3.1 | |
| 3.4 | A: skriv "B" › **Ja, lägg till** | B finns bland A:s kontakter | |
| 3.5 | Öppna **Min QR**, gå till en annan flik och tillbaka, och jämför koderna | Koden är ny varje gång (en ny engångsnyckel), utom på telefonen som nyss skannade: den visar samma svarskod i 10 minuter. Ett nytt tryck på fliken som redan är vald ger ingen ny kod | |
| 3.5b | **Min QR**: tryck **Lås upp för att visa** och lås upp. Håll in **Håll in för att visa**, släpp, och byt till en annan app och tillbaka | Koden syns inte före upplåsningen, syns bara medan du håller in och göms direkt när du släpper. Efter bytet av app måste du låsa upp igen | |
| 3.5c | Med TalkBack på: **Min QR**, lås upp och dubbeltryck på **Håll in för att visa** | Koden syns i 10 sekunder och göms sedan | |
| 3.5d | Båda har NFC påslaget. A och B: **Min QR** › **Håll ihop telefonerna**, lås upp, och håll telefonerna rygg mot rygg | Inom några sekunder visar båda arket med **samma** 20 siffror som vid QR. Lägg till båda. Skriv hur lång tid det tog | |
| 3.5e | Som 3.5d, men dra isär telefonerna direkt när de har hittat varandra | "Bytet blev inte klart. Håll ihop telefonerna igen." Håll ihop igen: bytet går, med en ny kod | |
| 3.5f | **Håll ihop telefonerna** och vänta 60 sekunder utan att hålla ihop | Sidan stängs: "Ingen telefon hittades. Försök igen eller visa QR-koden." | |
| 3.5g | **Håll ihop telefonerna**, och byt till en annan app eller släck skärmen | Sidan stängs. Ett nytt tryck kräver upplåsning igen | |
| 3.5h | Stäng av NFC i telefonens inställningar och tryck **Håll ihop telefonerna** | "NFC är avstängt …" med **Inställningar**, och ingen upplåsning | |
| 3.5i | Med appen stängd, eller på **Kontakter**: håll ihop telefonerna | Inget händer i SHA (NFC är av) | |
| 3.6 | Debug-bygget: **Min QR** › kopiera koden, sedan **Skanna** › **Ange kod manuellt (debug)** på samma telefon (en telefon kan inte skanna sin egen skärm) | "Det där är din egen kod." | |
| 3.7 | Tycker du att texten "Kontrollera att …s telefon visar exakt samma 20 siffror" går att följa? | Båda telefonerna visar siffrorna samtidigt: den som skannar i arket, och den andra på **Min QR** bredvid svarskoden (sedan F33). Skriv vad du tycker | |
| 3.7b | Under **Håll ihop telefonerna** på **Min QR** | "… Kameran är säkrast: NFC kan avlyssnas på nära håll." | |
| 3.8 | B (som inte har någon adress än): öppna kontakten A | "Ingen server är inställd än …" visas | |
| 3.9 | B: gör 2.3–2.4 och öppna kontakten A igen | Texten är borta | |

Använd inte "kopiera koden" och "Ange kod manuellt" för kontakterna i det
riktiga testet: en kontakt som läggs till så är inte verifierad i person.

## 4. Meddelanden

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 4.1 | A skriver "hej" till B | "Inte skickat än" försvinner inom några sekunder | |
| 4.2 | Vänta högst 2 minuter med B:s app öppen | "hej" visas hos B | |
| 4.3 | B svarar | Svaret visas hos A inom 2 minuter | |
| 4.4 | Skicka å, ä, ö och en emoji | Kommer fram oförändrat | |
| 4.5 | Skicka ett långt meddelande (flera stycken) | Kommer fram | |
| 4.6 | Lås B:s telefon i mer än 5 minuter medan A skriver. Lås upp och öppna SHA | SHA är låst (5 minuter är gränsen). Lås upp och öppna chatten: meddelandet visas först nu. Att inget hämtades medan appen var i bakgrunden syns inte här; det syns i relayns räknare (`fetched`, hämtade paket, ökar inte; `relay/DRIFT.md` avsnitt 5) | |
| 4.7 | Slå av nätet på A och skriv | "Inte skickat än" står kvar. Slå på nätet: det skickas vid nästa runda | |
| 4.8 | Välj "Varje timme" på B. Låt A skriva. Stäng B:s app helt, vänta en minut, öppna den och vänta tio sekunder | Meddelandet kommer inom några sekunder: när appen öppnas hämtas varje brevlåda vid en slumpad tid inom 5 sekunder, och först sedan följer intervallet (0004 §9, ägarens beslut 2026-11-29). Släck och tänd skärmen inom 30 sekunder: ingen ny hämtning då. Lämnar du appen innan de första sekunderna gått och kommer tillbaka, hämtas allt igen | |

## 5. Omstart

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 5.1 | Stäng SHA helt på A (svep bort den) och öppna igen | Identiteten och kontakten finns kvar, och chatten visar de meddelanden som har skickats och visats (historiken, 30 dagar som standard, 0010 (B)) | |
| 5.2 | Skriv till B | Det fungerar utan ny skanning | |
| 5.3 | Låt B skriva medan A:s app är stängd. Öppna A | Meddelandet visas | |
| 5.4 | Starta om telefonen A och öppna SHA | Som 5.1–5.2 | |
| 5.5 | Välj "Spara inte" under Inställningar › Historik på A, stäng SHA helt och öppna igen | Chatten är tom, utom meddelanden som inte har visats än och meddelanden som inte har skickats än (utkorgen). Innan omstarten visade chatten fortfarande det gamla: det finns i minnet tills appen stängs | |

## 5b. App-låset (F4, 0011 (B))

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 5b.1 | Stäng SHA helt och öppna igen | "SHA är låst", och telefonens egen fråga om fingeravtryck, ansikte eller PIN | |
| 5b.2 | Avbryt telefonens fråga | Appen är fortfarande låst. "Lås upp" frågar igen | |
| 5b.3 | Lås upp | Kontakter visas (appen börjar om på den fliken efter låset) | |
| 5b.4 | Gå till hemskärmen i 4 minuter och tillbaka | Appen är inte låst | |
| 5b.5 | Gå till hemskärmen i mer än 5 minuter och tillbaka | Appen är låst och frågar | |
| 5b.6 | Bara Android 9–10: lås upp med telefonens PIN | Det fungerar, och appen låses inte igen direkt | |
| 5b.7 | Öppna en chatt, gå till telefonens hemskärm i mer än 5 minuter och tillbaka | Låsskärmen visas, och efter upplåsning SHA:s flikar (Kontakter), inte chatten. Notera om chatten syns ett ögonblick först | |
| 5b.8 | På en telefon utan fingeravtrycksläsare, gärna Android 10 | Låset frågar efter PIN-kod och går att låsa upp | |
| 5b.9 | Lägg till en kontakt med TalkBack på, gå till telefonens hemskärm i mer än 5 minuter och tillbaka | Notisen "… är tillagd." syns inte och läses inte upp på låsskärmen | |


## 5c. Inställningar (F17)

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 5c.1 | **Inställningar › Integritet › Lås appen › Direkt**, gå till hemskärmen och tillbaka direkt | Appen är låst och frågar | |
| 5c.2 | Bara Android 9–10, med **Direkt**: lås upp med telefonens PIN | Det fungerar, och appen låses inte igen av PIN-skärmen | |
| 5c.3 | **Efter 15 minuter**: gå till hemskärmen i 10 minuter och tillbaka | Appen är inte låst | |
| 5c.4 | Skriv ett ovanligt påhittat ord i en chatt med Gboard, med **Inkognitotangentbord** på | Gboard visar inkognitoläge och föreslår inte ordet senare. Notera tangentbordet och om det följer flaggan | |
| 5c.5 | **Historik › För alltid**, stäng SHA helt och öppna igen | Gamla meddelanden finns kvar | |
| 5c.6 | **Chattar › Radera alla chattar** › **Radera** | Alla chattar är tomma, kontakterna finns kvar, och ni kan skriva vidare | |
| 5c.6b | Skriv ett meddelande i flygplansläge, välj **Chattar › Radera alla chattar** › **Radera**, och slå av flygplansläget | Meddelandet är borta och kommer inte fram till den andra telefonen | |
| 5c.6c | **Chattar › Radera en kontakt** › papperskorgen vid kontakten › **Radera** | Kontakten och chatten är borta, också efter att SHA har stängts och öppnats. Den andra telefonen har kvar kontakten, och det den skickar kommer inte fram. Efter en ny skanning åt båda håll kan ni skriva igen, i en tom chatt | |
| 5c.7 | **Om SHA** | Versionen är samma som `version:` i `pubspec.yaml`, och fingeravtrycket och licenserna syns | |
| 5c.7b | **Server och hämtning › Direkt (medan appen är öppen)** på båda telefonerna, sedan **Eget värde** 90 | Med "Direkt" kommer ett meddelande fram inom ett par sekunder medan appen är öppen, och ingenting hämtas när appen ligger i bakgrunden. Eget värde under 60 nekas. Med 90 sekunder kommer ett meddelande fram inom ungefär 90 sekunder | |
| 5c.8 | **Utseende › Ljust**, sedan **Mörkt**, sedan **Som telefonen** och byt telefonens mörka läge | Appen byter tema direkt. All text går att läsa i båda, också i chatten, på Min QR och i skannern | |
| 5c.9 | **Utseende › Störst**, öppna en chatt och Inställningar | Texten är större och inget klipps av eller hamnar utanför skärmen | |
| 5c.10 | Öppna en chatt › paletten överst › **Svartvitt** | Chatten blir svartvit och mörkare, de andra chattarna och resten av appen behåller sitt tema. "Verifierad i person" är fortfarande grön | |
| 5c.11 | **Chattar › Blockera**, blockera B på A. B skriver till A. Avblockera efter en minut | Medan B är blockerad visar chatten på A att B är blockerad och har inget skrivfält, och inget kommer fram. Efter avblockeringen kommer B:s meddelande fram vid nästa hämtning | |
| 5c.12 | **Om dig**: skriv ett namn på A och spara. Ha A:s app öppen. Öppna chatten med A på B och tryck på namnet överst | Inom ungefär en timme (oftast tidigare om appen stängs och öppnas) står A:s namn under "Kallar sig" hos B, med texten att det inte är kontrollerat. Överst står namnet B gav A. Listorna och chattens huvud visar fortfarande namnet B gav | |
| 5c.13 | Ta bort namnet på A och spara. Vänta som i 5c.12 | "Kallar sig" försvinner hos B | |
| 5c.14 | **Egen bild**: på A, Om dig › Välj bild. Välj ett foto taget med kameran (med plats påslagen), gärna ett stående | Androids egen väljare öppnas utan att appen frågar om behörighet. Bilden visas rund under "Din bild", rättvänd. Är app-låset satt till "Direkt" låses appen när du kommer tillbaka; bilden finns ändå där efter upplåsning | |
| 5c.15 | Vänta som i 5c.12 och öppna kontaktvyn för A på B | A:s bild visas under "Kallar sig" (eller under "Egen bild" om A inte har något namn), med texten att det inte är kontrollerat. Listorna och chattens huvud visar fortfarande initialerna | |
| 5c.16 | På A: Ta bort bilden, läs frågan och bekräfta. Vänta som i 5c.12 | Frågan säger att kontakterna får veta det och att bilden kan ha sparats. Bilden försvinner hos B | |
| 5c.17 | **Ringar (0031)**, läskvitton av på båda (som från början): A skriver till B, B öppnar chatten | Hos A står en ring vid meddelandet när det är skickat. Den blir aldrig två | |
| 5c.18 | Slå på **Integritet › Skicka och visa läskvitton** på båda. A skriver till B. B öppnar chatten och har appen öppen en halv minut. A har chatten öppen | En ring hos A när det är skickat. Två ringar, kraftigare och ljusare, inom ungefär en halv minut efter att B läste plus A:s hämtning. Inget nytt meddelande och ingen ruta "Nytt meddelande" hos A. Gör samma sak med en bild och ett röstmeddelande | |
| 5c.19 | Stäng av läskvitton på B. A skriver till B, B läser | Hos A stannar det på en ring. Stäng i stället av på A och slå på på B: också en ring | |

## 5d. Tor via Orbot (F28, 0019)

Kräver appen Orbot på telefon A. Inget av detta är provat i CI: testerna
där kör mot en låtsad proxy.

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 5d.1 | Starta Orbot utan VPN-läge och vänta tills det är anslutet. **Inställningar › Server och hämtning › Använd Tor (kräver Orbot)** | Valet är av från början. När det är på står "Orbots port: 8118" under det. Notera vilken port Orbot visar för HTTP | |
| 5d.2 | Skriv till B och låt B svara | Båda kommer fram. Det kan ta längre tid än utan Tor. Notera ungefär hur lång | |
| 5d.3 | Om du har `tcpdump` på servern (`relay/DRIFT.md`; servern har ingen logg med adresser): titta på adressen som A:s anrop kommer från | Det är inte A:s egen IP-adress | |
| 5d.4 | Stoppa Orbot helt. Skriv ett meddelande på A | Meddelandet väntar ("inte skickat än"), och chatten visar "Appen når inte Orbot. Starta Orbot, eller stäng av Tor under Inställningar." Ingenting kommer fram till B | |
| 5d.5 | Starta Orbot igen och vänta | Meddelandet skickas, och texten om Orbot försvinner | |
| 5d.6 | **Ändra port** › skriv `0`, sedan `9999` | `0` nekas med "Skriv ett tal från 1 till 65535." Med `9999` (där ingen lyssnar) visas texten om Orbot i chatten. Sätt tillbaka porten | |
| 5d.7 | Stäng av valet i appen. Slå på Orbots VPN-läge med SHA valt som app | Meddelanden kommer fram åt båda håll | |
| 5d.8 | Med valet på: byt under **Hämta nya meddelanden** mellan **Direkt (medan appen är öppen)** och **Varje minut** | Meddelanden kommer fram med båda | |

## 5e. Kontroll i bakgrunden (F37, 0030)

Av från början. Stegen är också provet av (K1) i 0030: att appens egen
nätkod går att köra i bakgrunden. Med en dator och `adb` går en kontroll
att starta direkt, utan att vänta 15 minuter:
`adb shell cmd jobscheduler run -f <appens id> 372535`.

| Steg | Gör | Förväntat | OK? |
| --- | --- | --- | --- |
| 5e.1 | **Inställningar › Hämtning** på B | **Bara när SHA är öppen** är valt. Texten säger att notisen bara säger "Nytt meddelande" | |
| 5e.2 | Välj **Också i bakgrunden** | En ruta förklarar vad servern då ser. **Avbryt** ändrar inget | |
| 5e.3 | Välj igen och tryck **Slå på** | Android frågar om notiser (Android 13 och senare). Efter ja är **Också i bakgrunden** valt, **Kolla var** visar 15 minuter, 30 minuter, 1 timme och Eget värde | |
| 5e.4 | **Eget värde** › `14`, sedan `20` | `14` nekas. `20` sparas och visas som "20 minuter" | |
| 5e.5 | Välj 15 minuter. Stäng SHA på B (svep bort den). Skriv från A. Vänta upp till 30 minuter med upplåst telefon, eller starta kontrollen med `adb` | Notisen **Nytt meddelande** kommer på B, utan namn och text. Skriv upp hur lång tid det tog | |
| 5e.6 | Tryck på notisen | SHA öppnas, app-låset frågar som vanligt, och meddelandet finns i chatten. Notisen är borta | |
| 5e.7 | Vänta på nästa kontroll utan att A skriver något | Ingen ny notis | |
| 5e.8 | Lås B:s telefon. Skriv från A. Vänta upp till 30 minuter, eller starta kontrollen med `adb` | Ingenting syns på låsskärmen. När telefonen låses upp finns notisen bland notiserna | |
| 5e.9 | Låt B ligga stilla och låst över en natt. Skriv från A en gång på kvällen | Skriv upp när notisen kom, och batteriets förbrukning för SHA under natten (Inställningar › Batteri) | |
| 5e.10 | Starta om B:s telefon, lås upp den, öppna inte SHA. Skriv från A | Notisen kommer ändå (kontrollen överlever en omstart) | |
| 5e.11 | Med SHA öppen på B: skriv från A | Rutan i appen visas som vanligt, ingen notis utanför appen | |
| 5e.12 | Med **Använd Tor** på och Orbot stoppad: stäng SHA, skriv från A, starta kontrollen | Ingen notis, och servern ser inget anrop direkt från telefonen (relayns räknare ökar inte). Starta Orbot: nästa kontroll ger notisen | |
| 5e.13 | Blockera A på B. Stäng SHA. Skriv från A | Ingen notis | |
| 5e.14 | Välj **Bara när SHA är öppen**. Stäng SHA. Skriv från A | Ingen notis, hur länge du än väntar | |
| 5e.15 | Slå på igen, och öppna inte SHA på 4 dygn | Notisen **Öppna SHA för att fortsätta få notiser** kommer | |
| 5e.16 | På en Samsung eller Xiaomi, om det finns: 5e.5 med telefonens eget batterisparläge på | Skriv upp om notisen kom | |

## 6. Tillgänglighet (TalkBack)

| # | Gör | Förväntat | Resultat |
| --- | --- | --- | --- |
| 6.1 | Slå på TalkBack. Gå igenom Kontakter, Min QR, Skanna, en chatt och Inställningar | Allt läses upp på appens språk, och knapparna har namn | |
| 6.2 | I en chatt | "Verifierad i person" läses upp i rubriken | |
| 6.3 | Skicka ett meddelande med TalkBack | Det går | |
| 6.4 | Telefonen på svenska: **Utseende › Språk › English**, gå igenom flikarna och Inställningar, lämna appen tills den låses och lås upp. Välj sedan **Svenska** | Allt byter språk direkt, också rutan från telefonens skärmlås och licenssidan. "Svenska" och "English" heter likadant på båda språken | |
| 6.5 | Välj **Som telefonen**. Byt telefonens språk till engelska medan appen är öppen, och sedan till ett tredje språk, till exempel finska | Appen blir engelsk, och är engelsk också på det tredje språket | |

## 7. Farten i valvet (StrongBox)

Det här **raderar appens valv** på telefonen: identitet, kontakter och
sessioner. Gör det sist, och skanna igen efteråt om du vill fortsätta.

0. Skriv först upp vad appen visade om nyckelns skydd vid steg 1.1
   (StrongBox, TEE eller bara mjukvara): ______________________
1. Koppla telefonen till datorn med USB-felsökning på.
2. Kör från repot (kräver Flutter, Android SDK, NDK och Rust):
   ```sh
   flutter test integration_test/vault_test.dart integration_test/olm_service_test.dart -d <telefonens id>
   ```
3. Skriv in raderna som börjar med `VAULT`, `MEASURE-0005` och
   `MEASURE-P4`:

| Mätning | Värde | Gräns |
| --- | --- | --- |
| VAULT 512 KiB, skriv / läs | | – |
| VAULT 2048 KiB, skriv / läs | | – |
| MEASURE-0005, största skrivning | | 300 ms (0005) |
| MEASURE-P4, största skrivning | | 300 ms |
| Alla tester gröna? | | Ja |

Efteråt är appen borttagen från telefonen: `flutter test` avinstallerar
den när testerna är klara. Installera APK:n igen (`docs/prototyp.md`, steg
2 och 3), med `adb install -r build/app/outputs/flutter-apk/app-debug.apk`,
och stäng av USB-felsökningen.

Det här är också körningen på en riktig arm64-telefon i villkor 1 i 0003
(R8), för Olm-testerna i appen. Spiken körs enligt
`spike/vodozemac/README.md`.

## 8. Det som inte ska hända

Skriv om något av detta händer:
- appen kraschar eller fryser;
- ett meddelande visas två gånger, eller försvinner innan det har visats
  (visade meddelanden finns kvar i 30 dagar, 5.1; bara med "Spara inte" är
  de borta efter en omstart, 5.5);
- en text innehåller konstiga tecken, långa koder eller engelska feltexter;
- appen hämtar när den inte är öppen (syns som datatrafik i Android).

Ägarens sammanfattning: ________________________________________________
