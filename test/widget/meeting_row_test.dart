// F33, 0029: the row about the meeting's key is shown under the contact in
// the contact list, in the contact view and above the text field in the
// chat.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/contacts/contact_screen.dart';
import 'package:sha/features/contacts/contacts_screen.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/profile/contact_profiles.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/in_memory_vault.dart';

final class _Settings extends TransportSettingsStore {
  _Settings(this.blocked);

  final Set<String> blocked;

  @override
  Future<TransportSettings> build() async {
    var settings = TransportSettings(server: Uri.parse('https://server.test'));
    for (final id in blocked) {
      settings = settings.withBlocked(id, true);
    }
    return settings;
  }
}

final class _Profiles extends ContactProfiles {
  @override
  Future<void> get ready async {}

  @override
  Map<String, Profile> build() => const {};
}

const _missing =
    'Saknar mötesnyckel. Skanna varandras QR-koder nästa gång ni ses.';
const _wait =
    'Väntar på att mötet bekräftas. Det sker när ni båda har haft appen '
    'öppen en stund.';

Contact _contact({
  bool isNew = false,
  bool awaits = false,
  bool peerScanned = false,
  OlmMeetingState meeting = OlmMeetingState.none,
}) {
  final key = Uint8List.fromList(List.generate(32, (i) => i + 1));
  return Contact.fromOlm(
    OlmContact(
      id: 'a' * 64,
      identityKey: key,
      addressingKey: isNew
          ? null
          : Uint8List.fromList(List.generate(32, (i) => i + 3)),
      name: 'Jonas',
      metAt: DateTime.utc(2026, 10, 12),
      meeting: meeting,
      awaitsConfirmation: awaits,
      peerHasScanned: peerScanned,
    ),
  );
}

Future<void> _pump(
  WidgetTester tester,
  Contact contact,
  Widget home, {
  bool blocked = false,
}) async {
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(
        () => _Settings({if (blocked) contact.id}),
      ),
      contactProfilesProvider.overrideWith(_Profiles.new),
    ],
  );
  addTearDown(container.dispose);
  container.read(contactsProvider.notifier).add(contact);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildShaTheme(), home: home),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the contact list and the contact view say that the meeting '
      'key is missing', (tester) async {
    final contact = _contact();
    await _pump(tester, contact, const ContactsScreen());
    expect(find.text(_missing), findsOneWidget);
    await _pump(tester, contact, ContactScreen(contactId: contact.id));
    expect(find.text(_missing), findsOneWidget);
  });

  testWidgets('the chat says what the meeting waits for, above the text '
      'field', (tester) async {
    final contact = _contact(
      awaits: true,
      peerScanned: true,
      meeting: OlmMeetingState.unconfirmed,
    );
    await _pump(tester, contact, ChatScreen(contactId: contact.id));
    expect(find.text(_wait), findsOneWidget);
  });

  testWidgets('a new contact that has not scanned back: the list says that '
      'what is written does not arrive', (tester) async {
    final contact = _contact(
      isNew: true,
      awaits: true,
      meeting: OlmMeetingState.unconfirmed,
    );
    await _pump(tester, contact, const ContactsScreen());
    expect(
      find.text(
        'Mötet är inte klart. Har den andra inte skannat din QR-kod kommer '
        'det du skriver inte fram.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a blocked contact: the chat says nothing about the meeting', (
    tester,
  ) async {
    final contact = _contact(
      awaits: true,
      peerScanned: true,
      meeting: OlmMeetingState.unconfirmed,
    );
    await _pump(
      tester,
      contact,
      ChatScreen(contactId: contact.id),
      blocked: true,
    );
    expect(find.text(_wait), findsNothing);
  });

  testWidgets('nothing is said in the list once the meeting is confirmed', (
    tester,
  ) async {
    final contact = _contact(meeting: OlmMeetingState.confirmed);
    await _pump(tester, contact, const ContactsScreen());
    expect(find.text('Jonas'), findsOneWidget);
    expect(find.textContaining('mötesnyckel'), findsNothing);
    expect(find.textContaining('Mötet'), findsNothing);
  });

  testWidgets('nothing is said in the chat once the meeting is confirmed', (
    tester,
  ) async {
    final contact = _contact(meeting: OlmMeetingState.confirmed);
    await _pump(tester, contact, ChatScreen(contactId: contact.id));
    expect(find.text('Jonas'), findsOneWidget);
    expect(find.textContaining('mötesnyckel'), findsNothing);
    expect(find.textContaining('mötet'), findsNothing);
  });
}
