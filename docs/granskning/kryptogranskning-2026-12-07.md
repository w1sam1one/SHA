# Oberoende kryptogranskning 2026-12-07

En oberoende granskning av kryptot, gjord i claude.ai 2026-12-07 på
ägarens begäran. Själva granskningen finns inte i repot. Det här är fynden
som ägaren återgav dem, och ägarens svar samma kväll. Det är **inte**
G6: kryptoexperten har inte granskat något, och alla frågor nedan går
till hen.

Fynd 1–6 besvarades av ägaren i projektet 2026-12-07 kl. 21:47, med ett
tillägg om fynd 1 kl. 21:53. Fynd 3 avgjordes kl. 22:17 (G26, (P2)). Svaren är inskrivna i underlagen som står i
tabellen. Ingen kod ändrades.

## Fynden och svaren

| # | Nivå | Fynd | Ägarens svar | Står i |
| --- | --- | --- | --- | --- |
| 1 | Hög, framtid | Allt innehåll vilar på Curve25519 i Olm. Inspelad trafik kan läsas med en kvantdator. | Två lås (0025 del 1, 0027), och skyddet mot kvantdatorer bara med symmetriska nycklar från mötet. Inget kvantsäkert asymmetriskt nyckelutbyte som tredje lås. | [0027](../decisions/0027-tva-las.md), "Ägarens beslut 2026-12-07 (kväll)"; [hotmodell.md](hotmodell.md) |
| 2 | Medel | Kontrollkoden (20 siffror, cirka 66 bitar) räknas bara på identitetsnycklarna (`sha_olm_service.dart:261-272`, `:1630-1642`). En mellanhand som ser båda nycklarna kan offline leta fram två egna med samma kod (cirka 2^33 försök per sida) och sedan reläa vid NFC. Förslag: commitment vid NFC. | Ja till commitment vid NFC. Inget Bluetooth. Schemat från ett publicerat och granskat protokoll, valt av kryptoexperten. Byggs efter G6. | [0028](../decisions/0028-motet-och-kontrollkoden.md), punkt 2; fråga 57 |
| 3 | Medel | Kontrollkoden täcker inte adresseringsnyckeln (0004 §3, `contact_code.dart:35-38`). Ett NFC-relä kan byta bara den. Förslag: kontrollkoden på hela koden från båda telefonerna. | Först "Proposed – owner decides". Samma kväll: ja till (P2), byggs i F33 efter G6 (G26). | [0028](../decisions/0028-motet-och-kontrollkoden.md), punkt 3; fråga 58 |
| 4 | Medel | Mötets hemlighet över NFC kan avlyssnas (0026 (a)). | Ägaren godtar risken. Användaren väljer kamera eller NFC vid varje möte. Texten under knappen ändras i F33. | [0026](../decisions/0026-nfc-vid-motet.md), "Ägarens beslut 2026-12-07 (kväll)"; fråga 52; [hotmodell.md](hotmodell.md) |
| 5 | Låg | Brevlådorna räknas från den statiska adresseringsnyckeln (`sha_crypto_service.dart:165-180`). En stulen nyckel avslöjar alla brevlådor bakåt och framåt. Förslag: blanda in mötets hemlighet. | Ja. Byggs med två lås i F33, efter G6. | [0028](../decisions/0028-motet-och-kontrollkoden.md), punkt 5; fråga 59 |
| 6 | Låg | Relayn ser Olm-typen och identitetsnyckeln i de första meddelandena (#90). Förslag: ingen åtgärd, eftersom 0027 gör innehållet oberoende av det. | Ja, ingen åtgärd. | [hotmodell.md](hotmodell.md) |

## Fynd 7–10 och ägarens svar

Ägaren i projektet, 2026-12-07 kl. 22:24, ordagrant:

> Ägarens svar på fynd 7–10 i granskningen från 2026-12-07:
> - 9: Ja, rätta nu. unpad i olm_padding.dart tar bort användarens egna
>   mellanslag i slutet. Rätta det som en bugg med tester först, utan att
>   ändra säkerheten. Kräver rättningen ett nytt paketformat eller
>   påverkar den gamla meddelanden, stanna och fråga.
> - 7: Ingen ändring nu. Lägg en fråga till kryptoexperten i fragor.md:
>   bör picklenyckeln kräva ny upplåsning
>   (setUserAuthenticationParameters med tidsgräns), vägt mot hämtning i
>   bakgrunden?
> - 8: Ingen åtgärd. Står redan som T0 och 0025 del 2.
> - 10: Behåll RSA-4096 (G9). Skriv i docs/release.md en plan för APK
>   Signature Scheme v3.2 (hybrid med ML-DSA) när Android 17 och apksigner
>   stöder det.
>
> Följ CLAUDE.md och merga själv om reglerna tillåter det.

| # | Fynd | Ägarens svar | Står i |
| --- | --- | --- | --- |
| 7 | Valvet utan ny upplåsning | Ingen ändring nu. En fråga till kryptoexperten. | [fragor.md](fragor.md), fråga 60; 0011, steg 2 |
| 8 | Klassisk TLS i appen | Ingen åtgärd. | 0025 del 2 (T0, F32) |
| 9 | Mellanslag som försvinner i `olm_padding` (`unpad`) | Ja, rätta nu, med tester först. | "Fynd 9: vad testerna visade" nedan |
| 10 | RSA-signering av APK:n | Behåll RSA-4096 (G9). En plan för APK Signature Scheme v3.2. | [release.md](../release.md), punkt 1 och "Senare: kvantsäker signering" |

## Fynd 9: vad testerna visade

Testerna skrevs först och kördes 2026-12-07 på datorn, med riktig Olm.
De gick igenom utan att någon kod ändrades:

- **Utfyllnaden tar inte bort användarens mellanslag.** Texten ligger
  alltid inuti JSON (`{"v":3,…,"m":"slut  "}`), som slutar med `}`.
  `unpad` tar bara bort mellanslagen efter `}`. Sex texter med mellanslag
  och radbrytningar i början och slutet kom fram oförändrade genom Olm
  åt ena hållet, och en åt andra hållet
  (`test/features/transport_test.dart`). Samma texter går oförändrade
  genom `pad` och `unpad` utan Olm
  (`test/features/message_payload_test.dart`). Två mutationer (texten
  klipps i `encode` respektive `decode`) fäller båda testerna.
- **Det är chatten som tar bort dem.** `ChatController.send` klipper
  mellanslag och radbrytningar i början och slutet innan texten
  krypteras (`text.trim()`, `lib/features/chat/chat_controller.dart`).
  Mellanslag inne i texten är kvar. Det är nu låst i ett test
  (`test/features/chat_controller_test.dart`).
- **Det som är sant i fyndet:** `unpad` kan inte skilja utfyllnaden från
  mellanslag i slutet av en text som inte är JSON. Appen skickar aldrig en
  sådan text. Det står nu i kommentarerna i `olm_padding.dart` och
  `olm_service.dart`.
- **Inte ändrat:** att göra `unpad` exakt kräver ett nytt format inuti Olm
  och påverkar hur meddelanden läses. Enligt ägarens ord stannar arbetet
  där.
- **Ägarens val** (beslutskort i projektets tråd, 2026-12-07 kl. 22:37).
  Frågan: "Ska chatten sluta ta bort mellanslag i slutet av det du
  skriver?" Valt: "Nej, behåll som i dag" ("Chatten klipper mellanslag
  och radbrytningar i början och slutet innan den skickar, som de flesta
  chattappar. Inget mer ändras."). `unpad` och paketformatet ändras
  alltså inte.

## Kontrollerat i koden för fynd 4

Läst 2026-12-07, inte kört på en telefon: "Min QR" erbjuder alltid
kameran, och NFC startar bara efter att användaren har tryckt på "Håll
ihop telefonerna" och, om telefonen har ett skärmlås, gett telefonens
lås. Detaljerna står i 0026,
"Ägarens beslut 2026-12-07 (kväll)", punkt 3.
