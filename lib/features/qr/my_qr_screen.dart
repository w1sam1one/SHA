import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../../ui/hash_format.dart';
import '../../ui/notice_quiet.dart';
import '../onboarding/identity_controller.dart';
import 'contact_code.dart';
import 'nfc_meet_screen.dart';
import 'qr_reveal.dart';
import 'scan_screen.dart';

/// Shows this device's identity as a QR code for someone to scan in person.
///
/// Every time the screen opens it shows a new code: a new one-time key and
/// a new secret, saved before the code is drawn (0029, rule 1). If the
/// phone has just scanned someone, the code is the reply to that person,
/// with the check code of that meeting and "Ny kod" for anyone else.
/// HomeShell makes a new screen each time the tab is chosen. The code is
/// hidden until the phone's lock is given and "Håll in för att visa" is
/// held ([QrReveal]).
///
/// OGRANSKAT (0029): the code holds the meeting's secret.
class MyQrScreen extends ConsumerStatefulWidget {
  const MyQrScreen({super.key});

  @override
  ConsumerState<MyQrScreen> createState() => _MyQrScreenState();
}

class _MyQrScreenState extends ConsumerState<MyQrScreen> {
  late Future<OlmShownMeetingCode> _code = _makeCode(fresh: false);

  Future<OlmShownMeetingCode> _makeCode({required bool fresh}) async {
    final olm = ref.read(cryptoServiceProvider).olm;
    await olm.ensureAccount();
    return olm.showMeetingCode(fresh: fresh);
  }

  /// Back from the scanner or the NFC page: what was on the screen may be
  /// bound to a meeting now, so the code is asked for again (0029, rule
  /// 1). After a scan it is the reply, with the check code.
  void _refresh() {
    if (!mounted) return;
    setState(() {
      _code = _makeCode(fresh: false);
    });
  }

  /// "Kopiera koden" (debug only): a code without the secret, in the old
  /// format (0029, "Debug-bygget"). Nothing secret on the clipboard.
  Future<String> _publicCode() async {
    final olm = ref.read(cryptoServiceProvider).olm;
    final bundle = await olm.publishBundle();
    return ContactCode.encode(bundle, ref.read(ownIdentityProvider));
  }

  @override
  Widget build(BuildContext context) => NoticeQuiet(child: _page(context));

  Widget _page(BuildContext context) => FutureBuilder<OlmShownMeetingCode>(
    future: _code,
    // While a new code is made the old one is not shown.
    builder: (context, snapshot) => _build(
      context,
      snapshot.connectionState == ConnectionState.done ? snapshot.data : null,
      snapshot.hasError
          ? AppTexts.of(context).describeError(snapshot.error!)
          : null,
    ),
  );

  Widget _build(
    BuildContext context,
    OlmShownMeetingCode? shown,
    String? error,
  ) {
    final code = shown?.text;
    final reply = shown != null && shown.isReply;
    final identity = ref.watch(ownIdentityProvider);
    final t = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.myQr),
        // Copying puts your public key on the clipboard, readable by other
        // apps; only allowed in debug builds for emulator testing.
        actions: [
          if (kDebugMode && code != null)
            IconButton(
              tooltip: 'Kopiera koden som text',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                final public = await _publicCode();
                await Clipboard.setData(ClipboardData(text: public));
                if (!context.mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('Koden kopierad')));
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            decoration: BoxDecoration(
              color: context.sha.surface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              children: [
                Text(
                  t.myQrLetScan,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: context.sha.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                QrReveal(code: code, error: error),
                if (reply) ...[
                  const SizedBox(height: 16),
                  Text(
                    t.myQrReply,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: context.sha.text),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t.sharedCodeHeading,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                      color: context.sha.textSecondary,
                    ),
                  ),
                  for (final line in verificationCodeLines(
                    shown.verificationCode ?? '',
                  ))
                    Text(
                      line,
                      style: const TextStyle(
                        fontFamily: ShaFonts.mono,
                        fontSize: 20,
                        height: 28 / 20,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 2,
                      ),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      _code = _makeCode(fresh: true);
                    }),
                    child: Text(t.myQrNewCode),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  t.myQrIdentity,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  shortHash(identity.hash),
                  style: TextStyle(
                    fontFamily: ShaFonts.mono,
                    fontSize: 13,
                    letterSpacing: 0.8,
                    color: context.sha.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: context.sha.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t.myQrKeepPrivate,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 20 / 13.5,
                      color: context.sha.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // NFC at the meeting (F31, 0026), when the phone has it.
          NfcMeetButton(onReturn: _refresh),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () async {
              await ScanScreen.open(context);
              _refresh();
            },
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: Text(t.myQrScanOther),
          ),
        ],
      ),
    );
  }
}

/// The QR card on "Min QR": the code, or the progress or error while there is
/// none, with the logo in the middle. Its own widget, so that a test draws
/// exactly this and reads it with the scanner (0012 (C1),
/// test/features/qr_decoder_test.dart).
class ContactQrCode extends StatelessWidget {
  const ContactQrCode({super.key, required this.code, this.error});

  final String? code;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final code = this.code;
    final error = this.error;
    return Container(
      width: 262,
      height: 262,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.sha.qrBackground,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (code == null)
            error == null
                ? const CircularProgressIndicator()
                : Text(
                    error,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.sha.qrForeground),
                  )
          else
            QrImageView(
              data: code,
              padding: EdgeInsets.zero,
              // High error correction leaves room for the logo.
              errorCorrectionLevel: QrErrorCorrectLevel.H,
              backgroundColor: context.sha.qrBackground,
              eyeStyle: QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: context.sha.qrForeground,
              ),
              dataModuleStyle: QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: context.sha.qrForeground,
              ),
            ),
          if (code != null)
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: context.sha.qrForeground,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.verified_user_outlined,
                color: context.sha.qrBackground,
                size: 24,
              ),
            ),
        ],
      ),
    );
  }
}
