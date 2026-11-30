import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'about_page.dart';
import 'appearance_settings_page.dart';
import 'chats_settings_page.dart';
import 'history_settings_page.dart';
import 'privacy_settings_page.dart';
import 'server_settings_page.dart';

/// Inställningar (F17): one page per area. On purpose there are no read
/// receipts, no "skriver…", no "senast online" and no link previews: each
/// would tell the contact or the server more than the message itself.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(transportSettingsProvider).value;
    final server = settings?.server;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inställningar', style: TextStyle(fontSize: 26)),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _Entry(
            icon: Icons.dns_outlined,
            title: ServerSettingsPage.title,
            subtitle: server == null
                ? 'Ingen server är inställd'
                : '${server.host} · ${describeInterval(settings!.fetchEvery).toLowerCase()}',
            page: const ServerSettingsPage(),
          ),
          _Entry(
            icon: Icons.palette_outlined,
            title: AppearanceSettingsPage.title,
            subtitle: settings == null
                ? 'Tema och textstorlek'
                : '${settings.theme.label} · text ${settings.textSize.label.toLowerCase()}',
            page: const AppearanceSettingsPage(),
          ),
          const _Entry(
            icon: Icons.shield_outlined,
            title: PrivacySettingsPage.title,
            subtitle: 'Tangentbordet och app-låset',
            page: PrivacySettingsPage(),
          ),
          _Entry(
            icon: Icons.history_rounded,
            title: HistorySettingsPage.title,
            subtitle: settings?.history.label ?? '',
            page: const HistorySettingsPage(),
          ),
          const _Entry(
            icon: Icons.chat_bubble_outline_rounded,
            title: ChatsSettingsPage.title,
            subtitle: 'Radera chattar och kontakter, blockera',
            page: ChatsSettingsPage(),
          ),
          const _Entry(
            icon: Icons.info_outline_rounded,
            title: AboutPage.title,
            subtitle: 'Version, fingeravtryck och licenser',
            page: AboutPage(),
          ),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.page,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget page;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
    leading: Icon(icon, color: context.sha.primary),
    title: Text(title),
    subtitle: subtitle.isEmpty ? null : Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: () =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => page)),
  );
}
