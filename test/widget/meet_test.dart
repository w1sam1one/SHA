// F33, 0029: the meeting with `shaid:3` in the app. A code is scanned (or
// comes over NFC), the sheet shows the check code over both whole codes,
// and the contact and the meeting's key are saved only after a yes.
// OGRANSKAT (0029). Needs the native library (tool/build_native_host.sh).
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/onboarding/identity_controller.dart';
import 'package:sha/features/qr/contact_code.dart';
import 'package:sha/features/qr/met_contact.dart';
import 'package:sha/features/qr/my_qr_screen.dart';
import 'package:sha/features/qr/scan_screen.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/ui/hash_format.dart';

import '../crypto/olm_service_cases.dart';
import '../support/in_memory_vault.dart';

final class _Settings extends TransportSettingsStore {
  @override
  Future<TransportSettings> build() async => const TransportSettings();
}

final _own = PublicIdentity(List.generate(32, (i) => i + 7));

/// The app under test: a page with one button that hands [code] to
/// [addMetContact], as the scanner and the NFC page do.
final class _App {
  _App(this.tester, {this.oldCodes = true});

  final WidgetTester tester;
  final bool oldCodes;
  late final ProviderContainer container;
  String code = '';
  String? sent;
  final List<String> errors = [];
  MetContact? met;
  int done = 0;

  OlmService get olm => container.read(cryptoServiceProvider).olm;

  final vault = InMemoryVault();

  /// The phone's own meeting codes in the saved state.
  List<Object?> get savedCodes =>
      ((jsonDecode(utf8.decode(vault.values['olm.state.v1']!))
              as Map<String, Object?>)['codes']
          as List?) ??
      const [];

  Future<void> start() async {
    container = ProviderContainer(
      overrides: [
        keyVaultProvider.overrideWithValue(vault),
        transportSettingsProvider.overrideWith(_Settings.new),
        ownIdentityProvider.overrideWithValue(_own),
        oldCodesProvider.overrideWithValue(oldCodes),
      ],
    );
    addTearDown(container.dispose);
    await tester.runAsync(olm.ensureAccount);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildShaTheme(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () async {
                  met = await addMetContact(
                    context,
                    ref,
                    code,
                    showError: errors.add,
                    sentText: sent,
                  );
                  done++;
                },
                child: const Text('skanna'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Lets the native calls end, and the page settle.
  Future<void> settle() async {
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> scan(String text, {String? sentText}) async {
    code = text;
    sent = sentText;
    await tester.tap(find.text('skanna'));
    await settle();
  }

  Future<void> answer(String button) async {
    await tester.tap(find.text(button));
    await settle();
  }

  Future<T> run<T>(Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;
}

Future<Person> _peer(WidgetTester tester) async =>
    (await tester.runAsync(() => Person().start()))!;

void _digitsShown(String code) {
  for (final line in verificationCodeLines(code)) {
    expect(find.text(line), findsOneWidget);
  }
}

void main() {
  testWidgets('a new contact: the check code over both codes, a name, and '
      'the meeting is saved after the yes', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final first = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    await app.scan(first.text);
    expect(app.errors, isEmpty);
    expect(find.text('Ny kontakt hittad'), findsOneWidget);
    expect(find.textContaining('också skanna din QR-kod'), findsOneWidget);
    // No fingerprint of a key: it would not be the one Bob's phone shows
    // as his identity. The check code is what they compare.
    expect(find.text(shortHash(PublicIdentity(bob.key).hash)), findsNothing);
    // Nothing is saved while the sheet is open.
    expect(await app.run(app.olm.contacts), isEmpty);
    await tester.enterText(find.byType(TextField), 'Bob');
    await tester.pump();
    await app.answer('Ja, lägg till');
    expect(app.met!.isNew, isTrue);
    expect(app.met!.contact.name, 'Bob');
    final saved = app.container.read(contactsProvider).single.olm!;
    expect(saved.addressingKey, isNull);
    expect(saved.meeting, OlmMeetingState.unconfirmed);
    // The phone now shows the reply, and Bob gets the same digits from it.
    final reply = await app.run(app.olm.showMeetingCode);
    expect(reply.isReply, isTrue);
    final atBob = await app.run(() => bob.olm.scanMeetingCode(reply.text));
    expect(atBob.verificationCode, reply.verificationCode);
    expect(atBob.peerHasOurCode, isTrue);
  });

  testWidgets('"Stämmer inte" saves nothing, and the code can be scanned '
      'again', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final first = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    await app.scan(first.text);
    await app.answer('Stämmer inte');
    expect(app.done, 1);
    expect(app.met, isNull);
    expect(await app.run(app.olm.contacts), isEmpty);
    expect(app.container.read(contactsProvider), isEmpty);
    // The own code that was made for the scan is gone from the vault.
    expect(app.savedCodes, isEmpty);
    // No reply to show: the pairing was dropped.
    expect((await app.run(app.olm.showMeetingCode)).isReply, isFalse);
    await app.scan(first.text);
    expect(app.errors, isEmpty);
    expect(find.text('Ny kontakt hittad'), findsOneWidget);
  });

  testWidgets('a reply code: the other phone has this one already, so the '
      'sheet does not ask for a scan back', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final shown = await app.run(() => app.olm.showMeetingCode(fresh: true));
    final atBob = await app.run(() => bob.olm.scanMeetingCode(shown.text));
    await app.run(
      () => bob.olm.acceptMeeting(atBob, name: 'A', metAt: DateTime.utc(2026)),
    );
    final reply = await app.run(bob.olm.showMeetingCode);
    expect(reply.isReply, isTrue);
    await app.scan(reply.text);
    expect(find.text('Ny kontakt hittad'), findsOneWidget);
    expect(find.textContaining('också skanna'), findsNothing);
    _digitsShown(atBob.verificationCode);
  });

  testWidgets('a contact that is met again: no name is asked for, and the '
      'yes saves the meeting', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final first = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    await app.scan(first.text);
    await tester.enterText(find.byType(TextField), 'Bob');
    await tester.pump();
    await app.answer('Ja, lägg till');
    final again = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    await app.scan(again.text);
    expect(find.text('Nytt möte med Bob'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(
      find.textContaining('Den nya nyckeln gäller först när båda har skannat'),
      findsOneWidget,
    );
    await app.answer('Ja, spara');
    expect(app.met!.isNew, isFalse);
    expect(app.met!.contact.name, 'Bob');
    expect(app.container.read(contactsProvider), hasLength(1));
  });

  testWidgets('codes that are refused, each with its own text', (tester) async {
    final app = _App(tester, oldCodes: false);
    await app.start();
    final bob = await _peer(tester);
    final carol = await _peer(tester);
    // The phone's own code.
    final own = await app.run(() => app.olm.showMeetingCode(fresh: true));
    await app.scan(own.text);
    // A reply to someone else's code.
    final other = await app.run(() => carol.olm.showMeetingCode(fresh: true));
    final atBob = await app.run(() => bob.olm.scanMeetingCode(other.text));
    await app.run(
      () => bob.olm.acceptMeeting(atBob, name: 'C', metAt: DateTime.utc(2026)),
    );
    final reply = await app.run(bob.olm.showMeetingCode);
    await app.scan(reply.text);
    // A damaged code.
    await app.scan('${own.text.substring(0, own.text.length - 1)}!');
    // The old code without a secret is not read outside the debug build.
    final bundle = await app.run(carol.olm.publishBundle);
    await app.scan(ContactCode.encode(bundle, _own));
    expect(app.errors, [
      'Det där är din egen kod.',
      'Koden hör inte till det här mötet. Visa era koder igen och skanna '
          'varandra på nytt.',
      'Koden verkar vara skadad. Skanna igen.',
      'Koden kommer från en äldre version av SHA. Be den andra uppdatera '
          'appen.',
    ]);
    expect(find.text('Ny kontakt hittad'), findsNothing);
    expect(await app.run(app.olm.contacts), isEmpty);
  });

  testWidgets('over NFC the code that was sent is the one paired, and the '
      'sheet does not ask for a scan back', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final sent = await app.run(() => app.olm.showMeetingCode(fresh: true));
    // A newer code of the phone's own, which must not be the one used.
    await app.run(() => app.olm.showMeetingCode(fresh: true));
    final got = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    final atBob = await app.run(
      () => bob.olm.scanMeetingCode(sent.text, sentText: got.text),
    );
    await app.scan(got.text, sentText: sent.text);
    expect(find.textContaining('också skanna'), findsNothing);
    _digitsShown(atBob.verificationCode);
  });

  testWidgets('Min QR after a scan: the reply, its check code and "Ny kod"', (
    tester,
  ) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    final first = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    await app.scan(first.text);
    await tester.enterText(find.byType(TextField), 'Bob');
    await tester.pump();
    await app.answer('Ja, lägg till');
    // Tall enough for the whole page.
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app.container,
        child: MaterialApp(theme: buildShaTheme(), home: const MyQrScreen()),
      ),
    );
    await app.settle();
    expect(find.textContaining('svar till den du nyss skannade'), findsOne);
    final reply = await app.run(app.olm.showMeetingCode);
    _digitsShown(reply.verificationCode!);
    expect(find.textContaining('Koden är hemlig'), findsOneWidget);
    // No name on the screen: others may see it.
    expect(find.textContaining('Bob'), findsNothing);
    // "Kopiera koden" (debug only) gives a code without the secret, in
    // the old format: nothing secret on the clipboard.
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.tap(find.byTooltip('Kopiera koden som text'));
    await app.settle();
    expect(copied, startsWith('shaid:2:'));
    expect(copied, hasLength(136));
    await tester.ensureVisible(find.text('Ny kod'));
    final before = app.savedCodes.length;
    await tester.tap(find.text('Ny kod'));
    await tester.pump();
    // The reply is off the screen at once, also while the new code is made.
    expect(find.textContaining('svar till den du nyss skannade'), findsNothing);
    await app.settle();
    expect(find.textContaining('svar till den du nyss skannade'), findsNothing);
    expect(find.text('Ny kod'), findsNothing);
    // A new, free code of the phone's own was made and saved.
    expect(app.savedCodes, hasLength(before + 1));
  });

  testWidgets('Min QR, back from the scanner after a scan: the code on the '
      'screen is now the reply', (tester) async {
    final app = _App(tester);
    await app.start();
    final bob = await _peer(tester);
    tester.view.physicalSize = const Size(1080, 4000);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app.container,
        child: MaterialApp(theme: buildShaTheme(), home: const MyQrScreen()),
      ),
    );
    await app.settle();
    expect(find.textContaining('svar till den du nyss skannade'), findsNothing);
    await tester.tap(find.text('Skanna en kontakts kod'));
    await app.settle();
    // What the scanner does after a scan and a yes, while it is open.
    final first = await app.run(() => bob.olm.showMeetingCode(fresh: true));
    final pending = await app.run(() => app.olm.scanMeetingCode(first.text));
    await app.run(
      () => app.olm.acceptMeeting(
        pending,
        name: 'Bob',
        metAt: DateTime.utc(2026),
      ),
    );
    expect(find.byType(ScanScreen), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await app.settle();
    expect(find.textContaining('svar till den du nyss skannade'), findsOne);
    _digitsShown(pending.verificationCode);
    expect(find.text('Ny kod'), findsOneWidget);
  });

  testWidgets('a damaged old code outside the debug build is still called '
      'an older version', (tester) async {
    final app = _App(tester, oldCodes: false);
    await app.start();
    await app.scan('shaid:2:trasig');
    expect(app.errors, [
      'Koden kommer från en äldre version av SHA. Be den andra uppdatera '
          'appen.',
    ]);
  });

  test('the old code is read in the debug build only', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(oldCodesProvider), kDebugMode);
  });
}
