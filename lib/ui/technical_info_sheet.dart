import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../features/app_info/app_signature.dart';

/// Technical details for people who want them. This is the only screen that
/// names algorithms. Every statement must match the code or the docs:
/// - identity, hashing: lib/crypto/src/types.dart, sha_crypto_service.dart
/// - key storage: android/.../keystore/KeystoreVault.kt
/// - randomness: lib/crypto/src/entropy.dart
/// - Olm, sessions, saving: lib/crypto/src/sha_olm_service.dart, 0003,
///   0004 §6, 0005
/// - QR code, verification code: lib/features/qr/contact_code.dart, 0004 §1
/// - mailbox IDs: lib/crypto/src/key_agreement.dart, 0004 §3 (A)
/// - padding, packets: lib/crypto/src/olm_padding.dart,
///   olm_wire_format.dart, 0004 §4 and §5
/// - the server: lib/features/transport/, relay/README.md, 0002
/// - software-only warning: lib/features/home/home_shell.dart
/// - "Finns inte än": docs/ROADMAP.md
/// - the app's signature: lib/features/app_info/app_signature.dart,
///   AppSignatureChannel.kt, 0014 (2c)
/// The user sees "servern", never "relayn" (0004 §10).
Future<void> showTechnicalInfoSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ShaColors.navBar,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: const SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Teknisk information',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              _Section(
                title: 'Identitet',
                lines: [
                  'Appen har två nyckelpar: ett Olm-konto för meddelandena och '
                      'ett X25519-nyckelpar för brevlådorna. Det som visas som din '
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
              _Section(
                title: 'Kontakter',
                lines: [
                  'En kontakt läggs bara till genom att ni skannar varandras '
                      'QR-koder. Gör det när ni ses på riktigt. Koden innehåller '
                      'Olm-identitetsnyckeln, en ny engångsnyckel och en '
                      'X25519-nyckel för brevlådorna.',
                  'Kontrollkoden är 20 siffror som räknas fram med SHA-256 av '
                      'era två Olm-identitetsnycklar. Den omfattar inte '
                      'X25519-nyckeln för brevlådorna.',
                ],
              ),
              _Section(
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
              _Section(
                title: 'Servern',
                lines: [
                  'Meddelanden går via en server som du ställer in. Servern tar '
                      'bara emot och lämnar ut paket. Den har inga konton och '
                      'skickar inga notiser.',
                  'Ett paket är adresserat till ett brevlåde-id som byts varje '
                      'dygn och skiljer sig per kontakt och riktning. Servern ser '
                      'brevlåde-id, paketets storlek, när paketet kom fram, när '
                      'du hämtar och din IP-adress. Brevlådor som hämtas från '
                      'samma IP-adress vid ungefär samma tid kan kopplas ihop.',
                  'I de första meddelandena till en kontakt, och efter varje '
                      'ny skanning, tills kontakten har svarat, står din '
                      'Olm-identitetsnyckel okrypterad i paketet (så fungerar '
                      'Olm). Servern kan då se att de kommer från samma person '
                      'och hör till samma samtal, också i olika brevlådor, på '
                      'olika dygn och från olika IP-adresser. Nyckeln är inte '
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
                  'Appen hämtar bara när den är öppen: en gång inom några '
                      'sekunder när du öppnar den, och sedan varje brevlåda vid en '
                      'egen slumpad tid i varje runda. En runda är det intervall '
                      'du har valt, eller längre om du har många kontakter.',
                ],
              ),
              AppSignatureSection(),
              _Section(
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
              _Section(
                title: 'Finns inte än',
                lines: [
                  'Ingen säkerhetskopia. Tappar du telefonen måste ni träffas '
                      'och skanna varandras QR-koder på nytt.',
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  ', style: TextStyle(fontSize: 14.5)),
                  Expanded(
                    child: Text(
                      line,
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.45,
                        color: ShaColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The app's own signing certificate (F14, 0014 (2c)), from
/// [appSignatureProvider].
class AppSignatureSection extends ConsumerWidget {
  const AppSignatureSection({super.key});

  static const String title = 'Appens signatur';

  /// What is shown, not what it proves: a re-signed copy runs the same
  /// code and would say the same (review of #56).
  static const String intro =
      'Fingeravtrycket för certifikatet som appen är signerad med (SHA-256):';
  static const String notProof =
      'Jämför det med fingeravtrycket på hemsidan och i README. En falsk app '
      'kan visa vilket värde som helst här, så det ersätter inte kontrollen '
      'med apksigner eller ett verifieringsverktyg innan du installerar appen '
      'eller en ny version. Hur du gör står på hemsidan.';
  static const String debug =
      'Det här är en utvecklingsversion. Den är signerad med en nyckel för '
      'utveckling, så fingeravtrycket är inte det som står på hemsidan.';
  static const String unreadable = 'Fingeravtrycket gick inte att läsa.';
  static const String reading = 'Läser fingeravtrycket …';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signature = ref.watch(appSignatureProvider);
    const style = TextStyle(
      fontSize: 14.5,
      height: 1.45,
      color: ShaColors.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: const Text(
              title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          ...switch (signature) {
            AsyncData(:final value) => [
              const Text(intro, style: style),
              for (final fingerprint in value.sha256)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: SelectableText(
                    fingerprint,
                    style: const TextStyle(
                      fontFamily: ShaFonts.mono,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ),
              if (value.debuggable)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(debug, style: style),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(notProof, style: style),
              ),
            ],
            AsyncError() => [const Text(unreadable, style: style)],
            _ => [const Text(reading, style: style)],
          },
        ],
      ),
    );
  }
}
