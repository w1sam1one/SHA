# 0020 – Introduktion via en vän

Status: **Beslutat av ägaren 2026-11-30** (se "Ägarens beslut" nedan).
Skrivet 2026-11-30, efter ägarens beställning samma dag (punkt f). Rättat
samma dag efter en oberoende granskning. Inget är byggt. **Bygget väntar på
kryptoexperten**, som ägaren har bestämt.

## Ägarens beslut (2026-11-30)

1. **(F2)** med F:s intyg om N:s nyckel.
2. Ja, F får skanna N:s QR-kod vid samma möte.
3. Ja, A:s app väntar på N i 24 timmar.
4. Nej, en presenterad kontakt får inte presentera andra.
5. Ja, högst 3 förfrågningar per dygn och kontakt.
6. Ja, Claude förbereder en PR som ändrar `CLAUDE.md` ("En kontakt betyder
   verifierad i person") och 0001 D1. Bara ägaren mergar den (G19).
7. Texterna i appen godkänner ägaren i PR:en när de byggs; PR:en listar
   dem.

**Inget byggs före kryptoexperten (G18).** PR:en för F29 mergar ägaren först
när kryptoexperten har godkänt 0020.

## Ägarens beställning (2026-11-30)

> Introduktion via en vän: Vännen skickar en förfrågan och jag godkänner.
> Vännen får en QR-kod med min nyckel som gäller i 1 minut och kan skannas
> av en person en gång. Sedan godkänner jag den nya kontakten. Kontakten
> märks "Introducerad av [namn]", inte verifierad, och kan uppgraderas när
> vi träffas. Kräver kryptoexperten före bygget.

Nedan heter du som blir presenterad **A**, vännen **F** och den nya
personen **N**.

## Varför ett beslut behövs

- **Det ändrar vad en kontakt är.** `CLAUDE.md` ("Ägarens fasta val") och
  0001 D1 säger att en kontakt betyder "verifierad i person", och 0001 D1
  säger att det inte finns något läge för en kontakt som inte är verifierad.
  En presenterad kontakt är något nytt. De avsnitten får bara ägaren ändra.
- **Det är ett nytt protokollsteg ovanpå Olm:** en förfrågan, en kod som
  vidarebefordras och en koppling till rätt nyckel. Inga nya primitiver,
  men ett nytt sätt att sätta ihop dem. Det är kryptoexpertens sak.
- **Flera texter som lovar något** blir fel: att kontakter bara läggs till
  när man ses.
- **Ägarens flöde, ordagrant, binder inte koden till rätt person.** Den som
  hinner skanna först blir kontakten. Underlaget föreslår ett tillägg som
  löser det.

## Fakta

### Läst i repot (2026-11-30, `main` efter #87)

- **QR-koden `shaid:2`** innehåller Olm-identitetsnyckeln, en ny
  engångsnyckel och adresseringsnyckeln, 96 byte, 136 tecken, högst 160
  (`lib/features/qr/contact_code.dart:27-40`). Allt i den är offentligt.
- **Brevlåde-ID** räknas ur de två adresseringsnycklarna med X25519 och HKDF
  (0004 §3 (A), `OGRANSKAT`). Den som bara har fotograferat en QR-kod kan
  inte räkna ut dem (krav 5 i 0004 §3).
- **Kontrollkoden** räknas på de två Olm-identitetsnycklarna (0004 §1). Den
  omfattar inte adresseringsnycklarna (`docs/granskning/fragor.md`, fråga
  1).
- **Olm kontrollerar avsändarens nyckel.** `create_inbound_session` tar den
  nyckel appen väntar sig och ger fel om meddelandet har en annan (vodozemac
  0.11.2, `src/olm/account/mod.rs:251-261`, `MismatchedIdentityKey`). Appen
  anropar den redan med kontaktens nyckel (0004 §6).
- **En engångsnyckel används en gång:** Olm tar bort den när den första
  sessionen skapas (0004 §8), och appen kan ta bort en oanvänd nyckel
  (`removeOneTimeKey`).
- **Olm-kontot kan signera** med Ed25519 (`Account::sign`,
  `src/olm/account/mod.rs:169`). Det behövs inte i förslaget nedan.
- **Typ 0 bär avsändarens identitetsnyckel i klartext**
  (`src/olm/messages/pre_key.rs:111-127`; 0016, "Fakta"; PR #90).
- **Texter som lovar att man ses:**
  - "Kontakter läggs bara till genom att ni skannar varandras QR-koder. Gör
    det när ni ses på riktigt." (`lib/features/onboarding/identity_screen.dart:90-91`,
    `lib/ui/technical_info_sheet.dart:65`);
  - "Ni blir kontakter genom att skanna varandras QR-koder när ni ses."
    (`docs/butikstexter.md:56`, och `:59`, `:91`, `:94`);
  - märket "Verifierad i person" visas för varje kontakt
    (`lib/ui/avatar.dart:16-17`, `lib/ui/trust_display.dart:27`, `:75`).
- **En ny skanning av en känd kontakt** med en annan nyckel ger "Koden
  stämmer inte med den du har sparat som …"
  (`lib/features/qr/scan_screen.dart:85`).

### Ej verifierat

- Att Dart-API:t för `flutter_vodozemac` ger samma fel som craten vid fel
  nyckel (craten är läst, Dart-bindningen inte för just det här).

## Ägarens flöde, steg för steg, och var det brister

1. F väljer A och skickar en förfrågan: "Jag vill presentera dig för N."
2. A godkänner.
3. A:s app skickar en kod med A:s nycklar till F, krypterad med Olm.
4. F:s app visar koden som QR-kod i 1 minut.
5. N skannar koden från F:s skärm.
6. N:s app skickar ett första meddelande till A.
7. A godkänner N. N märks "Introducerad av F", inte verifierad.

**Bristen:** i steg 6 vet A:s app inte vem N är. Den som skannar koden
först, till exempel någon som fotograferar F:s skärm, blir den A godkänner.
Dessutom vet A inte N:s adresseringsnyckel, så N:s första meddelande måste
gå till en särskild brevlåda vars ID står i koden. Det är 0004 §3 (B): den
som har fotograferat koden kan fylla brevlådan och hämta paketet.

Tidsgränsen på 1 minut i steg 4 kan bara F:s app hålla. A:s app vet inte
när N skannade.

## Förslaget: samma flöde, plus att F intygar N:s nyckel

1. **F väljer A och "Presentera".** F väljer N bland sina verifierade
   kontakter, eller skannar N:s vanliga QR-kod just då, utan att N blir F:s
   kontakt.
2. **F:s app skickar förfrågan till A**, krypterad med Olm på F:s och A:s
   session: namnet F använder för N, N:s Olm-identitetsnyckel och N:s
   adresseringsnyckel.
3. **A ser:** "F vill presentera dig för N." A godkänner eller säger nej.
   Bara verifierade kontakter kan presentera.
4. **A:s app** skapar en ny engångsnyckel, sparar kontot (0004 §6) och
   sparar en väntande presentation: N:s nycklar, engångsnyckeln och en
   sista tid. Den skickar sin kod (identitetsnyckeln, engångsnyckeln och
   adresseringsnyckeln) till F med Olm. A:s app börjar hämta N:s brevlådor
   till A, som räknas ur adresseringsnycklarna som för alla kontakter.
5. **F:s app** säger "A har sagt ja". F trycker "Visa koden", och appen
   visar en QR-kod i 60 sekunder. Sedan döljs den och raderas från F:s
   telefon.
   - Koden har ett eget prefix, till exempel `shaintro:1:`, och innehåller
     bara A:s 96 byte som i `shaid:2`: 11 + 128 = 139 tecken, inom dagens
     gräns på 160.
   - Ingen uppgift om F står i koden. En del av F:s nyckel där, till
     exempel 8 byte av dess SHA-256, skulle låta N:s app hitta F själv,
     men den som fotograferar koden skulle då få en uppgift som går att
     följa (fråga 8 till kryptoexperten).
6. **N skannar koden** från F:s skärm. N:s app ser att det är en
   presentation och frågar N vem som visade den: N väljer F bland sina
   kontakter, eller skriver ett namn om F inte är N:s kontakt. Appen skapar
   en Olm-session med A:s engångsnyckel och skickar ett första meddelande
   till A:s brevlåda (som N räknar ut ur adresseringsnycklarna).
7. **A:s app** tar emot meddelandet och anropar `create_inbound_session`
   med **N:s nyckel från F:s förfrågan**. Har meddelandet en annan nyckel
   avvisar Olm det. A ser: "N, som F presenterade, vill bli din kontakt."
   A godkänner och ger N ett namn.
8. **Båda** har nu kontakten märkt "Introducerad av F" och "Inte verifierad
   i person".
9. **Den sista tiden:** har inget meddelande kommit 24 timmar efter att A
   godkände tar A:s app bort engångsnyckeln och den väntande
   presentationen, och säger att presentationen gick ut.
10. **När A och N ses** skannar de varandras QR-koder som vanligt och jämför
    kontrollkoden. Är identitetsnyckeln densamma blir kontakten "Verifierad
    i person". Är den en annan visas varningen som i dag.

**Varför det håller utan nya primitiver:**

- A litar på N:s nyckel för att F har sagt det, på en Olm-session som A har
  verifierat i person. F litar på den för att F har verifierat N, eller
  skannat N just då.
- Kontrollen att det är rätt nyckel gör Olm själv (`MismatchedIdentityKey`).
- Den som fotograferar koden får bara A:s offentliga nycklar, som när någon
  fotograferar A:s egen QR-kod. Den kan inte räkna ut brevlådan till A, och
  A:s app godtar inte dess nyckel.
- Tidsgränsen hålls av A:s app, som tar bort engångsnyckeln. Ingen signerad
  tid behövs, eftersom det är A som avgör vad A godtar. De 60 sekunderna på
  F:s skärm är en extra försiktighet, inte skyddet.

## Vad som kan gå fel och vad användaren ser

| Händelse | Vad som händer | Vad som visas |
| --- | --- | --- |
| Någon fotograferar F:s QR-kod | Får A:s offentliga nycklar. Kan inte nå A:s brevlåda och godtas inte av A:s app | Inget |
| Fler än en skannar koden | Bara N:s meddelande har rätt nyckel. Engångsnyckeln används en gång | Inget |
| N har bytt telefon eller nyckel sedan F intygade den | A:s app avvisar meddelandet | Hos A efter 24 h: "Presentationen av N gick ut. Be F försöka igen." |
| F har bytt nyckel (ny telefon) | F är en ny person för A tills de ses (0001 D1). Väntande presentationer från F:s gamla nyckel går ut | Som ovan |
| F ljuger, eller F:s upplåsta telefon används av någon annan | A får en kontakt som inte är den F sa | Märkningen "Introducerad av F, inte verifierad i person". Upptäcks när A och N ses: kontrollkoden stämmer inte |
| F sätter sig mitt emellan och byter nycklar åt båda håll | F kan läsa det A och N skriver | Samma: det är vad "introducerad" betyder. Upptäcks när A och N ses |
| Ingen skannar inom 60 s | F:s app raderar koden | Hos F: "Koden har gått ut." F kan be A igen |
| A:s app är stängd länge | Förfrågan väntar på servern i högst 48 timmar | Hos F: "Väntar på att A svarar." |
| F skickar många förfrågningar | Högst 3 per dygn och kontakt visas | Hos A: inget mer efter den tredje |
| Servern spelar upp ett paket igen | Olm och hasharna avvisar det (0004 §6) | Inget |

## Alternativ

- **(F1) Ägarens flöde som det står**, med en särskild brevlåda vars ID står
  i koden. A godkänner den som hör av sig.
  - Ingen kontakt med N behövs för F.
  - Den som skannar först vinner, och den som har fotograferat koden kan
    fylla brevlådan (0004 §3 (B)). Rekommenderas inte.
- **(F2) Förslaget ovan:** F intygar N:s nyckel, A:s app godtar bara den.
  - Löser bristen, och behöver ingen särskild brevlåda.
  - N måste vara F:s kontakt, eller visa sin QR-kod för F vid samma möte.
- **(F3) Utan QR-kod:** N är F:s kontakt, och F skickar A:s kod till N med
  Olm. A:s app godtar bara N:s nyckel, som i (F2).
  - Enklast, och inget att fotografera.
  - Fungerar på distans: F kan presentera vem som helst F har träffat
    någon gång, utan att vara med N just då.

## Rekommendation

**(F2).** Den håller ägarens flöde med QR-koden och de 60 sekunderna, och
lägger till det som gör att rätt person blir kontakten. Bara verifierade
kontakter kan presentera, och en presenterad kontakt kan inte presentera
vidare.

## Nya beroenden

**Inga.** Olm, QR-koden, skannern och brevlåde-ID:n finns redan.

## Vad kryptoexperten behöver granska

**Bygget väntar på granskningen** (ägarens beställning). Frågor:

1. **Förtroendet:** A godtar N:s nyckel på F:s ord, över två sessioner som
   är verifierade i person (A–F och F–N). Är "Introducerad av F, inte
   verifierad i person" en ärlig beskrivning? Vad kan en F som ljuger göra
   utöver det tabellen säger?
2. **Kopplingen:** räcker det att `create_inbound_session` får N:s nyckel
   från F:s förfrågan, eller behövs något mer, till exempel att N:s första
   meddelande upprepar presentationens id?
3. **Adresseringsnyckeln:** A får N:s adresseringsnyckel genom F, och den
   omfattas inte av kontrollkoden (fråga 1 i `fragor.md`). Gör det saken
   värre här?
4. **Tiden:** räcker det att A:s app tar bort engångsnyckeln efter 24
   timmar, och att F:s app döljer koden efter 60 sekunder, i stället för en
   signerad tidsgräns?
5. **Engångsnyckeln:** en egen nyckel per presentation, skapad när A
   godkänner, och städad efter 24 timmar. Påverkar det 0004 §8?
6. **Uppgraderingen:** när A och N ses och kontrollkoden stämmer fortsätter
   den session som presentationen gav. Är det rätt, eller ska en ny session
   börja?
7. **Vad servern ser:** A:s app börjar hämta nya brevlådor direkt efter ett
   paket från F, och N:s identitetsnyckel syns i klartext i N:s första
   meddelande (#90). Är det godtagbart?
8. **En uppgift om F i QR-koden:** ska koden ha en del av F:s nyckel (till
   exempel 8 byte av SHA-256), så att N:s app hittar F utan att fråga? Den
   som fotograferar koden får då en uppgift som pekar på F och går att
   följa. Förslaget är att låta bli.
9. **Mötesnyckeln genom vännen** (ägarens idé, 2026-12-07, efter
   [0027](0027-tva-las.md)). En introducerad kontakt har ingen nyckel från
   mötet och har bara Olm tills A och N ses (ägarens beslut 2026-12-07,
   se 0027).
   Ägarens idé: F skapar en ny hemlighet och skickar den till både A och N
   genom kanalerna A–F och F–N, som redan har mötesnyckeln (två lås). Kan
   A och N då använda den som yttre lås tills de ses, så att sekretessen
   inte heller här beror bara på asymmetrisk kryptering? F känner
   hemligheten, men kan redan läsa det A och N skriver genom att ljuga
   (tabellen ovan). Det hjälper bara om både A–F och F–N har två lås. Om
   det går: hur ska det göras med granskade delar, utan egen kryptografi?
   Står också som fråga 56 i `docs/granskning/fragor.md`.

## Vad servern ser och lär sig

- **Tre vanliga paket:** F till A (förfrågan), A till F (koden), N till A
  (första meddelandet, typ 0). Inget av innehållet.
- **N:s identitetsnyckel** i klartext i typ 0, som för alla första
  meddelanden. Servern kan känna igen N om N har skickat typ 0 till andra.
- **Tiden:** A:s app börjar hämta nya brevlådor strax efter ett paket från
  F:s brevlåda. Med samlad hämtning (0016) syns det tydligt. Servern kan
  gissa att A har fått en ny kontakt genom F.

## Manifestet, integritetspolicyn och Data safety

- **Manifestet:** ingenting; kameran finns redan.
- **Integritetspolicyn:** att en kontakt också kan läggas till genom en
  presentation, att den då är märkt som inte verifierad, och vad den som
  presenterar får veta (de två nycklarna, inget innehåll).
- **Data safety:** ingen ny sorts data. Under "Vad som sparas": väntande
  presentationer i högst 24 timmar, och vem som presenterade en kontakt.
- **Butikstexterna, hemsidan och README:** meningarna om att man blir
  kontakter genom att ses skrivs om (se "Fakta").
- **`CLAUDE.md`, "Ägarens fasta val", och 0001 D1:** "En kontakt betyder
  verifierad i person" och "no unverified … state" ändras. Bara ägaren
  ändrar dem; Claude kan förbereda en PR.

## Texter i appen (förslag, ägaren godkänner)

- **Hos N, när koden skannas:** "Vem visade koden?" och sedan "Väntar på
  att A säger ja."
- **Hos F:** "Presentera för …", sedan "Väntar på att A svarar.", "A har
  sagt ja. Visa koden för N nu. Den gäller i 1 minut.", "Koden har gått ut."
- **Hos A, förfrågan:** "F vill presentera dig för N. Du blir kontakt med N
  först när N har skannat koden hos F, och du har sagt ja en gång till."
- **Hos A, när N hör av sig:** "N, som F presenterade, vill bli din kontakt.
  Ni har inte skannat varandras QR-koder, så kontakten är inte verifierad i
  person."
- **Märkningen:** "Introducerad av F" och "Inte verifierad i person", i
  stället för märket "Verifierad i person".
- **I chatten:** "Ni har inte skannat varandras QR-koder. Träffas och
  skanna dem för att verifiera kontakten."
- **I kontaktvyn, tills ni ses** (ägarens text 2026-12-07,
  [0027](0027-tva-las.md)): "Saknar mötesnyckel. Skanna varandras
  QR-koder nästa gång ni ses."
- **Efter skanningen:** "Verifierad i person" som i dag.
- **De nya meningarna om hur man blir kontakter:** "Kontakter läggs till när
  ni skannar varandras QR-koder, eller när en vän presenterar er. En
  presenterad kontakt är inte verifierad förrän ni har setts och skannat."

## Så testas det

- **Flödet med två, tre och fyra appinstanser** (A, F, N och en som
  fotograferar): rätt kontakt läggs till, märkt; den som fotograferade får
  inget.
- **Kopplingen:** ett första meddelande med en annan identitetsnyckel än den
  F intygade avvisas. Mutation: att ta nyckeln ur meddelandet i stället för
  ur förfrågan får testet att falla.
- **Tiden:** efter 24 timmar är engångsnyckeln och den väntande
  presentationen borta (låtsasklocka). Hos F döljs koden efter 60 sekunder.
- **Reglerna:** bara verifierade kontakter kan presentera; högst 3
  förfrågningar per dygn och kontakt.
- **Uppgraderingen:** samma nyckel ger "Verifierad i person"; en annan
  nyckel ger varningen.
- **Krascher** i varje steg hos A, som i 0004 §6.
- **Texterna** går igenom `wording_test.dart`.

## Paket i färdplanen (förslag)

F17–F23 och G13–G17 är redan tagna i fas 2b. Numren fortsätter från F24 och
G18, i ägarens ordning a–g, och förs in i färdplanen när underlaget är
beslutat.

- **G18 – Kryptoexperten granskar 0020** (grind). Inget byggs före den.
- **G19 – Ägarens ändring** av `CLAUDE.md` ("En kontakt betyder verifierad i
  person") och 0001 D1 (grind). Claude förbereder PR:en; bara ägaren
  mergar.
- **F29 – Introduktion via en vän**, efter G18, G19 och fynden från
  granskningen.

## Ägaren beslutar

1. Vilket flöde: **(F1)** som beställt, **(F2)** med F:s intyg om N:s
   nyckel, eller **(F3)** utan QR-kod? Rekommenderas: (F2).
2. Får F skanna N:s QR-kod vid samma möte om N inte är F:s kontakt? Ja eller
   nej. Rekommenderas: ja.
3. Hur länge väntar A:s app på N efter att A har godkänt: 24 timmar? Ja
   eller nej (ange annars en tid).
4. Får en presenterad kontakt presentera andra? Ja eller nej. Rekommenderas:
   nej.
5. Högst 3 förfrågningar per dygn och kontakt? Ja eller nej.
6. Ska Claude förbereda en PR som ändrar `CLAUDE.md` ("En kontakt betyder
   verifierad i person") och 0001 D1, för ägaren att merga? Ja eller nej.
7. Godkänns texterna i appen ovan, som underlag till granskningen? Ja eller
   nej.
