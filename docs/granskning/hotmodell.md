# Hotmodell

## Vad SHA lovar

- **Innehållet** i ett meddelande kan bara läsas av de två personerna.
- **En kontakt är verifierad i person** (0001, D1): två personer har mötts,
  skannat varandras QR-koder och jämfört en kontrollkod.
- **Servern** (relayn) ser så lite som möjligt och sparar ingen IP-adress
  på disk eller i loggar (0002).
- Säkerhet och anonymitet går före bekvämlighet (`CLAUDE.md`, "Målet").

Appen lovar **inte** anonymitet mot servern eller nätet: "anonym" får inte
användas (0002, "Formuleringar i appen").

## Tillgångar

| Tillgång | Var | Skydd |
| --- | --- | --- |
| Olm-kontot och sessionerna (pickles) | Valvposten `olm.state.v1` | Pickles krypterade av vodozemac med pickle-nyckeln; posten krypterad med AES-GCM av en nyckel i Android Keystore |
| Pickle-nyckeln (32 byte) | Valvposten `olm.pickle-key.v1` | Keystore-nyckeln |
| X25519-nyckeln för brevlådor | Valvposten för identiteten | Keystore-nyckeln |
| Meddelanden som inte har skickats eller visats | Utkorg och inkorg i `olm.state.v1` | Som ovan; bara tills de har skickats eller visats (0005 (i)) |
| Skickade och visade meddelanden (historiken) | Egna valvposter `h.<16 slumpade hex>`, en eller flera per kontakt, listade i `olm.state.v1`, den tid användaren valt (0010 (B)) | Samma Keystore-nyckel; en raderad post kan finnas kvar på flashminnet och läsas tills `resetIdentity()` eller avinstallation. Filernas tider visar ungefär när man skrivit med varje kontakt, utan att visa vem |
| Kontakter: namn, när ni möttes, nycklar, mötets hemligheter (0029) | `olm.state.v1` | Som ovan |
| Inställningar: serverns adress, intervallet, historikens längd, låstiden och tangentbordet | `olm.state.v1` | Som ovan |

## Angripare

| Angripare | Kan | Kan inte (om koden stämmer) |
| --- | --- | --- |
| **Den som driver servern** | Se brevlåde-ID, paketets storlek (hinken, typ 0, kedjeindex; 0004 §4), när det kom och IP-adressen; för äldre kontakter utan det yttre låset (paketformat 3; med format 4, 0029, ser servern inget av Olm): i ett första meddelande (Olm typ 0, tills sessionen har läst ett svar) avsändarens Olm-identitetsnyckel, basnyckeln och mottagarens engångsnyckel i klartext (vodozemac 0.11.2, `src/olm/messages/pre_key.rs:111-127`), så att samma avsändare kan kännas igen i flera brevlådor och från flera IP-adresser, och kopplas till en QR-kod som servern har sett; i vanliga meddelanden avsändarens ratchet-nyckel och kedjeindex, och eftersom samma ratchet-nyckel står kvar tills sessionen har läst ett svar kan servern koppla ihop en konversations brevlådor mellan dygn och IP-adresser (mot 0004 §3); tappa, fördröja, kopiera eller flytta paket; lämna egna paket i en känd brevlåda | Läsa innehållet; se vem som pratar med vem utöver IP och tid, utom genom nycklarna i Olm:s klartext: har servern sett båda QR-koderna ser den vem som skriver till vem (mottagarens engångsnyckel i typ 0); få appen att visa ett ändrat paket (Olm-MAC) |
| **Den som driver servern, när kontrollen i bakgrunden är på** (0030, av från början, `OGRANSKAT (0030)`) | Dessutom: se samma IP-adress fråga efter samma brevlådor runda efter runda, dygnet runt, också när appen är stängd; därmed koppla ihop brevlådorna och, utan Tor, känna igen telefonen från dag till dag och över nätbyten (varje dygns brevlåda frågas i tre dygn); se hur ofta telefonen frågar och när den är avstängd eller utan nät; se kontakternas IP-adresser skriva till en telefon den kan följa | Få en lista eller en fast adress från telefonen; läsa något. Med Tor via Orbot har den bara tiderna |
| **Den som läser appens lagring utanför valvet** på en upplåst telefon (root eller en undersökning), när kontrollen i bakgrunden är på (0030) | Läsa serverns adress, Orbots port, brevlåde-ID för de dygn som hämtas nu och 3 dygn framåt och en markör per brevlåda (som visar när det senaste paketet kom); med dem hämta de krypterade paketen, bevaka brevlådorna på avstånd de dygnen, lämna skräp som ger falska notiser eller fyller brevlådan, och räkna kontakterna | Läsa paketen eller få fram nycklar, namn eller meddelanden: de ligger i valvet |
| **Nätet mellan telefon och server** | Se att telefonen pratar med servern, och storlek och tid. Med kontrollen i bakgrunden (0030): jämna anrop dygnet runt, och på svarets storlek när något nytt kom | Läsa eller ändra något: TLS med systemets CA:er |
| **Den som känner en brevlådes ID** (0002, fråga c och i) | Lämna skräp eller kopior där; hämta de krypterade paketen; fylla brevlådan, så att riktiga paket får 507 i upp till 48 timmar | Läsa paketen; få skräpet visat som ett meddelande. Raderna "kunde inte läsas", "saknas" och "kom fram för sent" kan dock visas (0008 (i)) |
| **Vem som helst som når servern** | Fylla hela serverns minne med skräp till slumpade brevlåde-ID:n, utan att kunna något ID: med 192 MiB räcker en enda adress i cirka 25 minuter (räknat, inte kört). Alla får då 507 när de skickar, i upp till 48 timmar åt gången (`relay/README.md`, "Hela servern kan fyllas"; kodgranskningen 2026-12-07, fynd 4) | Läsa eller ta bort det som redan ligger där; få appen att tappa det som väntar på att skickas |
| **En kontakt** | Läsa det du skickar till den; skicka meddelanden med påhittade ID eller tider | Läsa dina andra konversationer |
| **Den som har telefonen i handen, upplåst** | Läsa det som visas | App-låset (F4): appen låses när den öppnas och efter den tid i bakgrunden som användaren valt (direkt, 1, 5 eller 15 minuter, 5 från början; F17), med telefonens eget lås. Det döljer bara skärmen; valvets nyckel kräver inte upplåsning (steg 2 i 0011) |
| **Den som har telefonen, låst** | – | Läsa valvet (Keystore-nyckeln kräver upplåst telefon på Android 9+) |
| **En annan app på telefonen** | – | Läsa appens filer (privat katalog, ingen backup, `FLAG_SECURE`) |
| **Leverantörskedjan** | Ett ändrat paket på pub.dev, crates.io eller i en action | – (se `flutter-och-bygget.md`) |
| **Den som sprider en falsk APK på en falsk sida** (0014 §1–2) | Få den som hämtar appen från fel ställe att installera en ändrad app, som då kan göra vad den vill med nycklar och meddelanden; låta den falska appen visa vilket fingeravtryck som helst i "Teknisk information" | Få den installerad som uppdatering över den riktiga appen: certifikatet skiljer sig och Android vägrar (Androids regel, "ej provat här" enligt 0014); klara kontrollen före installationen med `apksigner` mot certifikatets fingeravtryck i README, SECURITY.md, releasen och på hemsidan (0014 §2 (2b)) |
| **Den som får tag i signeringsnyckeln** (0014 §2) | Signera en ändrad app som Android installerar som uppdatering över den riktiga, med samma fingeravtryck som det publicerade, så att också kontrollen med `apksigner` går igenom | Lägga den på ägarens GitHub eller hemsida utan att också ha kontot. Skyddet är att nyckeln bara finns hos ägaren, aldrig i repot eller CI: `.gitignore` tar nyckelfiler och `key.properties`, `test/security/no_keys_test.dart` kontrollerar att inga ligger i repot, och release-bygget sker på ägarens dator (0014 §2, `CLAUDE.md` "Aldrig"). **Förlorad nyckel:** ingen uppdatering kan längre installeras över den gamla appen; användarna måste avinstallera och installera om, och Google säger att paketet då inte går att registrera (0014, "Registrering"; verifieringen från 2027) |
| **Den som tar över ägarens GitHub-konto eller repot** (0014 §1, §3) | Lägga upp en release med en ändrad APK; ändra README, SECURITY.md, hemsidan (om den ligger på GitHub Pages) och versionsfilen, så att en ny användare får fel app och fel fingeravtryck att jämföra med, och så att uppdateringskontrollen säger att en ny version finns (länken i appen är fast och går till hemsidan, 0014 §3); ändra koden på `main` eller flytta taggen, så att ägarens nästa release bygger in ändringen med den riktiga signaturen | Själv signera en uppdatering: nyckeln finns inte på GitHub, så den som redan har appen är skyddad av certifikatet tills ägaren bygger från ändrad kod. Därför måste ägaren läsa diffen sedan förra releasen innan en release byggs; det steget saknas i `docs/release.md` i dag (F16). Kontots skydd (tvåfaktor, skyddade grenar) är ägarens sak; inget i repot kontrollerar det |

## Godtagna risker (ägaren 2026-12-07)

Ägarens svar på den oberoende kryptogranskningen 2026-12-07
([`kryptogranskning-2026-12-07.md`](kryptogranskning-2026-12-07.md)).

- **NFC vid mötet kan avlyssnas** (fynd 4, [0026](../decisions/0026-nfc-vid-motet.md),
  "Ägarens beslut 2026-12-07 (kväll)"). Den som har en antenn inom några
  meter under bytet får båda telefonernas koder. Med `shaid:3` (F33) är
  det båda riktningarnas hemlighet, och då är Olm det enda låset mot den
  personen. Ägaren godtar risken. Användaren väljer kamera eller NFC vid
  varje möte: "Min QR" visar alltid QR-koden och kameran, och NFC startar
  bara när användaren trycker på "Håll ihop telefonerna". Appens text om NFC säger att kameran är säkrast. Kryptoexperten svarar på om risken är godtagbar (fråga 52). Den som
  har en förberedd enhet **mellan** telefonerna kan dessutom sitta mitt i
  båda låsen och få samma kontrollkod på båda, med ungefär 2^33 hashar (0029,
  "NFC utan commitment"). Därför krävs commitment, eller att NFC är av, före
  första utdelningen.
- **Servern ser Olm-typen och avsändarens identitetsnyckel i de första
  meddelandena** (fynd 6, #90, och raden "Den som driver servern" ovan).
  Ingen åtgärd: med två lås (0027) beror innehållets sekretess inte på
  det. F33 är byggt, så för kontakter som har mötts med `shaid:3` ligger det
  under det yttre låset. Det gäller bara äldre kontakter som inte har mötts
  igen.
- **För äldre kontakter, som inte har mötts igen sedan F33, vilar
  innehållet bara på Curve25519** (Olm). Efter
  NSA:s varning i december 2026 kan en ny klassisk attack mot 256-bitars
  kurvor inte uteslutas (0025, "Efter NSA:s varning (2026-12-18)"). Det
  som står om en kvantdator nedan gäller också en sådan attack.
- **Den som filmade QR-koden eller avlyssnade NFC-bytet och senare har en
  kvantdator** kan läsa det mötets meddelanden (ägaren 2026-12-07 kväll,
  [0027](../decisions/0027-tva-las.md)): hen har mötets hemlighet och kan
  knäcka Olm. Det krävs båda koderna: en film av
  båda skärmarna eller ett avlyssnat NFC-byte. Ett foto av en kod räcker
  inte (0029, "Vad det ger, och inte"). Skyddet mot kvantdatorer vilar bara på symmetriska nycklar från
  mötet, och inget kvantsäkert asymmetriskt nyckelutbyte planeras.
- **Introducerade kontakter** (0020) har bara Olm tills ni har mötts.
- **Tas telefonens skärmlås bort på Android 12 till 14 försvinner
  identiteten.** Valvets nyckel kräver en upplåst telefon
  (`KeystoreVault.kt`), och Android raderar den då. Kontakterna och
  historiken går inte att få tillbaka, och ni måste mötas igen. Utan
  skärmlås går det inte heller att skapa en identitet där. Kört 2026-12-27
  på emulatorer (API 31 till 34; på API 35 finns identiteten kvar), inte på
  en riktig telefon. Vad som ska gälla väljer ägaren.

## Utanför modellen i den här fasen

- En telefon med root, eller med skadlig kod som läser minnet.
- Trafikanalys över tid, och att flera brevlådor från samma IP kan kopplas
  ihop (0002, fråga a; 0004 §9).
- Att leverantören av servern loggar (0002, fråga b).
- Säkerhetskopior.
- Hur säkert det yttre låset med mötets nyckel är (0027, 0029): det är
  byggt och används, men ingen kryptoexpert har granskat det (G6).
