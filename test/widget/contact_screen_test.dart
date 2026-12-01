// F24a, 0015 items 7 and 8: the contact view shows the name the user gave
// first, and under it, marked as the person's own choice, what the person
// calls itself. Everywhere else only the name the user gave is shown.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/chat/chats_screen.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/contacts/contact_screen.dart';
import 'package:sha/features/contacts/contacts_screen.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/profile/contact_profiles.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/profile/profile_picture.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/in_memory_vault.dart';
import '../support/test_jpeg.dart';

final class _Settings extends TransportSettingsStore {
  @override
  Future<TransportSettings> build() async => const TransportSettings();
}

/// The kept profiles, without a vault. [tries] counts the reads.
final class _Profiles extends ContactProfiles {
  _Profiles(this.kept);

  final Map<String, Profile> kept;
  int tries = 0;

  @override
  Future<void> get ready async => tries++;

  @override
  Map<String, Profile> build() => kept;

  void put(String id, Profile profile) => state = {...state, id: profile};
}

final _peer = PublicIdentity(List.generate(32, (i) => i + 1));
final _id = _peer.hash.hex;

Future<_Profiles> _pump(
  WidgetTester tester,
  Widget home, {
  Map<String, Profile> profiles = const {},
  bool message = false,
}) async {
  final kept = _Profiles(profiles);
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(_Settings.new),
      contactProfilesProvider.overrideWith(() => kept),
    ],
  );
  addTearDown(container.dispose);
  container
      .read(contactsProvider.notifier)
      .add(
        Contact(
          identity: _peer,
          name: 'Jonas',
          verifiedAt: DateTime(2026, 10, 12),
        ),
      );
  if (message) {
    container
        .read(messageStoreProvider.notifier)
        .add(
          _id,
          ChatMessage(
            id: 'm1',
            outgoing: false,
            sentAt: DateTime(2026, 10, 13),
            text: 'Hej',
          ),
        );
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: buildShaTheme(), home: home),
    ),
  );
  await tester.pumpAndSettle();
  return kept;
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  testWidgets('the name you gave first, the person\'s own name under it and '
      'marked as not checked, then "Verifierad i person"', (tester) async {
    await _pump(
      tester,
      ContactScreen(contactId: _id),
      profiles: {_id: const Profile(serial: 3, name: 'Kungen')},
    );
    expect(find.text('Kontakt'), findsOneWidget);
    expect(find.text('Namnet du gav'), findsOneWidget);
    expect(find.text('Kallar sig'), findsOneWidget);
    expect(
      find.text('Det här har Jonas valt själv. Det är inte kontrollerat.'),
      findsOneWidget,
    );
    final order = [
      _top(tester, 'Namnet du gav'),
      _top(tester, 'Jonas'),
      _top(tester, 'Kallar sig'),
      _top(tester, 'Kungen'),
      _top(tester, 'Det här har Jonas valt själv. Det är inte kontrollerat.'),
      _top(tester, 'Verifierad i person · Möttes 12 okt'),
    ];
    expect(order, [...order]..sort());
    // The name you gave is the bigger one.
    double size(String text) =>
        tester.widget<Text>(find.text(text)).style!.fontSize!;
    expect(size('Jonas'), greaterThan(size('Kungen')));
  });

  testWidgets('without a name of its own, or with one taken away, nothing '
      'is said about it', (tester) async {
    final profiles = await _pump(tester, ContactScreen(contactId: _id));
    expect(find.text('Jonas'), findsOneWidget);
    expect(find.text('Kallar sig'), findsNothing);
    expect(find.textContaining('valt själv'), findsNothing);
    expect(find.text('Verifierad i person · Möttes 12 okt'), findsOneWidget);

    // A profile that comes while the view is open is shown.
    profiles.put(_id, const Profile(serial: 1, name: 'Kungen'));
    await tester.pumpAndSettle();
    expect(find.text('Kungen'), findsOneWidget);
    profiles.put(_id, const Profile(serial: 2, name: ''));
    await tester.pumpAndSettle();
    expect(find.text('Kallar sig'), findsNothing);
  });

  testWidgets('the view reads the kept profiles again when it opens', (
    tester,
  ) async {
    final profiles = await _pump(tester, ContactScreen(contactId: _id));
    expect(profiles.tries, 1);
  });

  testWidgets('the chat\'s header opens the view, and shows only the name '
      'you gave', (tester) async {
    await _pump(
      tester,
      ChatScreen(contactId: _id),
      profiles: {_id: Profile(serial: 1, name: 'Kungen', image: testJpeg())},
    );
    expect(find.text('Jonas'), findsOneWidget);
    expect(find.textContaining('Kungen'), findsNothing);
    // Nor the person's own picture (0015 (B1)).
    expect(find.byType(ProfilePicture), findsNothing);
    await tester.tap(find.text('Jonas'));
    await tester.pumpAndSettle();
    expect(find.byType(ContactScreen), findsOneWidget);
    expect(find.text('Kungen'), findsOneWidget);
    expect(find.byType(ProfilePicture), findsOneWidget);
  });

  testWidgets('the lists show the name you gave, never the person\'s own', (
    tester,
  ) async {
    for (final list in const [ChatsScreen(), ContactsScreen()]) {
      await _pump(
        tester,
        list,
        profiles: {_id: Profile(serial: 1, name: 'Kungen', image: testJpeg())},
        message: true,
      );
      expect(find.textContaining('Jonas'), findsWidgets);
      expect(find.textContaining('Kungen'), findsNothing);
      expect(find.byType(ProfilePicture), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a contact that does not exist', (tester) async {
    await _pump(tester, const ContactScreen(contactId: 'saknas'));
    expect(find.text('Kontakten finns inte.'), findsOneWidget);
    expect(find.text('Namnet du gav'), findsNothing);
  });

  // F24b, 0015 (B1): the person's own picture only here, under the name
  // the user gave, and marked as not checked.
  testWidgets('the person\'s own picture is shown under its own name, '
      'marked as not checked', (tester) async {
    await _pump(
      tester,
      ContactScreen(contactId: _id),
      profiles: {_id: Profile(serial: 3, name: 'Kungen', image: testJpeg())},
    );
    expect(find.byType(ProfilePicture), findsOneWidget);
    expect(
      tester.widget<ProfilePicture>(find.byType(ProfilePicture)).label,
      'Bild som Jonas har valt',
    );
    final picture = tester.getTopLeft(find.byType(ProfilePicture)).dy;
    expect(picture, greaterThan(_top(tester, 'Jonas')));
    expect(picture, greaterThan(_top(tester, 'Kungen')));
    expect(
      picture,
      lessThan(
        _top(tester, 'Det här har Jonas valt själv. Det är inte kontrollerat.'),
      ),
    );
  });

  testWidgets('a picture without a name has its own heading, and one taken '
      'away is gone', (tester) async {
    final profiles = await _pump(
      tester,
      ContactScreen(contactId: _id),
      profiles: {_id: Profile(serial: 1, name: '', image: testJpeg())},
    );
    expect(find.text('Egen bild'), findsOneWidget);
    expect(find.text('Kallar sig'), findsNothing);
    expect(find.byType(ProfilePicture), findsOneWidget);
    expect(find.textContaining('valt själv'), findsOneWidget);

    profiles.put(_id, const Profile(serial: 2, name: ''));
    await tester.pumpAndSettle();
    expect(find.byType(ProfilePicture), findsNothing);
    expect(find.text('Egen bild'), findsNothing);
    expect(find.textContaining('valt själv'), findsNothing);
  });
}
