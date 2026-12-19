import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../ui/notice_quiet.dart';
import '../../l10n/app_texts.dart';
import 'met_contact.dart';
import 'my_qr_screen.dart';
import 'qr_camera.dart';

/// Scans another person's SHA QR code and adds them as a contact.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const ScanScreen()));

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  final ValueNotifier<bool> _torch = ValueNotifier(false);
  final ValueNotifier<bool> _cameraRunning = ValueNotifier(false);

  /// True while a scanned code is being checked or shown, so further
  /// detections are ignored.
  bool _busy = false;

  /// After a rejected or cancelled code, ignore the camera briefly so the same
  /// code still in view does not immediately pop up again.
  DateTime _ignoreCameraUntil = DateTime(0);

  @override
  void dispose() {
    _torch.dispose();
    _cameraRunning.dispose();
    super.dispose();
  }

  void _onCode(String raw) {
    if (DateTime.now().isBefore(_ignoreCameraUntil)) return;
    _handleCode(raw);
  }

  Future<void> _handleCode(String raw) async {
    if (_busy || !mounted) return;
    // Read before the first wait: the screen may be gone after it.
    final t = AppTexts.of(context);
    setState(() => _busy = true);
    try {
      final met = await addMetContact(context, ref, raw, showError: _showError);
      if (met == null) return;
      final contact = met.contact;
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final screenReader = MediaQuery.accessibleNavigationOf(context);
      final navigator = Navigator.of(context)..pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            met.isNew
                ? t.scanAdded(contact.name)
                : t.scanMetAgain(contact.name),
          ),
          duration: const Duration(seconds: 8),
          // A snackbar with an action would otherwise never time out. Keep
          // that only for screen-reader users, so they can reach the action.
          persist: screenReader,
          action: SnackBarAction(
            label: t.scanShowMyQr,
            onPressed: () => navigator.push(
              MaterialPageRoute<void>(builder: (_) => const MyQrScreen()),
            ),
          ),
        ),
      );
    } finally {
      _ignoreCameraUntil = DateTime.now().add(const Duration(seconds: 3));
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _enterManually() async {
    assert(kDebugMode, 'Manual entry is a development aid only');
    final controller = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ange kod manuellt'),
        content: TextField(
          controller: controller,
          autofocus: true,
          enableIMEPersonalizedLearning: false,
          autocorrect: false,
          enableSuggestions: false,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'shaid:3:…'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Avbryt'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Lägg till'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (raw != null && raw.trim().isNotEmpty) await _handleCode(raw);
  }

  @override
  Widget build(BuildContext context) => NoticeQuiet(child: _themed(context));

  Widget _themed(BuildContext context) {
    // Always the dark theme: the text lies on the camera's image and a
    // dark veil, whatever the app's theme (review of #91).
    return Theme(
      data: buildCameraTheme(),
      child: Builder(builder: _page),
    );
  }

  Widget _page(BuildContext context) {
    final t = AppTexts.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          QrCamera(onCode: _onCode, torch: _torch, running: _cameraRunning),
          const _ScanFrame(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: t.close,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                      Expanded(
                        child: Text(
                          t.scanTitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ValueListenableBuilder(
                        valueListenable: _cameraRunning,
                        builder: (context, running, _) =>
                            ValueListenableBuilder(
                              valueListenable: _torch,
                              builder: (context, torchOn, _) =>
                                  IconButton.filledTonal(
                                    tooltip: t.torch,
                                    onPressed: running
                                        ? () => _torch.value = !torchOn
                                        : null,
                                    icon: Icon(
                                      torchOn
                                          ? Icons.flashlight_off_rounded
                                          : Icons.flashlight_on_rounded,
                                    ),
                                  ),
                            ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
                  decoration: BoxDecoration(
                    color: context.sha.navBar,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _busy ? t.scanChecking : t.scanAim,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.5,
                          color: context.sha.textSecondary,
                        ),
                      ),
                      // Only in debug builds (emulators without a camera):
                      // SHA contacts are added in person, by scanning.
                      if (kDebugMode) ...[
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: _busy ? null : _enterManually,
                          icon: const Icon(Icons.keyboard_rounded),
                          label: const Text('Ange kod manuellt (debug)'),
                        ),
                      ],
                    ],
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

class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Center(
        child: Container(
          width: 240,
          height: 240,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: context.sha.primary, width: 4),
            boxShadow: [
              BoxShadow(color: context.sha.scrim, spreadRadius: 1000),
            ],
          ),
        ),
      ),
    );
  }
}
