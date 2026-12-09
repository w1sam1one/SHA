import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../core/providers.dart';

import '../chat/chats_screen.dart';
import '../chat/new_message_banner.dart';
import '../chat/unread.dart';
import '../contacts/contacts_store.dart';
import '../contacts/contacts_screen.dart';
import '../qr/my_qr_screen.dart';
import '../settings/settings_screen.dart';
import '../transport/transport_lifecycle.dart';

/// Bottom navigation: Chattar · Kontakter · Min QR · Inställningar. The
/// transport runs only while this is in front ([TransportLifecycle]).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 1;

  /// The tab with the list of chats.
  static const _chats = 0;

  /// The tab "Min QR".
  static const _myQr = 2;

  /// Counts the times "Min QR" was chosen: each time is a new screen, and so
  /// a new one-time key (0004 §1). The tab is not kept alive in the stack.
  int _qrShown = 0;

  @override
  Widget build(BuildContext context) {
    final protection = ref.watch(keyProtectionProvider).value;
    final t = AppTexts.of(context);
    final warning = protection == null
        ? null
        : !protection.deviceSecure
        ? t.homeNoScreenLock
        : !protection.isHardwareBacked
        ? t.homeNoSecureHardware
        : null;
    // False while a chat or another page is open on top of the tabs.
    final front = ModalRoute.of(context)?.isCurrent ?? true;
    return TransportLifecycle(
      child: NewMessageBanner(
        // The list of chats in front marks the new messages itself, and
        // "Min QR" is shown to someone else: no name of a contact there.
        quiet: () => front && (_index == _chats || _index == _myQr),
        onShowChats: () {
          Navigator.of(context).popUntil((route) => route.isFirst);
          setState(() => _index = _chats);
        },
        child: _scaffold(t, warning),
      ),
    );
  }

  Widget _scaffold(AppTexts t, String? warning) {
    // New messages in the chats that the list shows, for the tab's badge.
    final ids = {for (final c in ref.watch(contactsProvider)) c.id};
    final unread = ref
        .watch(unreadProvider)
        .entries
        .where((e) => ids.contains(e.key))
        .fold(0, (sum, e) => sum + e.value);
    return Scaffold(
      body: Column(
        children: [
          if (warning != null)
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                color: context.sha.warningContainer,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: context.sha.warning,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        warning,
                        style: TextStyle(
                          color: context.sha.warning,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: warning != null,
              child: IndexedStack(
                index: _index,
                children: [
                  const ChatsScreen(),
                  const ContactsScreen(),
                  if (_index == _myQr)
                    MyQrScreen(key: ValueKey(_qrShown))
                  else
                    const SizedBox.shrink(),
                  const SettingsScreen(),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() {
          if (i == _myQr && _index != _myQr) _qrShown++;
          _index = i;
        }),
        destinations: [
          NavigationDestination(
            icon: Badge(
              // Read out as "3 nya meddelanden", not only a number.
              label: Text('$unread', semanticsLabel: t.unreadCount(unread)),
              isLabelVisible: unread > 0,
              child: const Icon(Icons.chat_bubble_outline_rounded),
            ),
            label: t.chatsTitle,
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_alt_outlined),
            label: t.contactsTitle,
          ),
          NavigationDestination(
            icon: const Icon(Icons.qr_code_2_rounded),
            label: t.myQr,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: t.settingsTitle,
          ),
        ],
      ),
    );
  }
}
