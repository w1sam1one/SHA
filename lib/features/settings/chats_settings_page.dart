import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/errors.dart';
import '../transport/transport.dart';
import 'settings_page.dart';

/// The chats (F17): "Radera alla chattar". Blocking and removing a contact
/// come in their own PR.
class ChatsSettingsPage extends ConsumerStatefulWidget {
  const ChatsSettingsPage({super.key});

  static const String title = 'Chattar';

  static const String deleteAllText =
      'Tar bort alla meddelanden i alla chattar ur appen. Kontakterna finns '
      'kvar.';

  static const String confirmTitle = 'Radera alla chattar?';

  static const String confirmText =
      'Alla meddelanden i alla chattar tas bort ur appen, också de du inte '
      'har läst. Kontakterna finns kvar. Det går inte att ångra.\n\n'
      'Meddelanden som inte har skickats än ligger kvar. De skickas som '
      'vanligt och sparas sedan som du har valt under Historik.';

  static const String done = 'Alla chattar är raderade.';

  @override
  ConsumerState<ChatsSettingsPage> createState() => _ChatsSettingsPageState();
}

class _ChatsSettingsPageState extends ConsumerState<ChatsSettingsPage> {
  bool _busy = false;
  String? _error;

  Future<void> _deleteAll() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(ChatsSettingsPage.confirmTitle),
        content: const Text(ChatsSettingsPage.confirmText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Avbryt'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: ShaColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Radera'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(transportProvider).deleteAllChats();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(ChatsSettingsPage.done)));
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(ChatsSettingsPage.title)),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const SettingsHeading('Radera alla chattar', first: true),
        const SettingsText(ChatsSettingsPage.deleteAllText),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: const TextStyle(color: ShaColors.danger),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: ShaColors.danger,
              side: const BorderSide(color: ShaColors.danger),
            ),
            onPressed: _busy ? null : _deleteAll,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Radera alla chattar'),
          ),
        ),
      ],
    ),
  );
}
