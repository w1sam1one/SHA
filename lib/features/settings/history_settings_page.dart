import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// How long the history is kept (F3, 0010 (B)), with "För alltid" last
/// (the owner's decision 2026-11-30).
class HistorySettingsPage extends StatelessWidget {
  const HistorySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.historyTitle,
      body: (context, current, save, busy) => [
        SettingsText(t.historyIntro),
        SettingsChoice<HistoryLength>(
          values: HistoryLength.values,
          label: t.historyLength,
          subtitle: (h) => h == HistoryLength.forever ? t.historyForever : null,
          chosen: current.history,
          onChosen: busy ? null : (h) => save((s) => s.copyWith(history: h)),
        ),
      ],
    );
  }
}
