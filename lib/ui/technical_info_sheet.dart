import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme.dart';
import '../features/app_info/app_signature.dart';
import '../l10n/app_texts.dart';

/// Technical details for people who want them. This is the only screen that
/// names algorithms. The texts are in `lib/l10n/technical_sv.dart` and
/// `technical_en.dart`. Every statement must match the code or the docs:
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
    backgroundColor: context.sha.navBar,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppTexts.of(context).technicalInfo,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final s in AppTexts.of(context).technical.before)
                _Section(title: s.title, lines: s.lines),
              const AppSignatureSection(),
              for (final s in AppTexts.of(context).technical.after)
                _Section(title: s.title, lines: s.lines),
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
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.45,
                        color: context.sha.textSecondary,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signature = ref.watch(appSignatureProvider);
    final t = AppTexts.of(context).technical;
    final style = TextStyle(
      fontSize: 14.5,
      height: 1.45,
      color: context.sha.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              t.signatureTitle,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          ...switch (signature) {
            AsyncData(:final value) => [
              Text(t.signatureIntro, style: style),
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
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(t.signatureDebug, style: style),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(t.signatureNotProof, style: style),
              ),
            ],
            AsyncError() => [Text(t.signatureUnreadable, style: style)],
            _ => [Text(t.signatureReading, style: style)],
          },
        ],
      ),
    );
  }
}
