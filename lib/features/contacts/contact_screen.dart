import 'meeting_row.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/avatar.dart';
import '../../ui/trust_display.dart';
import '../profile/contact_profiles.dart';
import '../profile/profile_picture.dart';
import 'contacts_store.dart';

/// The contact view (0015 item 7), opened from the chat's header. First
/// and biggest the name the user gave at the meeting; under it, marked as
/// the person's own choice and not checked, what the person calls itself
/// and its picture;
/// then the line about the meeting and its day, as everywhere else. The name
/// the user gave is the only one used outside this page (item 8).
class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen({super.key, required this.contactId});

  final String contactId;

  static Future<void> open(BuildContext context, String contactId) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ContactScreen(contactId: contactId),
        ),
      );

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  @override
  void initState() {
    super.initState();
    // If the kept profiles could not be read at the start (a locked
    // phone), this tries again. An error shows no name, which is true to
    // what the app knows.
    ref.read(contactProfilesProvider.notifier).ready.ignore();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    final contact = ref.watch(
      contactsProvider.select(
        (all) => all.where((c) => c.id == widget.contactId).firstOrNull,
      ),
    );
    final profile = ref.watch(
      contactProfilesProvider.select((all) => all[widget.contactId]),
    );
    final own = profile?.name ?? '';
    final picture = profile?.image;
    return Scaffold(
      appBar: AppBar(title: Text(t.contactViewTitle)),
      body: contact == null
          ? Center(child: Text(t.contactMissing))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              children: [
                Center(
                  child: ContactAvatar(
                    name: contact.name,
                    hash: contact.identity.hash,
                    size: 88,
                  ),
                ),
                const SizedBox(height: 24),
                _Label(t.nameYouGave),
                Text(
                  contact.name,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (own.isNotEmpty || picture != null) ...[
                  const SizedBox(height: 24),
                  _Label(
                    own.isNotEmpty ? t.ownNameHeading : t.ownImageOnlyHeading,
                  ),
                  // Clipped: marks stacked on a letter must not be drawn
                  // over the name the user gave (review of #119).
                  if (own.isNotEmpty)
                    ClipRect(
                      child: Text(
                        own,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                  // Only here, under the name the user gave and marked as
                  // the person's own choice (0015 (B1)).
                  if (picture != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ProfilePicture(
                          bytes: picture,
                          label: t.contactImageLabel(contact.name),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    t.ownNameNotChecked(contact.name),
                    style: TextStyle(color: context.sha.textSecondary),
                  ),
                ],
                const SizedBox(height: 24),
                VerifiedInPerson(verifiedAt: contact.verifiedAt),
                MeetingRow(contact: contact, fontSize: 14),
              ],
            ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: context.sha.textSecondary),
    ),
  );
}
