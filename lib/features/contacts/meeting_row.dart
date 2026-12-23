import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../crypto/crypto.dart';
import '../../l10n/app_texts.dart';
import 'contacts_store.dart';

/// What the row under a contact says about the meeting's key (0029,
/// "Bekräftelsen" and "Befintliga kontakter"); null when there is nothing
/// to say: the meeting is confirmed.
///
/// - No meeting with `shaid:3` yet: the contact has only Olm.
/// - A meeting only this phone has scanned: the other must scan too. For a
///   new contact nothing arrives until then.
/// - Both have scanned: the phones wait to see the key work.
String? meetingRowText(AppTexts t, Contact contact) {
  final olm = contact.olm;
  if (olm == null) return null;
  if (olm.awaitsConfirmation) {
    if (olm.peerHasScanned) return t.meetingAwaitsConfirmation;
    final isNew =
        olm.meeting != OlmMeetingState.confirmed && olm.addressingKey == null;
    return isNew ? t.meetingPeerMustScanNew : t.meetingPeerMustScan;
  }
  return olm.meeting == OlmMeetingState.none ? t.meetingKeyMissing : null;
}

/// True while what is written to [contact] waits in the outbox for the
/// meeting to be confirmed (0029, "En helt ny kontakt"): a new contact,
/// met with `shaid:3`, whose meeting no packet has confirmed yet. Its sent
/// messages are shown as waiting, not as sent. A contact that had
/// something before is still written to with that, so nothing waits.
bool sentMessagesWait(Contact contact) {
  final olm = contact.olm;
  return olm != null &&
      olm.awaitsConfirmation &&
      olm.meeting != OlmMeetingState.confirmed &&
      olm.addressingKey == null;
}

/// [meetingRowText] as a line of text, or nothing.
class MeetingRow extends StatelessWidget {
  const MeetingRow({super.key, required this.contact, this.fontSize = 13});

  final Contact contact;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final text = meetingRowText(AppTexts.of(context), contact);
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        text,
        style: TextStyle(fontSize: fontSize, color: context.sha.textSecondary),
      ),
    );
  }
}
