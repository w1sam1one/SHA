import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../transport/transport.dart';
import 'about_page.dart';
import 'about_you_page.dart';
import 'appearance_settings_page.dart';
import 'background_settings_page.dart';
import 'chats_settings_page.dart';
import 'history_settings_page.dart';
import 'notice_settings_page.dart';
import 'privacy_settings_page.dart';
import 'server_settings_page.dart';

/// Inställningar (F17): one page per area. On purpose there is no
/// "skriver…", no "senast online" and no link previews: each would tell the
/// contact or the server more than the message itself. Read receipts are
/// off from the start (0031).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(transportSettingsProvider).value;
    final server = settings?.server;
    final t = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.settingsTitle, style: const TextStyle(fontSize: 26)),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _Entry(
            icon: Icons.person_outline_rounded,
            title: t.aboutYouTitle,
            subtitle: switch (settings?.profileName) {
              null => '',
              '' => t.settingsNoOwnName,
              final name => name,
            },
            page: const AboutYouPage(),
          ),
          _Entry(
            icon: Icons.dns_outlined,
            title: t.serverTitle,
            subtitle: server == null
                ? t.settingsNoServer
                : t.settingsServerSummary(server.host, settings!.fetchEvery),
            page: const ServerSettingsPage(),
          ),
          _Entry(
            icon: Icons.palette_outlined,
            title: t.appearanceTitle,
            subtitle: settings == null
                ? t.settingsAppearanceHint
                : t.settingsAppearanceSummary(
                    settings.theme,
                    settings.textSize,
                  ),
            page: const AppearanceSettingsPage(),
          ),
          _Entry(
            icon: Icons.shield_outlined,
            title: t.privacyTitle,
            subtitle: t.settingsPrivacyHint,
            page: const PrivacySettingsPage(),
          ),
          _Entry(
            icon: Icons.notifications_none_rounded,
            title: t.noticeTitle,
            subtitle: t.settingsNoticeHint,
            page: const NoticeSettingsPage(),
          ),
          _Entry(
            icon: Icons.sync_rounded,
            title: t.backgroundTitle,
            subtitle: t.backgroundHint,
            page: const BackgroundSettingsPage(),
          ),
          _Entry(
            icon: Icons.history_rounded,
            title: t.historyTitle,
            subtitle: settings == null ? '' : t.historyLength(settings.history),
            page: const HistorySettingsPage(),
          ),
          _Entry(
            icon: Icons.chat_bubble_outline_rounded,
            title: t.chatsTitle,
            subtitle: t.settingsChatsHint,
            page: const ChatsSettingsPage(),
          ),
          _Entry(
            icon: Icons.info_outline_rounded,
            title: t.aboutTitle,
            subtitle: t.settingsAboutHint,
            page: const AboutPage(),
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
