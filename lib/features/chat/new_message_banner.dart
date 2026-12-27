import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/notice_quiet.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport.dart';
import 'chat_controller.dart';
import 'chat_screen.dart';
import 'message_store.dart';
import 'unread.dart';

/// Says inside the app that a message has come, when the chat it is in is
/// not in front: "Nytt meddelande från Anna", with a button that opens the
/// chat. Never the text, and nothing outside the app: no notification, no
/// sound and no permission (the owner's choice 2026-12-09). Under
/// Inställningar › Notiser i appen it can be turned off, be without the
/// name, and come with a short vibration.
///
/// - Near the top of the screen, under the bar with the back button, over
///   whatever page is open: it never covers the field a message is
///   written in, or the way back.
/// - Not while a page is shown to someone else ([NoticeQuiet]): it has a
///   contact's name.
/// - Seen only while the app is open and unlocked: the transport runs
///   only then (0002), and the notice is in the navigator, which the lock
///   hides.
/// - Not for what was saved before the app was closed: those messages
///   are marked in the list of chats, but are not new now.
class NewMessageBanner extends ConsumerStatefulWidget {
  const NewMessageBanner({
    super.key,
    required this.quiet,
    required this.onShowChats,
    required this.child,
  });

  /// How long the notice is seen.
  static const Duration shown = Duration(seconds: 4);

  /// With TalkBack and the like, where reaching the button takes longer.
  static const Duration shownAccessible = Duration(seconds: 15);

  /// True while no notice should come: the list of chats is in front and
  /// marks the new messages itself.
  final bool Function() quiet;

  /// Shows the list of chats, when messages came in more than one chat.
  final VoidCallback onShowChats;

  final Widget child;

  @override
  ConsumerState<NewMessageBanner> createState() => _NewMessageBannerState();
}

class _NewMessageBannerState extends ConsumerState<NewMessageBanner> {
  OverlayEntry? _entry;
  Timer? _timer;

  /// The chats the notice on the screen is about, in the order they came.
  final List<Contact> _chats = [];

  @override
  void initState() {
    super.initState();
    NoticeQuiet.pages.addListener(_quietNow);
  }

  @override
  void didUpdateWidget(NewMessageBanner old) {
    super.didUpdateWidget(old);
    // The tab was changed, or a page was opened or closed.
    _quietNow();
  }

  @override
  void dispose() {
    NoticeQuiet.pages.removeListener(_quietNow);
    _hide();
    super.dispose();
  }

  bool get _quiet => NoticeQuiet.active || widget.quiet();

  /// Takes the notice away if it should not be seen where the user is now.
  void _quietNow() {
    if (_entry != null && _quiet) _hide();
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    _chats.clear();
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    // Also when it has not been built yet (the app in the background, or
    // shown and hidden within one frame): `mounted` is false then, and an
    // entry left in the overlay would stay on the screen for good (the
    // second review of #159).
    entry
      ..remove()
      ..dispose();
  }

  void _changed(
    Map<String, List<ChatMessage>> before,
    Map<String, List<ChatMessage>> now,
  ) {
    // What the notice is about may have been read meanwhile: a chat that
    // was open when the notification shade was pulled down shows its
    // message when the app is back (granskningen av #179).
    if (_entry != null) {
      final had = _chats.length;
      _chats.removeWhere((c) => !(now[c.id] ?? const []).any(isUnread));
      if (_chats.isEmpty) {
        _hide();
      } else if (_chats.length != had) {
        _entry?.markNeedsBuild();
      }
    }
    // What was saved before the app was closed is not new now.
    if (!ref.read(transportProvider).restored) return;
    // Until the settings are read: as from the start.
    final settings = ref.read(transportSettingsProvider).value;
    if (!(settings?.notice ?? true)) return;
    final contacts = ref.read(contactsProvider.notifier);
    final blocked = ref.read(blockedChatsProvider);
    var changed = false;
    for (final MapEntry(key: contactId, value: list) in now.entries) {
      final known = {for (final m in before[contactId] ?? const []) m.id};
      if (!list.any((m) => isUnread(m) && !known.contains(m.id))) continue;
      // The chat in front shows the message itself. One that is open under
      // another page does not (granskningen 2026-12-27).
      final chat = chatProvider(contactId);
      if (ref.exists(chat) && ref.read(chat.notifier).inFront) continue;
      if (blocked.contains(contactId)) continue;
      final contact = contacts.byId(contactId);
      if (contact == null) continue;
      _chats
        ..removeWhere((c) => c.id == contactId)
        ..add(contact);
      changed = true;
    }
    if (!changed) return;
    if (_quiet) {
      _hide();
      return;
    }
    _show();
    if (settings?.noticeVibrate ?? false) unawaited(HapticFeedback.vibrate());
  }

  void _show() {
    final overlay = Overlay.maybeOf(context);
    if (overlay == null) return;
    final entry = _entry;
    if (entry == null) {
      overlay.insert(_entry = OverlayEntry(builder: _notice));
    } else {
      entry.markNeedsBuild();
    }
    _timer?.cancel();
    _timer = Timer(
      MediaQuery.accessibleNavigationOf(context)
          ? NewMessageBanner.shownAccessible
          : NewMessageBanner.shown,
      _hide,
    );
  }

  void _open() {
    final one = _chats.length == 1 ? _chats.single : null;
    _hide();
    if (one == null) {
      widget.onShowChats();
    } else {
      ChatScreen.open(context, one.id);
    }
  }

  Widget _notice(BuildContext context) {
    // Nothing to say: never built like this, but an empty notice must not
    // be a broken one.
    if (_chats.isEmpty) return const SizedBox.shrink();
    final t = AppTexts.of(context);
    final c = context.sha;
    // Read when the notice is made or changed, not watched: this is not
    // the widget's own build.
    final names =
        ref.read(transportSettingsProvider).value?.noticeNames ?? true;
    return Align(
      alignment: Alignment.topCenter,
      child: SafeArea(
        child: Padding(
          // Under the bar at the top, so the back button is free.
          padding: const EdgeInsets.fromLTRB(12, kToolbarHeight + 8, 12, 0),
          child: Dismissible(
            key: const ValueKey('new-message-notice'),
            direction: DismissDirection.up,
            onDismissed: (_) => _hide(),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Material(
                color: c.primaryContainer,
                elevation: 6,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _chats.length > 1
                              ? t.newMessagesFrom(_chats.length)
                              : names
                              ? t.newMessageFrom(_chats.single.name)
                              : t.newMessage,
                          style: TextStyle(
                            color: c.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _open,
                        style: TextButton.styleFrom(
                          foregroundColor: c.onPrimaryContainer,
                        ),
                        child: Text(t.newMessageShow),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      messageStoreProvider,
      (before, now) => _changed(before ?? const {}, now),
    );
    return widget.child;
  }
}
