import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/avatar.dart';
import '../contacts/contacts_store.dart';
import 'chat_screen.dart';
import 'message_store.dart';
import 'unread.dart';

/// Conversations that have at least one message. Shows only the name, the
/// number of messages (or of new ones) and the time, never the text. A
/// chat with new messages has a dot.
class ChatsScreen extends ConsumerWidget {
  const ChatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(contactsProvider);
    final messages = ref.watch(messageStoreProvider);
    final unread = ref.watch(unreadProvider);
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
                  _ChatTile(
                    contact: t.contact,
                    messages: t.messages,
                    unread: unread[t.contact.id] ?? 0,
                  ),
              ],
            ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.contact,
    required this.messages,
    required this.unread,
  });

  final Contact contact;
  final List<ChatMessage> messages;
  final int unread;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final fresh = unread > 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      minTileHeight: 64,
      leading: ContactAvatar(name: contact.name, hash: contact.identity.hash),
      title: Text(
        contact.name,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: fresh
          ? Text(
              texts.unreadCount(unread),
              style: TextStyle(
                color: context.sha.primary,
                fontWeight: FontWeight.w600,
              ),
            )
          : Text(texts.messageCount(messages.length)),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            texts.timeOrDay(messages.last.sentAt, DateTime.now()),
            style: TextStyle(fontSize: 12, color: context.sha.textMuted),
          ),
          if (fresh) ...[
            const SizedBox(height: 6),
            // The words say it too, for TalkBack and without colours.
            ExcludeSemantics(
              child: Container(
                key: const ValueKey('unread-dot'),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: context.sha.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ],
      ),
      onTap: () => ChatScreen.open(context, contact.id),
    );
  }
}
