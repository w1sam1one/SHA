import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
import 'chat_controller.dart';
import 'chat_screen.dart';
import 'message_store.dart';
import 'unread.dart';

/// Says inside the app that a message has come, when the chat it is in is
/// not open: "Nytt meddelande från Anna", with a button that opens the
/// chat. Never the text, and nothing outside the app: no notification, no
/// sound and no permission (the owner's choice 2026-12-09).
///
/// It is seen only while the app is open and unlocked: the transport runs
/// only then (0002), and the lock hides the app's own messenger.
class NewMessageBanner extends ConsumerWidget {
  const NewMessageBanner({
    super.key,
    required this.quiet,
    required this.onShowChats,
    required this.child,
  });

  /// True while the list of chats is in front. It marks the new messages
  /// itself.
  final bool Function() quiet;

  /// Shows the list of chats, when messages came in more than one chat.
  final VoidCallback onShowChats;

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
      messageStoreProvider,
      (before, now) => _changed(context, ref, before ?? const {}, now),
    );
    return child;
  }

  void _changed(
    BuildContext context,
    WidgetRef ref,
    Map<String, List<ChatMessage>> before,
    Map<String, List<ChatMessage>> now,
  ) {
    final contacts = ref.read(contactsProvider.notifier);
    final chats = <Contact>[];
    for (final MapEntry(key: contactId, value: list) in now.entries) {
      final known = {for (final m in before[contactId] ?? const []) m.id};
      if (!list.any((m) => isUnread(m) && !known.contains(m.id))) continue;
      // The open chat shows the message itself.
      if (ref.exists(chatProvider(contactId))) continue;
      final contact = contacts.byId(contactId);
      if (contact != null) chats.add(contact);
    }
    if (chats.isEmpty || quiet()) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final t = AppTexts.of(context);
    final one = chats.length == 1 ? chats.single : null;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          // Goes away by itself: with a button it would otherwise stay
          // until it is answered.
          persist: false,
          content: Text(
            one == null
                ? t.newMessagesFrom(chats.length)
                : t.newMessageFrom(one.name),
          ),
          action: SnackBarAction(
            label: t.newMessageShow,
            onPressed: () =>
                one == null ? onShowChats() : ChatScreen.open(context, one.id),
          ),
        ),
      );
  }
}
