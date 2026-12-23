import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';

/// One page under Inställningar that changes the saved settings (F17): it
/// shows them when read, an error if they cannot be, and saves a change at
/// once.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, required this.title, required this.body});

  final String title;

  /// The page's content. [save] changes the settings as they are when it is
  /// its turn, not as they were when the page was built, so that a change
  /// made meanwhile is not undone; [busy] is true while it does.
  final List<Widget> Function(
    BuildContext context,
    TransportSettings current,
    SettingsSaver save,
    bool busy,
  )
  body;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

typedef SettingsSaver = Future<bool> Function(
  TransportSettings Function(TransportSettings) to,
);

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _busy = false;
  String? _error;

  /// Saves the change [to]. Returns whether it was saved.
  Future<bool> _save(TransportSettings Function(TransportSettings) to) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(transportSettingsProvider.notifier).change(to);
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _error = AppTexts.of(context).describeError(e));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(transportSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: switch (settings) {
        AsyncData(:final value) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(color: context.sha.danger),
                  ),
                ),
              ),
            ...widget.body(context, value, _save, _busy),
          ],
        ),
        AsyncError(:final error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              AppTexts.of(context).describeError(error),
              textAlign: TextAlign.center,
            ),
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

/// A heading on a settings page.
class SettingsHeading extends StatelessWidget {
  const SettingsHeading(this.text, {super.key, this.first = false});

  final String text;

  /// No space above the first heading on a page.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : 28, bottom: 6),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
  );
}

/// An explanation under a heading.
class SettingsText extends StatelessWidget {
  const SettingsText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: TextStyle(color: context.sha.textSecondary)),
  );
}

/// One choice of [values], saved when tapped.
class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice({
    super.key,
    required this.values,
    required this.label,
    required this.chosen,
    required this.onChosen,
    this.subtitle,
  });

  final List<T> values;
  final String Function(T) label;
  final String? Function(T)? subtitle;
  final T chosen;

  /// Null while a save runs.
  final void Function(T)? onChosen;

  @override
  Widget build(BuildContext context) => RadioGroup<T>(
    groupValue: chosen,
    onChanged: (v) {
      if (v != null) onChosen?.call(v);
    },
    child: Column(
      children: [
        for (final v in values)
          RadioListTile<T>(
            contentPadding: EdgeInsets.zero,
            enabled: onChosen != null,
            value: v,
            title: Text(label(v)),
            subtitle: switch (subtitle?.call(v)) {
              final String s => Text(s),
              null => null,
            },
          ),
      ],
    ),
  );
}
