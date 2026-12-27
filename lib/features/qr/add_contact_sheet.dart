import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../crypto/crypto.dart';
import '../../ui/hash_format.dart';
import '../../ui/identicon.dart';
import '../contacts/contacts_store.dart';

/// Asks for a name and has the user confirm that both phones show the same
/// verification code. Returns the new contact, or null if cancelled.
/// [incognitoKeyboard] asks the keyboard not to learn the name (F17).
Future<Contact?> showAddContactSheet(
  BuildContext context, {
  required PublicIdentity peer,
  required String verificationCode,
  bool incognitoKeyboard = true,
  String? knownName,
  bool askToScan = true,
  bool showFingerprint = true,
  Uri? server,
}) {
  return showModalBottomSheet<Contact>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.sha.navBar,
    builder: (_) => _AddContactSheet(
      peer: peer,
      code: verificationCode,
      incognitoKeyboard: incognitoKeyboard,
      knownName: knownName,
      askToScan: askToScan,
      showFingerprint: showFingerprint,
      server: server,
    ),
  );
}

class _AddContactSheet extends StatefulWidget {
  const _AddContactSheet({
    required this.peer,
    required this.code,
    required this.incognitoKeyboard,
    this.knownName,
    this.askToScan = true,
    this.showFingerprint = true,
    this.server,
  });

  /// This phone's server, so that the two can see that they have the same.
  final Uri? server;

  /// False for a meeting with `shaid:3` (0029): [peer] is then the Olm
  /// identity key, whose fingerprint is not the one the other phone shows
  /// as "Din identitet". What the two compare is the check code.
  final bool showFingerprint;

  final PublicIdentity peer;
  final String code;
  final bool incognitoKeyboard;

  /// The name of a contact that is already saved and is met again (0029):
  /// no name is asked for.
  final String? knownName;

  /// False when the other phone already has this phone's code (0029): the
  /// user is not told to have it scanned.
  final bool askToScan;

  @override
  State<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends State<_AddContactSheet> {
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final known = widget.knownName;
    final name = known ?? _name.text.trim();
    final t = AppTexts.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: avatarColors[2].$1,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Identicon(
                  hash: widget.peer.hash,
                  size: 30,
                  color: avatarColors[2].$2,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      known == null
                          ? t.newContactTitle
                          : t.meetAgainTitle(known),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (widget.showFingerprint)
                      Text(
                        shortHash(widget.peer.hash),
                        style: TextStyle(
                          fontFamily: ShaFonts.mono,
                          fontSize: 13,
                          letterSpacing: 0.6,
                          color: context.sha.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (known == null)
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 64,
              enableIMEPersonalizedLearning: !widget.incognitoKeyboard,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: t.newContactName,
                border: const OutlineInputBorder(),
                // The theme outline is too faint (1.8:1) on the sheet.
                enabledBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: context.sha.fieldBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: context.sha.primary, width: 2),
                ),
              ),
            ),
          if (known == null) const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            decoration: BoxDecoration(
              color: context.sha.surfaceHigh,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.sharedCodeHeading,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: context.sha.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                for (final line in verificationCodeLines(widget.code))
                  Text(
                    line,
                    style: const TextStyle(
                      fontFamily: ShaFonts.mono,
                      fontSize: 26,
                      height: 36 / 26,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 3,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  t.sharedCodeCheck(name),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: context.sha.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (widget.askToScan) ...[
            const SizedBox(height: 12),
            Text(
              known == null ? t.askToScanYou(name) : t.askToScanYouAgain(known),
              style: TextStyle(fontSize: 13.5, color: context.sha.text),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            t.meetSameServer(widget.server?.authority),
            style: TextStyle(fontSize: 13.5, color: context.sha.textSecondary),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(t.codeMismatchButton),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: name.isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          Contact(
                            identity: widget.peer,
                            name: name,
                            verifiedAt: DateTime.now(),
                          ),
                        ),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    known == null ? t.addContactButton : t.saveMeetingButton,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
