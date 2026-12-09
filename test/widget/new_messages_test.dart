import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/chats_screen.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/new_message_banner.dart';
import 'package:sha/features/chat/unread.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/home/home_shell.dart';

import '../support/in_memory_vault.dart';

final _jonas = PublicIdentity(List.generate(32, (i) => i + 1));
final _sara = PublicIdentity(List.generate(32, (i) => i + 2));

ProviderContainer _container() {
  final container = ProviderContainer(
    overrides: [keyVaultProvider.overrideWithValue(InMemoryVault())],
  );
  addTearDown(container.dispose);
  final contacts = container.read(contactsProvider.notifier);
  for (final (identity, name) in [(_jonas, 'Jonas'), (_sara, 'Sara')]) {
    contacts.add(
      Contact(identity: identity, name: name, verifiedAt: DateTime(2026, 12)),
    );
  }
  return container;
}

var _next = 0;

/// A text message. Incoming ones are new until the chat has shown them.
ChatMessage _message({bool outgoing = false, bool shown = false}) =>
    ChatMessage(
      id: 'm${_next++}',
      outgoing: outgoing,
      sentAt: DateTime(2026, 12, 9, 10, _next),
      text: 'hej',
      shown: outgoing || shown,
    );

void _add(ProviderContainer c, PublicIdentity who, ChatMessage m) =>
    c.read(messageStoreProvider.notifier).add(who.hash.hex, m);

Future<void> _pump(WidgetTester tester, ProviderContainer c, Widget home) =>
    tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildShaTheme(),
          locale: const Locale('sv'),
          home: home,
        ),
      ),
    );

/// Lets the notice come in after the store has changed.
Future<void> _arrive(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Lets the notice go away again, so that no timer is left.
Future<void> _leave(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  test('only incoming messages the chat has not shown are new', () {
    final c = _container();
    _add(c, _jonas, _message());
    _add(c, _jonas, _message());
    _add(c, _jonas, _message(shown: true));
    _add(c, _jonas, _message(outgoing: true));
    _add(c, _sara, _message(shown: true));
    expect(c.read(unreadProvider), {_jonas.hash.hex: 2});
  });

  testWidgets('the list of chats marks a chat with new messages', (
    tester,
  ) async {
    final c = _container();
    _add(c, _jonas, _message());
    _add(c, _jonas, _message());
    _add(c, _sara, _message(shown: true));
    _add(c, _sara, _message(outgoing: true));
    await _pump(tester, c, const ChatsScreen());
    await tester.pumpAndSettle();

    expect(find.text('2 nya meddelanden'), findsOneWidget);
    expect(find.text('2 meddelanden'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);
    // Never the text of a message.
    expect(find.text('hej'), findsNothing);
  });

  group('NewMessageBanner', () {
    Future<List<String>> pumpBanner(
      WidgetTester tester,
      ProviderContainer c, {
      bool quiet = false,
    }) async {
      final shown = <String>[];
      await _pump(
        tester,
        c,
        Scaffold(
          body: NewMessageBanner(
            quiet: () => quiet,
            onShowChats: () => shown.add('chats'),
            child: const SizedBox.expand(),
          ),
        ),
      );
      return shown;
    }

    testWidgets('says who wrote, never what', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      expect(find.text('Visa'), findsOneWidget);
      expect(find.text('hej'), findsNothing);
      await _leave(tester);
    });

    testWidgets('says nothing for what this phone sent', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message(outgoing: true));
      await _arrive(tester);
      expect(find.byType(SnackBar), findsNothing);
      await _leave(tester);
    });

    testWidgets('says nothing for a message already shown', (tester) async {
      final c = _container();
      _add(c, _jonas, _message());
      await pumpBanner(tester, c);
      final id = c.read(messageStoreProvider)[_jonas.hash.hex]!.single.id;
      c
          .read(messageStoreProvider.notifier)
          .update(_jonas.hash.hex, id, (m) => m.copyWith(shown: true));
      await _arrive(tester);
      expect(find.byType(SnackBar), findsNothing);
      await _leave(tester);
    });

    testWidgets('says a message once, not again when another chat changes', (
      tester,
    ) async {
      final c = _container();
      _add(c, _jonas, _message());
      await pumpBanner(tester, c);
      _add(c, _sara, _message(outgoing: true));
      await _arrive(tester);
      expect(find.byType(SnackBar), findsNothing);
      await _leave(tester);
    });

    testWidgets('says nothing while the list of chats is in front', (
      tester,
    ) async {
      final c = _container();
      await pumpBanner(tester, c, quiet: true);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.byType(SnackBar), findsNothing);
      await _leave(tester);
    });

    testWidgets('counts the chats when several get messages at once', (
      tester,
    ) async {
      final c = _container();
      final shown = await pumpBanner(tester, c);
      final store = c.read(messageStoreProvider.notifier);
      store.state = {
        _jonas.hash.hex: [_message()],
        _sara.hash.hex: [_message()],
      };
      await _arrive(tester);
      expect(find.text('Nya meddelanden i 2 chattar'), findsOneWidget);
      await tester.tap(find.text('Visa'));
      expect(shown, ['chats']);
      await _leave(tester);
    });

    testWidgets('says nothing for the chat that is open', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      final open = c.listen(chatProvider(_jonas.hash.hex), (_, _) {});
      addTearDown(open.close);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.byType(SnackBar), findsNothing);
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Sara'), findsOneWidget);
      await _leave(tester);
    });
  });

  testWidgets('the tabs count the new messages, and the list of chats needs '
      'no notice', (tester) async {
    final c = _container();
    await _pump(tester, c, const HomeShell());
    await tester.pump();
    Finder badge(String count) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(count),
    );

    // The app opens on the contacts.
    _add(c, _jonas, _message());
    await _arrive(tester);
    expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
    expect(badge('1'), findsOneWidget);
    await _leave(tester);
    // The notice goes away by itself.
    expect(find.byType(SnackBar), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Chattar'),
      ),
    );
    await tester.pumpAndSettle();
    _add(c, _sara, _message());
    await _arrive(tester);
    expect(find.byType(SnackBar), findsNothing);
    expect(badge('2'), findsOneWidget);
    expect(find.text('1 nytt meddelande'), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
