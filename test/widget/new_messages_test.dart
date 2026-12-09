// F36: a new message is seen inside the app. A dot and a count in the
// list of chats and on its tab, and a notice at the top in other views.
// Never the text of a message.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/app.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/chat/chats_screen.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/new_message_banner.dart';
import 'package:sha/features/chat/unread.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/home/home_shell.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import 'package:sha/ui/notice_quiet.dart';

import '../support/in_memory_vault.dart';
import '../support/no_screen_lock.dart';
import '../support/phone_language.dart';

final _jonas = PublicIdentity(List.generate(32, (i) => i + 1));
final _sara = PublicIdentity(List.generate(32, (i) => i + 2));

/// Settings fixed for the test, so no vault or Olm is needed.
final class _FixedSettings extends TransportSettingsStore {
  _FixedSettings(this._settings);

  final TransportSettings _settings;

  @override
  Future<TransportSettings> build() async => _settings;
}

/// A transport that has read what was saved, or not.
final class _Transport extends Transport {
  _Transport(super.ref, {required this.restored});

  @override
  final bool restored;

  @override
  void resume() {}
}

ProviderContainer _container({
  bool restored = true,
  Set<String> blocked = const {},
  bool notice = true,
  bool noticeNames = true,
  bool noticeVibrate = false,
}) {
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
      transportProvider.overrideWith(
        (ref) => _Transport(ref, restored: restored),
      ),
      transportSettingsProvider.overrideWith(
        () => _FixedSettings(
          TransportSettings(
            blockedChats: blocked,
            notice: notice,
            noticeNames: noticeNames,
            noticeVibrate: noticeVibrate,
          ),
        ),
      ),
    ],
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
      sentAt: DateTime(2026, 12, 9, 10).add(Duration(seconds: _next)),
      text: 'hej',
      shown: outgoing || shown,
    );

void _add(ProviderContainer c, PublicIdentity who, ChatMessage m) =>
    c.read(messageStoreProvider.notifier).add(who.hash.hex, m);

Future<void> _pump(
  WidgetTester tester,
  ProviderContainer c,
  Widget home,
) async {
  // The settings are read, as when the app has started.
  await c.read(transportSettingsProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildShaTheme(),
        locale: const Locale('sv'),
        home: home,
      ),
    ),
  );
  await tester.pump();
}

final _notice = find.byKey(const ValueKey('new-message-notice'));

/// Takes the app away and lets the notice's timer run out.
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(NewMessageBanner.shownAccessible);
}

/// Lets the notice come after the store has changed.
Future<void> _arrive(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(Duration.zero);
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

  testWidgets('a blocked contact has no new messages', (tester) async {
    final c = _container(blocked: {_jonas.hash.hex});
    await _pump(tester, c, const SizedBox());
    _add(c, _jonas, _message());
    _add(c, _sara, _message());
    expect(c.read(unreadProvider), {_sara.hash.hex: 1});
    await tester.pump(Duration.zero);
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

    expect(find.text('2 nya meddelanden'), findsOneWidget);
    expect(find.text('2 meddelanden'), findsOneWidget);
    expect(find.byKey(const ValueKey('unread-dot')), findsOneWidget);
    // Never the text of a message.
    expect(find.text('hej'), findsNothing);
    await tester.pump(Duration.zero);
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

    testWidgets('says who wrote, never what, and goes away by itself', (
      tester,
    ) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      expect(find.text('Visa'), findsOneWidget);
      expect(find.text('hej'), findsNothing);

      await tester.pump(
        NewMessageBanner.shown - const Duration(milliseconds: 1),
      );
      expect(_notice, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      expect(_notice, findsNothing);
    });

    testWidgets('stays longer with TalkBack', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      await tester.pump(NewMessageBanner.shown);
      expect(_notice, findsOneWidget);
      await tester.pump(NewMessageBanner.shownAccessible);
      expect(_notice, findsNothing);
    });

    testWidgets('says nothing for what this phone sent', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message(outgoing: true));
      await _arrive(tester);
      expect(_notice, findsNothing);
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
      expect(_notice, findsNothing);
    });

    testWidgets('says a message once, not again when another chat changes', (
      tester,
    ) async {
      final c = _container();
      _add(c, _jonas, _message());
      await pumpBanner(tester, c);
      _add(c, _sara, _message(outgoing: true));
      await _arrive(tester);
      expect(_notice, findsNothing);
    });

    testWidgets('says nothing for what was saved before the app was closed', (
      tester,
    ) async {
      final c = _container(restored: false);
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
    });

    testWidgets('says nothing for a blocked contact', (tester) async {
      final c = _container(blocked: {_jonas.hash.hex});
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
    });

    /// What the app asks the phone to do, such as to vibrate.
    List<String> platformCalls(WidgetTester tester) {
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call.method);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      return calls;
    }

    testWidgets('says nothing when it is turned off under Inställningar, '
        'and the phone does not vibrate', (tester) async {
      final calls = platformCalls(tester);
      final c = _container(notice: false, noticeVibrate: true);
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
      expect(calls, isNot(contains('HapticFeedback.vibrate')));
      // The list of chats still counts it.
      expect(c.read(unreadProvider), {_jonas.hash.hex: 1});
    });

    testWidgets('without names it only says that a message came', (
      tester,
    ) async {
      final c = _container(noticeNames: false);
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande'), findsOneWidget);
      expect(find.textContaining('Jonas'), findsNothing);
      await _end(tester);
    });

    testWidgets('vibrates with the notice only when that is chosen, and not '
        'while it is quiet', (tester) async {
      final calls = platformCalls(tester);
      final off = _container();
      await pumpBanner(tester, off);
      _add(off, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);
      expect(calls, isNot(contains('HapticFeedback.vibrate')));
      await _end(tester);

      final quiet = _container(noticeVibrate: true);
      await pumpBanner(tester, quiet, quiet: true);
      _add(quiet, _jonas, _message());
      await _arrive(tester);
      expect(calls, isNot(contains('HapticFeedback.vibrate')));
      await _end(tester);

      final on = _container(noticeVibrate: true);
      await pumpBanner(tester, on);
      _add(on, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);
      expect(calls.where((m) => m == 'HapticFeedback.vibrate'), hasLength(1));
      await _end(tester);
    });

    testWidgets('is near the top, under the bar with the back button', (
      tester,
    ) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      final place = tester.getRect(_notice);
      expect(place.top, greaterThanOrEqualTo(kToolbarHeight));
      expect(place.bottom, lessThan(200));
      await _end(tester);
    });

    testWidgets('a later message keeps it on the screen from then', (
      tester,
    ) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      await tester.pump(const Duration(seconds: 3));
      _add(c, _jonas, _message());
      await _arrive(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(_notice, findsOneWidget, reason: '6 s after the first');
      await tester.pump(const Duration(seconds: 1));
      expect(_notice, findsNothing);
    });

    testWidgets('is swept away upwards', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      await tester.drag(_notice, const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(_notice, findsNothing);
      await _end(tester);
    });

    // The second review of #159: an entry that was never built was left
    // in the overlay for good.
    testWidgets('a message that came while nothing was drawn leaves no '
        'notice behind', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      // The app is in the background: no frames, but the clock goes on.
      _add(c, _jonas, _message());
      await tester.binding.delayed(
        NewMessageBanner.shown + const Duration(seconds: 1),
      );
      await tester.pump();
      expect(_notice, findsNothing);
      expect(find.text('Visa'), findsNothing);
      expect(tester.takeException(), isNull);

      // The next one is as usual.
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Sara'), findsOneWidget);
      await tester.pump(NewMessageBanner.shown);
      expect(_notice, findsNothing);
    });

    testWidgets('no notice while a page is shown to someone else, and one '
        'that is seen is taken away', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);

      // "Min QR", the scanner or the meeting over NFC is opened.
      Navigator.of(tester.element(find.byType(NewMessageBanner))).push(
        MaterialPageRoute<void>(
          builder: (_) => const NoticeQuiet(child: Scaffold()),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(_notice, findsNothing);
      await tester.pumpAndSettle();
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);

      // Closed again: the next message is said.
      Navigator.of(tester.element(find.byType(NoticeQuiet))).pop();
      await tester.pumpAndSettle();
      expect(NoticeQuiet.active, isFalse);
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Sara'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('says nothing while it is told to be quiet', (tester) async {
      final c = _container();
      await pumpBanner(tester, c, quiet: true);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
    });

    testWidgets('says nothing for the chat that is open', (tester) async {
      final c = _container();
      await pumpBanner(tester, c);
      final open = c.listen(chatProvider(_jonas.hash.hex), (_, _) {});
      addTearDown(open.close);
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Sara'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('counts the chats when a second one gets a message while '
        'the notice is seen', (tester) async {
      final c = _container();
      final shown = await pumpBanner(tester, c);
      _add(c, _jonas, _message());
      await tester.pump(const Duration(seconds: 1));
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);
      expect(find.text('Nya meddelanden i 2 chattar'), findsOneWidget);

      await tester.tap(find.text('Visa'));
      await _arrive(tester);
      expect(shown, ['chats']);
      expect(_notice, findsNothing);

      // The next notice starts over.
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Sara'), findsOneWidget);
      await _end(tester);
    });
  });

  // The three pages where the phone is held up to someone else. "Min QR"
  // is also tried in the app below; the scanner needs a camera and the
  // meeting needs NFC.
  test('"Min QR", the scanner and the meeting over NFC are quiet pages', () {
    for (final page in ['my_qr_screen', 'scan_screen', 'nfc_meet_screen']) {
      expect(
        File('lib/features/qr/$page.dart').readAsStringSync(),
        contains('Widget build(BuildContext context) => NoticeQuiet('),
        reason: page,
      );
    }
  });

  group('HomeShell', () {
    Finder tab(String name) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(name),
    );

    testWidgets('the tab counts the new messages, and the list of chats '
        'needs no notice', (tester) async {
      final c = _container();
      await _pump(tester, c, const HomeShell());

      // The app opens on the contacts.
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      expect(tab('1'), findsOneWidget);
      // Read out as words, not only a number.
      expect(tester.widget<Text>(tab('1')).semanticsLabel, '1 nytt meddelande');
      await tester.pump(NewMessageBanner.shown);

      await tester.tap(tab('Chattar'));
      await tester.pumpAndSettle();
      _add(c, _sara, _message());
      // A message in a chat that the list does not show is not counted.
      c.read(messageStoreProvider.notifier).add('unknown', _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
      expect(tab('2'), findsOneWidget);
      expect(find.text('1 nytt meddelande'), findsNWidgets(2));
      await _end(tester);
    });

    testWidgets('a page on top of the list of chats gets the notice', (
      tester,
    ) async {
      final c = _container();
      await _pump(tester, c, const HomeShell());
      await tester.tap(tab('Chattar'));
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.byType(ChatsScreen)))
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
      await tester.pumpAndSettle();
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      await _end(tester);
    });

    // The whole app, with Olm: "Min QR" needs the identity. Needs the
    // native library (tool/build_native_host.sh).
    testWidgets('"Min QR" is shown to someone else: no notice there', (
      tester,
    ) async {
      swedishPhone(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            keyVaultProvider.overrideWithValue(InMemoryVault()),
            appLockPlatformProvider.overrideWithValue(const NoScreenLock()),
          ],
          child: const ShaApp(),
        ),
      );
      Future<void> wait() async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pumpAndSettle();
      }

      await wait();
      await tester.tap(find.text('Fortsätt'));
      await tester.pumpAndSettle();
      // The first round has read what was saved.
      await wait();
      final c = ProviderScope.containerOf(
        tester.element(find.byType(HomeShell)),
      );
      c
          .read(contactsProvider.notifier)
          .add(
            Contact(
              identity: _jonas,
              name: 'Jonas',
              verifiedAt: DateTime(2026, 12),
            ),
          );

      // On the contacts the notice comes.
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(find.text('Nytt meddelande från Jonas'), findsOneWidget);
      await tester.pump(NewMessageBanner.shown);
      expect(_notice, findsNothing);

      await tester.tap(tab('Min QR'));
      await wait();
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsNothing);
      expect(tab('2'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('the notice goes away when the list of chats is chosen, and '
        '"Visa" for several chats shows the list', (tester) async {
      final c = _container();
      await _pump(tester, c, const HomeShell());
      _add(c, _jonas, _message());
      await _arrive(tester);
      expect(_notice, findsOneWidget);
      await tester.tap(tab('Chattar'));
      await tester.pump();
      await tester.pump();
      expect(_notice, findsNothing);

      await tester.tap(tab('Kontakter'));
      await tester.pumpAndSettle();
      _add(c, _jonas, _message());
      _add(c, _sara, _message());
      await _arrive(tester);
      expect(find.text('Nya meddelanden i 2 chattar'), findsOneWidget);
      await tester.tap(find.text('Visa'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
      await _end(tester);
    });

    testWidgets('"Visa" opens the chat', (tester) async {
      final c = _container();
      await _pump(tester, c, const HomeShell());
      _add(c, _jonas, _message());
      await _arrive(tester);
      await tester.tap(find.text('Visa'));
      await tester.pumpAndSettle();
      expect(_notice, findsNothing);
      expect(
        tester.widget<ChatScreen>(find.byType(ChatScreen)).contactId,
        _jonas.hash.hex,
      );
      await _end(tester);
    });
  });
}
