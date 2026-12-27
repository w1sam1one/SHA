# SHA – hemsidans text

Text till hemsidan (0014 (1a)), byggd på butikstexterna i
[`butikstexter.md`](butikstexter.md). Hemsidans adress är inte bestämd än
(G12). Texten publiceras först när appen delas ut, efter G6, G8 och allt
under "Före första utdelning" i [`ROADMAP.md`](ROADMAP.md).

---

## SHA

Krypterade meddelanden med personer du har träffat och skannat QR-kod med.
Det behövs inget telefonnummer och inget konto.

Vad appen gör, och vad servern ser, står i appens "Teknisk information" och
i [integritetspolicyn](integritetspolicy.md).

Vill du inte att servern ska se din IP-adress kan du använda VPN, eller
låta appens trafik gå genom Tor med appen Orbot: med valet "Använd Tor
(kräver Orbot)" under Inställningar, eller med Orbots VPN-läge. Med Orbots
VPN-läge kan du inte samtidigt använda en annan VPN-app.

*Anteckning, publiceras inte: texten från `docs/butikstexter.md` ("Så
fungerar det", "Vad servern ser" och "Bra att veta") läggs in här när ägaren
har godkänt den (G10, när hemsidan publiceras). Den filen är ett internt utkast och ska inte länkas
från hemsidan.*

## Ladda ner

- Den senaste versionen finns under releaser på GitHub:
  https://github.com/w1sam1one/SHA/releases
- Appen kräver Android 9 eller senare.
- Telefonen frågar om du vill tillåta installation från den app du laddar
  ner med, till exempel webbläsaren.
- Vill du få nya versioner automatiskt kan du följa releaserna med
  Obtainium (https://github.com/ImranR98/Obtainium).

## Kontrollera appen innan du installerar den

Varje APK är signerad med samma nyckel. Jämför signeringscertifikatets
fingeravtryck med det här innan du installerar. Den första raden är i den
form som de flesta verktyg visar, den andra som `apksigner verify
--print-certs SHA-x.y.z.apk` visar den på en dator ("SHA-256 digest",
gemener utan kolon). Stämmer det inte, installera inte appen.

Signeringscertifikatets SHA-256: inte skapat än (G9)

Samma värde som apksigner visar det: inte skapat än (G9)

Fingeravtrycket står också i README och SECURITY.md i repot. APK-filens
egen SHA-256 står i releasen och här nedan för varje version.

Appen visar sitt eget fingeravtryck under "Teknisk information". En falsk
app kan visa vilket värde som helst, så det ersätter inte kontrollen före
installationen.

## Versioner

Ingen version är släppt än. För varje version står här versionen, datumet,
APK-filens SHA-256 och en länk till releasen, och ändringarna står i
[`CHANGELOG.md`](../CHANGELOG.md).

## Från 2027

Google kräver från 2027 att appar på vanliga Android-telefoner kommer från
en registrerad utvecklare. Annars måste du slå på ett "avancerat flöde" i
telefonen, med ett dygns väntan, eller installera med ADB. SHA ska
registreras innan appen släpps öppet (0014).
