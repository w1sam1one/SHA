import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../l10n/texts_en.dart';
import '../background/background_service.dart';
import 'settings_page.dart';

/// Inställningar › Hämtning (F37, 0030): two ways. Only while SHA is open,
/// as from the start, or in the background too, where the app asks the
/// server every so often whether something has come and shows the notice
/// "Nytt meddelande". Before the second is turned on the user is told what
/// the server then learns, and the phone asks for POST_NOTIFICATIONS. The
/// words are 0030's.
class BackgroundSettingsPage extends StatelessWidget {
  const BackgroundSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return SettingsPage(
      title: t.backgroundTitle,
      body: (context, current, save, busy) => [
        SettingsText(t.backgroundText),
        const BackgroundChoice(),
      ],
    );
  }
}

class BackgroundChoice extends ConsumerStatefulWidget {
  const BackgroundChoice({super.key});

  /// The times offered; anything else is "Eget värde".
  static const List<int> offered = [15, 30, 60];

  @override
  ConsumerState<BackgroundChoice> createState() => _BackgroundChoiceState();
}

class _BackgroundChoiceState extends ConsumerState<BackgroundChoice> {
  bool? _on;
  int _minutes = backgroundShortestMinutes;
  bool _busy = false;
  BackgroundProblem? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var on = false;
    var minutes = backgroundShortestMinutes;
    try {
      final s = await ref.read(backgroundServiceProvider).status();
      on = s.on;
      if (isAllowedBackgroundMinutes(s.minutes)) minutes = s.minutes;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _on = on;
        _minutes = minutes;
      });
    }
  }

  Future<void> _turn(bool on) async {
    if (on == _on) return;
    final t = AppTexts.of(context);
    if (on) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.backgroundConfirmTitle),
          content: SingleChildScrollView(child: Text(t.backgroundConfirmText)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t.backgroundTurnOn),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    await _apply(on, _minutes);
  }

  Future<void> _apply(bool on, int minutes) async {
    // The notice's words follow the app's language, as the texts do.
    final language = AppTexts.of(context) is EnTexts ? 'en' : 'sv';
    setState(() {
      _busy = true;
      _problem = null;
    });
    final service = ref.read(backgroundServiceProvider);
    BackgroundProblem? problem;
    try {
      if (on) {
        problem = await service.enable(minutes, language);
      } else {
        await service.disable();
      }
    } catch (_) {
      problem = on ? BackgroundProblem.unavailable : null;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
      if (problem == null) {
        _on = on;
        _minutes = minutes;
      }
    });
  }

  Future<void> _custom() async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => _CustomMinutesDialog(initial: _minutes),
    );
    if (minutes == null || !mounted) return;
    await _apply(true, minutes);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    final on = _on;
    final problem = _problem;
    final isCustom = !BackgroundChoice.offered.contains(_minutes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RadioGroup<bool>(
          groupValue: on,
          onChanged: (v) {
            if (v != null && on != null && !_busy) _turn(v);
          },
          child: Column(
            children: [
              RadioListTile<bool>(
                contentPadding: EdgeInsets.zero,
                value: false,
                title: Text(t.backgroundOnlyOpen),
              ),
              RadioListTile<bool>(
                contentPadding: EdgeInsets.zero,
                value: true,
                title: Text(t.backgroundAlso),
              ),
            ],
          ),
        ),
        if (on == true) ...[
          const SizedBox(height: 8),
          Text(
            t.backgroundEvery,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          RadioGroup<int>(
            groupValue: isCustom ? -1 : _minutes,
            onChanged: (v) {
              if (v == null || _busy) return;
              if (v == -1) {
                _custom();
              } else if (v != _minutes) {
                _apply(true, v);
              }
            },
            child: Column(
              children: [
                for (final m in BackgroundChoice.offered)
                  RadioListTile<int>(
                    contentPadding: EdgeInsets.zero,
                    value: m,
                    title: Text(t.backgroundMinutes(m)),
                  ),
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  value: -1,
                  title: Text(t.backgroundCustom),
                  subtitle: isCustom
                      ? Text(t.backgroundMinutes(_minutes))
                      : null,
                ),
              ],
            ),
          ),
          SettingsText(t.backgroundOnNote),
        ],
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t.backgroundProblem(problem),
              style: TextStyle(color: context.sha.danger),
            ),
          ),
      ],
    );
  }
}

class _CustomMinutesDialog extends StatefulWidget {
  const _CustomMinutesDialog({required this.initial});

  final int initial;

  @override
  State<_CustomMinutesDialog> createState() => _CustomMinutesDialogState();
}

class _CustomMinutesDialogState extends State<_CustomMinutesDialog> {
  late final _text = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final minutes = int.tryParse(_text.text.trim());
    if (minutes == null || !isAllowedBackgroundMinutes(minutes)) {
      setState(() => _error = AppTexts.of(context).backgroundCustomError);
      return;
    }
    Navigator.of(context).pop(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return AlertDialog(
      title: Text(t.backgroundCustom),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        // A number: nothing for the keyboard to learn.
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          labelText: t.backgroundCustomHint,
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.cancel),
        ),
        TextButton(onPressed: _done, child: Text(t.save)),
      ],
    );
  }
}
