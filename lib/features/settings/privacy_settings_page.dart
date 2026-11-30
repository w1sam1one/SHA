import 'package:flutter/material.dart';

import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The keyboard and the app lock (F17; 0011, the owner's decision
/// 2026-11-30).
class PrivacySettingsPage extends StatelessWidget {
  const PrivacySettingsPage({super.key});

  static const String title = 'Integritet';

  static const String keyboard =
      'Appen ber tangentbordet att inte lära sig av det du skriver, till '
      'exempel nya ord och namn. De flesta tangentbord följer det, men appen '
      'kan inte kontrollera det.';

  static const String lock =
      'Appen låses när den öppnas, och igen när den har varit i bakgrunden '
      'så länge som du väljer här. Du låser upp med telefonens eget lås. Har '
      'telefonen inget skärmlås låses appen inte.';

  @override
  Widget build(BuildContext context) => SettingsPage(
    title: title,
    body: (context, current, save, busy) => [
      const SettingsHeading('Tangentbordet', first: true),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Inkognitotangentbord'),
        subtitle: const Text(keyboard),
        value: current.incognitoKeyboard,
        onChanged: busy
            ? null
            : (on) => save(current.copyWith(incognitoKeyboard: on)),
      ),
      const SettingsHeading('Lås appen'),
      const SettingsText(lock),
      SettingsChoice<LockAfter>(
        values: LockAfter.values,
        label: (l) => l.label,
        chosen: current.lockAfter,
        onChosen: busy ? null : (l) => save(current.copyWith(lockAfter: l)),
      ),
    ],
  );
}
