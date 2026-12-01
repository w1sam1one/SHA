import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../profile/own_image.dart';
import '../profile/profile.dart';
import '../profile/profile_picture.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'settings_page.dart';

/// "Om dig" (0015 item 1): the user's own name and picture, which go
/// encrypted to the contacts.
class AboutYouPage extends ConsumerWidget {
  const AboutYouPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppTexts.of(context);
    final incognito = ref.watch(incognitoKeyboardProvider);
    // One change at a time on this page: a name saved while a picture is
    // being saved would write over it. (Other settings pages save a copy
    // of what they were built with too; see the PR of F24b part 3.)
    final picturing = ref.watch(ownImageProvider) == OwnImageState.working;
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
          busy: busy || picturing,
          incognito: incognito,
          now: ref.read(transportClockProvider),
        ),
        SettingsHeading(t.ownImageHeading),
        _OwnPicture(
          key: const ValueKey('own-picture'),
          current: current,
          busy: busy,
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

/// The user's own picture, with the buttons that choose and remove it.
/// Saved at once when chosen ([OwnImage]).
class _OwnPicture extends ConsumerStatefulWidget {
  const _OwnPicture({super.key, required this.current, required this.busy});

  final TransportSettings current;

  /// The name is being saved.
  final bool busy;

  @override
  ConsumerState<_OwnPicture> createState() => _OwnPictureState();
}

class _OwnPictureState extends ConsumerState<_OwnPicture> {
  @override
  void initState() {
    super.initState();
    // A failure from an earlier visit is not shown again.
    final own = ref.read(ownImageProvider.notifier);
    Future.microtask(own.forget);
  }

  Future<void> _remove() async {
    final t = AppTexts.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.ownImageRemoveTitle),
        content: Text(t.ownImageRemoveText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.ownImageRemove),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await ref.read(ownImageProvider.notifier).remove();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    final state = ref.watch(ownImageProvider);
    final working = widget.busy || state == OwnImageState.working;
    final image = widget.current.profileImage;
    final own = ref.read(ownImageProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        if (image == null)
          Semantics(
            // A node of its own, not read together with the text under.
            container: true,
            label: t.ownImageNone,
            child: CircleAvatar(
              radius: 48,
              backgroundColor: context.sha.surfaceHigh,
              child: Icon(
                Icons.person_outline,
                size: 44,
                color: context.sha.textSecondary,
              ),
            ),
          )
        else
          ProfilePicture(bytes: image, label: t.ownImageHeading),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: working ? null : own.choose,
              child: Text(image == null ? t.ownImageChoose : t.ownImageChange),
            ),
            if (image != null)
              TextButton(
                onPressed: working ? null : _remove,
                child: Text(t.ownImageRemove),
              ),
            // The chooser may wait for a picture kept in the cloud.
            if (state == OwnImageState.working)
              const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
          ],
        ),
        if (state == OwnImageState.unusable || state == OwnImageState.notSaved)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 4),
            child: Semantics(
              liveRegion: true,
              child: Text(
                state == OwnImageState.unusable
                    ? t.ownImageFailed
                    : t.errorGeneric,
                style: TextStyle(color: context.sha.danger),
              ),
            ),
          ),
        const SizedBox(height: 4),
        SettingsText(t.ownImageText),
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
