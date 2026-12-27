# Logg

Loggen över paket och körningar, flyttad hit ur
[`ROADMAP.md`](ROADMAP.md) 2026-11-30.

Nyast först. En rad per paket eller körning som ändrar något.

- 2026-12-27 – F39, del 3: README, integritetspolicyn, `data-safety.md`,
  butikstexterna och granskningsdokumenten beskriver `shaid:3`,
  paketformat 4 och de tre behörigheterna för kontrollen i bakgrunden.
  Policyn på engelska har fått styckena om NFC och notiser. Butikstexterna
  säger att servern bara sparar i 48 timmar. Texten "Kameran är säkrast:
  NFC kan avlyssnas på nära håll", som ägaren beställde 2026-12-07 och som
  glömdes i F33, finns nu i appen, med ett test att "Min QR" alltid erbjuder
  kameran. Hotmodellen säger vad som händer när skärmlåset tas bort på
  Android 12 till 14.
- 2026-12-27 – F39, del 2: en chatt under en annan sida räknar inte
  meddelanden som visade och skickar inget läskvitto (regel 1 i 0031),
  bakgrundskontrollen missar inte bilder på en långsam lina, och ett
  tillfälligt fel i nyckellagret leder inte till sidan som raderar
  identiteten. Under Server: "Prova anslutningen", en fråga innan adressen
  byts, och den går att ta bort. Mötet säger vilken server du har. Utkast i
  text finns kvar när appen låses, bildminnet töms när den låser sig, och
  notisen följer appens språk. Relayn släpper platsen för den som väntar
  innan svaret skrivs. CI kräver bakgrundstjänsten i manifestet och kör
  `audit` när `relay/` ändras. Inte ändrat: `KeystoreVault.kt` skapar en ny
  nyckel när den gamla saknas, som testet i `integration_test/` kräver. Kört
  i molnet: hela sviten, relayns tester och en mutation per regel. Ej
  provat på telefon.
- 2026-12-27 – F39, del 1: fel från de två granskningarna samma dag som
  kunde radera meddelanden eller stoppa det som skickas (ägarens ja samma
  dag). Äldre brevlådor läses före nyare, ett nekat paket stoppar inte
  resten av utkorgen, en klocka som hoppar framåt raderar inte historiken,
  en borttagen kontakt kommer inte tillbaka, och "Kom kanske inte fram"
  visas efter 48 timmar utan livstecken från kontakten. Också: ett stort
  paket får mer tid på en långsam lina, i appen och i relayn (90 sekunder,
  mot 30 förut, och `408` i stället för `400` när tiden går ut), och en
  blockering gäller mitt i en hämtning. Den oberoende granskningen hittade
  fyra fel på vägen, som är rättade: en långsam lina räknades som ett nej
  från servern, ett nekat meddelande kunde skickas så sent att det inte gick
  att läsa, en nekad bild fastnade efter omstart, och på en telefon som
  stängs av varje natt togs historiken aldrig bort. Kört i molnet: hela
  sviten och en mutation per regel. Ej provat på telefon.
- 2026-12-27 – 0014, ägarens beslut samma dag om Googles
  utvecklarverifiering: ADB under testfasen, och ett fullt konto (V1) före
  det öppna släppet. Googles regler är lästa igen. 0014, `release.md`,
  `hemsida.md`, F9, G9 och G11 är uppdaterade. Bara dokument.
- 2026-12-23 – F38 byggt (0031, ägarens beslut samma dag): ringar för
  skickat och läst i chatten. En ring när servern har tagit emot
  meddelandet, två när kontakten har läst det. Kvittot är ett vanligt
  Olm-meddelande och skickas bara för ett meddelande som bad om det och
  som chatten har visat, efter 2 till 20 sekunders slumpad väntan.
  Läskvitton är av från början (Inställningar › Integritet). Inget steg
  för "mottaget", ingen ändring i relayn, ingen ny kryptografi. Rättat på
  vägen: en chatt som öppnades med ungefär tjugo olästa meddelanden eller
  fler blev aldrig klar. Kört i molnet: hela sviten och en mutation per
  regel. Ej provat på telefon.
- 2026-12-23 – Kodgranskningen 2026-12-07, fynd 5: CI letar varje måndag
  efter kända sårbarheter i Rust-paketen i `flutter_vodozemac` och i relayns
  Go. Första körningen gav fyra träffar i Rust-paketen, och ingen av dem når
  appen (`docs/granskning/flutter-och-bygget.md`).
  I Go hittade den GO-2026-7052, rättad i Go 1.27.5, så CI bygger och
  testar nu relayn med den versionen.
- 2026-12-23 – Kodgranskningen 2026-12-07, fynd 3, 4 och 6–9 och
  småsakerna (fynd 1 och 2 rättades i #158; fynd 5 är raden ovan). En full
  brevlåda kommer fram också på en långsam lina: tidsgränsen gäller tystnad,
  i appen och i relayn, och högst tio minuter för ett svar. Tor eller en ny
  server gäller från nästa paket, också mitt i en sändning, och avbryter en
  hämtning som pågår den gamla vägen. Skrivfältet töms
  direkt, och texten kommer bara tillbaka om meddelandet inte finns bland
  det sparade (eller om det inte gick att läsa efter). Rensningen av
  historiken läser inte allt varje runda. Mottagna bilder måste vara vanlig
  JPEG. Inställningar som sparas skriver inte över varandra. Att vem som
  helst kan fylla hela serverns minne står nu i hotmodellen och i
  `relay/README.md`; skyddet är ett val för ägaren före G2. Relayn behöver
  uppdateras på servern för att den långa skrivtiden ska gälla.
- 2026-12-23 – F33, efter provet på telefonerna: bekräftelsepaketets
  slumpade tid räknas vidare när appen pausas, i stället för att slumpas
  om varje gång skärmen släcks (0029, "inom en timme medan appen är
  öppen"). I debug-bygget är tiden högst en halv minut. Ett meddelande
  till en ny kontakt som väntar på att mötet bekräftas visas som "Väntar
  på mötet · tid", inte som skickat. `OGRANSKAT (0029)`.
- 2026-12-23 – F35 borttaget: ägaren skrev "Vi tar bort ntfy iden nu."
  All push från PR #169 är borttagen ur relayn, appen, manifestet och
  dokumenten (0024, "Ändring 2026-12-23"). Appen hämtar som före F35,
  bara när den är öppen.
- 2026-12-23 – F37, steg ett: kontroll i bakgrunden (0030 (M1), (K1)),
  efter ägarens ja samma dag (G27). Inställningar › Hämtning med två
  lägen. I bakgrunden frågar appen relayn om något nytt finns, var 15:e
  minut eller glesare, och visar notisen "Nytt meddelande"; inget tas
  emot eller dekrypteras, och valvet rörs inte. Brevlådor för 3 dygn
  framåt, serveradressen och Tor-porten sparas utanför valvet.
  Androids egen schemaläggare, inga nya beroenden, tre nya behörigheter.
  "Målet" i `CLAUDE.md` har den nya meningen. Inte provat på telefon.
  `OGRANSKAT (0030)`.
- 2026-12-23 – Underlag 0030: kontroll i bakgrunden med eget intervall
  (ägarens beställning samma dag), med grinden G27, paketet F37 och
  frågorna 74–78 till kryptoexperten. Inget är byggt.
- 2026-12-21 – F35: notiser när appen är stängd (0024), före G2 efter
  ägarens ord samma dag. Relayn tar emot anmälningar under `/v2/push/`
  med `-push-base` och skickar en tom signal till ntfy på maskinen, högst
  en per adress och minut. Appen har egen Kotlin för UnifiedPush AND_3,
  notisen "Nytt meddelande" utan något på låsskärmen, `POST_NOTIFICATIONS`
  och en egen sida under Inställningar. `check-manifest.py` släpper bara
  igenom mottagaren och tjänsten avstängda. Inte provat på telefon.
  `OGRANSKAT (0024)`.
- 2026-12-19 – F33, steg 5: raden om mötets nyckel under kontakten, i
  kontaktlistan, kontaktvyn och ovanför textfältet i chatten: "Saknar
  mötesnyckel …" för kontakter från före lagret, att den andra också
  behöver skanna, och att mötet väntar på bekräftelse. "Teknisk
  information" säger vad koden innehåller nu och att lagret är ogranskat.
  Rutan vid ett möte med `shaid:3` visar inget fingeravtryck.
  `OGRANSKAT (0029)`.
- 2026-12-19 – F33, steg 4: `shaid:3` och mötet i appen (0029, "Mötets kod
  på telefonen", "Debug-bygget"). "Min QR" visar en kod med mötets
  hemlighet, eller svaret till den man nyss skannade med kontrollkoden och
  "Ny kod". Skannern och NFC räknar ihop koderna, visar kontrollkoden över
  hela koden och sparar först efter ett ja. En kontakt som redan finns får
  en egen ruta utan namnfält. `shaid:2` läses bara i debug-bygget, och
  "Kopiera koden" kopierar en kod utan hemligheten. Texten "Koden är inte
  hemlig" är bytt: koden är hemlig nu. NFC bär hemligheten utan commitment
  (grind före utdelning). `OGRANSKAT (0029)`.
- 2026-12-19 – F33, steg 3: paket version 4 i transporten (0029,
  "Paketet", "Bekräftelsen", "Befintliga kontakter"). Det yttre låset
  läggs vid varje sändning (`sealForRelay`), brevlådorna räknas ur mötets
  nyckel, bekräftelsepaketet går vid en slumpad tid inom timmen och igen
  efter ett dygn, en ny kontakts paket ligger kvar tills mötet är
  bekräftat, och det gamla (version 3) stängs 48 timmar efter att
  kontakten har bytt och alla brevlådor har hämtats en gång till. Relayn
  tar emot 65 740 byte. Ändrat i 0029: bekräftelsepaketet är alltid tomt,
  aldrig profilen, är skyldigt efter varje möte, och säger om avsändaren
  själv är obekräftad (då svarar den andra, högst en gång per dygn).
  Granskningen hittade två allvarliga fel som är rättade: i "Direkt"
  stängdes det gamla aldrig, och en telefon som redan var bekräftad
  skickade aldrig sitt paket. Inget möte med `shaid:3` går att göra i
  appen än.
  `OGRANSKAT (0029)`.
- 2026-12-18 – F33, steg 2: mötets koder och nyckel i valvet (0029,
  "Mötets kod på telefonen"). `OlmService` har `showMeetingCode`,
  `scanMeetingCode`, `acceptMeeting` och `cancelMeeting`: lediga och bundna
  koder, svarsmärket, 10 och 30 minuter, och mötets nyckel sparad som
  obekräftad i samma skrivning som sessionen. Texten `shaid:3` läses och
  skrivs i `lib/crypto/`. En kontakt från `shaid:3` har ingen
  adresseringsnyckel. Inget i appen använder det än, och bekräftelsen
  finns inte (steg 3). 29 tester av flödena i 0029.

- 2026-12-18 – F33, steg 1: kryptokärnan (0029). `meeting_key.dart`
  (koden, svarsmärket, kontrollkoden över hela koden, `T`, de fyra
  nycklarna, brevlåde-ID:t) och `packet_v4.dart` (det yttre låset), märkta
  `OGRANSKAT (0029)`. Inget i appen använder dem än. Fasta vektorer
  räknade med Python (`hashlib`, `hmac`, egen HKDF kontrollerad mot RFC
  5869 A.3 och mot `cryptography`), och ett paket låst i Python som appen
  öppnar. 13 mutationer, alla fångade; granskaren körde 12 egna, och de
  som överlevde (storleksgränserna) har fått tester.

- 2026-12-18 – F33, beslutet (ägaren 2026-12-18: "bygg nu" och, om
  AI-granskningens tre ändringar, "ta hansyns till det också"). Nytt
  underlag 0029: mötets nyckel som den byggs, med en gemensam nyckel ur
  båda hemligheterna, brevlådorna ur mötets hemlighet och det yttre låset
  lagt vid sändningen. Beslut 7 i `CLAUDE.md`. Bara text, ingen kod.
  Två oberoende granskningar av underlaget: svarsmärket i koden, reglerna
  för mötets kod, bekräftelsen och frågorna 71–73 kom till efter dem, och
  är Claudes, inte ägarens eller AI-granskningens.

- 2026-12-18 – AI-granskning av kryptot (ägaren 2026-12-18, i projektet:
  "ja" till att lägga in svaren i `fragor.md`). Svaren på frågorna 1–66,
  tolv fynd och förslagen framåt står i
  `docs/granskning/ai-kryptogranskning-2026-12-18.md`, och `fragor.md`
  har en hänvisning dit och följdfrågorna 67–70. Det är inte G6:
  kryptoexperten ska bekräfta svaren. Bara text, ingen kod. Granskningen
  gjordes på `1a2fb8b`, före #161.
- 2026-12-18 – Efter NSA:s varning (ägaren 2026-12-18: "fixa alla fel
  och ta reda på om det appen Är  verkligen kvant och AI resesistent,
  krypter mässigt."). Flutter 3.47.7 → 3.47.9 (Dart 3.13.7) i CI, spiken
  och `pubspec.yaml`: 3.47.8 rättar hur `dart:io` litar på certifikat
  (GHSA-frr6-h895-5pxp, läst i en andrahandskälla). Paketversionerna i
  låsfilerna är oförändrade. Med Dart 3.13.7 erbjuder appen X25519MLKEM768, så T0 i F32
  är uppfylld och testet som låser grupperna har den nya listan. Relayns
  driftanvisning har P-384 som reserv i nginx och i certifikatets nyckel
  (inte provat med nginx). 0025 har ett nytt avsnitt, 0027 och
  hotmodellen en rad om en klassisk attack mot kurvan, och `fragor.md`
  frågorna 62–66. F33 är inte byggt: innehållet vilar fortfarande bara på
  Curve25519. Testerna är körda lokalt med Flutter 3.47.9. Inte provat
  på en telefon.

- 2026-12-09 – F36, inställningar för rutan (ägarens beställning
  2026-12-09: "Lägg till Notification settings i Inställningar kanske").
  Ny sida Inställningar › Notiser i appen: visa rutan (på från början),
  visa vem som skrev (på; av ger bara "Nytt meddelande") och vibrera kort
  (av). Pricken och antalet i chattlistan finns alltid. Tre nya
  inställningar i den sparade kartan, bara när de ändras. Nio nya texter.
  Vibrationen går genom Flutters `HapticFeedback`: ingen behörighet och
  inget beroende. Testerna är körda lokalt med Flutter 3.47.7. Inte
  provat på en telefon, och vibrationen kan bara provas där.
- 2026-12-09 – F36, nya meddelanden syns i appen (ägarens beställning
  2026-12-08: "Själva appen visar inte notiser när jag får ett
  medelande.", och valet "Oläst-prick + ruta i appen"). Chattlistan visar
  en prick och "N nya meddelanden", fliken Chattar ett antal, och i andra
  vyer kommer rutan "Nytt meddelande från [namn]" med knappen "Visa"
  överst på skärmen. Aldrig text ur meddelandet. Fyra nya texter. Inget
  utanför appen: ingen notis, inget ljud, ingen behörighet, inget
  beroende och inget i kryptot. I transporten bara en läsning av att det
  sparade är inläst. Två oberoende granskningar: den andra hittade ett
  allvarligt fel (en ruta som aldrig ritats låg kvar på skärmen), rättat
  med test. Rutan är också tyst på Min QR, skannern och NFC-mötet. Det
  som inte är rättat står i PR:en. Testerna är körda lokalt med Flutter
  3.47.7. Inte provat på en telefon.
- 2026-12-07 – Fynd 1 och 2 i kodgranskningen 2026-12-07, tester först
  (fem nya, alla röda före rättningen). Fynd 1: en ny kontakt med en annan
  kontakts adressnyckel nekas i `met_contact.dart` och i Olm-lagret, och
  läget "Direkt" frågar bara en gång per brevlåda. Regeln är fråga 61 till
  kryptoexperten. Fynd 2: hämtrundan slumpar tiden i millisekunder, så ett
  eget intervall upp till ett dygn fungerar med en kontakt. En ny text i
  appen (`scanAddressTaken`).
- 2026-12-07 – Fynd 9 i kryptogranskningen (`unpad`): tester först, körda
  med riktig Olm. Utfyllnaden tar inte bort användarens mellanslag i
  slutet, eftersom texten ligger inuti JSON. Det är chatten som klipper
  texten innan den skickas. Tre nya tester och tydligare kommentarer;
  inget i kryptot eller paketformatet ändrat. Ägaren valde att chatten
  klipper texten som i dag, och `unpad` ändras inte.
- 2026-12-07 – Ägarens svar på fynd 7, 8 och 10 i kryptogranskningen:
  fråga 60 till kryptoexperten (ny upplåsning för pickle-nyckeln), ingen
  åtgärd för klassisk TLS (T0), och RSA-4096 i `docs/release.md` med en
  plan för APK Signature Scheme v3.2 (hybrid med ML-DSA). Fynd 9 tas i
  en egen PR. Ingen kod.
- 2026-12-07 – G26: ägaren valde (P2) i 0028, kontrollkoden räknas på
  hela koden från båda telefonerna. Byggs i F33 efter G6, med
  kryptoexpertens konstruktion (fråga 58). Ingen kod.
- 2026-12-07 – Ägarens svar på den oberoende kryptogranskningen samma
  dag (`docs/granskning/kryptogranskning-2026-12-07.md`). Nytt underlag
  0028: ja till commitment vid NFC (inget Bluetooth) och till brevlådor
  från mötets hemlighet, båda i F33 efter G6; kontrollkoden över hela
  koden väntar på ägaren (G26). 0026: ägaren godtar risken med NFC, och
  användaren väljer kamera eller NFC vid varje möte (läst i koden). 0027:
  bara symmetriska nycklar mot kvantdatorer, inget tredje lås. Frågorna
  57–59 och hotmodellen. Ingen kod.
- 2026-12-07 – G25, ägarens svar på kvällen: raden i kontaktvyn blir
  "Saknar mötesnyckel. Skanna varandras QR-koder nästa gång ni ses.",
  också för introducerade kontakter, som bara har Olm tills ni ses.
  Kravet att låsen är granskade och byggda före utdelning står kvar.
  Ägarens idé om en ny hemlighet genom vännen är fråga 9 i 0020 och 56 i
  `fragor.md`. Ingen kod.
- 2026-12-07 – G25: ägaren valde (A) två lås. Nytt underlag 0027
  ("Accepted by owner"): nyckeln från mötet (0025 del 1) är SHA:s
  huvudlås runt Olm, och sekretessen får aldrig bero på asymmetrisk
  kryptering. 0025 och 0026 uppdaterade (NFC bär hemligheten när del 1
  byggs), F33 först bland paketen som väntar på G6, och kryptoexperten
  börjar med frågorna 54–55. Förslag på texten "Skanna igen för fullt
  skydd" för kontakter från före lagret (K1). Ingen kod; butikstexterna
  och integritetspolicyn är oförändrade.
- 2026-12-03 – F31 del 2 (0026): knappen "Håll ihop telefonerna" på Min
  QR efter telefonens lås, sidan med nedräkning, samma ark och kontrollkod
  som vid QR, texterna och testprotokollet 3.5d–3.5i. F31 klart och i
  arkivet; bytet mellan riktiga telefoner är ej verifierat.
- 2026-12-03 – F31 del 1 (0026, NFC vid mötet): ägarens ja inskrivet i
  0026 (G24 klar). Ramen och mötet i Dart med en ny kod för varje försök,
  HCE-tjänsten och läsarläget i Kotlin, behörigheten `NFC` och den skyddade
  tjänsten i manifestet och manifestkontrollen. Märkt `OGRANSKAT (0026)`,
  frågorna 50–53. Ingen knapp än.
- 2026-12-03 – G22: ägaren sa ja till 0024 (notiser utan Google) med
  alla rekommendationer. Besluten står i underlaget, och bygget är
  paketet F35, efter G2. Inget är byggt. "Målet" i `CLAUDE.md` och 0002
  har den nya meningen om push (0024, "Målet"). Ägaren sa samma dag att
  Claude mergar också den ändringen.
- 2026-12-03 – F32, T0 (0025): `relay/tlsprobe` svarar på `/groups` med
  de grupper klienterna erbjöd, och ett test i
  `test/chain/tls_resumption_test.dart` låser appens grupper till X25519,
  P-256 och P-384. Faller när Dart börjar erbjuda X25519MLKEM768. Kört
  här: Go-testerna (med en mutation) och samma anrop med Dart SDK 3.13.5
  på Linux. Flutter-testet körs bara i CI. Inte på en telefon.
- 2026-12-03 – G23: ägaren sa ja till 0025 med alla rekommendationer
  (K1, `shaid:3`, kopiering utan hemlighet, Debian 13, T0). 0025 är
  "Accepted by owner". Serverns del av F32 är inskriven i `relay/DRIFT.md`
  och `relay/README.md` (ej provad, G2). F33 väntar på kryptoexperten.
- 2026-12-03 – F34, Min QR göms bakom upplåsning (ägarens beställning
  2026-12-03, punkt 2): `QrReveal` och `AppLock.confirm`, fem nya texter.
  Testerna är körda lokalt med Flutter 3.47.7 och i CI. Fingeravtryck,
  PIN-skärmen och TalkBack är inte provade på en telefon.
- 2026-12-03 – Underlag 0025, kvantresistens (G23, "Proposed – owner
  decides"): (2) en hemlighet från mötet, ny vid varje visning, som ett
  yttre lager utanför Olm med QR-formatet `shaid:3`, och (7) hybrid-TLS
  X25519MLKEM768 mellan appen och relayn. Frågorna 40–49 till
  kryptoexperten i `fragor.md`, och paketen F32 och F33. Kört: Dart SDK
  3.13.5 (Flutter 3.47.7) på Linux erbjuder bara X25519, P-256 och P-384.
  Inget är byggt; inget provat på telefon eller server.
- 2026-12-03 – Underlag 0026, NFC vid mötet (G24, "Proposed – owner
  decides"): samma text som QR-koden över HCE och läsarläge, bara på i
  högst 60 s efter upplåsning, förslag att kontrollkoden förblir obligatorisk, avlyssning,
  reläattacker och hemligheten i 0025. Inget byggt.
- 2026-12-01 – `CLAUDE.md`, "Ägarens beslut" 4–6: Claude mergar också
  PR:er som skriver in ägarens egna beslut i Målet, Ägarens beslut eller
  Aldrig, och PR:er med nya texter i appen. Inte det som står sist under
  Aldrig. F29 mergar ägaren, efter G18.
- 2026-12-01 – Underlag 0024, notiser utan Google (G22, "Proposed –
  owner decides"): UnifiedPush med ntfy på samma VPS som relayn, vad
  servern och push-tjänsten då ser, och frågorna 32–39 till
  kryptoexperten i `fragor.md`. Inget är byggt eller provat. unifiedpush.org
  och docs.ntfy.sh är spärrade i molnmiljön och ej lästa.
- 2026-12-01 – G19 och G21: `CLAUDE.md` ("Målet") och 0001 D1 har
  undantaget för presenterade kontakter (0020), och intervallen i "Målet"
  och 0002 stämmer med appen (#126). Ägaren sa 2026-12-01 att Claude
  mergar också de PR:erna; båda är granskade av en separat agent.
- 2026-12-01 – F28, del 2 (0019, "Texter i appen"): valet "Använd Tor
  (kräver Orbot)" och porten under Inställningar › Server och hämtning,
  beskedet i chatten när appen inte når Orbot (`ServerStatus.noTor`),
  ett stycke i "Teknisk information", integritetspolicyn,
  `data-safety.md`, hemsidans text, ändringsloggen och testprotokollet
  (5d). F28 är flyttat till arkivet. Testerna är körda bara i CI.
  Riktig Orbot är inte provad.
- 2026-12-01 – F28, del 1 (0019 (T2), (I1), (I2)): `HttpRelayClient` kan
  gå genom Orbot (`TorProxy`): en tunnel till servern med dess namn,
  aldrig direkt, bara `https`, 60 sekunders tidsgräns och ett namn för
  Tor per anrop eller per start. Inställningarna `tor` och `torPort`
  (8118) sparas. Inget val i appen än (del 2). Testerna är körda bara i
  CI, mot en låtsad proxy; riktig Orbot och Tor är **ej verifierat**.
- 2026-12-01 – F27, del 3 (0018, "Texter i appen"): mikrofonknappen i
  chatten (håll in), appens förklaring före Androids fråga, "Spelar in …"
  med tid och stapel, röstmeddelandet visas innan det skickas, spelare i
  chattbubblan, och beskeden säger "röstmeddelande". Svenska och engelska
  texter. F27 är flyttat till arkivet. Testerna är körda bara i CI på
  GitHub, med en låtsad telefon; mikrofonen, Androids fråga, ljudet och
  TalkBack är **ej verifierat**.
- 2026-12-01 – F27, del 2 (0018, "Så skulle det fungera" 5–7): röst
  skickas och tas emot som bitar med `"k":"röst"`
  (`MessagingService.sendVoice`, `ChatController.sendVoice`), sparas som
  bilderna och kontrolleras med `VoiceClip.check` innan den skickas,
  sparas, lämnas ut eller spelas. `VoiceChannel.kt` spelar upp från minnet
  (`MediaPlayer` med `MediaDataSource`). Längden skickas inte; den räknas
  ur filen. Ingen knapp och ingen spelare i chatten än (del 3). Att
  ljudet hörs är **ej verifierat**. Testerna är körda bara i CI på
  GitHub (uppspelningen på emulatorn, utan ljud).
- 2026-12-01 – F27, del 1 (0018 (R1), (K1), (L1), (B1), ägarens beslut 6):
  manifestet begär `RECORD_AUDIO` (och kräver ingen mikrofon), och CI:s
  kontroll godtar den men avvisar fortfarande det biblioteken lägger till.
  `VoiceChannel.kt` spelar in i minnet med `AudioRecord` och `MediaCodec`
  (AAC LC i ADTS, 16 kHz, högst 960 000 byte) och slänger inspelningen när
  appen går i bakgrunden. `VoiceClip` kontrollerar filen. Ingen knapp i
  appen än. Kodaren körs på emulatorn; mikrofonen och Androids fråga är
  **ej verifierade** (kräver en telefon).
- 2026-12-01 – F26b, del 3 (0017, "Texter i appen"): knappen "Skicka
  bild", den omgjorda bilden med förklaringen innan den skickas, bilder i
  chatten (tryck för att se den större), beskeden om en bild som inte kom
  fram helt eller inte kunde visas, och "Bilden tas emot …" medan bitar
  väntar. Integritetspolicyn, `docs/data-safety.md` och ändringsloggen
  nämner bilderna. F26b är klart och flyttat till arkivet. Ej verifierat
  på en telefon. Mutationer bedömda genom läsning, inte körda.
- 2026-12-01 – F26b, del 2b (0017, "Avsändaren" 3–4, "Mottagaren" 4–7):
  appen skickar en bild i bitar (`MessagingService.sendImage`,
  `ChatController.sendImage`) och tar emot den: en hel, ren JPEG sparas
  och blir ett meddelande i chatten, annat ger ett besked. Bilderna läses
  via `ChatFiles`, följer historiken, "Radera alla chattar" och en
  borttagen kontakt, och hålls i minnet med "Spara inte". Ingen skärm
  än: det går inte att välja en bild i appen, och chatten visar en bild
  som "kunde inte läsas" tills del 3. Mutationer bedömda genom läsning,
  inte körda.
- 2026-12-01 – F26b, del 2a (0017, "Mottagaren" 5): Olm-lagret sparar en
  hel fil i en egen valvpost (`keepFile`, `files`, `fileBytes`,
  `markFileShown`, `file` i `encryptAll`). En skickad fil sparas i samma
  skrivning som bitarna och blir historik när den sista biten har lämnat
  utkorgen; en mottagen väntar tills den har visats. Filerna tas bort med
  historiken, utkorgen och kontakten. OGRANSKAT (0017), fråga 28 i
  `fragor.md`. Inget i appen använder det än. Mutationer bedömda genom
  läsning, inte körda.
- 2026-12-01 – F26b, del 1 (0017, "Avsändaren" 2): telefonen gör om en
  vald bild för en chatt (`pickLarge` och `remakeLarge` i
  `ProfileImageChannel`): hela bilden, vriden rätt, långa sidan högst
  1 600, JPEG med kvaliteten 80 som sänks stegvis och sedan mindre bild
  tills filen är högst 960 000 byte. Appens egen kontroll av filen
  (`ChatImage`, `lib/core/clean_jpeg.dart`, flyttad från profilbilden)
  vägrar allt utom en ren JPEG, både före sändning (högst 1 600 per sida)
  och för en bild från en kontakt (högst 2 048). Inget i appen använder
  det än. Mutationer bedömda genom läsning, inte körda.
- 2026-12-01 – F26a, del 3 (0017, "Mottagaren" 3, 6 och 7): appen tar
  emot bitar utan att visa dem som meddelanden, sätter ihop filen och
  lämnar över den, tar bort ofullständiga filer efter 72 timmar och
  slänger en fil om en bit bryter mot reglerna. En stor text vars valvpost
  saknas tas bort ur korgen. F26a är klart och flyttat till arkivet.
  Frågorna 25–27 i `fragor.md`.
  Mutationer bedömda genom läsning, inte körda.
- 2026-12-01 – F26a, del 2 (0017, "Avsändaren" 4 och "Mottagaren" 2):
  bitarnas paket och stora mottagna texter ligger i egna valvposter, som
  skrivs före tillståndet under namn som tillståndet redan har i reserv.
  En krasch vid någon skrivning lämnar sessionen som den var. Märkt
  `OGRANSKAT (0017)`. Mutationer bedömda genom läsning, inte körda.
- 2026-12-01 – F26a, del 1 (0017 (M1), (S1), (H2)): en fil delas i högst
  20 bitar om 48 000 byte, och sätts ihop igen med kontroll av antal,
  storlek och SHA-256. Märkt `OGRANSKAT (0017)` och listat i
  `ogranskat.md` och `fragor.md` (18–24). Inget i appen skickar bitar än. Två mutationer,
  bedömda genom läsning och inte körda.
- 2026-12-01 – Färdplanen städad: F24a, F24b, F25b, F25c och de gjorda
  delarna av F17 är flyttade till arkivet. Ägaren sa 2026-12-01 att Claude
  mergar också PR:erna med texter, och bekräftade taken i F25b.
- 2026-12-01 – F25c, del 2 (0016, fråga 2): valet "Direkt (medan appen är
  öppen)" ersätter 5, 10 och 30 sekunder, och ett eget värde är minst en
  minut. Sparade val på 5–59 sekunder läses som "Direkt", som de redan
  betedde sig efter del 1. Under valet står vad servern då ser, och samma
  sak står i "Teknisk information", integritetspolicyn, butikstexterna,
  Data safety och README. Varningen om för täta hämtningar visas inte för
  "Direkt" upp till 85 kontakter. Ägaren godkänner texterna i PR:en.
- 2026-12-01 – F25c, del 1 (0016 (B4)): appen använder `POST /v2/fetch`.
  Med ett intervall under en minut (5, 10, 30 s och egna värden) frågar
  appen efter alla brevlådor i ett anrop, varje kontakts äldsta först, och
  servern håller svaret i högst 25 sekunder. Nästa anrop följer tidigast
  en sekund efter det förra; efter ett tomt svar som servern inte väntade
  med, eller ett fel, pausar appen 30 sekunder. `pause()` avbryter anropet
  som väntar. Fler än 256 brevlådor (85 kontakter): varje brevlåda för
  sig, som förut. De längre intervallen hämtar som förut men ger varje
  kontakts brevlådor tiderna äldst först (fråga 10). Texterna och
  integritetspolicyn säger ännu inget om snabbläget; det är del 2, och
  delarna mergas ihop. En relay utan `/v2/fetch` ger "servern svarar inte"
  i snabbläget. Granskningen fann tre allvarliga fel, som är rättade:
  efter en omstart av relayn kunde en gammal markör få varje anrop att
  lämna ut allt igen, ett anrop som avbröts medan det anslöt blev kvar hos
  servern, och en paus medan markörerna lästes stoppade inte anropet.
- 2026-12-01 – F24b, del 3 (0015 punkt 1 och 7, (B1)): bilden under
  "Om dig" (välj, byt, ta bort med fråga först) och kontaktens bild i
  kontaktvyn, under namnet du gav och märkt som inte kontrollerad. En vald
  bild sparas direkt, också om appen hinner låsas medan väljaren är öppen.
  Integritetspolicyn, Data safety, Teknisk information och testprotokollet
  (5c.14–5c.16) nämner nu bilden. Texterna väntar på ägarens godkännande.
- 2026-12-01 – F24a, del 3 (0015 punkt 1, 7 och 8): "Om dig" under
  Inställningar med det egna namnet (högst 40 tecken), och kontaktvyn som
  öppnas från chattens huvud: namnet du gav först, under det vad personen
  kallar sig, märkt som personens eget val, och sedan "Verifierad i
  person". Listorna och chattens huvud visar bara namnet du gav.
  Integritetspolicyn, `data-safety.md` och "Teknisk information" säger vad
  som skickas och sparas. Texterna väntar på ägarens godkännande.
- 2026-12-01 – F17, radera en kontakt, tillägg efter F24a: raderingen tar
  också bort det kontakten har sagt om sig själv (valvposten och det som
  visas) och anteckningen om att kontakten har fått din profil. "Radera
  alla chattar" tar med en profil som väntar i utkorgen, och kontakten
  antecknas då som att den inte har fått den, så att den skickas igen.
- 2026-12-01 – F25b (0016 (B4)): `POST /v2/fetch` i relayn. Flera
  brevlådor i ett anrop, med markörer, och svaret hålls i högst 25
  sekunder tills ett paket kommer. Tak: 256 brevlådor per anrop, 2 000
  väntande totalt och 50 per klient (nya flaggor), 8 MiB per svar. Över
  taket och vid avstängning svarar relayn direkt och säger det i svaret,
  utan `429`. Mätt: 2 000 väntande med 256 brevlådor var tar cirka 67 MiB.
  Instansen står också i anropet (avvikelse från 0016, se
  `relay/README.md`). nginx-exemplet och `DRIFT.md` har fått blocket och
  de höjda gränserna, som inte är provade. Appen använder det inte än
  (F25c). Granskningen fann att programmet avslutades innan de väntande
  hann få svar vid avstängning; `run` väntar nu på `Shutdown`.
- 2026-12-01 – F24b, del 2 (0015 punkt 3 och 6): bilden går i
  profilmeddelandet (fältet `b`, base64) och sparas hos mottagaren i
  kontaktens profilpost. Mottagaren läser bara en bild som appen själv
  skulle skicka (`ProfileImage.check`); annars räknas namnet och numret
  ändå, utan bild. Den egna bilden ligger bland inställningarna, i
  tillståndets post. Ingen skärm ännu: del 3. Inga nya anrop i Olm-lagret
  och ingen ny text i appen.
- 2026-12-01 – F24b, del 1 (0015 (A1), (D1)): Androids egen bildväljare
  och omgörningen av den valda bilden i Kotlin (`ProfileImageChannel`),
  utan nytt beroende och utan ny behörighet: 256 × 256, JPEG, högst
  11 000 byte, skriven från bildpunkterna så att inget av originalets
  Exif, XMP eller IPTC följer med. Appen kontrollerar själv den nya filen
  (`ProfileImage.check`): den går igenom hela filen block för block och
  tar inte emot Exif, XMP, IPTC, färgprofil, kommentar eller något efter
  bildens slut. Själva bilddatat och tabellerna kan den inte se in i. Test
  på emulatorn (bara Android 15, API 35) med en bild som har GPS,
  orientering 6, XMP och IPTC. Det Androids kodare själv lägger till
  före bilddatat (till exempel en färgprofil) tas bort i Kotlin
  (`withoutExtras`), efter att emulatortestet föll utan det. Inget i appen
  använder bilden än. Manifestkontrollen stoppar
  nu komponenter från Google Play-tjänster.
- 2026-12-01 – F24a, del 2 (0015 (C2)): det egna namnet sparas i
  inställningarna med ett löpnummer, och skickas till varje kontakt vid en
  egen slumpad tid inom en timme från ändringen (från mötet för en ny
  kontakt), bara medan appen är öppen och aldrig två i samma sekund. Det
  som skulle ha gått medan appen var stängd skickas utspritt över den
  första minuten när den öppnas. En blockerad kontakt får inget förrän den
  avblockeras. Namnet går ännu inte att välja i appen: det kommer i del 3.
- 2026-12-01 – F24a, del 1 (0015): profilen som ett vanligt
  Olm-meddelande (`{"v":3,"id","t","p":{"n","r"}}`). Mottagaren sparar den i
  en egen valvpost per kontakt, behåller högst löpnummer, och visar den
  aldrig som ett meddelande eller i historiken. Namnet rensas från
  styrtecken och tecken som vänder textens riktning. Inget skickar en profil
  än, och inget visas: det kommer i del 2 och 3. Lagringen är märkt
  `OGRANSKAT (0004 §7)`, och frågorna 15–17 står i `fragor.md`.
- 2026-11-30 – F17 Språk (B2), sista delen (0022): valet Språk under
  Utseende ("Som telefonen", "Svenska", "English"), sparat som de andra
  inställningarna, och engelskan påslagen. En telefon på ett tredje språk
  får engelska. Rutan från telefonens skärmlås, licensnamnen och felrutan
  följer appens språk. Butikstexten säger "Swedish and English" och den
  engelska integritetspolicyn använder valens engelska namn. Mergas när
  ägaren har godkänt de engelska texterna.
- 2026-11-30 – F17 Språk (B2), del 7 (0022): sidan Chattar under
  Inställningar är flyttad till `lib/l10n`. Kvar utanför tabellerna är
  bara rutan från telefonens skärmlås, licensnamnen, felrutan ("Något gick
  fel i appen.") och texter som bara finns i debug-byggen. De tre första
  flyttas i sista delen, när engelskan slås på. Svenskan är oförändrad.
- 2026-11-30 – F17 Språk (B2), del 6 (0022): "Teknisk information" är
  flyttad till egna tabeller, `lib/l10n/technical_sv.dart` och
  `technical_en.dart`. Jargongtestets undantag följer med texterna dit,
  och arket har inget undantag längre. Ordvalstestet läser båda engelska
  filerna. Svenskan är oförändrad.
- 2026-11-30 – F17 Språk (B2), del 5 (0022): chatten, texterna om fel och
  servern ur 0004 §10 (`NoticeTexts` är borta), dagar och månader,
  "Verifierad i person" och chattens tema är flyttade till `lib/l10n`.
  Chatten bär nu räknarna och säger dem själv, i stället för färdiga
  rader. Vakttestet för "Verifierad" följer med: orden får bara stå i
  tabellerna och bara läsas i `lib/ui/trust_display.dart`. Svenskan är
  oförändrad.
- 2026-11-30 – F17 Språk (B2), del 4 (0022): första starten, sidan när
  identiteten inte kan öppnas och app-låsets egen skärm är flyttade till
  `lib/l10n`, med beskrivningen av var nyckeln skyddas. Rutan från
  telefonens skärmlås ("Lås upp SHA") flyttas i sista delen, när appen vet
  vilket språk som gäller utanför en sida. Svenskan är oförändrad.
- 2026-11-30 – F17 Språk (B2), del 3 (0022): feltexterna
  (`describeError`, nu i tabellen; `lib/core/errors.dart` är borta),
  startsidans flikar och varningar, listan med chattar, Kontakter, Min QR,
  skanningen med kamerans och kodens fel, och arket för en ny kontakt är
  flyttade till `lib/l10n`. `ContactCodeException` bär en sorts fel i
  stället för en text. Svenskan är oförändrad ord för ord.
- 2026-11-30 – F17 Språk (B2), del 2 (0022): Server och hämtning är
  flyttad till `lib/l10n`, med hur ett intervall sägs ("Var 45:e sekund",
  "Every 45 seconds"), varningen när appen hämtar för ofta och felet för en
  ogiltig serveradress. Svenskan är oförändrad ord för ord.
- 2026-11-30 – F17 Språk (B2), del 1 (0022): appens egna texter flyttas
  till tabeller i `lib/l10n` (`AppTexts` med `SvTexts` och `EnTexts`), ett
  område i taget. Först sidorna Utseende, Integritet, Historik och Om SHA
  och listan under Inställningar. Appen är fortfarande bara på svenska:
  engelskan slås på i sista delen, när alla texter är flyttade och ägaren
  har godkänt de engelska. Ordvalstestet läser den engelska tabellen med
  den engelska listan över förbjudna ord.
- 2026-11-30 – F17, radera en kontakt och tömma utkorgen (G15): två nya
  anrop i Olm-lagret, `removeContact` och `clearOutbox`, märkta
  `OGRANSKAT (G15)` och listade med frågor i `ogranskat.md`. Ingen ny
  kryptografi, bara att sparat tas bort. Inställningar › Chattar har fått
  "Radera en kontakt", och "Radera alla chattar" tar nu också bort det som
  inte har skickats. En kontakt som raderas medan en hämtning pågår läses
  inte och sparas inte igen. Nya och ändrade texter står i PR:en för
  ägarens godkännande.
- 2026-11-30 – F17 Språk (A), d-7 i F16 (0022): Flutters egna texter är
  på svenska, också på en telefon med ett annat språk
  (`flutter_localizations` ur Flutter 3.47.7, `supportedLocales: [sv]`).
  `intl` 0.20.3 står i låsfilen som indirekt beroende; raden är skriven
  för hand med kontrollsumman från pub.dev, och CI:s
  `flutter pub get --enforce-lockfile` är beviset. Inga nya texter i
  appen. Ej mätt: hur mycket större APK:n blir.
- 2026-11-30 – F25a, appens del (0016): appen hämtar varje brevlåda från
  den sparade markören (`fetchAfter`) och sparar relayns nya markör när
  alla paket är lästa och sparade, bara om något kom. Markörerna ligger i
  Olm-tillståndets valvpost (`relayCursors`, `saveRelayCursor`) och tas
  bort efter 72 timmar, som hasharna. En egen skrivning, inte samma som
  hasharna: kraschar appen däremellan hämtas paketen igen och känns igen.
  En relay utan markör fungerar som förut.
- 2026-11-30 – F25a, relayns del (0016): varje paket får en markör
  (mikrosekunder sedan start, alltid växande i hela relayn) och relayn en
  slumpad instans per start. `GET` svarar med `Sha-Cursor` och
  `Sha-Instance`; med `?after=&instance=` lämnas bara nyare paket ut, och
  en annan instans ger allt. Okänd och tom brevlåda ser likadana ut också
  med markör. Felaktiga parametrar ger `400` och räknas som
  `rejected_cursor`. Appens del kommer i en egen PR.
- 2026-11-30 – F16 a-5 (resten): kastar `markSent` efter att ha sparat,
  läser transporten utkorgen och visar meddelandet som skickat om det har
  lämnat den. Kastar `addContact` efter att ha sparat, läser
  kontaktlistan om de sparade kontakterna. Felet kastas vidare som förut.
  Tre tester, varav ett som visar att ett meddelande som inte sparades
  fortfarande väntar.
- 2026-11-30 – F16 e-12 (resten): nytt steg 2 under "Bygg" i
  `docs/release.md`: läs diffen sedan förra releasen innan bygget, särskilt
  kryptot, Android-bygget, CI och beroendena, eftersom allt i repot får
  ägarens signatur. Stegen efter fick nya nummer.
- 2026-11-30 – TLS (ägarens fråga): appens TLS-klient återupptar aldrig
  en session. Läst i Dart SDK:ns källkod och prövat av
  `test/chain/tls_resumption_test.dart` mot `relay/tlsprobe`, som delar ut
  biljetter (TLS 1.3 och 1.2, dart:io på datorn, inte på en telefon).
  nginx-exemplet stänger av biljetter och sessionscache (ej provat med
  nginx).
- 2026-11-30 – F16 f-5: `distributionSha256Sum` för gradle-9.3.1-all.zip
  i appens och spikens `gradle-wrapper.properties`, med summan som ägaren
  kontrollerade mot gradle.org. `gradle_wrapper_test.dart` stoppar en
  wrapper utan summa, med fel summa eller med en ny version utan
  kontrollerad summa.
- 2026-11-30 – Ägarens beslut om G13–G17 inskrivna: 0015–0021 med de
  rekommenderade svaren och ägarens tillägg, 0022 (A) nu och (B2) sedan,
  0023 (D) vänta. Paketen F24a–F30 och grindarna G18–G20 i färdplanen,
  G13–G15 och G17 till arkivet, nya punkter under "Före första utdelning"
  (G15, 0017, snabbläget, 0020), och Tor-raden i 0002 och "Efter version
  1" (0019, fråga 6). Svartvitt (F18) behåller grönt, gult och rött.
- 2026-11-30 – Färdplanen delad (ägarens beställning, steg 0): loggen
  flyttad till `docs/logg.md`, och färdiga paket, gjorda delpunkter i F16
  och F17 och klara grindar till `docs/roadmap-arkiv.md`. Inget innehåll
  ändrat. Regel 7 i `CLAUDE.md` och `docs/schemalagd-korning.md` pekar nu
  på `docs/logg.md`. `ROADMAP.md` gick från 1119 till 282 rader.
- 2026-11-30 – F17, blockera: under Inställningar › Chattar kan en kontakt
  blockeras (dialogen frågar först och säger vad som händer). Appen hämtar
  då inga av kontaktens brevlådor och skickar inget till den; det som väntar
  i utkorgen skickas när kontakten avblockeras, och chatten visar att den är
  blockerad i stället för skrivfältet. Valet sparas i inställningarna
  (`blocked`, bara kontakt-ID:n). Att radera en kontakt väntar på G15.
  Efter granskningen: blockeringen gäller också en hämtning eller sändning
  som redan pågår, rundtestet prövar nu rundan, och dialogen säger att det
  som ligger kvar på servern (högst 48 timmar) visas vid nästa hämtning
  efter avblockeringen.
- 2026-11-30 – F19: hämtintervallen 5, 10 och 30 sekunder, 1, 5, 15 och 60
  minuter och ett eget värde (5 sekunder till ett dygn), efter G16 (#89).
  Valet sparas som `fetch` och `fetchSeconds`; ett val sparat före F19
  (minuter under `interval`) läses fortfarande. Under Server och hämtning
  varnar appen när intervallet är för tätt för antalet kontakter (3
  brevlådor per kontakt, högst 100 anrop i minuten från appen, under
  serverns 120) och säger hur ofta den hämtar i stället; rundan blir längre
  som förut (`planRound`). 0002, 0004 §9, ändringsloggen och butikstexterna
  (behöver ägarens ok) säger det. 0016 i #93 kan ändra snabbläget senare.
- 2026-11-30 – F21: appens ikon är loggan "Länkade ringar" (ägarens val
  2026-11-30). Källan `docs/brand/sha-ikon.svg`; en adaptiv ikon i
  `mipmap-anydpi-v26` (`ic_launcher` och `ic_launcher_round`) med
  bakgrunden #0B1A26, förgrunden som VectorDrawable (skalad 0,84 och
  flyttad 12/12,42, inom den säkra zonen på 66 dp), ett monokromt lager för
  temaikoner och en vit notisikon (`ic_stat_sha`, används först med
  notiser, G14). Flutters PNG-ikoner är borttagna, inga nya beroenden.
  `test/release/app_icon_test.dart` kontrollerar banorna, strecken, den
  säkra zonen och att inga PNG:er finns kvar.
- 2026-11-30 – Beslutsunderlagen för G13 och G14 (Proposed – owner
  decides): [0022](decisions/0022-sprak-i-appen.md) språk i appen
  (rekommendation: Flutters egna texter på svenska nu med
  `flutter_localizations`, sedan hela appen på engelska med egna tabeller)
  och [0023](decisions/0023-notiser.md) notiser (rekommendation: en frivillig
  förgrundstjänst om ägaren ändrar "Målet", annars vänta). 0023 fann att
  valvets nyckel på Android 12 och senare kräver en upplåst telefon också
  för att spara, så appen kan där troligen inte ta emot något medan
  telefonen är låst (ej provat).
- 2026-11-30 – F22: lasttest av relayn med Go:s egna verktyg
  (`relay/load_test.go`, bara standardbiblioteket, körs bara med `-bench`)
  och resultatet i `relay/DRIFT.md`, avsnitt 8. Mätt i molnmaskinen: en tom
  hämtning med ny TLS-anslutning, som appen gör, kostar relayn 270–390 µs
  CPU-tid (2 500–3 800 per sekund och kärna) och 2 138 byte TLS med testets
  certifikat (cirka 3 000 byte med TCP- och IP-huvud, räknat); ett kort
  paket tar 450–470 byte minne. Uppskattat: en VPS med 1 kärna och 1 GB
  klarar cirka 1 000 tomma hämtningar per sekund, alltså minst 600
  samtidigt öppna appar, och processorn tar slut före minnet. Inte mätt:
  nginx framför, en riktig VPS, appens egen TLS-klient och long polling
  (0016).
- 2026-11-30 – Hotmodellen rättad: ett Olm-meddelande av typ 0 (allt före
  det första svaret) bär avsändarens identitetsnyckel, basnyckeln och
  mottagarens engångsnyckel i klartext (vodozemac 0.11.2,
  `pre_key.rs:111-127`). Servern kan alltså känna igen samma avsändare i
  flera brevlådor tills svaret kommit. Hittat under arbetet med
  beslutsunderlagen för DEL 2.
  Hotmodellen, frågan till kryptoexperten (`fragor.md` 4), `ogranskat.md`,
  "Teknisk information", README, `relay/README.md`, `lib/crypto/README.md`,
  Data safety, integritetspolicyn och butikstexterna (de två sista behöver
  ägarens ok) säger det nu, också att samma ratchet-nyckel i typ 1 kopplar
  ihop en konversations brevlådor mellan dygn tills ett svar har lästs.
  Kommentaren i `olm_wire_format.dart` som sade att servern bara ser
  brevlåde-ID och storlek är rättad. Ingen logik ändras, bara texter.
- 2026-11-30 – F18: tema per chatt, Standard eller Svartvitt, i chattens
  meny (paletten-knappen överst). Svartvitt är en mörkare palett i grått,
  svart och vitt (`ShaColors.monochrome`); grönt för "verifierad i person",
  varning och fara behåller sina färger, eftersom de betyder något. Valet
  sparas per kontakt i inställningarna (`monochromeChats`), bara kontakt-ID:n
  läses. Kontrasttestet gäller också den paletten.
- 2026-11-30 – F17, Utseende: tema som telefonen (från början), ljust
  eller mörkt, och textstorleken Mindre, Normal, Större eller Störst
  utöver telefonens egen. Färgerna är nu ett tema-tillägg (`ShaColors` med
  `dark` och `light` i `lib/app/theme.dart`) som skärmarna läser med
  `context.sha`; ett test stoppar en skärm som väljer palett själv, och
  kontrasttestet gäller båda paletterna (4,5:1 för text, 3:1 för
  fältkanter). De sista fasta färgerna utanför temat (identitetsskärmen,
  skannerns ram) läses nu ur temat. QR-koden har en egen mörk färg i alla
  teman, och skannern är alltid mörk (granskningen av #91).
- 2026-11-30 – F23: beslutsunderlagen 0015–0021 för DEL 2 (Proposed –
  owner decides), med nya beroenden (inga föreslås; alternativen med
  version och licens), vad kryptoexperten behöver granska, och frågor till
  ägaren. Granskade av en separat agent; de allvarliga fynden (radnummer,
  Darts proxy, krocken med F19 och #89, paketnummer, ratchet-nyckeln i typ
  1, ordningen vid hämtning, ljudets storlek och "ingen fil") är rättade.
  0016 föreslår att F19 väntar på beslutet om long polling.
- 2026-11-30 – Olm 0.10.0 i appen och spiken, enligt ägarens besked
  2026-11-29 (0004 §12 punkt 4): Dependabots #86 gällde bara spiken, så
  båda uppdaterades här med Flutter 3.47.7 och #86 stängs. 0.10.0 är 0.9.2
  utgiven på nytt: Rust-koden, cargokit, Android-delen och Dart-koden är
  identiska, och `rust.txt` är oförändrad.
- 2026-11-30 – Ägarens beställning efter G3 i fas 2b (F17–F23, G13–G17).
  F17, första delen: Inställningar har en sida per område. Integritet:
  inkognitotangentbordet (på från början; chatten, kontaktens namn och
  sökningen följer det, och ett test kräver att varje textfält säger
  något om det) och låset direkt, efter 1, 5 eller 15 minuter (0011),
  som låser direkt medan inställningarna inte är lästa. Historik: "För
  alltid" sist (0010), som inte tar bort något efter tid. Chattar:
  "Radera alla chattar" tar bort historiken, det lästa men inte visade och
  chattarna med Olm-lagrets befintliga anrop; det som väntar i utkorgen
  blir kvar, skickas och sparas sedan enligt Historik, och dialogen säger
  det. Om SHA: versionen från
  Android, fingeravtrycket och licenserna. Texterna i "Teknisk
  information", ändringsloggen, butikstexterna (behöver ägarens ok igen),
  integritetspolicyn, Data safety, README, hotmodellen och
  testprotokollet stämmer med det.
- 2026-11-29 – F16 småsakerna i koden: skannern väntar på att de sparade
  kontakterna lästs innan den avgör om en kod är en känd kontakt
  (`ContactsStore.byIdWhenReady`, två tester); relayns minnestest använder
  format 3:s paketstorlekar ur konstanterna; `check-manifest.py` kräver
  `allowBackup="false"`, `usesCleartextTraffic="false"`, `exported` på varje
  komponent och bara startaktiviteten exporterad, med sju nya fall i
  `test-ci-scripts.sh`. Appens manifest tar därför bort androidx:s
  exporterade `ProfileInstallReceiver` (profilinstallation via adb, som
  appen inte använder), och skannern visar ett fel också när en sparad
  kontakt inte går att läsa.
- 2026-11-29 – F16 f-4: `cryptography` är låst exakt (2.9.0) i
  `pubspec.yaml`, som Olm-paketen, med en egen Dependabot-grupp, och ett
  test kräver det (`build_pins_test`). Låsfilen är oförändrad. f-5
  (Gradles `distributionSha256Sum`) väntar på kontrollsumman.
- 2026-11-29 – F16 e-12: hotmodellen har angriparna från utdelningen
  enligt 0014: en falsk APK på en falsk sida, en läckt eller förlorad
  signeringsnyckel och ett kapat GitHub-konto, med vad var och en kan och
  inte kan, och vad som skyddar (certifikatets fingeravtryck, nyckeln bara
  hos ägaren, kontots skydd som ägarens sak).
- 2026-11-29 – F16 d-6: ordtestet (`store_texts_test`) läser också
  integritetspolicyn, README, SECURITY.md och `data-safety.md` mot 0002:s
  förbjudna ord på svenska och engelska (en rad som citerar regeln får
  nämna orden). En ändring i policyn eller `data-safety.md` kör nu
  Flutter-jobbet i CI, som README och SECURITY.md redan gjorde.
- 2026-11-29 – F16 a-6: fel som ingen fångar slängs utan text
  (`dropUncaughtErrors` i `main()`: `FlutterError.onError`,
  `PlatformDispatcher.onError` och `ErrorWidget.builder` med en fast text),
  så ingen bibliotekstext med nycklar hamnar i loggen eller på skärmen;
  appen har ingen fellogg alls. `no_logging_test` täcker nu också
  `lib/crypto` för felobjekt i texter (ett ställe som bara läser texten för
  att sortera felet är märkt och räknat), `FlutterError.presentError` och
  `System.out`/`System.err` i Kotlin. Tre tester, sex mutationer.
- 2026-11-29 – F16 a-1 (resten): fasta testvektorer för brevlåde-ID (0004
  §11.4) och för kopian av kontrollkoden i `sha_crypto_service.dart`, från
  RFC 7748:s X25519-nycklar och räknade på sidan med Pythons `cryptography`
  (`test/crypto/fixed_vectors_test.dart`). Samma ID på båda sidor, olika
  per riktning och dag; de två kopiorna av sifferfunktionen ger samma kod.
- 2026-11-29 – F16 a-2 (ägarens ok): visade engångsnycklar som ingen
  använt på 30 dagar tas bort i varje runda (`removeOldSessions`), inte
  bara när QR-koden visas igen. Samma kod som vid visningen (ett försök per
  nyckel på ett nytt konto ur pickeln); pickle-nyckeln läses bara när någon
  nyckel har gått ut. Tre tester, en mutation.
- 2026-11-29 – F16 a-5: ett anrop som kastar kan ändå ha sparat
  (`olm_service.dart`). Efter ett fel från `receive` i hämtningen och från
  `encrypt` i chatten läser transporten in- och utkorgen igen
  (`Transport.reloadSaved()`), så meddelandet visas direkt och inte först
  vid nästa start; ett utgående skickas också direkt. En omläsning väntar
  på en pågående läsning och gör sedan om den. Samtidigt dubblettvägen i
  `_addIncoming`: en inkorgspost
  som redan ligger i chatten med samma `savedId` är ingen dubblett och
  stannar i inkorgen tills chatten visat den, så att den sparas i historiken;
  förut togs den bort utan `keep`. Testvalvet kan låta en skrivning landa
  och sedan kasta. Tre tester, fyra mutationer.
- 2026-11-29 – F16 a-4: ett skadat Olm-tillstånd har en väg ut. När
  identiteten läses vid start kontrolleras också att det Olm sparat går att
  öppna (`OlmService.checkSaved()`: tillståndet avkodas, pickle-nyckeln
  finns och kontot och sessionerna öppnas med den). Går det inte visas
  återställningsskärmen, som förut bara visades för en oläsbar
  identitetsnyckel; tidigare blev kontaktlistan tom utan fel och rundorna
  misslyckades tyst. En låst telefon ger "Försök igen" som förut. Skärmens
  text nämner att det sparade kan vara skadat. Åtta enhetstester och tre
  widgettester.
- 2026-11-29 – Ägarens besked: 5 och 30 sekunder i öppningsrundan godkända
  (0004 §9), servertexten "Servern kan inte läsa dina meddelanden" godkänd
  ("Före första utdelning"), och 0.10.0 av Olm-paketen tas in i appen när
  Dependabot öppnar PR:en för spiken (0004 §12 punkt 4). F16 påbörjas;
  ägaren kör G3 under tiden.
- 2026-11-29 – `flutter_vodozemac` och `vodozemac` 0.9.1 → 0.9.2 i appen och
  spiken tillsammans (ägarens val A efter Dependabots #69, som bara gällde
  spiken; 0004 §12 punkt 4). Olm-craten är kvar på 0.11.2; inga ändringar i
  Dart-API:t. Låsfilerna räknade om med Flutter 3.47.7, `rust.txt` skapad
  på nytt ur pluginets nya `Cargo.lock`.
- 2026-11-29 – Ägarens beslut efter helhetsgranskningen, inskrivna:
  identitetstexten och de övriga texterna godkända (#72), tre brevlådor
  behålls, en runda när appen öppnas (#73, 0004 §9), frågan om
  adresseringsnyckeln märkt viktig i `fragor.md`, Rust och cargokits
  Dart-paket godtagna för prototypen (0004 §13 punkt 10), kontaktadressen i
  integritetspolicyn, a-2 in i F16, d-7 efter G3. Förslaget till `CLAUDE.md`
  ligger i en PR som ägaren mergar.
- 2026-11-29 – CI: Gradle frågar inte längre Maven Central efter Flutters
  motor (`io.flutter`), som bara finns i Flutters eget förråd; `429 Too
  Many Requests` därifrån fällde arm64-jobbet igen efter granskningen.
  Inget nytt beroende (F16, CI-punkten). Testet av CI-skripten läser hela
  svaret från `changed-jobs.sh` innan det söker i det: `grep -q` stängde
  röret i förtid och `pipefail` gjorde det till ett fel (#70).
- 2026-11-29 – En runda när appen öppnas (ägarens beslut efter
  helhetsgranskningen, b-B3): varje brevlåda hämtas vid en slumpad tid inom
  5 sekunder när appen öppnas, sedan följer rundorna intervallet som förut.
  En paus och återkomst inom 30 sekunder startar ingen ny öppningsrunda.
  0004 §9, "Teknisk information", inställningarnas text och testprotokollets
  4.8 är uppdaterade; två tester.
- 2026-11-29 – Texterna i appen enligt ägarens beslut efter
  helhetsgranskningen: identitetstexten säger att kontrollkoden gäller
  nyckeln som krypterar (d-A2), "Teknisk information" säger att
  kontrollkoden inte omfattar X25519-nyckeln, vad "Spara inte" betyder
  (a-3) och att bara X25519-nyckeln kommer från de två slumpkällorna (d-3);
  "Nyckeln sparas krypterad med en nyckel i …" (d-1); "Kontakter läggs bara
  till genom att ni skannar varandras QR-koder. Gör det när ni ses på
  riktigt." (d-10); brevlåde-id per kontakt och riktning i butikstexterna
  och policyn (d-2, e-9); och småsakerna: rubriken "Historik", "be den
  andra", återställningstexten, PIN-kod/mönster/lösenord, datum på äldre
  meddelanden, "utvecklingsversion", licenssidans rubriker på svenska.
- 2026-11-28 – **Helhetsgranskningen** av hela repot på ägarens begäran,
  före G2 och G3: sex oberoende granskare (kryptot och lagringen, hela
  flödet, relayn, appens texter, dokumenten, bygget och CI), rapport i
  `docs/granskning/helhetsgranskning-2026-11.md`. Sju allvarliga fynd: sex
  rättade i egna PR:er (#59 relayns minnesräkning, #60 hämtfönstret, #62
  historiken i chatten, #64 CI för filerna testerna läser, #65 F15 och
  README), ett väntar på ägaren (identitetstexten). Bör rättas: 36 fynd,
  17 rättade (#61, #63, #65–#67 med flera), 11 väntar på ägaren, 8 är
  paketet F16. Dessutom #57 (arm64-bygget i CI) och #58 (Dependabot) på ägarens
  begäran. Inget hindrar G2 eller G3 när PR:erna är mergade.
- 2026-11-28 – Testprotokollet och `docs/prototyp.md`, helhetsgranskningen
  (område b, e-3): appen låser direkt efter **Fortsätt** (1.2 och
  prototypen), Kontakter visas efter upplåsning (5b.3, 5b.7), 4.6 säger
  vad som går att se, 5.5 nämner utkorgen, en ny punkt 4.8 om "Varje
  timme", 3.5 och 3.6 stämmer med knapparna, ordningen 5b.8/5b.9, och
  raden i avsnitt 8 om visade meddelanden följer 0010.
- 2026-11-28 – Dokumenten, helhetsgranskningen (område e, delar av f och
  a): F15 står som pausat av ägaren; README lovar inte mer om nätet än vad
  som är kontrollerat och pekar på `docs/granskning/`; `SECURITY_REVIEW.md`
  är märkt historisk; `lib/crypto/README.md` beskriver Olm och märker format
  2 som oanvänt; Play-underlagen säger att Play är uppskjutet; gamla
  uppgifter om minSdk 24, "meddelanden sparas bara tills de har visats",
  `se.sha.sha` och radnummer är rättade; "Före första utdelning" har fått
  ägarens godkännande av texterna och upphovsrättskontrollen från 0012;
  cargokits olåsta Dart-paket står i `flutter-och-bygget.md`.
- 2026-11-28 – `relay/DRIFT.md`, helhetsgranskningen (område c): port 80
  och 443 öppnas först när nginx är inställt utan loggar; ett steg om swap
  (IP-adresser får inte hamna på disk) och `MemorySwapMax=0`, `LimitCORE=0`
  och `IPAddressDeny` i tjänsten; minnesgränserna sänkta till vad 1 GB
  rymmer (`-max-total-mib 192`, `GOMEMLIMIT=400MiB`, `MemoryMax=600M`, ej
  mätta); DNS-steget, kopieringen med `scp` och `install`, filnamnet för
  443-blocket, Go-versionen (Debians räcker inte), klockan och
  `unattended-upgrades`. Inget är provat på en riktig Debian 13 (G2).
- 2026-11-28 – Testluckor, helhetsgranskningen (a-1, d-5): en fast
  testvektor för kontrollkodens 20 siffror (0004 §11.3) och för
  `sortedConcat`; och de svenska förbjudna orden från butikstexttestet
  ("spåras", "ingen ser att", …) gäller nu också appens texter. Kvar: en
  vektor för brevlåde-ID (§11.4) och för kopian av kontrollkoden i
  `sha_crypto_service.dart`.
- 2026-11-28 – CI, helhetsgranskningen (allvarligt fynd f-1): README.md,
  SECURITY.md och `docs/hemsida.md` räknades som dokument, så Flutter-jobbet
  kördes inte när de ändrades, fast `fingerprint_test.dart` läser just dem.
  Ett fel fingeravtryck inskrivet i G9 hade passerat CI. De tre körs nu
  Flutter-jobbet för, och `test-ci-scripts.sh` kontrollerar att varje fil
  som ett test namnger gör det. Dessutom: JDK 17 låses på GitHubs runners och skrivs
  ut i Android-jobben, `.gitignore` tar alla nyckelformat och `key.properties`
  överallt, och en oanvänd variabel i `spike-android.yml` är borttagen.
- 2026-11-28 – Historiken i chatten, helhetsgranskningen (allvarligt fynd
  d-A1): inställningen sa "tas bort ur appen när tiden har gått", men bara
  valvposterna togs bort. Chatten visade meddelandena tills appen startades
  om. Nu tas de bort ur chatten i samma rensning, i varje runda och när
  valet sparas, efter tiden då meddelandet sparades i historiken (samma
  tid som på disken, granskningen av #62). Ett meddelande som väntar i
  inkorgen eller utkorgen stannar. Med "Spara inte" finns det som visats
  kvar i minnet tills appen stängs, som "Teknisk information" säger. Fyra
  tester.
- 2026-11-27 – Dependabot, helhetsgranskningen och ägarens begäran:
  versionsuppdateringarna för appens Dart-paket är avstängda i
  `.github/dependabot.yml`, eftersom Dependabot räknade fram låsfilen med en
  annan Flutter än 3.47.7 och varje sådan PR föll i CI (#19, #51). Orsaken
  är att appens `pubspec.yaml` inte låste Flutter-versionen; den låser nu
  `flutter: 3.47.7` som spiken, vars uppdateringar är kvar. #51
  (flutter_riverpod 3.5.0) är stängd utan uppdatering: den drar in fyra nya
  paket som inte står i något beslutsunderlag. Förslaget till hur
  Dart-paketen och deras säkerhetsuppdateringar sköts står i 0004 §12,
  punkt 4, och godkänns i G7.
- 2026-11-28 – Hämtfönstret, helhetsgranskningen (allvarligt fynd b-A1):
  appen hämtade bara dagens och gårdagens brevlåda, men relayn sparar ett
  paket i 48 timmar från det att det lämnades. Ett meddelande som skickades
  sent på dag D och inte hämtades under dag D + 1 hämtades aldrig, fast
  relayn hade det. Appen hämtar nu också förrgårdagens brevlåda, med ett
  test runt dygnsskiftet. Tre brevlådor per kontakt i stället för två, så
  spamgränsen räcker för cirka 40 kontakter med intervallet 1 minut (0004
  §9, 0002 (a) uppdaterade).
- 2026-11-28 – Chatten, helhetsgranskningen (fynd b-B1): stängdes chatten
  medan ett meddelande krypterades, kastade `send` ett fel efter `await`
  (chattens provider är auto-disposed). Meddelandet låg då i utkorgen och
  skickades i nästa runda utan att chatten någonsin visade det, så
  användaren kunde skicka det en gång till. Allt läses nu före `await`,
  med ett test som stänger chatten mitt i krypteringen.
- 2026-11-28 – Relayn, helhetsgranskningen (allvarligt fynd): minnestaket
  räknade `len(paket) + 64` byte, men sparade bufferten från `io.ReadAll`,
  som börjar på 512 byte. Många små paket kunde därför ta nio gånger mer
  minne än det som räknades, och kärnan dödade relayn i stället för att den
  svarade 507. Varje paket sparas nu som en kopia av exakt sin längd, med
  ett test. Läsfel har en egen räknare (`read_errors`), och ett test håller
  löftet om 90 sekunder för IP-adresser.
- 2026-11-27 – CI, helhetsgranskningen: ett nytt jobb, `app-arm64`, bygger
  debug-APK:n för riktiga telefoner (arm64) och kontrollerar att Flutter,
  Olm (`libvodozemac_bindings_dart.so`) och alla andra inbyggda bibliotek
  finns med för arm64 (`.github/scripts/check-apk-abi.py`). Inget laddas
  upp, och appen körs inte på någon telefon (G3). Bygget körs om efter en
  minut om Maven Central svarar 429, högst tre gånger, och jobbet sparar en
  egen Cargo-cache på `main`. Första gröna bygget 2026-11-28.
  `docs/prototyp.md` säger hur ägaren bygger samma APK.
- 2026-11-25 – F14, appens fingeravtryck (0014 (2c)). "Teknisk information"
  har avsnittet "Appens signatur": SHA-256-fingeravtrycket för certifikatet
  som appen är signerad med, i keytools form, med texten att en falsk app
  kan visa vilket värde som helst och att det inte ersätter kontrollen före
  installationen. Ett debug-bygge säger att fingeravtrycket inte är det som
  står på hemsidan, och ett fel säger att det inte gick att läsa. Värdet
  kommer från Android (`PackageManager.signingInfo`, ny kanal
  `AppSignatureChannel.kt`), utan nytt beroende, och kontrolleras i Dart
  innan det visas. Widgettester med en låtsastelefon och ett emulatortest
  som läser det riktiga certifikatet. Ej provat: en release-APK med
  ägarens nyckel (G9).
- 2026-11-25 – F13, utdelning utan Play (0014). `docs/release.md` är
  omskriven för hemsidan och GitHub Releases: signeringsnyckeln med
  säkerhetskopia och fingeravtryck, bygget av en release-APK, kontrollen
  med `apksigner`, provet med ADB, publiceringen och
  utvecklarverifieringen; Play står sist, om det blir aktuellt. README,
  SECURITY.md och den nya `docs/hemsida.md` har raden för certifikatets
  fingeravtryck ("inte skapat än (G9)") och en länk till releaserna, och
  ett test kräver samma värde i alla tre. Ett annat test stoppar
  nyckelfiler och `key.properties` i repot. `applicationId` är nu
  `io.github.w1sam1one.sha` (Kotlin-paketet och `namespace` är kvar), och
  `minSdk` är 28; CI:s manifestkontroll, valvtestet, Data safety-underlaget
  och texterna om Android 7 följer med. En APK efter bytet är en ny app
  bredvid den gamla (`docs/prototyp.md`). Rättat efter den oberoende
  granskningen: fingeravtrycket står i två former, keytools och den som
  `apksigner` visar (gemener utan kolon), och testet kräver att de stämmer;
  `release.md` jämför dem i ett kommando. Hemsidans text kontrolleras mot
  0002. Ej provat: ett release-bygge och `apksigner`, eftersom nyckeln
  skapas i G9.
- 2026-11-25 – F12. `CHANGELOG.md` med version 1.0.0+1, "inte släppt": vad
  som finns med och vad som inte gör det, med samma ord som appen och
  butikstexterna. `test/release/changelog_test.dart` kontrollerar att den
  översta rubriken är versionen i `pubspec.yaml`, att versionCode minskar
  nedåt i filen, att versionsnamnen inte går bakåt, att bara den översta
  är "inte släppt", och att texten följer 0002. CI kör testet också när
  bara ändringsloggen ändras. I `docs/release.md` nämner versionssteget
  ändringsloggen, och varningen överst säger att appen aldrig hämtar i
  bakgrunden. Resten av `release.md` skrivs om i F13.
- 2026-11-25 – Ägarens beslut om 0014 inskrivna: (1a) hemsidan och GitHub
  Releases, F-Droid efter G8 med ägarens nyckel om det går, Google Play
  uppskjutet; (2b) certifikatets fingeravtryck på alla fyra ställen och
  APK:ns SHA-256 i releasen och på hemsidan; (2c) appen visar sitt
  fingeravtryck; `SHA256SUMS` signeras inte nu; (3b) med versionsfilen på
  GitHub Pages och texterna i 0014; ADB eller (V2) under testfasen, (V1)
  eller (V3) beslutas 2027; `applicationId` `io.github.w1sam1one.sha` och
  `minSdk` 28. Fas 3 heter nu "Version 1.0 som APK", F9, F10, F11, G9,
  G10 och G11 är ändrade, och F13–F15 är nya. Öppen fråga: hemsidans
  adress.
- 2026-11-23 – Beslutsunderlaget 0014 om hur appen delas ut, efter
  ägarens önskemål: samma APK på hemsidan och i GitHub Releases, F-Droid
  efter G8, Google Play senare; fingeravtrycken i README, SECURITY.md,
  releaserna och på hemsidan, och i appen; en frivillig
  uppdateringskontroll som bara hämtar en versionsfil. Alternativen jämförs
  för varje punkt, med Googles utvecklarverifiering (2027 globalt; hemsidor
  och andra butiker omfattas inte än), skydd och säkerhetskopia av
  signeringsnyckeln, och vilka paket som ändras. Ny grind G12. Inget är
  byggt.
- 2026-11-23 – Rättningar efter den oberoende granskningen av F11 (#49),
  som ägaren mergade innan granskningen var klar. Allvarligt: dokumentet
  sade att skärmbildstestet aldrig raderar något, men `flutter test` och
  `flutter drive` avinstallerar SHA efteråt, och ibland före. Det raderar
  identiteten, kontakterna och historiken. Nu står det överst: bara på en
  emulator, aldrig på en telefon där SHA används. Övrigt: testet för
  `FLAG_SECURE` fångar nu också en tidig `return`, ett andra `setFlags`,
  `.attributes` och andra aktiviteter i kod och manifest; varje skärmbild
  kontrollerar att den visar rätt skärm och inte låset (det visade att
  bilden "2-chattar" i #49 var fliken Kontakter, som appen öppnar på; nu
  trycks varje flik fram); butikstexterna säger
  att låset kräver ett skärmlås, att rundorna kan ta längre tid, och det om
  brevlåde-id som integritetspolicyn säger; raden om AGPL-3.0 står utanför
  texterna tills G8, och ett test stoppar den; fler förbjudna fraser.
- 2026-11-19 – F11. Butikstexterna på svenska och engelska står som utkast i
  `docs/butikstexter.md`, för ägaren att godkänna: namn, kort och
  fullständig beskrivning, med det appen gör och det servern ser, och utan
  det som `release.md`, punkt 7, förbjuder. Ett test stoppar orden som 0002
  förbjuder och för långa texter, och CI kör det också när bara den filen
  ändras. Skärmbilderna tas med `integration_test/screenshots_test.dart`,
  genom Flutters egen ritning i ett debug-bygge, så `FLAG_SECURE` stängs
  aldrig av. Ett test visar att flaggan sätts utan villkor och att ingen
  källkod stänger av den. Testet stannar om SHA redan har en identitet på
  enheten, så att bilderna aldrig visar någons riktiga kontakter. Inte med
  än: en chatt med meddelanden. Ej kontrollerat: Plays krav på längder och
  bilder (F9).
- 2026-11-19 – F5 klart. Under Inställningar › Server och i "Teknisk
  information" står nu vad servern ser: IP-adressen, när du hämtar och hur
  stora paketen är, men inte meddelandena. Där står också att SHA:s
  serverprogram inte sparar IP-adressen på disk eller i loggar, och
  VPN-meningen från 0008. Ett test stoppar orden som 0002 förbjuder, som
  "anonym" och "inga loggar". Licenssidan har nu alla 66 Android-bibliotek
  i release-bygget och ZXing. Listan jämförs i CI med Gradles egen lista,
  med licensen ur varje biblioteks POM-fil. Alla har Apache 2.0, utom
  Flutters motor (BSD-3, texten finns under "flutter"), och `camera-core`
  har dessutom libyuv (BSD-3). Libyuvs text är
  hämtad ur den kopia som paketet `yuv-sys` på crates.io har med, eftersom
  Googles egna sidor är spärrade i molnmiljön. Ett bibliotek under BSD eller
  MIT måste ha sin text på sidan, annars faller CI. Rättat efter den
  oberoende granskningen: en rad i Gradles träd med ett versionsintervall
  föll bort ur kontrollen utan fel; nu måste varje rad ha en exakt version.
  Licensnamnen jämfördes ord för ord, så att till exempel "Apache 2.0 with
  Commons Clause" gick igenom; nu måste namnet stå på en kort lista. Texten
  om spamgränsen sade "högst 90 sekunder", men servern har adressen så länge
  appen hämtar; nu står det "senast 90 sekunder efter appens senaste kontakt
  med servern", också i relayns README, integritetspolicyn och underlaget
  till Data safety. Fyra moduler utan egen kod är borta ur listan: två
  BOM-filer och två Kotlin-rotmoduler, vars kod finns i `-jvm`-modulerna.
  De står på en uttrycklig lista i skriptet, och varje annan sådan modul
  stoppar CI. Efter den andra granskningen: spamgränsen räknar per
  IP-adress, inte per app, så texten säger nu att adressen finns kvar så
  länge det kommer anrop från den, även från andra på samma nät.
  Förhandsvarningen och "Finns inte än" rättades redan i P6. Ej provat:
  riktiga telefoner (G3).
- 2026-11-19 – F4 steg 1, app-låset enligt (B) i 0011: appen låses när den
  öppnas och efter 5 minuter i bakgrunden, och låses upp med telefonens eget
  lås. Från Android 11 med plattformens `BiometricPrompt` (fingeravtryck,
  ansikte, PIN, mönster eller lösenord), på Android 7–10 med
  `KeyguardManager` (PIN, mönster eller lösenord). Inget nytt beroende, bara
  behörigheten `USE_BIOMETRIC`, som CI:s manifestkontroll nu kräver. Låset
  ligger runt hela navigationen, så att inget som är öppet syns och det
  stängs när appen låses. Tiden i bakgrunden mäts med telefonens tid sedan
  start (`elapsedRealtime`), som inte går att ställa om. Ett fel från
  telefonen håller appen låst. Rättat efter den oberoende granskningen: en
  öppen chatt syntes ovanpå låset, Android 10 kunde låsas för gott, ett fel i
  telefonens fråga låste appen tills den startades om, och klockan kunde
  ställas tillbaka. Efter den andra granskningen: en notis kunde synas på
  låsskärmen; skärmen täcks nu direkt när appen går till bakgrunden, tills
  tiden är kontrollerad. #46 (F3) mergades med texterna i PR:en. Ej provat:
  riktiga telefoner (G3), och Android-delen bara byggd i CI.
- 2026-11-19 – F3, historiken enligt (B) i 0010. Ett meddelande sparas i
  historiken innan det tas bort ur inkorgen eller utkorgen, i egna
  valvposter med slumpade namn (`h.` och 16 hex), högst 100 meddelanden per
  post, listade i Olm-tillståndet. Namnet bokas i tillståndet innan posten
  skrivs, så att ingen post blir kvar som tillståndet inte känner till, och
  ett meddelande som redan finns sparas inte igen. Under Inställningar:
  Spara inte, 7 dagar, 30 dagar (standard) och 1 år. Varje runda tar bort
  det som är äldre, och ett kortare val gäller direkt. Rättat efter den
  oberoende granskningen: en kallstart rensar efter det sparade valet, inte
  standardvalet; en post som valvet inte kan läsa stoppar inte rundorna; en
  dubblett vid gränsen 100 hindras; historiken som visas vid start följer
  valet. Texten i appen läggs fram för ägaren. Ej provat: riktiga telefoner
  (G3).
- 2026-11-19 – Ägarens beslut: Claude mergar också PR:er som förbereder
  utdelningen (`CLAUDE.md`, "Ägarens beslut", punkt 3). Själva utdelningen,
  `LICENSE`, avsnitten Målet, Ägarens beslut och Aldrig, `permissions:` och
  signering är fortfarande ägarens. Ägaren mergar PR:en (#45).
- 2026-11-19 – Rättningar efter granskningen av F2 (#43): tre delar av
  regeln saknade tester, så att ett fel där inte märktes. Nu har de det:
  `markSent` flyttar tiden för vårt senaste paket, villkor 4 räknar med när
  kontakten skrev, och villkor 5 med när vi läste. Raden om F2 nedan sade
  "mutationer för varje villkor"; det stämmer först med #44.
- 2026-11-19 – F2, radering av gamla sessioner enligt (iv) i 0009, med
  24 h marginal (OGRANSKAT (0009)). Varje session har nu tiden för vårt
  senaste paket (`sent`, satt vid `markSent`) och tiden när den blev gammal
  (`qualified`). Varje paket i utkorgen vet sin session. Appen lämnar
  kontaktens tid `t` till `receive`, och regeln körs vid varje skrivning och
  i varje runda. Tillstånd från före F2 räknas försiktigt. Testerna i 0009,
  med mutationer för varje villkor. Ej provat: riktiga telefoner (G3).
- 2026-11-18 – Inför att ägaren gör repot publikt: en varning överst i
  README (ogranskad prototyp, All rights reserved), `SECURITY.md` om att
  rapportera säkerhetsbuggar privat, och samma sak om licensen i
  `CLAUDE.md` ("Målet"), G8 och 0002. Den schemalagda körningen litar bara
  på ägarens egna PR:er och kommentarer, och 0007 säger att CI-artefakter
  inte används. `LICENSE` är oförändrad. Ägaren mergar.
- 2026-11-18 – Ägarens beslut inskrivna: 0007 (b), ägaren bygger APK:n
  själv, så "Klart när" punkt 4 är ändrad och P8 är klar. 0008: VPN-texten
  används (även i 0002), och paket som försvinner vid en omstart godtas.
  0009 (iv) med 24 h marginal, 0010 (B) med 30 dagar som standard, och 0011
  (B) med steg 1 i version 1 (5 minuter) och steg 2 efter telefontester och
  G6. Stegen för att bygga APK:n är ej provade.
- 2026-11-18 – Ägaren valde (C1) i 0012: `zxing2` 0.2.4 med `camera`
  0.12.2 ersätter `mobile_scanner`.
- 2026-11-18 – F5, QR-skannern (0012 (C1)): `mobile_scanner` och ML Kit är
  borta. Kameran tas via `camera` 0.12.2 (CameraX, utan ljud), och koden
  läses av `zxing2` 0.2.4 i ren Dart, i en bakgrundsisolat, en bild i
  taget. `zxing2` hittade inte vissa koder som de var ritade (3 av 120
  med perfekta pixlar), och kastade ibland andra fel än "hittade inget". En
  bild som inte gav något vrids därför ett kvarts och ett halvt varv (0 av
  1000 missade i mätningen). Kameran stängs i bakgrunden och startar igen,
  även efter en nekad behörighet. `RECORD_AUDIO`, `WRITE_EXTERNAL_STORAGE`
  och kravet på kamera tas bort ur manifestet. Det gör också
  `READ_EXTERNAL_STORAGE`, som följer med `WRITE_EXTERNAL_STORAGE`, och
  `ACCESS_NETWORK_STATE` från media3 i CameraX videodel, som skannern inte
  använder. CI bygger appen och kontrollerar release-manifestet.
  Ej provat: en riktig kamera (G3).
- 2026-11-17 – Rättelser efter den oberoende granskningen av PR #39 (0013):
  varje push till `main` har en egen grupp i `concurrency`, så att ingen
  körning där ersätts och lämnar en push oprovad. En flyttad fil räknas med
  båda sökvägarna, och namn med å, ä och ö skrivs som de är
  (`changed-files.sh`). `pipefail` i `changes`. `LICENSE` kör Flutter-jobbet.
  Rätt katalog för cargokits Rust-bygge i cachen. Dependabot följer
  `actions/cache`. Ägaren mergar.
- 2026-11-17 – CI använder färre Actions-minuter
  ([0013](decisions/0013-ci-minuter.md)), efter att budgeten tog slut kl.
  10:04 UTC. Ett nytt jobb, `changes`, väljer jobb efter de ändrade
  filerna: en PR med bara dokument kör bara en snabb kontroll. `concurrency`
  per gren, och cacher för pub, Cargo och Gradle med `actions/cache` 6.1.0
  (ett nytt beroende). Ägaren mergar.
- 2026-11-17 – F9, första delen: `docs/play-krav.md`. Målnivån är läst
  (API 36 från 31 augusti 2026; SHA bygger med 36 enligt källkoden). De fem
  sidorna på support.google.com gick inte att nå från molnmiljön och är ej
  lästa, och tre av adresserna är inte kontrollerade. Rättat 2026-11-19
  efter den oberoende granskningen: sidans datum, antalet sidor och
  citatet.
- 2026-11-17 – F10 klar: utkast till integritetspolicy på svenska och
  engelska (`docs/integritetspolicy.md`) och underlaget till Data safety med
  fil som källa (`docs/data-safety.md`). Punkt 6 och 7 i `docs/release.md`
  pekar dit och stämmer med P6. Mot Googles definitioner kontrolleras
  svaren i F9. Uppdaterat 2026-11-19 efter den nya skannern (#41): QR-koden
  läses i appen, utan ML Kit. Och efter den oberoende granskningen:
  policyn säger att användaren väljer servern och att meningarna om
  servern gäller SHA:s serverprogram, IP-adressen finns i serverns minne i
  högst 90 sekunder, `release.md` säger inte längre att inget skickas, och
  det som saknas för GDPR står som öppet till F9 och G10.
- 2026-11-17 – Rättningar efter den andra oberoende granskningen av fas 2
  (PR #35): villkor 5 i 0009 räknas från det första meddelandet som
  uppfyller villkor 4 (`qualifiedAt`), så att en aktiv chatt inte stoppar
  raderingen, och vår egen klocka står bland luckorna. Steg 3.8 i
  testprotokollet går nu att göra (B väntar med adressen). Skräp i format 3
  kan visa tre olika rader (0008 (i), hotmodellen, fråga 12). nginx-loggen
  högst upp i filen, `sudo -i` och `--run-deploy-hooks` i `relay/DRIFT.md`;
  `docs/prototyp.md` pekar dit. API 28 och `FingerprintManager` i 0011,
  och antagandet om Keystore i 0010.
- 2026-11-17 – Rättningar efter den oberoende granskningen av fas 2:
  TLS och minnet i `relay/DRIFT.md` (port 80 för certbot, `GOMEMLIMIT`),
  rad (i) i 0008, ett femte villkor i 0009 efter ett motexempel, (B2) med
  en nyckel per post i 0010, API-nivåer och minSdk i 0011, och mindre fel i
  F1, F6 och F5.
- 2026-11-17 – F5: beslutsunderlaget
  [0012](decisions/0012-qr-skannern-och-agpl.md) om QR-skannern. ML Kit i
  `mobile_scanner` är inte öppen källkod, och `flutter_vodozemac` har
  AGPL-3.0 utan undantag, så det ser ut som en konflikt redan vid första
  utdelningen. Rekommendation: (C1), `zxing2` med `camera`, en skanner i
  ren Dart, med `RECORD_AUDIO` och `WRITE_EXTERNAL_STORAGE` borttagna ur
  manifestet. En ny grind och en ny punkt under "Före första utdelning".
- 2026-11-17 – F5, första delen: en licenssida under Inställningar ›
  Licenser, med Dart-paketen (bland dem AGPL-3.0 för flutter_vodozemac och
  vodozemac), de två typsnitten (SIL OFL) och de 129 Rust-paketen för
  Olm-biblioteket för Android (`tool/rust_licenses.py`; några används bara
  vid bygget). Förhandsvarningen och "Finns inte än" rättades redan i P6.
  Kvar: VPN-texten (väntar på 0008), §7 i `docs/release.md` (en PR som
  ägaren mergar), och licenserna för Android-biblioteken som
  `mobile_scanner` drar in (ML Kit med Googles villkor, CameraX,
  kotlinx-coroutines, AndroidX), som Flutter inte samlar in.
- 2026-11-17 – F4, första steget: beslutsunderlaget
  [0011](decisions/0011-app-las.md) om app-lås. Rekommendation: (B),
  telefonens eget lås med plattformens `BiometricPrompt`, utan nytt
  beroende. Bygget väntar på ägarens beslut.
- 2026-11-17 – F3, första steget: beslutsunderlaget
  [0010](decisions/0010-historik-i-version-1.md) om historik i version 1.
  Rekommendation efter granskningen: (B2), egna valvposter med en egen
  nyckel per post och en gräns som användaren väljer. Bygget väntar på
  ägarens beslut.
- 2026-11-17 – F2, första steget: beslutsunderlaget
  [0009](decisions/0009-radering-av-gamla-sessioner.md) om när gamla
  sessioner får raderas. Rekommendation: (iv), radera bara när kontakten
  bevisligen har gått vidare. Bygget väntar på ägarens beslut.
- 2026-11-17 – F7 klar: `relay/DRIFT.md` (härdning, systemd, TLS med
  certbot, uppdateringar och övervakning utan IP-adresser; ej provat på en
  riktig server) och beslutsunderlaget 0008 med svar på de öppna frågorna i
  0002. Två beslut väntar på ägaren.
- 2026-11-17 – F6 klar: `docs/testprotokoll.md` med steg, förväntat
  resultat och en ruta för ägarens resultat, inklusive TalkBack och farten i
  valvet på en riktig telefon. Ägaren fyller i det vid G3.
- 2026-11-17 – F1 klar: granskningspaketet i `docs/granskning/`
  (hotmodell, alla OGRANSKAT-punkter med fil och rad, vad som är testat,
  frågor till kryptoexperten, och underlaget för granskningen av
  Flutter/Dart-lagret och bygget). Det används vid G6.
- 2026-11-16 – P8, första delen: `docs/prototyp.md` (servern, APK:n, två
  telefoner) och beslutsunderlaget 0007 om att ladda upp debug-APK:n från
  CI. Ny grind G-P8: P8 väntar på ägarens beslut.
- 2026-11-16 – P7 klar: `test/chain/relay_chain_test.dart` kör två appar
  mot den riktiga relayn i CI (`tool/build_relay.sh`, Go i Flutter-jobbet):
  204, 507 och 429, dubbletter, en krasch efter att relayn tog paketet och
  en misslyckad skrivning hos mottagaren. Mutationer: fel brevlåda och ingen
  kontroll av dubbletter fångas.
- 2026-11-16 – P6 klar: appen skickar och hämtar via servern. En
  relay-klient med `dart:io`, varje brevlåda vid en egen slumpad tid i
  intervallet (§9 (b)), bara när appen är öppen, och `Retry-After` vid 429.
  Chatten använder Olm, paketformat 3 och texterna i §10. Serverns adress
  och intervallet (1, 5, 15 eller 60 minuter) ställs in i appen och sparas i
  Olm-tillståndets valvpost (0005, punkt 9). `INTERNET` i release-manifestet.
- 2026-11-16 – P5 klar: paketformat 3 och utfyllnad innanför Olm
  (OGRANSKAT, 0004 §4 (A) och §5 (a)). Alla rader i storlekstabellen stämmer
  med riktiga Olm-meddelanden, och kedjeindex 16 384 är nu mätt. Relayns
  största paket är 65 712 byte, provat även bakom nginx. Appen kopplas om
  i P6.
- 2026-11-16 – P4 klar: QR-koden `shaid:2` (136 tecken), kontrollkoden på
  Olm-nycklarna och adresseringsnyckeln (OGRANSKAT, §1 och §3 (A)).
  Kontakterna sparas i Olm-tillståndets valvpost. Sessionsregeln enligt
  0006 (b) och (iii), med en engångsnyckel per session, och oanvända
  engångsnycklar tas bort efter 30 dagar. 0006:s tester och fyra mutationer.
  En session väger 3,8 kB efter 30 meddelanden. Mätningen med 50 sessioner
  för en kontakt skrivs ut av emulatortestet.
- 2026-11-16 – P3 klar: Olm bakom `CryptoService.olm` (OGRANSKAT, 0004 §6).
  Hela tillståndet i valvposten `olm.state.v1` och pickle-nyckeln i en egen
  post. Ordningen vid mottagning, sändning och QR-koden följer §6. R1–R7 som
  tester mot appens klasser, krascher och `resetIdentity()`, på datorn och
  på emulatorn. Mätningen i 0005 skrivs ut av emulatortestet.
- 2026-11-16 – P3, första delen: valvet görs säkert enligt 0005. Skrivningen
  fsyncar filen och mappen och ger fel i stället för att bara logga, och
  `reset()` raderar nyckeln först. Nytt emulatortest
  `integration_test/vault_test.dart`. P3 fortsätter med Olm-tillståndet.
- 2026-11-16 – Färdplanen utökad enligt ägarens instruktion: fas 2 (F1–F8,
  G6–G8) och fas 3 (F9–F12, G9–G11) med "Klart när", och "Efter version 1".
  Historiken (F3), raderingen av sessioner (F2) och det interna testet (G11)
  har flyttats från "Efter prototypen". Inget är bockat som inte är gjort.
  Ägaren skrev README "Saknas" för app-låset; avsnittet heter "Nästa steg".
  `docs/schemalagd-korning.md` följer de nya faserna.
- 2026-11-16 – G5 klar: ägaren valde (b) och (iii) i 0006, som har status
  "Accepted by owner". Raderingsregeln för gamla sessioner står under "Före
  första utdelning". Texterna i 0004 §10 är godkända, med antal meddelanden
  i raden "kunde inte läsas" och "servern" i allt användaren ser. 0004
  "Beslut", §2, §6, §8, §10 och §13, 0005 och P4 och P6 här är uppdaterade.
- 2026-11-16 – G5: beslutsunderlag 0006 (sessionsregeln) skrivet och
  rättat efter granskning. Rekommendation: senast aktiva sessionen, som i
  matrix-js-sdk v30, och ingen radering av sessioner i prototypen. P4
  väntar på G5.
- 2026-11-16 – CI: emulatorjobben föll för att runnern fick slut på minne
  (Gradle-daemonen upp till 3,8 GB samtidigt som emulatorn och rustc, 235 MB
  ledigt före avbrottet). APK:n byggs nu innan emulatorn startar, Gradle får
  2 GB och lämnar ingen daemon kvar. Minst 2,7 GB ledigt i mätningen efteråt.
- 2026-11-14 – G4 klar: ägaren valde (A) och (i) i 0005, med gränsen
  300 ms. 0005 har status "Accepted by owner". 0004 §6 och §7 och P3 här
  är uppdaterade.
- 2026-11-14 – G4: beslutsunderlag 0005 (lagring i prototypen) skrivet.
  Ny grind G5 för den öppna frågan i 0004 §2. P3 väntar på G4.
- 2026-11-14 – Rättelser efter granskningarna av P1 och P2 (PR #11, #12):
  0004 "Beslut", §2, §6, §8, §12 och §13. Android-bygget använder
  CI-maskinens stabila Rust, inte 1.97.0 (cargokit kör `rustup run stable`
  utan `--locked`); versionen skrivs nu i loggen. Nytt test att appen och
  spiken har samma Olm-versioner. Ny öppen fråga till ägaren i 0004 §2,
  före P4.
- 2026-11-14 – P2: `flutter_vodozemac` 0.9.1, `vodozemac` 0.9.1 och
  `flutter_rust_bridge` 2.13.0 i appens `pubspec.yaml`, samma versioner och
  SHA-256 som spiken. Nytt CI-jobb `app-android` i `ci.yml`: Rust (se
  rättelsen ovan), appens APK på en Android-emulator och
  `integration_test/olm_build_test.dart`.
  Ingen funktion i appen ändrad. Pluginet lägger inte till några
  Android-behörigheter.
- 2026-11-14 – P1: PR #8 mergad (0899c76). 0004 har status "Accepted by
  owner for an internal prototype" och ett avsnitt "Beslut", §12 följer
  merge-reglerna i `CLAUDE.md`, och OGRANSKAT-punkterna står ovan. 0004 är
  också rättad efter flera oberoende granskningar: typ 0 gäller allt före det
  första svaret, ett misslyckat försök kan ändra en session i minnet, ett
  ändrat typ 0-meddelande får inte leda till "träffas igen", en utträngd
  kedja ger `invalid MAC`, och två märkningar saknades. Ny grind G4
  (lagring) före P3.
- 2026-11-14 – G1: PR #9 mergad av ägaren (edb983d).
- 2026-11-14 – P0: regler och färdplan skrivna. Väntar på G1.
