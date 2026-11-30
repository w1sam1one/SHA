import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/errors.dart';
import '../transport/transport.dart';
import '../contacts/contacts_store.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// The server address and how often to fetch (P6, 0002), under
/// Inställningar (F17).
class ServerSettingsPage extends ConsumerStatefulWidget {
  const ServerSettingsPage({super.key});

  static const String title = 'Server och hämtning';

  /// The warning when the interval is too short for the contacts (F19).
  /// The real interval is rounded up: never shorter than the app keeps to.
  static String tooOften(int contacts, Duration real) {
    final seconds = (real.inMilliseconds / 1000).ceil();
    return 'Du har $contacts ${contacts == 1 ? 'kontakt' : 'kontakter'}. '
        'Appen hämtar $mailboxesPerContact brevlådor per kontakt och håller '
        'sig under serverns gräns på 120 anrop i minuten från samma '
        'IP-adress, som du kan dela med andra på samma nät eller VPN. Därför '
        'hämtar appen mer sällan än du har valt: ungefär '
        '${describeInterval(Duration(seconds: seconds)).toLowerCase()}.';
  }

  static const String customTitle = 'Eget värde';
  static const String customHint = 'Antal sekunder, minst 5';
  static const String customError =
      'Skriv ett antal sekunder, från 5 till 86 400 (ett dygn).';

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

  Future<void> _save(TransportSettings current, {Uri? server}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(transportSettingsProvider.notifier)
          .save(current.copyWith(server: server));
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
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
      current.copyWith(
        interval: FetchInterval.custom,
        customInterval: Duration(seconds: seconds),
      ),
    );
  }

  Future<void> _saveAddress(TransportSettings current) async {
    final Uri server;
    try {
      server = TransportSettings.parseServer(_address.text);
    } on ServerAddressException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    _address.text = server.toString();
    await _save(current, server: server);
    if (mounted && _error == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Adressen är sparad.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(transportSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text(ServerSettingsPage.title)),
      body: switch (settings) {
        AsyncData(:final value) => _form(value),
        AsyncError(:final error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Text(describeError(error), textAlign: TextAlign.center),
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        const SettingsHeading('Server', first: true),
        const Text(
          'Meddelanden går via servern på den här adressen.',
          style: TextStyle(color: ShaColors.textSecondary),
        ),
        const SizedBox(height: 6),
        // What the server sees, and the VPN sentence the owner approved
        // (0002, 0008). Only SHA's own server program is known not to keep
        // the address: the user can enter any server.
        const Text(
          'Servern kan inte läsa dina meddelanden. Den ser din IP-adress, när '
          'du skickar och hämtar, och hur stora paketen är. SHA:s '
          'serverprogram sparar inte din IP-adress på disk eller i loggar, men '
          'den som driver servern kan ändå se och spara trafiken. Vi '
          'rekommenderar VPN om du inte vill att servern ska se din '
          'IP-adress.',
          style: TextStyle(color: ShaColors.textSecondary),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _address,
          enabled: !_busy,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: 'Serverns adress',
            hintText: 'https://server.example.se',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _saveAddress(current),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _busy ? null : () => _saveAddress(current),
            child: const Text('Spara adressen'),
          ),
        ),
        const SettingsHeading('Hämta nya meddelanden'),
        const Text(
          'Appen hämtar bara när den är öppen: en gång när du öppnar den, '
          'och sedan så ofta du väljer här. Inga notiser.',
          style: TextStyle(color: ShaColors.textSecondary),
        ),
        RadioGroup<FetchInterval>(
          groupValue: current.interval,
          onChanged: (i) {
            if (i == null || _busy) return;
            if (i == FetchInterval.custom) {
              _chooseCustom(current);
            } else {
              _save(current.copyWith(interval: i));
            }
          },
          child: Column(
            children: [
              for (final i in FetchInterval.values)
                RadioListTile<FetchInterval>(
                  contentPadding: EdgeInsets.zero,
                  value: i,
                  title: Text(i.label),
                  subtitle: i == FetchInterval.custom
                      ? Text(describeInterval(current.customInterval))
                      : null,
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
              label: const Text('Ändra eget värde'),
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
                ServerSettingsPage.tooOften(
                  ref.watch(contactsProvider).length,
                  real,
                ),
                style: const TextStyle(color: ShaColors.warning),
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
      setState(() => _error = ServerSettingsPage.customError);
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(ServerSettingsPage.customTitle),
    content: TextField(
      controller: _seconds,
      autofocus: true,
      keyboardType: TextInputType.number,
      // A number: nothing for the keyboard to learn.
      enableIMEPersonalizedLearning: false,
      decoration: InputDecoration(
        labelText: ServerSettingsPage.customHint,
        errorText: _error,
        errorMaxLines: 3,
      ),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Avbryt'),
      ),
      TextButton(onPressed: _done, child: const Text('Spara')),
    ],
  );
}
