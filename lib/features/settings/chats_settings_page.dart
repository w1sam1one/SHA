import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
import '../push/push_platform.dart';
import '../transport/transport.dart';
import 'settings_page.dart';

/// The chats (F17): "Radera alla chattar", blocking, and removing a
/// contact.
class ChatsSettingsPage extends ConsumerStatefulWidget {
  const ChatsSettingsPage({super.key});

  @override
  ConsumerState<ChatsSettingsPage> createState() => _ChatsSettingsPageState();
}

class _ChatsSettingsPageState extends ConsumerState<ChatsSettingsPage> {
  bool _busy = false;
  String? _error;

  Future<void> _deleteAll() async {
    final t = AppTexts.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.deleteAllConfirmTitle),
        content: Text(t.deleteAllConfirmText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.sha.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.delete),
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
      // The notice "Nytt meddelande" goes too (F35, 0024).
      unawaited(
        ref.read(pushPlatformProvider).clearNotice().catchError((_) {}),
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t.deleteAllDone)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = t.describeError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteContact(Contact contact) async {
    final t = AppTexts.of(context);
    final name = contact.name;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.deleteContactTitle(name)),
        content: Text(t.deleteContactConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.sha.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.delete),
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
      await ref.read(transportProvider).deleteContact(contact);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t.deleteContactDone(name))));
      }
    } catch (e) {
      // Here, not in the text at the top of the page, which may be
      // scrolled away.
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t.describeError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setBlocked(Contact contact, bool blocked) async {
    final t = AppTexts.of(context);
    if (blocked) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.blockTitle(contact.name)),
          content: Text(t.blockConfirm(contact.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t.block),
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
        setState(() => _error = t.describeError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.chatsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          SettingsHeading(t.deleteAllChats, first: true),
          SettingsText(t.deleteAllText),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: TextStyle(color: context.sha.danger),
                ),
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
              label: Text(t.deleteAllChats),
            ),
          ),
          SettingsHeading(t.block),
          SettingsText(t.blockText),
          for (final c in ref.watch(contactsProvider))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c.name, semanticsLabel: t.blockContact(c.name)),
              value:
                  ref.watch(transportSettingsProvider).value?.isBlocked(c.id) ??
                  false,
              onChanged: _busy ? null : (on) => _setBlocked(c, on),
            ),
          SettingsHeading(t.deleteContactHeading),
          SettingsText(t.deleteContactText),
          for (final c in ref.watch(contactsProvider))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c.name),
              trailing: IconButton(
                tooltip: t.deleteContact(c.name),
                color: context.sha.danger,
                onPressed: _busy ? null : () => _deleteContact(c),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ),
        ],
      ),
    );
  }
}
