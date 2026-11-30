import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/avatar.dart';
import '../../ui/time_format.dart';
import '../contacts/contacts_store.dart';
import 'chat_screen.dart';
import 'message_store.dart';

/// Conversations that have at least one message. Shows only the name, the
/// number of messages and the time, never the text.
class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(contactsProvider);
    final messages = ref.watch(messageStoreProvider);
    final threads = [
      for (final c in contacts)
        if (messages[c.id]?.isNotEmpty ?? false)
          (contact: c, messages: messages[c.id]!),
    ]..sort((a, b) => b.messages.last.sentAt.compareTo(a.messages.last.sentAt));

    final texts = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(texts.chatsTitle, style: const TextStyle(fontSize: 26)),
      ),
      body: threads.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Text(
                  texts.chatsEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.sha.textSecondary),
                ),
              ),
            )
          : ListView(
              children: [
                for (final t in threads)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                    minTileHeight: 64,
                    leading: ContactAvatar(
                      name: t.contact.name,
                      hash: t.contact.identity.hash,
                    ),
                    title: Text(
                      t.contact.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(texts.messageCount(t.messages.length)),
                    trailing: Text(
                      formatWhen(t.messages.last.sentAt, DateTime.now()),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.sha.textMuted,
                      ),
                    ),
                    onTap: () => ChatScreen.open(context, t.contact.id),
                  ),
              ],
            ),
    );
  }
}
