import 'package:flutter/material.dart';

import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// How long the history is kept (F3, 0010 (B)), with "För alltid" last
/// (the owner's decision 2026-11-30).
class HistorySettingsPage extends StatelessWidget {
  const HistorySettingsPage({super.key});

  static const String title = 'Historik';

  static const String intro =
      'Hur länge appen sparar meddelanden som har skickats eller visats. '
      'De sparas krypterade på telefonen och tas bort ur appen när tiden '
      'har gått, om du inte väljer För alltid.';

  /// The owner's text for "För alltid" (2026-11-30).
  static const String forever =
      'Meddelandena sparas krypterade på telefonen tills du raderar dem '
      'själv, under Chattar.';

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: title,
    body: (context, current, save, busy) => [
      const SettingsText(intro),
      SettingsChoice<HistoryLength>(
        values: HistoryLength.values,
        label: (h) => h.label,
        subtitle: (h) => h == HistoryLength.forever ? forever : null,
        chosen: current.history,
        onChosen: busy ? null : (h) => save(current.copyWith(history: h)),
      ),
    ],
  );
}
