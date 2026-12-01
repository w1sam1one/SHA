// F24a and F24b, 0015 item 1: "Om dig" under Inställningar, with the
// user's own name (at most 40 characters) and picture. Saving either gives
// the profile a new number, which is what sends it to the contacts.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/features/profile/own_image.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/profile/profile_image.dart';
import 'package:sha/features/profile/profile_picture.dart';
import 'package:sha/features/settings/about_you_page.dart';
import 'package:sha/features/settings/settings_screen.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';
import '../support/test_jpeg.dart';

final class _Settings extends TransportSettingsStore {
  _Settings(this.initial);

  final TransportSettings initial;
  final List<TransportSettings> saved = [];

  /// The next save fails, as when the vault cannot be written.
  bool failNext = false;

  @override
  Future<TransportSettings> build() async => initial;

  @override
  Future<void> save(TransportSettings settings) async {
    if (failNext) {
      failNext = false;
      throw StateError('trasigt');
    }
    saved.add(settings);
    state = AsyncData(settings);
  }

  @override
  Future<void> change(TransportSettings Function(TransportSettings) to) async {
    final next = to(state.value!);
    if (!identical(next, state.value)) await save(next);
  }
}

/// The phone's chooser: gives [next] when [done] completes, or at once.
final class _Chooser implements ProfileImagePlatform {
  Uint8List? next;
  bool fail = false;
  Completer<void>? done;
  int opened = 0;

  @override
  Future<Uint8List?> pick() async {
    opened++;
    await done?.future;
    if (fail) throw const ProfileImageException();
    return next;
  }

  @override
  Future<Uint8List> remake(Uint8List original) => throw UnimplementedError();
}

final _chooser = _Chooser();

const sv = SvTexts();
final _now = DateTime.utc(2026, 12, 1, 10, 30, 15, 250);

Future<_Settings> _pump(
  WidgetTester tester,
  Widget home, {
  TransportSettings initial = const TransportSettings(),
}) async {
  final settings = _Settings(initial);
  _chooser
    ..next = null
    ..fail = false
    ..done = null
    ..opened = 0;
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(() => settings),
      transportClockProvider.overrideWithValue(() => _now),
      profileImagePlatformProvider.overrideWithValue(_chooser),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
  return settings;
}

void main() {
  testWidgets('the page says what happens to the name and the picture, in '
      'the words of 0015', (tester) async {
    await _pump(tester, const AboutYouPage());
    expect(find.text('Om dig'), findsOneWidget);
    expect(
      find.text(
        'Ditt namn och din bild skickas krypterade till dina kontakter. '
        'Servern kan inte läsa dem. Båda är frivilliga.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Ett nytt namn eller en ny bild skickas till dina kontakter inom '
        'ungefär en timme medan appen är öppen, annars nästa gång du öppnar '
        'den. De får det när de öppnar sin app. Tar du bort namnet eller '
        'bilden skickas det också.',
      ),
      findsOneWidget,
    );
    expect(find.text('Ditt namn'), findsOneWidget);
  });

  testWidgets('a name is saved cleaned, with number 1 and the time of the '
      'change', (tester) async {
    final settings = await _pump(tester, const AboutYouPage());
    await tester.enterText(find.byType(TextField), '  Sara  ');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    final saved = settings.saved.single;
    expect(saved.profileName, 'Sara');
    expect(saved.profileSerial, 1);
    expect(saved.profileChangedAt, DateTime.utc(2026, 12, 1, 10, 30, 15));
    expect(find.text('Namnet är sparat.'), findsOneWidget);
    // The field shows what was kept.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Sara',
    );
  });

  testWidgets('the same name again saves nothing, and a new one raises the '
      'number', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    expect(find.text('Sara'), findsOneWidget);
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    expect(find.text('Namnet är sparat.'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Sara S');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, 'Sara S');
    expect(settings.saved.single.profileSerial, 2);
  });

  testWidgets('a save that fails keeps what was typed, and the next save '
      'stores it (review of #119)', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    settings.failNext = true;
    await tester.enterText(find.byType(TextField), 'Sara S');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    expect(find.text(sv.errorGeneric), findsOneWidget);
    expect(find.text('Namnet är sparat.'), findsNothing);
    expect(find.text('Sara S'), findsOneWidget);

    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, 'Sara S');
    expect(find.text('Sara S'), findsOneWidget);
    expect(find.text('Namnet är sparat.'), findsOneWidget);
  });

  testWidgets('removing the name is saved too', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, '');
    expect(settings.saved.single.profileSerial, 2);
  });

  testWidgets('the field stops at 40 characters, counted as the name is '
      'kept', (tester) async {
    final settings = await _pump(tester, const AboutYouPage());
    final forty = 'a' * Profile.maxNameLength;
    await tester.enterText(find.byType(TextField), forty);
    await tester.enterText(find.byType(TextField), '${forty}b');
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      forty,
    );
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileName, forty);
  });

  testWidgets('the field follows the keyboard setting (F17)', (tester) async {
    await _pump(tester, const AboutYouPage());
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .enableIMEPersonalizedLearning,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings(incognitoKeyboard: false),
    );
    expect(
      tester
          .widget<TextField>(find.byType(TextField))
          .enableIMEPersonalizedLearning,
      isTrue,
    );
  });

  testWidgets('Inställningar shows the name, or that there is none, and '
      'opens the page', (tester) async {
    await _pump(tester, const SettingsScreen());
    expect(find.text('Inget namn'), findsOneWidget);
    await tester.tap(find.text('Om dig'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutYouPage), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      const SettingsScreen(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Inget namn'), findsNothing);
  });

  // F24b: the picture.
  const underPicture =
      'Appen gör om bilden innan den sparas. Den blir mindre, och '
      'platsuppgifter och annan information i bildfilen följer inte med.';
  const whenRemoved =
      'Dina kontakter får veta att du har tagit bort bilden. Den som redan '
      'har fått den kan ha sparat den, till exempel genom att fotografera '
      'skärmen.';

  testWidgets('a chosen picture is saved at once with the next number, and '
      'shown, with the words of 0015 under it', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileName('Sara', _now),
    );
    expect(find.text('Din bild'), findsOneWidget);
    expect(find.text(underPicture), findsOneWidget);
    expect(find.byType(ProfilePicture), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Ingen bild',
      ),
      findsOneWidget,
    );
    expect(find.text('Ta bort bilden'), findsNothing);

    _chooser.next = testJpeg(padding: 50);
    await tester.tap(find.text('Välj bild'));
    await tester.pumpAndSettle();
    final saved = settings.saved.single;
    expect(saved.profileImage, _chooser.next);
    expect(saved.profileName, 'Sara');
    expect(saved.profileSerial, 2);
    expect(saved.profileSentTo, isEmpty);
    expect(find.byType(ProfilePicture), findsOneWidget);
    expect(find.text('Byt bild'), findsOneWidget);
    expect(find.text('Ta bort bilden'), findsOneWidget);
  });

  testWidgets('closing the chooser without a picture changes nothing', (
    tester,
  ) async {
    final settings = await _pump(tester, const AboutYouPage());
    await tester.tap(find.text('Välj bild'));
    await tester.pumpAndSettle();
    expect(_chooser.opened, 1);
    expect(settings.saved, isEmpty);
    expect(find.byType(ProfilePicture), findsNothing);
  });

  testWidgets('removing the picture asks first, in the words of 0015, and '
      'is saved with the next number', (tester) async {
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileImage(testJpeg(), _now),
    );
    expect(find.byType(ProfilePicture), findsOneWidget);
    await tester.tap(find.text('Ta bort bilden'));
    await tester.pumpAndSettle();
    expect(find.text('Ta bort bilden?'), findsOneWidget);
    expect(find.text(whenRemoved), findsOneWidget);
    await tester.tap(find.text(sv.cancel));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    expect(find.byType(ProfilePicture), findsOneWidget);

    await tester.tap(find.text('Ta bort bilden'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Ta bort bilden').last);
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileImage, isNull);
    expect(settings.saved.single.profileSerial, 2);
    expect(find.byType(ProfilePicture), findsNothing);
  });

  testWidgets('a picture that cannot be used, or not saved, says so and '
      'keeps the one before', (tester) async {
    final before = testJpeg();
    final settings = await _pump(
      tester,
      const AboutYouPage(),
      initial: const TransportSettings().withProfileImage(before, _now),
    );
    const failed = 'Det gick inte att använda bilden. Välj en annan.';
    _chooser.fail = true;
    await tester.tap(find.text('Byt bild'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(settings.saved, isEmpty);

    // The vault cannot be written: other words (the picture was fine),
    // and nothing of the error.
    _chooser
      ..fail = false
      ..next = testJpeg(padding: 50);
    settings.failNext = true;
    await tester.tap(find.text('Byt bild'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(find.text(sv.errorGeneric), findsOneWidget);
    expect(find.textContaining('trasigt'), findsNothing);
    expect(settings.saved, isEmpty);

    // The next try that works takes the words away.
    await tester.tap(find.text('Byt bild'));
    await tester.pumpAndSettle();
    expect(find.text(sv.errorGeneric), findsNothing);
    expect(settings.saved.single.profileImage, _chooser.next);

    // A failure is not shown again when the page is opened anew.
    _chooser.fail = true;
    await tester.tap(find.text('Byt bild'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AboutYouPage)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AboutYouPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
  });

  testWidgets('while the chooser is open nothing else can be changed, and '
      'it is opened once', (tester) async {
    final settings = await _pump(tester, const AboutYouPage());
    _chooser
      ..done = Completer<void>()
      ..next = testJpeg();
    await tester.tap(find.text('Välj bild'));
    await tester.pump();
    // Shown as working, since the chooser may take its time.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Välj bild'), warnIfMissed: false);
    await tester.enterText(find.byType(TextField), 'Sara');
    await tester.tap(find.text(sv.save), warnIfMissed: false);
    await tester.pump();
    expect(_chooser.opened, 1);
    expect(settings.saved, isEmpty);

    _chooser.done!.complete();
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileImage, isNotNull);
    // Now the name can be saved, and the picture stays.
    await tester.tap(find.text(sv.save));
    await tester.pumpAndSettle();
    expect(settings.saved.last.profileName, 'Sara');
    expect(settings.saved.last.profileImage, isNotNull);
  });

  // The chooser puts the app in the background. If the app locks then,
  // the page is closed (AppLockGate): the picture is saved all the same.
  testWidgets('a picture chosen while the page was closed is still saved', (
    tester,
  ) async {
    final settings = await _pump(tester, const AboutYouPage());
    _chooser
      ..done = Completer<void>()
      ..next = testJpeg();
    await tester.tap(find.text('Välj bild'));
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AboutYouPage)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SizedBox()),
      ),
    );
    expect(settings.saved, isEmpty);
    _chooser.done!.complete();
    await tester.pumpAndSettle();
    expect(settings.saved.single.profileImage, _chooser.next);
    expect(container.read(ownImageProvider), OwnImageState.idle);
  });
}
