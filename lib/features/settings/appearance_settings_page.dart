import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The theme and the text size (F17), and the language (0022 (B2)).
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.appearanceTitle,
      body: (context, current, save, busy) => [
        SettingsHeading(t.themeHeading, first: true),
        SettingsChoice<ThemeChoice>(
          values: ThemeChoice.values,
          label: t.themeChoice,
          chosen: current.theme,
          onChosen: busy ? null : (c) => save((s) => s.copyWith(theme: c)),
        ),
        SettingsHeading(t.textSizeHeading),
        SettingsText(t.textSizeText),
        SettingsChoice<TextSize>(
          values: TextSize.values,
          label: t.textSize,
          chosen: current.textSize,
          onChosen: busy
              ? null
              : (size) => save((s) => s.copyWith(textSize: size)),
        ),
        const SizedBox(height: 8),
        Text(t.textSizeSample),
        SettingsHeading(t.languageHeading),
        SettingsChoice<AppLanguage>(
          values: AppLanguage.values,
          label: t.languageChoice,
          chosen: current.language,
          onChosen: busy ? null : (l) => save((s) => s.copyWith(language: l)),
        ),
      ],
    );
  }
}
