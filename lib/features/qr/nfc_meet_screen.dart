import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../l10n/app_texts.dart';
import '../lock/app_lock.dart';
import '../onboarding/identity_controller.dart';
import 'contact_code.dart';
import 'met_contact.dart';
import 'nfc_meeting.dart';

/// Whether this phone can do NFC at the meeting. Anything that fails, for
/// example in a test without the Android side, counts as no NFC: then the
/// page shows only QR, as before.
final nfcStateProvider = FutureProvider.autoDispose<NfcState>((ref) async {
  try {
    return await ref.read(nfcPlatformProvider).state();
  } catch (_) {
    return NfcState.unsupported;
  }
});

/// Makes a new code for one attempt: a new one-time key, saved before it is
/// sent, as for a new QR display (0004 §1 and §8). A provider, so that a
/// test can give codes without the native library.
final nfcCodeMakerProvider = Provider<Future<String> Function()>(
  (ref) => () async {
    final olm = ref.read(cryptoServiceProvider).olm;
    await olm.ensureAccount();
    final bundle = await olm.publishBundle();
    return ContactCode.encode(bundle, ref.read(ownIdentityProvider));
  },
);

/// "Håll ihop telefonerna" on "Min QR" (F31, 0026), with the owner's text
/// under it. Nothing when the phone has no NFC.
class NfcMeetButton extends ConsumerWidget {
  const NfcMeetButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(nfcStateProvider).value;
    if (state == null || state == NfcState.unsupported) {
      return const SizedBox.shrink();
    }
    final t = AppTexts.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => NfcMeetScreen.open(context, ref),
            icon: const Icon(Icons.nfc_rounded),
            label: Text(t.nfcHoldTogether),
          ),
          const SizedBox(height: 8),
          Text(
            t.nfcOnlyFaceToFace,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              color: context.sha.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// NFC at the meeting (F31, 0026). OGRANSKAT (0026).
///
/// NFC is on only while this page is open, after the phone's lock was given
/// ([open]). It is off after an exchange, after 60 seconds, or when the app
/// leaves the front, and the page then closes. The other phone's code is
/// read and checked like a scanned one, with the same sheet and the same
/// check code ([addMetContact]).
class NfcMeetScreen extends ConsumerStatefulWidget {
  const NfcMeetScreen({super.key});

  /// Asks for the phone's lock, the same as for the QR code, and opens the
  /// page only if it was given. NFC turned off in the phone: says so, with
  /// a way to the settings.
  static Future<void> open(BuildContext context, WidgetRef ref) async {
    final t = AppTexts.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final platform = ref.read(nfcPlatformProvider);
    final NfcState state;
    try {
      state = await platform.state();
    } catch (_) {
      return;
    }
    if (state == NfcState.off) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(t.nfcOff),
            action: SnackBarAction(
              label: t.nfcSettings,
              onPressed: () => unawaited(platform.openSettings()),
            ),
          ),
        );
      return;
    }
    if (state != NfcState.on || !context.mounted) return;
    final result = await ref
        .read(appLockProvider.notifier)
        .confirm(title: t.nfcPromptTitle, text: t.lockPromptText);
    // A phone without a screen lock has nothing to ask with, as for the QR
    // code; the home screen already warns about it.
    if (result == UnlockResult.cancelled || !context.mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const NfcMeetScreen()));
  }

  @override
  ConsumerState<NfcMeetScreen> createState() => _NfcMeetScreenState();
}

class _NfcMeetScreenState extends ConsumerState<NfcMeetScreen> {
  late final NfcMeeting _meeting;
  Timer? _tick;
  int _left = nfcTimeout.inSeconds;
  bool _broken = false;

  @override
  void initState() {
    super.initState();
    _meeting = NfcMeeting(
      platform: ref.read(nfcPlatformProvider),
      newCode: ref.read(nfcCodeMakerProvider),
      onBroken: () {
        if (mounted) setState(() => _broken = true);
      },
    );
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _left > 0) setState(() => _left--);
    });
    // After the first frame: the texts and the messenger are read then.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run());
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    unawaited(_meeting.cancel());
    super.dispose();
  }

  Future<void> _run() async {
    final t = AppTexts.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final NfcOutcome outcome;
    try {
      outcome = await _meeting.run();
    } catch (e) {
      if (!mounted) return;
      _say(messenger, t.describeError(e));
      Navigator.of(context).pop();
      return;
    }
    _tick?.cancel();
    if (!mounted) return;
    switch (outcome) {
      case NfcExchanged(:final code):
        unawaited(
          SemanticsService.sendAnnouncement(
            View.of(context),
            t.nfcDone,
            Directionality.of(context),
          ),
        );
        final contact = await addMetContact(
          context,
          ref,
          code,
          showError: (message) => _say(messenger, message),
        );
        if (!mounted) return;
        Navigator.of(context).pop();
        if (contact != null) _say(messenger, t.scanAdded(contact.name));
      case NfcStopped(reason: NfcStop.timeout || NfcStop.failed):
        _say(messenger, t.nfcNotFound);
        Navigator.of(context).pop();
      case NfcStopped(reason: NfcStop.background):
        Navigator.of(context).pop();
    }
  }

  static void _say(ScaffoldMessengerState messenger, String message) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.nfcHoldTogether)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        children: [
          Icon(Icons.nfc_rounded, size: 96, color: context.sha.primary),
          const SizedBox(height: 24),
          Text(
            _broken ? t.nfcBroken : t.nfcBackToBack,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          Text(
            t.nfcOnlyFaceToFace,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: context.sha.textSecondary),
          ),
          const SizedBox(height: 24),
          Text(
            t.nfcSecondsLeft(_left),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: ShaFonts.mono,
              color: context.sha.textSecondary,
            ),
          ),
          const SizedBox(height: 32),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.cancel),
          ),
        ],
      ),
    );
  }
}
