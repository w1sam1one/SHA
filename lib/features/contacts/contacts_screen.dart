import 'meeting_row.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/avatar.dart';
import '../../ui/trust_display.dart';
import '../chat/chat_screen.dart';
import '../qr/scan_screen.dart';
import '../transport/transport.dart';
import 'contacts_store.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(contactsProvider);
    final q = _query.trim().toLowerCase();
    final contacts = q.isEmpty
        ? all
        : all.where((c) => c.name.toLowerCase().contains(q)).toList();
    final t = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.contactsTitle, style: const TextStyle(fontSize: 26)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ScanScreen.open(context),
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: Text(t.scan),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              enableIMEPersonalizedLearning: !ref.watch(
                incognitoKeyboardProvider,
              ),
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: t.contactsSearch,
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: context.sha.surfaceHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: all.isEmpty
                ? const _EmptyContacts()
                : ListView(
                    padding: const EdgeInsets.only(top: 12, bottom: 96),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                        child: Text(
                          verifiedHeading(context, contacts.length),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: context.sha.textSecondary,
                          ),
                        ),
                      ),
                      for (final contact in contacts)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          minTileHeight: 64,
                          leading: ContactAvatar(
                            name: contact.name,
                            hash: contact.identity.hash,
                          ),
                          title: Text(
                            contact.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              VerifiedInPerson(verifiedAt: contact.verifiedAt),
                              MeetingRow(contact: contact),
                            ],
                          ),
                          onTap: () => ChatScreen.open(context, contact.id),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmptyContacts extends StatelessWidget {
  const _EmptyContacts();

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.people_alt_outlined,
              size: 48,
              color: context.sha.textMuted,
            ),
            const SizedBox(height: 16),
            Text(
              t.contactsEmptyTitle,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              t.contactsEmptyText,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.sha.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
