import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_texts.dart';
import '../../ui/technical_info_sheet.dart';
import '../app_info/app_version.dart';

/// Om SHA (F17): the version, the app's fingerprint (F14) and the
/// licenses, which were at the bottom of Inställningar before.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppTexts.of(context);
    final version = switch (ref.watch(appVersionProvider)) {
      AsyncData(:final value) => value.label,
      AsyncError() => t.versionUnreadable,
      _ => t.versionReading,
    };
    return Scaffold(
      appBar: AppBar(title: Text(t.aboutTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.versionHeading),
            subtitle: Text(version),
          ),
          const AppSignatureSection(),
          const SizedBox(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.technicalInfo),
            subtitle: Text(t.technicalInfoHint),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showTechnicalInfoSheet(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.licenses),
            subtitle: Text(t.licensesHint),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () =>
                showLicensePage(context: context, applicationName: 'SHA'),
          ),
        ],
      ),
    );
  }
}
