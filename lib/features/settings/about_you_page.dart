import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_texts.dart';
import '../profile/profile.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// "Om dig" (0015 item 1): the user's own name, which goes encrypted to
/// the contacts. The picture comes in F24b.
class AboutYouPage extends ConsumerWidget {
  const AboutYouPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppTexts.of(context);
    final incognito = ref.watch(incognitoKeyboardProvider);
    return SettingsPage(
      title: t.aboutYouTitle,
      body: (context, current, save, busy) => [
        SettingsText(t.aboutYouText),
        // Keyed: an error text above moves the children, and the field
        // must keep what is typed (review of #119).
        _OwnName(
          key: const ValueKey('own-name'),
          current: current,
          save: save,
          busy: busy,
          incognito: incognito,
          now: ref.read(transportClockProvider),
        ),
        const SizedBox(height: 12),
        SettingsText(t.aboutYouWhen),
      ],
    );
  }
}

class _OwnName extends StatefulWidget {
  const _OwnName({
    super.key,
    required this.current,
    required this.save,
    required this.busy,
    required this.incognito,
    required this.now,
  });

  final TransportSettings current;
  final SettingsSaver save;
  final bool busy;
  final bool incognito;
  final DateTime Function() now;

  @override
  State<_OwnName> createState() => _OwnNameState();
}

class _OwnNameState extends State<_OwnName> {
  late final _name = TextEditingController(text: widget.current.profileName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = widget.current.withProfileName(_name.text, widget.now());
    // What is kept is the cleaned name: show that.
    _name.text = next.profileName;
    if (identical(next, widget.current)) return;
    final messenger = ScaffoldMessenger.of(context);
    final saved = AppTexts.of(context).ownNameSaved;
    if (await widget.save(next)) {
      messenger.showSnackBar(SnackBar(content: Text(saved)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          // Counted as the name is kept: in characters (code points).
          inputFormatters: const [_MaxRunes(Profile.maxNameLength)],
          maxLines: 1,
          // Ask the keyboard not to learn from what is typed, unless the
          // user has turned it off (F17).
          enableIMEPersonalizedLearning: !widget.incognito,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: t.ownNameLabel),
          onSubmitted: (_) => widget.busy ? null : _save(),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: widget.busy ? null : _save,
            child: Text(t.save),
          ),
        ),
      ],
    );
  }
}

/// Cuts the text at [max] characters (code points), as [Profile.cleanName]
/// counts them.
class _MaxRunes extends TextInputFormatter {
  const _MaxRunes(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final runes = newValue.text.runes;
    if (runes.length <= max) return newValue;
    // Cut, so that a longer pasted name gives its first characters.
    final cut = String.fromCharCodes(runes.take(max));
    return TextEditingValue(
      text: cut,
      selection: TextSelection.collapsed(offset: cut.length),
    );
  }
}
