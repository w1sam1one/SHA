import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/technical_info_sheet.dart';
import '../app_info/app_version.dart';

/// Om SHA (F17): the version, the app's fingerprint (F14) and the
/// licenses, which were at the bottom of Inställningar before.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  static const String title = 'Om SHA';
  static const String reading = 'Läser versionen …';
  static const String unreadable = 'Versionen gick inte att läsa.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = switch (ref.watch(appVersionProvider)) {
      AsyncData(:final value) => value.label,
      AsyncError() => unreadable,
      _ => reading,
    };
    return Scaffold(
      appBar: AppBar(title: const Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Version'),
            subtitle: Text(version),
          ),
          const AppSignatureSection(),
          const SizedBox(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Teknisk information'),
            subtitle: const Text('Hur appen krypterar, sparar och skickar'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showTechnicalInfoSheet(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Licenser'),
            subtitle: const Text('Programvara och typsnitt som SHA bygger på'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () =>
                showLicensePage(context: context, applicationName: 'SHA'),
          ),
        ],
      ),
    );
  }
}
