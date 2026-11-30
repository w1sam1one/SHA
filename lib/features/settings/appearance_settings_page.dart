import 'package:flutter/material.dart';

import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The theme and the text size (F17). The language comes with its own
/// decision (G13 in docs/ROADMAP.md).
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  static const String title = 'Utseende';

  static const String textSizeText =
      'Gäller utöver telefonens egen textstorlek.';

  static const String sample = 'Så här stor blir texten i appen.';

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: title,
    body: (context, current, save, busy) => [
      const SettingsHeading('Tema', first: true),
      SettingsChoice<ThemeChoice>(
        values: ThemeChoice.values,
        label: (t) => t.label,
        chosen: current.theme,
        onChosen: busy ? null : (t) => save(current.copyWith(theme: t)),
      ),
      const SettingsHeading('Textstorlek'),
      const SettingsText(textSizeText),
      SettingsChoice<TextSize>(
        values: TextSize.values,
        label: (t) => t.label,
        chosen: current.textSize,
        onChosen: busy ? null : (t) => save(current.copyWith(textSize: t)),
      ),
      const SizedBox(height: 8),
      const Text(sample),
    ],
  );
}
