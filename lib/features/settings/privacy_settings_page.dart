import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The keyboard and the app lock (F17; 0011, the owner's decision
/// 2026-11-30).
class PrivacySettingsPage extends StatelessWidget {
  const PrivacySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.privacyTitle,
      body: (context, current, save, busy) => [
        SettingsHeading(t.keyboardHeading, first: true),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.incognitoKeyboard),
          subtitle: Text(t.keyboardText),
          value: current.incognitoKeyboard,
          onChanged: busy
              ? null
              : (on) => save((s) => s.copyWith(incognitoKeyboard: on)),
        ),
        SettingsHeading(t.readReceiptsHeading),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.readReceipts),
          subtitle: Text(t.readReceiptsText),
          value: current.readReceipts,
          onChanged: busy
              ? null
              : (on) => save((s) => s.copyWith(readReceipts: on)),
        ),
        SettingsHeading(t.lockHeading),
        SettingsText(t.lockText),
        SettingsChoice<LockAfter>(
          values: LockAfter.values,
          label: t.lockAfter,
          chosen: current.lockAfter,
          onChosen: busy ? null : (l) => save((s) => s.copyWith(lockAfter: l)),
        ),
      ],
    );
  }
}
