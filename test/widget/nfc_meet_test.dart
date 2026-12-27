// NFC at the meeting (F31, 0026): the button and the page, with the phone's
// lock and the Android side faked. The exchange between two real phones is
// in docs/testprotokoll.md; the frame and the new code per attempt are in
// test/features/nfc_meeting_test.dart.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/features/lock/app_lock.dart';
import 'package:sha/features/qr/nfc_meet_screen.dart';
import 'package:sha/features/qr/nfc_meeting.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/app_texts.dart';

import 'app_lock_test.dart' show FakeLock, FakeSettings;

final button = find.text('Håll ihop telefonerna');
final underButton = find.text(
  'Håll bara ihop telefonen med den du ser framför dig. Kameran är '
  'säkrast: NFC kan avlyssnas på nära håll.',
);
final backToBack = find.text('Håll telefonerna rygg mot rygg.');

class FakeNfc implements NfcPlatform {
  FakeNfc(this.current);

  NfcState current;
  NfcListener? listener;
  int starts = 0;
  int stops = 0;
  int settings = 0;

  @override
  Future<NfcState> state() async => current;

  @override
  Future<void> start(List<Uint8List> commands, NfcListener listener) async {
    starts++;
    this.listener = listener;
  }

  @override
  Future<void> update(List<Uint8List> commands) async {}

  @override
  Future<void> stop(NfcListener owner) async => stops++;

  @override
  Future<void> openSettings() async => settings++;
}

Future<(FakeLock, FakeNfc)> pumpButton(
  WidgetTester tester, {
  NfcState state = NfcState.on,
}) async {
  final lock = FakeLock();
  final nfc = FakeNfc(state);
  var made = 0;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLockPlatformProvider.overrideWithValue(lock),
        transportSettingsProvider.overrideWith(
          () => FakeSettings(LockAfter.five),
        ),
        nfcPlatformProvider.overrideWithValue(nfc),
        nfcCodeMakerProvider.overrideWithValue(
          () async => 'shaid:2:${'A' * 127}${made++}',
        ),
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
        home: const Scaffold(body: NfcMeetButton()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // The app lock at start.
  lock.asked.single.complete(UnlockResult.unlocked);
  await tester.pumpAndSettle();
  return (lock, nfc);
}

/// Taps the button and answers the phone's prompt.
Future<void> tapAndUnlock(
  WidgetTester tester,
  FakeLock lock, [
  UnlockResult answer = UnlockResult.unlocked,
]) async {
  final before = lock.asked.length;
  await tester.tap(button);
  await tester.pump();
  await tester.pump();
  expect(lock.asked, hasLength(before + 1), reason: 'the phone\'s lock first');
  lock.asked.last.complete(answer);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no button on a phone without NFC', (tester) async {
    await pumpButton(tester, state: NfcState.unsupported);
    expect(button, findsNothing);
    expect(underButton, findsNothing);
  });

  testWidgets('the button and the owner\'s text under it', (tester) async {
    await pumpButton(tester);
    expect(button, findsOneWidget);
    expect(underButton, findsOneWidget);
  });

  testWidgets('NFC is not turned on without the phone\'s lock', (tester) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock, UnlockResult.cancelled);
    expect(backToBack, findsNothing);
    expect(nfc.starts, 0);
  });

  testWidgets('with NFC off in the phone: a way to the settings, no prompt', (
    tester,
  ) async {
    final (lock, nfc) = await pumpButton(tester, state: NfcState.off);
    final before = lock.asked.length;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(lock.asked, hasLength(before));
    expect(find.textContaining('NFC är avstängt'), findsOneWidget);
    await tester.tap(find.text('Inställningar'));
    await tester.pumpAndSettle();
    expect(nfc.settings, 1);
    expect(nfc.starts, 0);
  });

  testWidgets('after the lock: NFC on, and off when the page closes', (
    tester,
  ) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock);
    expect(backToBack, findsOneWidget);
    expect(nfc.starts, 1);
    expect(find.text('Stängs av om 60 s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Stängs av om 55 s'), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(backToBack, findsNothing);
    expect(nfc.stops, greaterThan(0));
  });

  testWidgets('after 60 seconds the page closes and says so', (tester) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock);
    nfc.listener!.onStopped(NfcStop.timeout);
    await tester.pumpAndSettle();
    expect(backToBack, findsNothing);
    expect(
      find.text('Ingen telefon hittades. Försök igen eller visa QR-koden.'),
      findsOneWidget,
    );
  });

  testWidgets('in the background the page closes; a new tap asks again', (
    tester,
  ) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock);
    nfc.listener!.onStopped(NfcStop.background);
    await tester.pumpAndSettle();
    expect(backToBack, findsNothing);
    await tapAndUnlock(tester, lock);
    expect(nfc.starts, 2);
  });

  testWidgets('an outcome while the page closes does not close Min QR too', (
    tester,
  ) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock);
    final listener = nfc.listener!;
    await tester.tap(find.text('Avbryt'));
    await tester.pump();
    expect(nfc.stops, greaterThan(0), reason: 'NFC off at once');
    listener.onStopped(NfcStop.timeout);
    await tester.pumpAndSettle();
    expect(backToBack, findsNothing);
    expect(button, findsOneWidget, reason: 'the page under it is still there');
  });

  testWidgets('a broken attempt says so and keeps NFC on', (tester) async {
    final (lock, nfc) = await pumpButton(tester);
    await tapAndUnlock(tester, lock);
    nfc.listener!.onRead(2, [
      Uint8List.fromList([1, 0x90, 0]),
    ]);
    await tester.pumpAndSettle();
    expect(
      find.text('Bytet blev inte klart. Håll ihop telefonerna igen.'),
      findsOneWidget,
    );
    expect(nfc.stops, 0);
  });
}
