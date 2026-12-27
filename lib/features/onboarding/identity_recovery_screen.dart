import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../core/providers.dart';
import '../background/background_service.dart';
import '../chat/chat_controller.dart';
import '../chat/chat_text_draft.dart';
import '../chat/message_store.dart';
import '../chat/messaging_service.dart';
import '../transport/transport.dart';
import '../contacts/contacts_store.dart';
import '../profile/contact_profiles.dart';
import 'identity_controller.dart';

/// Shown when the identity cannot be opened because the key protecting it is
/// gone or unreadable. Retrying cannot fix that, so the user may also delete
/// everything and start over with a new identity.
class IdentityRecoveryScreen extends ConsumerStatefulWidget {
  const IdentityRecoveryScreen({super.key});

  @override
  ConsumerState<IdentityRecoveryScreen> createState() =>
      _IdentityRecoveryScreenState();
}

class _IdentityRecoveryScreenState
    extends ConsumerState<IdentityRecoveryScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _startOver() async {
    final confirmed = await _confirm(context);
    if (confirmed != true || !mounted) return;
    // Captured now: once the providers below are invalidated this screen is
    // either replaced (onboarding) or rebuilt as a new screen for a new
    // error, so its state must not be touched afterwards.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The check in the background goes with the identity (F37, 0030):
      // its list of mailboxes outside the vault is the old identity's.
      // Whatever goes wrong there, the reset goes on.
      try {
        await container.read(backgroundServiceProvider).disable();
      } catch (_) {}
      await container.read(cryptoServiceProvider).resetIdentity();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = AppTexts.of(context).describeError(e);
        });
      }
      return;
    }
    container
      ..invalidate(chatProvider)
      ..invalidate(chatTextDraftProvider)
      ..invalidate(transportProvider)
      ..invalidate(transportSettingsProvider)
      ..invalidate(serverStatusProvider)
      ..invalidate(messagingServiceProvider)
      ..invalidate(messageStoreProvider)
      ..invalidate(contactsProvider)
      ..invalidate(contactProfilesProvider)
      ..invalidate(keyProtectionProvider)
      ..invalidate(identityProvider);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.gpp_bad_outlined, size: 48),
              const SizedBox(height: 16),
              Text(
                t.recoveryTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t.recoveryText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: context.sha.textSecondary,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, textAlign: TextAlign.center),
              ],
              const SizedBox(height: 32),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => ref.invalidate(identityProvider),
                child: Text(t.tryAgain),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.sha.danger,
                  side: BorderSide(color: context.sha.danger),
                ),
                onPressed: _busy ? null : _startOver,
                child: _busy
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: t.recoveryWorking,
                        ),
                      )
                    : Text(t.recoveryStartOver),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks the user to confirm the irreversible reset. Returns true only after
/// the checkbox is ticked and "Radera och skapa ny" is pressed.
Future<bool?> _confirm(BuildContext context) {
  var understood = false;
  final t = AppTexts.of(context);
  return showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        scrollable: true,
        title: Text(t.recoveryConfirmTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.recoveryConfirmText),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: understood,
              onChanged: (value) => setState(() => understood = value ?? false),
              title: Text(t.recoveryUnderstood),
            ),
          ],
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: context.sha.danger,
              foregroundColor: context.sha.dangerContainer,
            ),
            onPressed: understood ? () => Navigator.pop(context, true) : null,
            child: Text(t.recoveryConfirm),
          ),
        ],
      ),
    ),
  );
}
