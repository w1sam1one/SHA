import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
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

  static const String blockText =
      'En blockerad kontakt får du inga meddelanden från, och appen skickar '
      'inga till den. Kontakten finns kvar.';

  static String blockTitle(String name) => 'Blockera $name?';

  static String blockConfirm(String name) =>
      'Appen hämtar inga meddelanden från $name medan kontakten är '
      'blockerad. Det $name skickar under tiden ligger kvar på servern i högst '
      '48 timmar. När du har avblockerat visas vid nästa hämtning det som '
      'fortfarande ligger kvar, och det som är äldre har försvunnit. Det du '
      'har skrivit men inte skickat än skickas först när du avblockerar. SHA '
      'säger inget till $name, men servern kan se att appen inte hämtar det '
      '$name skickar.';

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
            style: TextButton.styleFrom(foregroundColor: context.sha.danger),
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
      if (mounted) {
        setState(() => _error = AppTexts.of(context).describeError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setBlocked(Contact contact, bool blocked) async {
    if (blocked) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(ChatsSettingsPage.blockTitle(contact.name)),
          content: Text(ChatsSettingsPage.blockConfirm(contact.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Avbryt'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Blockera'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    // Read after the dialog, so that nothing saved meanwhile is undone
    // (review of #98).
    final settings = ref.read(transportSettingsProvider).value;
    if (settings == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(transportSettingsProvider.notifier)
          .save(settings.withBlocked(contact.id, blocked));
    } catch (e) {
      if (mounted) {
        setState(() => _error = AppTexts.of(context).describeError(e));
      }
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
              child: Text(_error!, style: TextStyle(color: context.sha.danger)),
            ),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.sha.danger,
              side: BorderSide(color: context.sha.danger),
            ),
            onPressed: _busy ? null : _deleteAll,
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Radera alla chattar'),
          ),
        ),
        const SettingsHeading('Blockera'),
        const SettingsText(ChatsSettingsPage.blockText),
        for (final c in ref.watch(contactsProvider))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(c.name, semanticsLabel: 'Blockera ${c.name}'),
            value:
                ref.watch(transportSettingsProvider).value?.isBlocked(c.id) ??
                false,
            onChanged: _busy ? null : (on) => _setBlocked(c, on),
          ),
      ],
    ),
  );
}
