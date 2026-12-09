import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transport/transport.dart';
import 'message_store.dart';

/// An incoming message that its chat has not shown yet. It stops being
/// unread when the chat with it is open (`ChatController`).
bool isUnread(ChatMessage m) => !m.outgoing && !m.shown;

/// The contacts that are blocked (F17). Empty until the settings are read.
final blockedChatsProvider = Provider<Set<String>>(
  (ref) => ref.watch(
    transportSettingsProvider.select(
      (s) => s.value?.blockedChats ?? const <String>{},
    ),
  ),
);

/// The number of unread messages per contact ID. Contacts with none are
/// left out, and so are blocked ones: nothing is fetched from them, and
/// what came before the block is not said to be new.
final unreadProvider = Provider<Map<String, int>>((ref) {
  final all = ref.watch(messageStoreProvider);
  final blocked = ref.watch(blockedChatsProvider);
  return {
    for (final MapEntry(key: contactId, value: list) in all.entries)
      if (!blocked.contains(contactId))
        if (list.where(isUnread).length case final count when count > 0)
          contactId: count,
  };
});
