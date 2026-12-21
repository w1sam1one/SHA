import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../l10n/texts_en.dart';
import '../push/push_service.dart';
import 'settings_page.dart';

/// Notifications when the app is closed (F35, 0024): off from the start.
/// Before they are turned on the user is told what the server then learns,
/// and the phone asks for POST_NOTIFICATIONS. The words are 0024's.
class PushSettingsPage extends StatelessWidget {
  const PushSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.pushTitle,
      body: (context, current, save, busy) => [
        SettingsText(t.pushText),
        const PushSwitch(),
      ],
    );
  }
}

class PushSwitch extends ConsumerStatefulWidget {
  const PushSwitch({super.key});

  @override
  ConsumerState<PushSwitch> createState() => _PushSwitchState();
}

class _PushSwitchState extends ConsumerState<PushSwitch> {
  bool? _on;
  bool _busy = false;
  PushProblem? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool on;
    try {
      on = (await ref.read(pushServiceProvider).status()).on;
    } catch (_) {
      on = false;
    }
    if (mounted) setState(() => _on = on);
  }

  Future<void> _change(bool on) async {
    final t = AppTexts.of(context);
    if (on) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.pushConfirmTitle),
          content: Text(t.pushConfirmText),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t.pushTurnOn),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    // The notice's words follow the app's language, as the texts do.
    final language = t is EnTexts ? 'en' : 'sv';
    setState(() {
      _busy = true;
      _problem = null;
    });
    final push = ref.read(pushServiceProvider);
    PushProblem? problem;
    try {
      if (on) {
        problem = await push.enable(language);
      } else {
        await push.disable();
      }
    } catch (_) {
      problem = on ? PushProblem.unavailable : null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
      _on = on && problem == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    final on = _on;
    final problem = _problem;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.pushSwitch),
          value: on ?? false,
          onChanged: on == null || _busy ? null : _change,
        ),
        if (on == true) SettingsText(t.pushOnNote),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t.pushProblem(problem),
              style: TextStyle(color: context.sha.danger),
            ),
          ),
      ],
    );
  }
}
