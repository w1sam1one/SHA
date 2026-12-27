// A chat that is open under another page, or behind the lock, has not shown
// anything (granskningen 2026-12-27).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/chat/chat_text_draft.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/new_message_banner.dart';
import 'package:sha/features/chat/unread.dart';
import 'package:sha/features/contacts/contact_screen.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/home/home_shell.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/features/profile/contact_profiles.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/in_memory_vault.dart';
import '../support/no_screen_lock.dart';

final _jonas = PublicIdentity(List.generate(32, (i) => i + 1));
final _sara = PublicIdentity(List.generate(32, (i) => i + 2));

final class _FixedSettings extends TransportSettingsStore {
  @override
  Future<TransportSettings> build() async => const TransportSettings(
    readReceipts: true,
    history: HistoryLength.none, // "Spara inte"
  );
}

final class _Transport extends Transport {
  _Transport(super.ref);
  final List<String> read = [];
  @override
  bool get restored => true;
  @override
  void resume() {}
  @override
  void sendSoon() {}

  /// Holds a failed message until the test lets go of it.
  final reloaded = Completer<void>();
  @override
  Future<void> reloadSaved() => reloaded.future;
  @override
  Future<void> noteRead(
    String contactId, {
    Iterable<String> texts = const [],
    Iterable<String> files = const [],
  }) async => read.addAll(texts);
}

final class _Olm implements OlmService {
  final List<String> shown = [];
  @override
  Future<void> markShown(String id, {bool keep = false}) async =>
      shown.add('$id sparas=$keep');
  @override
  Future<OlmFailureCounts> failureCounts(List<int> peer) async =>
      const OlmFailureCounts();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final class _Crypto implements CryptoService {
  _Crypto(this.olm);
  @override
  final OlmService olm;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

var _next = 0;
ChatMessage _message() => ChatMessage(
  id: 'm${_next++}',
  outgoing: false,
  sentAt: DateTime(2026, 12, 9, 10).add(Duration(seconds: _next)),
  text: 'hej $_next',
  shown: false,
  savedId: 's$_next',
  asksReceipt: true,
);

typedef _Setup = ({ProviderContainer c, _Olm olm, _Transport Function() t});

/// A phone with a screen lock. The lock is refused after the first time.
final class _ScreenLock implements AppLockPlatform {
  int asked = 0;
  Duration now = Duration.zero;
  @override
  Future<bool> canLock() async => true;
  @override
  Future<UnlockResult> unlock({
    required String title,
    required String text,
  }) async => asked++ == 0 ? UnlockResult.unlocked : UnlockResult.cancelled;
  @override
  Future<Duration> elapsed() async => now;
  @override
  Future<int> boots() async => 1;
}

Future<_Setup> _app(WidgetTester tester, {_ScreenLock? lock}) async {
  final olm = _Olm();
  late _Transport transport;
  final c = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      cryptoServiceProvider.overrideWithValue(_Crypto(olm)),
      keyProtectionProvider.overrideWith(
        (ref) async => throw UnimplementedError(),
      ),
      appLockPlatformProvider.overrideWithValue(lock ?? const NoScreenLock()),
      transportProvider.overrideWith((ref) => transport = _Transport(ref)),
      transportSettingsProvider.overrideWith(_FixedSettings.new),
      contactProfilesProvider.overrideWith(_NoProfiles.new),
    ],
    retry: (_, _) => null,
  );
  addTearDown(c.dispose);
  final contacts = c.read(contactsProvider.notifier);
  for (final (id, name) in [(_jonas, 'Jonas'), (_sara, 'Sara')]) {
    contacts.add(
      Contact(identity: id, name: name, verifiedAt: DateTime(2026, 12)),
    );
  }
  await c.read(transportSettingsProvider.future);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildShaTheme(),
        locale: const Locale('sv'),
        builder: lock == null ? null : (_, child) => AppLockGate(child: child!),
        home: const HomeShell(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (c: c, olm: olm, t: () => transport);
}

final class _NoProfiles extends ContactProfiles {
  @override
  Future<void> get ready async {}
}

final _notice = find.byKey(const ValueKey('new-message-notice'));

Future<void> _arrive(WidgetTester tester, ProviderContainer c) async {
  c.read(messageStoreProvider.notifier).add(_jonas.hash.hex, _message());
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 10));
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(NewMessageBanner.shownAccessible);
}

int _unread(_Setup a) => a.c.read(unreadProvider)[_jonas.hash.hex] ?? 0;

Finder get _shell => find.byType(HomeShell);

Future<void> _openJonas(WidgetTester tester) async {
  ChatScreen.open(tester.element(_shell), _jonas.hash.hex).ignore();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('under the contact page: said, unread and no receipt, until '
      'the chat is back', (tester) async {
    final a = await _app(tester);
    await _openJonas(tester);
    ContactScreen.open(
      tester.element(find.byType(ChatScreen)),
      _jonas.hash.hex,
    ).ignore();
    await tester.pumpAndSettle();
    await _arrive(tester, a.c);
    expect(_notice, findsOneWidget);
    expect(_unread(a), 1);
    expect([...a.olm.shown, ...a.t().read], isEmpty);

    Navigator.of(tester.element(find.byType(ContactScreen))).pop();
    await tester.pumpAndSettle();
    expect(_unread(a), 0);
    expect(a.olm.shown.single, endsWith('sparas=false'));
    expect(a.t().read, hasLength(1));
    await _end(tester);
  });

  testWidgets('"Visa" moves a chat that is open under another one to the '
      'front', (tester) async {
    final a = await _app(tester);
    await _openJonas(tester);
    await tester.enterText(find.byType(TextField), 'halvskrivet');
    a.c.read(messageStoreProvider.notifier).add(_sara.hash.hex, _message());
    await tester.pump();
    await tester.tap(find.text('Visa'));
    await tester.pumpAndSettle();
    a.olm.shown.clear();
    a.t().read.clear();
    await _arrive(tester, a.c);
    expect(_notice, findsOneWidget);
    expect((_unread(a), a.t().read.length), (1, 0));

    await tester.tap(find.text('Visa'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen, skipOffstage: false), findsNWidgets(2));
    expect((_unread(a), a.t().read.length), (0, 1));
    expect(find.text('halvskrivet'), findsOneWidget);
    // Back goes to the other chat, and then home.
    Navigator.of(tester.element(find.byType(ChatScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Sara'), findsWidgets);
    Navigator.of(tester.element(find.byType(ChatScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen, skipOffstage: false), findsNothing);
    await _end(tester);
  });

  testWidgets('the app in the background: nothing is shown until it is '
      'back', (tester) async {
    final a = await _app(tester);
    await _openJonas(tester);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    a.c.read(messageStoreProvider.notifier).add(_jonas.hash.hex, _message());
    await tester.pump(const Duration(milliseconds: 10));
    expect((_unread(a), a.olm.shown.length, a.t().read.length), (1, 0, 0));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect((_unread(a), a.t().read.length), (0, 1));
    await _end(tester);
  });

  Future<void> away(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  void back(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('the app comes back locked: nothing is shown or receipted '
      'behind the lock', (tester) async {
    final lock = _ScreenLock();
    final a = await _app(tester, lock: lock);
    await _openJonas(tester);
    await away(tester);
    // It was already on its way when the app was left.
    a.c.read(messageStoreProvider.notifier).add(_jonas.hash.hex, _message());
    lock.now = const Duration(hours: 1);
    back(tester);
    await tester.pumpAndSettle();
    expect(a.c.read(appLockProvider), AppLockState.locked);
    expect((_unread(a), a.olm.shown.length, a.t().read.length), (1, 0, 0));
    await _end(tester);
  });

  testWidgets('the app comes back before the lock time: the chat shows it, '
      'also when no frame was drawn meanwhile', (tester) async {
    final lock = _ScreenLock();
    final a = await _app(tester, lock: lock);
    await _openJonas(tester);
    await away(tester);
    a.c.read(messageStoreProvider.notifier).add(_jonas.hash.hex, _message());
    back(tester);
    await tester.pumpAndSettle();
    expect(a.c.read(appLockProvider), AppLockState.open);
    expect((_unread(a), a.t().read.length), (0, 1));
    await _end(tester);
  });

  testWidgets('a message while the notification shade is down: no notice '
      'over its own chat when it is up again', (tester) async {
    final a = await _app(tester);
    await _openJonas(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _arrive(tester, a.c);
    expect((_unread(a), a.t().read.length), (1, 0));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(_unread(a), 0);
    expect(_notice, findsNothing);
    await _end(tester);
  });

  testWidgets('"Visa" with a dialog over that chat closes the dialog', (
    tester,
  ) async {
    final a = await _app(tester);
    await _openJonas(tester);
    showDialog<void>(
      context: tester.element(find.byType(ChatScreen)),
      builder: (_) => const AlertDialog(content: Text('fråga')),
    ).ignore();
    await tester.pumpAndSettle();
    await _arrive(tester, a.c);
    expect(_unread(a), 1);
    ChatScreen.open(
      tester.element(find.byType(AlertDialog)),
      _jonas.hash.hex,
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.text('fråga', skipOffstage: false), findsNothing);
    expect(find.byType(ChatScreen, skipOffstage: false), findsOneWidget);
    expect(_unread(a), 0);
    await _end(tester);
  });

  for (final removed in [false, true]) {
    testWidgets('a message that fails after the chat is closed is '
        '${removed ? 'gone with a removed contact' : 'there next time'}', (
      tester,
    ) async {
      final a = await _app(tester);
      final id = _jonas.hash.hex;
      await _openJonas(tester);
      await tester.enterText(find.byType(TextField), 'kom inte iväg');
      await tester.tap(find.byTooltip('Skicka'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(ChatScreen))).pop();
      await tester.pumpAndSettle();
      if (removed) a.c.read(contactsProvider.notifier).remove(id);
      a.t().reloaded.complete();
      await tester.pumpAndSettle();
      expect(
        a.c.read(chatTextDraftProvider(id)),
        removed ? isEmpty : 'kom inte iväg',
      );
      await _end(tester);
    });
  }

  testWidgets('what is written and not sent is kept when the chat closes, '
      'and goes when the chats are deleted', (tester) async {
    final a = await _app(tester);
    await _openJonas(tester);
    await tester.enterText(find.byType(TextField), 'halvskrivet');
    Navigator.of(tester.element(find.byType(ChatScreen))).pop();
    await tester.pumpAndSettle();
    await _openJonas(tester);
    expect(find.text('halvskrivet'), findsOneWidget);
    a.c.invalidate(chatTextDraftProvider);
    await tester.pumpAndSettle();
    expect(find.text('halvskrivet'), findsNothing);
    await _end(tester);
  });
}
