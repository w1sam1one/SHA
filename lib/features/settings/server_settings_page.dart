import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../transport/relay_client.dart';
import '../transport/transport.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The server address and how often to fetch (P6, 0002), under
/// Inställningar (F17).
class ServerSettingsPage extends ConsumerStatefulWidget {
  const ServerSettingsPage({super.key});

  @override
  ConsumerState<ServerSettingsPage> createState() => _ServerSettingsPageState();
}

class _ServerSettingsPageState extends ConsumerState<ServerSettingsPage> {
  final _address = TextEditingController();
  bool _filled = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  /// Changes the settings as they are now, not as they were when the page
  /// or a dialog on it was opened.
  Future<void> _save(TransportSettings Function(TransportSettings) to) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(transportSettingsProvider.notifier).change(to);
    } catch (e) {
      if (mounted) {
        setState(() => _error = AppTexts.of(context).describeError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks for a value of its own, in seconds (F19), and saves it.
  Future<void> _chooseCustom(TransportSettings current) async {
    final seconds = await showDialog<int>(
      context: context,
      builder: (context) =>
          _CustomIntervalDialog(initial: current.customInterval.inSeconds),
    );
    if (seconds == null || !mounted) return;
    await _save(
      (s) => s.copyWith(
        interval: FetchInterval.custom,
        customInterval: Duration(seconds: seconds),
      ),
    );
  }

  /// Asks for the port where Orbot listens (0019, the owner's answer 4),
  /// and saves it.
  Future<void> _choosePort(TransportSettings current) async {
    final port = await showDialog<int>(
      context: context,
      builder: (context) => _TorPortDialog(initial: current.torPort),
    );
    if (port == null || !mounted) return;
    await _save((s) => s.copyWith(torPort: port));
  }

  Future<void> _saveAddress() async {
    final Uri server;
    try {
      server = TransportSettings.parseServer(_address.text);
    } on ServerAddressException {
      setState(() => _error = AppTexts.of(context).serverAddressError);
      return;
    }
    _address.text = server.toString();
    await _save((s) => s.copyWith(server: server));
    if (mounted && _error == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppTexts.of(context).serverSaved)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(transportSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(AppTexts.of(context).serverTitle)),
      body: switch (settings) {
        AsyncData(:final value) => _form(value),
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

  Widget _form(TransportSettings current) {
    if (!_filled) {
      _filled = true;
      _address.text = current.server?.toString() ?? '';
    }
    final t = AppTexts.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        SettingsHeading(t.serverHeading, first: true),
        Text(t.serverIntro, style: TextStyle(color: context.sha.textSecondary)),
        const SizedBox(height: 6),
        // What the server sees, and the VPN sentence the owner approved
        // (0002, 0008). Only SHA's own server program is known not to keep
        // the address: the user can enter any server.
        Text(t.serverSees, style: TextStyle(color: context.sha.textSecondary)),
        const SizedBox(height: 12),
        TextField(
          controller: _address,
          enabled: !_busy,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: t.serverAddressLabel,
            hintText: 'https://server.example.se',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _saveAddress(),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _busy ? null : () => _saveAddress(),
            child: Text(t.serverSave),
          ),
        ),
        // Tor through Orbot (0019 (T2)): off from the start.
        SettingsHeading(t.torHeading),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.torUse),
          value: current.tor,
          onChanged: _busy ? null : (on) => _save((s) => s.copyWith(tor: on)),
        ),
        Text(t.torText, style: TextStyle(color: context.sha.textSecondary)),
        if (current.tor) ...[
          const SizedBox(height: 8),
          Text(t.torPort(current.torPort)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _choosePort(current),
              icon: const Icon(Icons.edit_outlined),
              label: Text(t.torPortChange),
            ),
          ),
        ],
        SettingsHeading(t.fetchHeading),
        Text(t.fetchText, style: TextStyle(color: context.sha.textSecondary)),
        const SizedBox(height: 8),
        Text(
          t.fetchSeparateText,
          style: TextStyle(color: context.sha.textSecondary),
        ),
        RadioGroup<FetchInterval>(
          groupValue: current.interval,
          onChanged: (i) {
            if (i == null || _busy) return;
            if (i == FetchInterval.custom) {
              _chooseCustom(current);
            } else {
              _save((s) => s.copyWith(interval: i));
            }
          },
          child: Column(
            children: [
              for (final i in FetchInterval.values)
                RadioListTile<FetchInterval>(
                  contentPadding: EdgeInsets.zero,
                  value: i,
                  title: Text(t.fetchInterval(i)),
                  subtitle: switch (i) {
                    FetchInterval.custom => Text(
                      t.describeInterval(current.customInterval),
                    ),
                    FetchInterval.direct => Text(t.fetchDirectText),
                    _ => null,
                  },
                ),
            ],
          ),
        ),
        // A chosen radio does not answer a second tap, and a button inside
        // the tile is merged into it for TalkBack: the value is changed with
        // a button of its own (review of #94).
        if (current.interval == FetchInterval.custom)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _chooseCustom(current),
              icon: const Icon(Icons.edit_outlined),
              label: Text(t.customIntervalChange),
            ),
          ),
        if (stretchedRound(
              ref.watch(contactsProvider).length,
              current.fetchEvery,
            )
            case final Duration real)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                t.fetchTooOften(ref.watch(contactsProvider).length, real),
                style: TextStyle(color: context.sha.warning),
              ),
            ),
          ),
      ],
    );
  }
}

class _CustomIntervalDialog extends StatefulWidget {
  const _CustomIntervalDialog({required this.initial});

  final int initial;

  @override
  State<_CustomIntervalDialog> createState() => _CustomIntervalDialogState();
}

class _CustomIntervalDialogState extends State<_CustomIntervalDialog> {
  late final _seconds = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _seconds.dispose();
    super.dispose();
  }

  void _done() {
    final n = int.tryParse(_seconds.text.trim());
    if (n == null || !TransportSettings.isAllowedCustom(Duration(seconds: n))) {
      setState(() => _error = AppTexts.of(context).customIntervalError);
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return AlertDialog(
      title: Text(t.customIntervalTitle),
      content: TextField(
        controller: _seconds,
        autofocus: true,
        keyboardType: TextInputType.number,
        // A number: nothing for the keyboard to learn.
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          labelText: t.customIntervalHint,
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

class _TorPortDialog extends StatefulWidget {
  const _TorPortDialog({required this.initial});

  final int initial;

  @override
  State<_TorPortDialog> createState() => _TorPortDialogState();
}

class _TorPortDialogState extends State<_TorPortDialog> {
  late final _port = TextEditingController(text: '${widget.initial}');
  String? _error;

  @override
  void dispose() {
    _port.dispose();
    super.dispose();
  }

  void _done() {
    final n = int.tryParse(_port.text.trim());
    if (n == null || !TorProxy.isAllowedPort(n)) {
      setState(() => _error = AppTexts.of(context).torPortError);
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return AlertDialog(
      title: Text(t.torPortTitle),
      content: TextField(
        controller: _port,
        autofocus: true,
        keyboardType: TextInputType.number,
        // A number: nothing for the keyboard to learn.
        enableIMEPersonalizedLearning: false,
        decoration: InputDecoration(
          labelText: t.torPortHint,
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
