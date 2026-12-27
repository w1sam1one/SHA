import 'package:flutter/material.dart';

import '../../l10n/app_texts.dart';
import 'settings_page.dart';

/// The notice inside the app for new messages (F36, the owner's order
/// 2026-12-09): whether it is shown, whether it says who wrote, and
/// whether the phone vibrates with it. The notice outside the app is on a
/// page of its own (`BackgroundSettingsPage`, 0030).
class NoticeSettingsPage extends StatelessWidget {
  const NoticeSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.noticeTitle,
      body: (context, current, save, busy) => [
        SettingsText(t.noticeText),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.noticeShow),
          value: current.notice,
          onChanged: busy ? null : (on) => save((s) => s.copyWith(notice: on)),
        ),
        // The two below are about the notice: nothing to choose without it.
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.noticeNames),
          subtitle: Text(t.noticeNamesText),
          value: current.noticeNames,
          onChanged: busy || !current.notice
              ? null
              : (on) => save((s) => s.copyWith(noticeNames: on)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.noticeVibrate),
          subtitle: Text(t.noticeVibrateText),
          value: current.noticeVibrate,
          onChanged: busy || !current.notice
              ? null
              : (on) => save((s) => s.copyWith(noticeVibrate: on)),
        ),
      ],
    );
  }
}
