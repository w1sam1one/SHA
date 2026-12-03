import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../lock/app_lock.dart';
import 'my_qr_screen.dart';

/// The QR code on "Min QR", hidden until the owner of the phone shows it
/// (the owner's decision 2026-12-03):
///
/// - Hidden until the phone's lock is given ([AppLock.confirm]: fingerprint,
///   face, or the phone's PIN if there is none).
/// - Then shown only while "Håll in för att visa" is held down, and hidden
///   at once when it is let go.
/// - Hidden when the app leaves the front, and locked again when it goes to
///   the background (not for the prompt's own trip there).
/// - With TalkBack, a double tap shows it for [talkBackTime].
///
/// While the code is hidden, no [ContactQrCode] is built, so nothing of it
/// is drawn or in the semantics tree. The code may still be made when the
/// screen opens (0004 §1), only not shown.
class QrReveal extends ConsumerStatefulWidget {
  const QrReveal({super.key, required this.code, this.error});

  /// The code, or null while it is made or if it could not be.
  final String? code;
  final String? error;

  static const talkBackTime = Duration(seconds: 10);

  @override
  ConsumerState<QrReveal> createState() => _QrRevealState();
}

class _QrRevealState extends ConsumerState<QrReveal>
    with WidgetsBindingObserver {
  bool _unlocked = false;

  /// The phone's prompt is shown.
  bool _asking = false;

  /// Fingers on "Håll in för att visa".
  final Set<int> _pointers = {};

  /// Runs while a double tap with TalkBack shows the code.
  Timer? _timer;

  bool get _shown => _unlocked && (_pointers.isNotEmpty || _timer != null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  /// The app's last state, to tell the way down to the background from the
  /// way back up (paused, hidden, inactive, resumed).
  AppLifecycleState? _last = WidgetsBinding.instance.lifecycleState;

  static int _depth(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed => 0,
    AppLifecycleState.inactive => 1,
    AppLifecycleState.hidden => 2,
    AppLifecycleState.paused => 3,
    AppLifecycleState.detached => 4,
  };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final last = _last;
    _last = state;
    if (state == AppLifecycleState.resumed) return;
    // Not in front (the recent apps, the notification shade, a prompt):
    // hidden. On the way down to the background it is also locked again,
    // unless it is the prompt's own trip there (the PIN screen on Android
    // 9–10); then its answer decides. On the way back up it is not, so an
    // answer that came while away still counts.
    final down = last == null || _depth(state) > _depth(last);
    _hide(lock: down && _depth(state) >= 2 && !_asking);
  }

  void _hide({required bool lock}) {
    _timer?.cancel();
    setState(() {
      _timer = null;
      _pointers.clear();
      if (lock) _unlocked = false;
    });
  }

  Future<void> _unlock() async {
    if (_asking) return;
    final t = AppTexts.of(context);
    setState(() => _asking = true);
    final result = await ref
        .read(appLockProvider.notifier)
        .confirm(title: t.myQrPromptTitle, text: t.lockPromptText);
    if (!mounted) return;
    setState(() {
      _asking = false;
      // A phone without a screen lock has nothing to ask with, as for the
      // app lock; the home screen already warns about it.
      _unlocked = result != UnlockResult.cancelled;
    });
  }

  void _down(PointerDownEvent event) {
    if (!_unlocked) return;
    setState(() => _pointers.add(event.pointer));
  }

  void _up(PointerEvent event) {
    if (!_pointers.contains(event.pointer)) return;
    setState(() => _pointers.remove(event.pointer));
  }

  void _showForAWhile() {
    if (!_unlocked) return;
    _timer?.cancel();
    setState(() {
      _timer = Timer(QrReveal.talkBackTime, () {
        if (mounted) setState(() => _timer = null);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    final code = widget.code;
    return Column(
      children: [
        if (code == null || _shown)
          Semantics(
            label: t.myQrSemantics,
            child: ContactQrCode(code: code, error: widget.error),
          )
        else
          _HiddenCode(text: t.myQrHidden),
        const SizedBox(height: 16),
        if (!_unlocked)
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _asking ? null : _unlock,
            icon: const Icon(Icons.fingerprint_rounded),
            label: Text(t.myQrUnlockToShow),
          )
        else
          // TalkBack sends no touches, only the button's tap: it shows the
          // code for a while instead.
          Semantics(
            button: true,
            label: t.myQrHoldToShow,
            onTapHint: t.myQrShowForAWhile,
            onTap: _showForAWhile,
            excludeSemantics: true,
            child: Listener(
              onPointerDown: _down,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                // The touches are read above; the button only looks pressed.
                onPressed: () {},
                icon: Icon(
                  _shown
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                label: Text(t.myQrHoldToShow),
              ),
            ),
          ),
      ],
    );
  }
}

/// The place of the code while it is hidden: the same size, so nothing
/// moves when it is shown.
class _HiddenCode extends StatelessWidget {
  const _HiddenCode({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    width: 262,
    height: 262,
    decoration: BoxDecoration(
      color: context.sha.background,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 40,
          color: context.sha.textSecondary,
        ),
        const SizedBox(height: 12),
        Text(text, style: TextStyle(color: context.sha.textSecondary)),
      ],
    ),
  );
}
