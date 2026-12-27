// F17: Inställningar as one page per area. Integritet (the keyboard, the
// lock, 0011 2026-11-30), Historik with "För alltid" last (0010,
// 2026-11-30), Chattar with "Radera alla chattar", and Om SHA with the
// version, the fingerprint and the licenses.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/app_info/app_signature.dart';
import 'package:sha/features/app_info/app_version.dart';
import 'package:sha/features/settings/about_page.dart';
import 'package:sha/features/settings/background_settings_page.dart';
import 'package:sha/features/settings/chats_settings_page.dart';
import 'package:sha/features/settings/history_settings_page.dart';
import 'package:sha/features/settings/privacy_settings_page.dart';
import 'package:sha/features/settings/server_settings_page.dart';
import 'package:sha/features/settings/notice_settings_page.dart';
import 'package:sha/features/settings/settings_screen.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';
import 'package:sha/l10n/technical_sv.dart';

import '../support/in_memory_vault.dart';

/// Settings in memory. [saved] records each save.
final class _RecordingSettings extends TransportSettingsStore {
  _RecordingSettings([this.initial = const TransportSettings()]);

  final TransportSettings initial;
  final List<TransportSettings> saved = [];

  @override
  Future<TransportSettings> build() async => initial;

  @override
  Future<void> save(TransportSettings settings) async {
    saved.add(settings);
    state = AsyncData(settings);
  }

  @override
  Future<void> change(TransportSettings Function(TransportSettings) to) async =>
      save(to(await future));
}

final class _RecordingTransport extends Transport {
  _RecordingTransport(super.ref);

  int deletes = 0;

  /// What [tryServer] answers, and the addresses it was asked about.
  ServerStatus answers = ServerStatus.ok;
  final List<Uri> tried = [];

  @override
  Future<ServerStatus> tryServer(Uri server) async {
    tried.add(server);
    return answers;
  }

  @override
  Future<void> deleteAllChats() async => deletes++;

  final List<String> deletedContacts = [];

  @override
  Future<void> deleteContact(Contact contact) async =>
      deletedContacts.add(contact.name);
}

final class _Version implements AppVersionPlatform {
  _Version(this.answer);

  final Future<AppVersion> Function() answer;

  @override
  Future<AppVersion> read() => answer();
}

final class _Signature implements AppSignaturePlatform {
  @override
  Future<AppSignature> read() async => const AppSignature(
    sha256: [
      'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89:'
          'AB:CD:EF:01:23:45:67:89:AB:CD:EF:01:23:45:67:89',
    ],
    debuggable: false,
  );
}

const sv = SvTexts();

Future<({_RecordingSettings settings, ProviderContainer container})> pump(
  WidgetTester tester,
  Widget home, {
  Future<AppVersion> Function()? version,
  TransportSettings initial = const TransportSettings(),
}) async {
  final settings = _RecordingSettings(initial);
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(() => settings),
      transportProvider.overrideWith(_RecordingTransport.new),
      appVersionPlatformProvider.overrideWithValue(
        _Version(
          version ?? () async => const AppVersion(name: '1.0.0', code: 1),
        ),
      ),
      appSignaturePlatformProvider.overrideWithValue(_Signature()),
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
  return (settings: settings, container: container);
}

void main() {
  testWidgets('the server entry says the host and how often (F19)', (
    tester,
  ) async {
    await pump(
      tester,
      const SettingsScreen(),
      initial: TransportSettings(
        server: Uri.parse('https://server.example.se'),
        interval: FetchInterval.sixty,
      ),
    );
    expect(find.text('server.example.se · varje timme'), findsOneWidget);
  });

  testWidgets('one entry per area, each opening its page', (tester) async {
    await pump(tester, const SettingsScreen());
    for (final (title, page) in [
      (sv.serverTitle, ServerSettingsPage),
      (sv.privacyTitle, PrivacySettingsPage),
      (sv.noticeTitle, NoticeSettingsPage),
      (sv.backgroundTitle, BackgroundSettingsPage),
      (sv.historyTitle, HistorySettingsPage),
      (sv.chatsTitle, ChatsSettingsPage),
      (sv.aboutTitle, AboutPage),
    ]) {
      await tester.scrollUntilVisible(find.text(title), 100);
      await tester.pumpAndSettle();
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
      expect(find.byType(page), findsOneWidget, reason: title);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    // One entry more since F37: the list no longer fits, so each is
    // scrolled to.
    await tester.scrollUntilVisible(find.text(sv.serverTitle), -100);
    expect(find.text('Ingen server är inställd'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('30 dagar'), 100);
    expect(find.text('30 dagar'), findsOneWidget);
  });

  testWidgets('Server och hämtning: the six choices, what "Direkt" means, a '
      'value of its own with at least a minute, and the warning when it is '
      'too often for the contacts (F19, F25c)', (tester) async {
    final (:settings, :container) = await pump(
      tester,
      const ServerSettingsPage(),
    );
    for (final i in FetchInterval.values) {
      await tester.scrollUntilVisible(
        find.text(sv.fetchInterval(i)),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(sv.fetchInterval(i)), findsOneWidget, reason: i.name);
    }
    expect(FetchInterval.values, hasLength(6));
    expect(find.text('Direkt (medan appen är öppen)'), findsOneWidget);
    expect(
      find.text(
        'Appen håller en fråga öppen hos servern och hämtar alla dina '
        'brevlådor i samma fråga. Nya meddelanden hämtas så fort servern har '
        'dem, medan appen är öppen. Servern ser då att brevlådorna hör ihop, '
        'även om din IP-adress ändras, och det gäller också dina kontakters '
        'brevlådor till dig.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Med alla val utom "Direkt" hämtas varje brevlåda för sig, vid en '
        'slumpad tid.',
      ),
      findsOneWidget,
    );
    // A value of its own: 59 is refused, 90 is saved.
    final custom = find.byType(RadioListTile<FetchInterval>).last;
    await tester.ensureVisible(custom);
    await tester.pumpAndSettle();
    await tester.tap(custom);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Antal sekunder, minst 60'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '59');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(
      find.text('Skriv ett antal sekunder, från 60 till 86 400 (ett dygn).'),
      findsOneWidget,
    );
    expect(settings.saved, isEmpty);
    await tester.enterText(find.byType(TextField).last, '90');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.interval, FetchInterval.custom);
    expect(settings.saved.last.fetchEvery, const Duration(seconds: 90));
    expect(find.text('Var 90:e sekund'), findsOneWidget);
    // Cancelled: nothing changes.
    await tester.ensureVisible(find.text('Ändra eget värde'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ändra eget värde'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '600');
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.fetchEvery, const Duration(seconds: 90));
    // Changed again with its own button, which TalkBack reaches too: a
    // chosen radio does not answer a second tap.
    final edit = find.text('Ändra eget värde');
    await tester.ensureVisible(edit);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '120');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.fetchEvery, const Duration(minutes: 2));

    // "Direkt" is one call for up to 85 contacts: no warning.
    final direct = find.text('Direkt (medan appen är öppen)');
    await tester.ensureVisible(direct);
    await tester.pumpAndSettle();
    await tester.tap(direct);
    await tester.pumpAndSettle();
    expect(settings.saved.last.interval, FetchInterval.direct);
    for (var i = 0; i < 40; i++) {
      container
          .read(contactsProvider.notifier)
          .add(
            Contact(
              identity: PublicIdentity(
                List.generate(32, (j) => (j + i * 7) & 0xff),
              ),
              name: 'K$i',
              verifiedAt: DateTime(2026),
            ),
          );
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('hämtar appen mer sällan'), findsNothing);
    // Every minute with 40 contacts: too often, and the page says so.
    final minute = find.text('Varje minut');
    await tester.ensureVisible(minute);
    await tester.pumpAndSettle();
    await tester.tap(minute);
    await tester.pumpAndSettle();
    final warning = find.text(
      'Appen hämtar 120 brevlådor åt dina kontakter och håller '
      'sig under serverns gräns på 120 anrop i minuten från samma '
      'IP-adress, som du kan dela med andra på samma nät eller VPN. Därför '
      'hämtar appen mer sällan än du har valt: ungefär var 72:a sekund.',
    );
    await tester.scrollUntilVisible(
      warning,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(warning, findsOneWidget);
  });

  testWidgets('Server och hämtning: what is saved while a dialog is open is '
      'not undone (kodgranskningen 2026-12-07)', (tester) async {
    final (:settings, container: _) = await pump(
      tester,
      const ServerSettingsPage(),
      initial: const TransportSettings(tor: true),
    );
    await tester.scrollUntilVisible(
      find.text('Orbots port: 8118'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Ändra port'));
    await tester.pumpAndSettle();
    await settings.change((s) => s.withProfileSentTo('a' * 64));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '9150',
    );
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.torPort, 9150);
    expect(settings.saved.last.profileSentTo, {'a' * 64});
  });

  testWidgets('the server entry says "direkt" for the fast choice', (
    tester,
  ) async {
    await pump(
      tester,
      const SettingsScreen(),
      initial: TransportSettings(
        server: Uri.parse('https://server.example.se'),
        interval: FetchInterval.direct,
      ),
    );
    expect(find.text('server.example.se · direkt'), findsOneWidget);
  });

  testWidgets('Server och hämtning: an address without https is refused '
      'with the reason, and a good one is saved', (tester) async {
    final (:settings, container: _) = await pump(
      tester,
      const ServerSettingsPage(),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'http://server.example.se',
    );
    await tester.tap(find.text('Spara adressen'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Skriv serverns adress, till exempel https://server.example.se. '
        'Adressen måste börja med https://.',
      ),
      findsOneWidget,
    );
    expect(settings.saved, isEmpty);
    await tester.enterText(find.byType(TextField).first, 'server.example.se');
    await tester.tap(find.text('Spara adressen'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.server, Uri.parse('https://server.example.se'));
    expect(find.text('Adressen är sparad.'), findsOneWidget);
  });

  testWidgets('Server och hämtning: another address is asked about when '
      'there are contacts, and an empty field removes it (F39)', (
    tester,
  ) async {
    final old = Uri.parse('https://server.example.se');
    final (:settings, :container) = await pump(
      tester,
      const ServerSettingsPage(),
      initial: TransportSettings(server: old),
    );
    expect(find.text(sv.serverSame), findsOneWidget);
    Future<void> save(String address) async {
      await tester.enterText(find.byType(TextField).first, address);
      await tester.tap(find.text(sv.serverSave));
      await tester.pumpAndSettle();
    }

    // Nobody to lose yet.
    await save('ett.example.se');
    expect(settings.saved.single.server, Uri.parse('https://ett.example.se'));

    container
        .read(contactsProvider.notifier)
        .add(
          Contact(
            identity: PublicIdentity(List.generate(32, (i) => i)),
            name: 'Jonas',
            verifiedAt: DateTime(2026, 12),
          ),
        );
    await save('ett.example.se');
    expect(find.text(sv.serverChangeTitle), findsNothing, reason: 'the same');
    settings.saved.clear();
    await save('två.example.se');
    expect(find.text(sv.serverChangeText), findsOneWidget);
    await tester.tap(find.text(sv.cancel));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);
    await save('tva.example.se');
    await tester.tap(find.text(sv.serverChange));
    await tester.pumpAndSettle();
    expect(settings.saved.single.server, Uri.parse('https://tva.example.se'));

    await save('');
    expect(find.text(sv.serverRemoveText), findsOneWidget);
    await tester.tap(find.text(sv.serverRemove));
    await tester.pumpAndSettle();
    expect(settings.saved.last.server, isNull);
    expect(settings.saved.last.interval, settings.initial.interval);
  });

  testWidgets('Server och hämtning: "Prova anslutningen" asks the address in '
      'the field, saves nothing and says what it found (F39)', (tester) async {
    final (:settings, :container) = await pump(
      tester,
      const ServerSettingsPage(),
    );
    final transport = container.read(transportProvider) as _RecordingTransport;
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'server.example.se');
    for (final (answer, says) in [
      (ServerStatus.ok, sv.serverAnswers),
      (ServerStatus.unavailable, sv.serverNoAnswer),
      (ServerStatus.noTor, sv.torNoOrbot),
      (ServerStatus.busy, sv.serverTryLater),
    ]) {
      transport.answers = answer;
      await tester.tap(find.text(sv.serverTry));
      await tester.pumpAndSettle();
      expect(find.text(says), findsOneWidget, reason: '$answer');
    }
    expect(transport.tried.toSet(), {Uri.parse('https://server.example.se')});
    expect(settings.saved, isEmpty);
    // What was said was about the address that was there.
    await tester.enterText(field, 'annan.example.se');
    await tester.pumpAndSettle();
    expect(find.text(sv.serverTryLater), findsNothing);
  });

  testWidgets('Server och hämtning: Tor is off from the start, the text says '
      'what it does, and turning it on is saved (F28, 0019)', (tester) async {
    final (:settings, container: _) = await pump(
      tester,
      const ServerSettingsPage(),
    );
    final choice = find.widgetWithText(
      SwitchListTile,
      'Använd Tor (kräver Orbot)',
    );
    await tester.scrollUntilVisible(
      choice,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<SwitchListTile>(choice).value, isFalse);
    expect(
      find.text(
        'När det här är på går appens trafik till servern genom Orbot och '
        'Tor-nätet. Servern ser då en adress i Tor-nätet i stället för din '
        'IP-adress. Den ser fortfarande när du skickar och hämtar, och hur '
        'stora paketen är. Är Orbot inte igång skickar och hämtar appen '
        'ingenting.',
      ),
      findsOneWidget,
    );
    // The port is shown only when Tor is chosen.
    expect(find.text('Orbots port: 8118'), findsNothing);
    expect(find.text('Ändra port'), findsNothing);

    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(settings.saved, hasLength(1));
    expect(settings.saved.last.tor, isTrue);
    expect(settings.saved.last.torPort, 8118);
    expect(tester.widget<SwitchListTile>(choice).value, isTrue);
    expect(find.text('Orbots port: 8118'), findsOneWidget);

    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(settings.saved.last.tor, isFalse);
    expect(find.text('Orbots port: 8118'), findsNothing);
  });

  testWidgets('Server och hämtning: Orbot\'s port must be a number from 1 to '
      '65535, and a good one is saved with Tor still on (F28, 0019)', (
    tester,
  ) async {
    final (:settings, container: _) = await pump(
      tester,
      const ServerSettingsPage(),
      initial: const TransportSettings(tor: true),
    );
    // The line with the port, so that it and the button under it show.
    await tester.scrollUntilVisible(
      find.text('Orbots port: 8118'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Ändra port'));
    await tester.pumpAndSettle();
    expect(find.text('Orbots port'), findsOneWidget);
    expect(find.text('Ett tal från 1 till 65535'), findsOneWidget);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(field).controller!.text, '8118');
    for (final bad in ['0', '65536', '-1', 'x', '', '8118.5']) {
      await tester.enterText(field, bad);
      await tester.tap(find.text('Spara'));
      await tester.pumpAndSettle();
      expect(
        find.text('Skriv ett tal från 1 till 65535.'),
        findsOneWidget,
        reason: bad,
      );
      expect(settings.saved, isEmpty, reason: bad);
    }
    await tester.enterText(field, '9050');
    await tester.tap(find.text('Spara'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(settings.saved, hasLength(1));
    expect(settings.saved.last.torPort, 9050);
    expect(settings.saved.last.tor, isTrue);
    expect(find.text('Orbots port: 9050'), findsOneWidget);

    // "Avbryt" saves nothing.
    await tester.tap(find.text('Ändra port'));
    await tester.pumpAndSettle();
    await tester.enterText(field, '1234');
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(settings.saved, hasLength(1));
    expect(find.text('Orbots port: 9050'), findsOneWidget);
  });

  testWidgets('Integritet: the incognito keyboard is on from the start, and '
      'the lock offers at once, 1, 5 and 15 minutes, 5 chosen', (tester) async {
    final (:settings, container: _) = await pump(
      tester,
      const PrivacySettingsPage(),
    );
    expect(find.text(sv.keyboardText), findsOneWidget);
    expect(find.text(sv.lockText), findsOneWidget);
    final keyboard = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Inkognitotangentbord'),
    );
    expect(keyboard.value, isTrue);
    for (final label in [
      'Direkt',
      'Efter 1 minut',
      'Efter 5 minuter',
      'Efter 15 minuter',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      tester
          .widget<RadioGroup<LockAfter>>(find.byType(RadioGroup<LockAfter>))
          .groupValue,
      LockAfter.five,
    );

    await tester.tap(find.text('Inkognitotangentbord'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.incognitoKeyboard, isFalse);
    await tester.tap(find.text('Direkt'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.lockAfter, LockAfter.now);
    expect(settings.saved.last.incognitoKeyboard, isFalse);
  });

  testWidgets('Integritet: read receipts are off from the start, the text '
      'says what they show and to whom, and turning them on is saved (0031)', (
    tester,
  ) async {
    final (:settings, container: _) = await pump(
      tester,
      const PrivacySettingsPage(),
    );
    expect(find.text('Läskvitton'), findsOneWidget);
    expect(find.text(sv.readReceiptsText), findsOneWidget);
    expect(sv.readReceiptsText, contains('Av från början'));
    expect(sv.readReceiptsText, contains('också har slagit på det'));
    final receipts = find.widgetWithText(SwitchListTile, sv.readReceipts);
    expect(tester.widget<SwitchListTile>(receipts).value, isFalse);
    await tester.ensureVisible(receipts);
    await tester.tap(find.text(sv.readReceipts));
    await tester.pumpAndSettle();
    expect(settings.saved.last.readReceipts, isTrue);
    expect(settings.saved.last.incognitoKeyboard, isTrue);
  });

  testWidgets('Notiser i appen: the notice is on with names and without '
      'vibration, and without the notice the other two cannot be chosen', (
    tester,
  ) async {
    final (:settings, container: _) = await pump(
      tester,
      const NoticeSettingsPage(),
    );
    expect(find.text(sv.noticeText), findsOneWidget);
    SwitchListTile tile(String title) => tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, title),
    );
    expect(tile('Visa en ruta för nya meddelanden').value, isTrue);
    expect(tile('Visa vem som skrev').value, isTrue);
    expect(tile('Vibrera kort').value, isFalse);

    await tester.tap(find.text('Visa vem som skrev'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.noticeNames, isFalse);
    await tester.tap(find.text('Vibrera kort'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.noticeVibrate, isTrue);
    expect(settings.saved.last.noticeNames, isFalse);
    expect(settings.saved.last.notice, isTrue);

    await tester.tap(find.text('Visa en ruta för nya meddelanden'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.notice, isFalse);
    // What was chosen is kept, but cannot be changed now.
    expect(settings.saved.last.noticeVibrate, isTrue);
    expect(tile('Visa vem som skrev').onChanged, isNull);
    expect(tile('Vibrera kort').onChanged, isNull);
    final saves = settings.saved.length;
    await tester.tap(find.text('Vibrera kort'));
    await tester.pumpAndSettle();
    expect(settings.saved, hasLength(saves));
  });

  testWidgets('Historik: the five choices with "För alltid" last and the '
      'owner\'s text, 30 days chosen, and a choice is saved', (tester) async {
    final (:settings, container: _) = await pump(
      tester,
      const HistorySettingsPage(),
    );
    expect(find.text(sv.historyIntro), findsOneWidget);
    final labels = tester
        .widgetList<RadioListTile<HistoryLength>>(
          find.byType(RadioListTile<HistoryLength>),
        )
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(labels, ['Spara inte', '7 dagar', '30 dagar', '1 år', 'För alltid']);
    expect(
      find.text(
        'Meddelandena sparas krypterade på telefonen tills du raderar dem '
        'själv, under Chattar.',
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<RadioGroup<HistoryLength>>(
            find.byType(RadioGroup<HistoryLength>),
          )
          .groupValue,
      HistoryLength.month,
    );
    await tester.tap(find.text('För alltid'));
    await tester.pumpAndSettle();
    expect(settings.saved.single.history, HistoryLength.forever);
  });

  testWidgets('Chattar: "Radera alla chattar" asks first; "Avbryt" removes '
      'nothing, "Radera" removes', (tester) async {
    final (settings: _, :container) = await pump(
      tester,
      const ChatsSettingsPage(),
    );
    final transport = container.read(transportProvider) as _RecordingTransport;
    final button = find.widgetWithText(OutlinedButton, 'Radera alla chattar');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(sv.deleteAllConfirmTitle), findsOneWidget);
    expect(find.text(sv.deleteAllConfirmText), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(transport.deletes, 0);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Radera'));
    await tester.pumpAndSettle();
    expect(transport.deletes, 1);
    expect(find.text(sv.deleteAllDone), findsOneWidget);
  });

  testWidgets('Chattar: blocking a contact asks first; unblocking does not '
      '(F17)', (tester) async {
    final (:settings, :container) = await pump(
      tester,
      const ChatsSettingsPage(),
    );
    final peer = PublicIdentity(List.generate(32, (i) => i + 7));
    container
        .read(contactsProvider.notifier)
        .add(
          Contact(identity: peer, name: 'Jonas', verifiedAt: DateTime(2026)),
        );
    await tester.pumpAndSettle();
    expect(find.text(sv.blockText), findsOneWidget);
    final jonas = find.widgetWithText(SwitchListTile, 'Jonas');
    await tester.scrollUntilVisible(jonas, 100);
    // TalkBack says what the switch does, not only the name (review of #98).
    expect(find.bySemanticsLabel(RegExp('^Blockera Jonas')), findsOneWidget);
    await tester.tap(jonas);
    await tester.pumpAndSettle();
    expect(find.text(sv.blockTitle('Jonas')), findsOneWidget);
    expect(find.text(sv.blockConfirm('Jonas')), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(settings.saved, isEmpty);

    await tester.tap(jonas);
    await tester.pumpAndSettle();
    // Something else is saved while the dialog is open: blocking keeps it
    // (review of #98).
    final now = await container.read(transportSettingsProvider.future);
    await container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(theme: ThemeChoice.dark));
    await tester.tap(find.widgetWithText(TextButton, 'Blockera'));
    await tester.pumpAndSettle();
    expect(settings.saved.last.isBlocked(peer.hash.hex), isTrue);
    expect(settings.saved.last.theme, ThemeChoice.dark);

    await tester.tap(jonas);
    await tester.pumpAndSettle();
    expect(find.text(sv.blockTitle('Jonas')), findsNothing);
    expect(settings.saved.last.isBlocked(peer.hash.hex), isFalse);
  });

  testWidgets('Chattar: "Radera en kontakt" asks first; "Avbryt" removes '
      'nothing, "Radera" removes (F17)', (tester) async {
    final (settings: _, :container) = await pump(
      tester,
      const ChatsSettingsPage(),
    );
    final transport = container.read(transportProvider) as _RecordingTransport;
    container
        .read(contactsProvider.notifier)
        .add(
          Contact(
            identity: PublicIdentity(List.generate(32, (i) => i + 7)),
            name: 'Jonas',
            verifiedAt: DateTime(2026),
          ),
        );
    await tester.pumpAndSettle();
    expect(find.text(sv.deleteContactText), findsOneWidget);
    final button = find.byTooltip('Radera Jonas');
    await tester.scrollUntilVisible(button, 100);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(sv.deleteContactTitle('Jonas')), findsOneWidget);
    expect(find.text(sv.deleteContactConfirm('Jonas')), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(transport.deletedContacts, isEmpty);

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Radera'));
    await tester.pumpAndSettle();
    expect(transport.deletedContacts, ['Jonas']);
    expect(find.text(sv.deleteContactDone('Jonas')), findsOneWidget);
  });

  testWidgets('Om SHA: the version, the fingerprint and the licenses', (
    tester,
  ) async {
    await pump(tester, const AboutPage());
    expect(find.text('1.0.0 (1)'), findsOneWidget);
    expect(find.text(technicalSv.signatureTitle), findsOneWidget);
    expect(find.text('Licenser'), findsOneWidget);
    expect(find.text('Teknisk information'), findsOneWidget);
  });

  testWidgets('Om SHA: a version that cannot be read says so', (tester) async {
    final hold = Completer<AppVersion>();
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const AboutPage(), version: () => hold.future);
    expect(find.text(sv.versionReading), findsOneWidget);
    hold.completeError(StateError('not a version'));
    await tester.pumpAndSettle();
    expect(find.text(sv.versionUnreadable), findsOneWidget);
  });

  test('the version from Android is checked before it is shown', () {
    expect(
      AppVersion.parse(const {'name': '1.2.3', 'code': 7}).label,
      '1.2.3 (7)',
    );
    for (final bad in [
      const <String, Object>{},
      const {'name': '1.2', 'code': 7},
      const {'name': '1.2.3', 'code': '7'},
      const {'name': '1.2.3-x', 'code': 7},
    ]) {
      expect(() => AppVersion.parse(bad), throwsStateError, reason: '$bad');
    }
  });
}
