// The owner's decision 2026-12-03: "Min QR" is hidden until the phone's lock
// is given (AppLock.confirm, the same prompt as the app lock), then shown
// only while "Håll in för att visa" is held, hidden when the app leaves the
// front, and shown for 10 seconds by a double tap with TalkBack. The
// phone's prompt is a fake here (FakeLock).
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/features/qr/qr_reveal.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/app_texts.dart';

import 'app_lock_test.dart'
    show FakeLock, FakeSettings, lifecycle, toBackground, toFront;

final qr = find.byType(QrImageView);
final unlockButton = find.text('Lås upp för att visa');
final holdButton = find.text('Håll in för att visa');
final appLocked = find.text('SHA är låst');

/// The card inside the app lock, as on "Min QR", with the app already
/// unlocked.
Future<FakeLock> pumpReveal(
  WidgetTester tester, {
  bool secure = true,
  LockAfter lockAfter = LockAfter.five,
}) async {
  final lock = FakeLock(secure: secure);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLockPlatformProvider.overrideWithValue(lock),
        transportSettingsProvider.overrideWith(() => FakeSettings(lockAfter)),
      ],
      child: MaterialApp(
        theme: ThemeData(extensions: const [ShaColors.dark]),
        locale: const Locale('sv'),
        localizationsDelegates: const [
          AppTexts.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: const [Locale('sv')],
        builder: (context, child) => AppLockGate(child: child!),
        home: const Scaffold(
          body: SingleChildScrollView(child: QrReveal(code: 'shaid:2:test')),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (secure) {
    lock.asked.single.complete(UnlockResult.unlocked);
    await tester.pumpAndSettle();
  }
  return lock;
}

/// Taps "Lås upp för att visa" and answers the phone's prompt.
Future<void> unlockQr(
  WidgetTester tester,
  FakeLock lock, [
  UnlockResult answer = UnlockResult.unlocked,
]) async {
  final before = lock.asked.length;
  await tester.tap(unlockButton);
  await tester.pump();
  expect(lock.asked, hasLength(before + 1));
  lock.asked.last.complete(answer);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hidden until the phone is unlocked, and only while held', (
    tester,
  ) async {
    final lock = await pumpReveal(tester);
    expect(qr, findsNothing);
    expect(find.text('Koden är dold'), findsOneWidget);
    expect(holdButton, findsNothing);

    await unlockQr(tester, lock);
    expect(lock.prompts.last, (
      'Visa din QR-kod',
      'Använd telefonens skärmlås.',
    ));
    expect(qr, findsNothing, reason: 'unlocked, but not held');
    expect(unlockButton, findsNothing);

    final finger = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump();
    expect(qr, findsOneWidget);
    await tester.pump(const Duration(seconds: 30));
    expect(qr, findsOneWidget, reason: 'as long as it is held');

    await finger.up();
    await tester.pump();
    expect(qr, findsNothing, reason: 'hidden at once when let go');

    final again = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump();
    expect(qr, findsOneWidget, reason: 'no new prompt for the next hold');
    await again.cancel();
    await tester.pump();
    expect(qr, findsNothing);
  });

  testWidgets('cancelled: still hidden, and holding shows nothing', (
    tester,
  ) async {
    final lock = await pumpReveal(tester);
    await unlockQr(tester, lock, UnlockResult.cancelled);
    expect(holdButton, findsNothing);
    expect(unlockButton, findsOneWidget);
    final finger = await tester.startGesture(tester.getCenter(unlockButton));
    await tester.pump();
    expect(qr, findsNothing);
    await finger.up();
    await tester.pumpAndSettle();
    lock.asked.last.complete(UnlockResult.cancelled);
    await tester.pumpAndSettle();
    expect(qr, findsNothing);
  });

  testWidgets('an error from the phone keeps it hidden', (tester) async {
    final lock = await pumpReveal(tester);
    lock.failUnlock = StateError('x');
    await tester.tap(unlockButton);
    await tester.pumpAndSettle();
    expect(holdButton, findsNothing);
    expect(qr, findsNothing);
  });

  testWidgets('leaving the front hides it while held', (tester) async {
    final lock = await pumpReveal(tester);
    await unlockQr(tester, lock);
    final finger = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump();
    expect(qr, findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(qr, findsNothing, reason: 'hidden, though the finger is still down');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(qr, findsNothing, reason: 'the old touch does not count again');
    await finger.up();
    await tester.pump();

    // Only inactive: still unlocked, a new hold shows it.
    final again = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump();
    expect(qr, findsOneWidget);
    await again.up();
  });

  testWidgets('the background locks it again, though the app stays open', (
    tester,
  ) async {
    final lock = await pumpReveal(tester);
    await unlockQr(tester, lock);
    await lifecycle(tester, toBackground);
    lock.now += const Duration(seconds: 10);
    await lifecycle(tester, toFront);
    expect(appLocked, findsNothing, reason: 'within the 5 minutes');
    expect(holdButton, findsNothing);
    expect(unlockButton, findsOneWidget);
    expect(qr, findsNothing);
  });

  testWidgets('with TalkBack a double tap shows it for 10 seconds', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final lock = await pumpReveal(tester);
    await unlockQr(tester, lock);

    final node = tester.getSemantics(
      find.bySemanticsLabel('Håll in för att visa'),
    );
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    // TalkBack reads it as "Dubbeltryck för att visa koden i 10 sekunder".
    expect(node.hintOverrides?.onTapHint, 'visa koden i 10 sekunder');
    tester.semantics.tap(find.semantics.byLabel('Håll in för att visa'));
    await tester.pump();
    expect(qr, findsOneWidget);
    expect(
      find.semantics.byLabel(RegExp('^QR-kod med din identitet')),
      findsOne,
    );

    await tester.pump(QrReveal.talkBackTime - const Duration(seconds: 1));
    expect(qr, findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(qr, findsNothing);
    semantics.dispose();
  });

  testWidgets('with TalkBack: hidden at once when the app leaves the front', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final lock = await pumpReveal(tester);
    await unlockQr(tester, lock);

    tester.semantics.tap(find.semantics.byLabel('Håll in för att visa'));
    await tester.pump();
    expect(qr, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(qr, findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 11));
    semantics.dispose();
  });

  testWidgets('no screen lock: nothing to ask with, but still only while '
      'held', (tester) async {
    final lock = await pumpReveal(tester, secure: false);
    expect(qr, findsNothing);
    await tester.tap(unlockButton);
    await tester.pump();
    lock.asked.single.complete(UnlockResult.unavailable);
    await tester.pumpAndSettle();
    expect(qr, findsNothing);
    final finger = await tester.startGesture(tester.getCenter(holdButton));
    await tester.pump();
    expect(qr, findsOneWidget);
    await finger.up();
    await tester.pump();
    expect(qr, findsNothing);
  });

  group('AppLock.confirm (also for NFC later)', () {
    testWidgets('"Direkt": the PIN screen\'s own trip to the background does '
        'not lock the app when it is answered "unlocked"', (tester) async {
      for (final answerFirst in [true, false]) {
        final lock = await pumpReveal(tester, lockAfter: LockAfter.now);
        await tester.tap(unlockButton);
        await tester.pump();
        await lifecycle(tester, toBackground);
        if (answerFirst) {
          lock.asked.last.complete(UnlockResult.unlocked);
          await tester.pump();
          await lifecycle(tester, toFront);
        } else {
          for (final s in toFront) {
            tester.binding.handleAppLifecycleStateChanged(s);
          }
          await tester.pump();
          lock.asked.last.complete(UnlockResult.unlocked);
          await tester.pumpAndSettle();
        }
        expect(appLocked, findsNothing, reason: 'answerFirst: $answerFirst');
        expect(lock.asked, hasLength(2), reason: 'no second prompt');
        expect(holdButton, findsOneWidget, reason: 'answerFirst: $answerFirst');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('"Direkt": cancelled in the background locks the app as '
        'usual', (tester) async {
      final lock = await pumpReveal(tester, lockAfter: LockAfter.now);
      await tester.tap(unlockButton);
      await tester.pump();
      await lifecycle(tester, toBackground);
      lock.asked.last.complete(UnlockResult.cancelled);
      await tester.pump();
      await lifecycle(tester, toFront);
      expect(appLocked, findsOneWidget);
      expect(lock.asked, hasLength(3), reason: 'the app lock asks');
    });

    testWidgets('an unlock away does not carry over to the next trip', (
      tester,
    ) async {
      final lock = await pumpReveal(tester, lockAfter: LockAfter.now);
      await tester.tap(unlockButton);
      await tester.pump();
      await lifecycle(tester, toBackground);
      lock.asked.last.complete(UnlockResult.unlocked);
      await tester.pump();
      await lifecycle(tester, toFront);
      expect(appLocked, findsNothing);

      await lifecycle(tester, toBackground);
      await lifecycle(tester, toFront);
      expect(appLocked, findsOneWidget);
    });

    testWidgets('only one prompt at a time, and none while locked', (
      tester,
    ) async {
      final lock = await pumpReveal(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(QrReveal)),
      );
      final appLock = container.read(appLockProvider.notifier);
      final first = appLock.confirm(title: 'a', text: 'b');
      final second = appLock.confirm(title: 'a', text: 'b');
      await tester.pump();
      expect(lock.asked, hasLength(2), reason: 'no second prompt');
      expect(await second, UnlockResult.cancelled);
      lock.asked.last.complete(UnlockResult.unlocked);
      expect(await first, UnlockResult.unlocked);
      expect(lock.asked, hasLength(2));

      await lifecycle(tester, toBackground);
      lock.now += const Duration(minutes: 6);
      await lifecycle(tester, toFront);
      expect(appLocked, findsOneWidget);
      final whileLocked = appLock.confirm(title: 'a', text: 'b');
      await tester.pump();
      expect(lock.asked, hasLength(3), reason: 'only the app lock asked');
      expect(await whileLocked, UnlockResult.cancelled);
    });
  });
}
