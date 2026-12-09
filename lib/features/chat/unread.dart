import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'message_store.dart';

/// An incoming message that its chat has not shown yet. It stops being
/// unread when the chat with it is open (`ChatController`).
bool isUnread(ChatMessage m) => !m.outgoing && !m.shown;

/// The number of unread messages per contact ID. Contacts with none are
/// left out.
final unreadProvider = Provider<Map<String, int>>((ref) {
  final all = ref.watch(messageStoreProvider);
  return {
    for (final MapEntry(key: contactId, value: list) in all.entries)
      if (list.where(isUnread).length case final count when count > 0)
        contactId: count,
  };
});
