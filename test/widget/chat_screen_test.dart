import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/chat/notice_texts.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/in_memory_vault.dart';

const _noServer =
    'Ingen server är inställd än. Meddelanden sparas och skickas när du har '
    'skrivit in serverns adress under Inställningar.';

/// Settings fixed for the test, so no vault or Olm is needed.
final class _FixedSettings extends TransportSettingsStore {
  _FixedSettings(this._settings);

  final TransportSettings _settings;

  final List<TransportSettings> saved = [];

  @override
  Future<TransportSettings> build() async => _settings;

  @override
  Future<void> save(TransportSettings settings) async {
    saved.add(settings);
    state = AsyncData(settings);
  }
}

Future<ProviderContainer> _pumpChat(
  WidgetTester tester, {
  ServerStatus status = ServerStatus.ok,
  Uri? server,
  bool incognitoKeyboard = true,
  Set<String> monochromeChats = const {},
  Set<String> blockedChats = const {},
}) async {
  final container = ProviderContainer(
    overrides: [
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      transportSettingsProvider.overrideWith(
        () => _FixedSettings(
          TransportSettings(
            server: server,
            incognitoKeyboard: incognitoKeyboard,
            monochromeChats: monochromeChats,
            blockedChats: blockedChats,
          ),
        ),
      ),
    ],
  );
  container.read(serverStatusProvider.notifier).set(status);
  addTearDown(container.dispose);
  final peer = PublicIdentity(List.generate(32, (i) => i + 1));
  container
      .read(contactsProvider.notifier)
      .add(
        Contact(
          identity: peer,
          name: 'Jonas',
          verifiedAt: DateTime(2026, 10, 12),
        ),
      );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildShaTheme(),
        home: ChatScreen(contactId: peer.hash.hex),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

final _peerId = PublicIdentity(List.generate(32, (i) => i + 1)).hash.hex;

void main() {
  testWidgets('a blocked contact: the chat says so and has no input (F17)', (
    tester,
  ) async {
    await _pumpChat(tester, blockedChats: {_peerId});
    expect(
      find.text(
        'Du har blockerat Jonas. Appen hämtar inga meddelanden från Jonas och '
        'skickar inga. Du avblockerar under Inställningar › Chattar.',
      ),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.byTooltip('Skicka'), findsNothing);
  });

  testWidgets('"Svartvitt" shows the chat in the black and white palette, '
      'and the menu saves the choice for this chat only (F18)', (tester) async {
    BuildContext field() => tester.element(find.text('Skriv ett meddelande'));
    final container = await _pumpChat(tester);
    expect(field().sha, ShaColors.dark);

    await tester.tap(find.byTooltip('Chattens tema'));
    await tester.pumpAndSettle();
    expect(find.text('Standard'), findsOneWidget);
    await tester.tap(find.text('Svartvitt'));
    await tester.pumpAndSettle();
    final saved = await container.read(transportSettingsProvider.future);
    expect(saved.monochromeChats, {_peerId});
    expect(field().sha, ShaColors.monochrome);

    await tester.pumpWidget(const SizedBox());
    await _pumpChat(tester, monochromeChats: {_peerId});
    expect(field().sha, ShaColors.monochrome);
    await tester.pumpWidget(const SizedBox());
    await _pumpChat(tester, monochromeChats: {'ab' * 32});
    expect(field().sha, ShaColors.dark);
  });

  testWidgets('the incognito keyboard: on from the start, and off when the '
      'user turns it off (F17)', (tester) async {
    await _pumpChat(tester);
    TextField field() => tester.widget<TextField>(find.byType(TextField));
    expect(field().enableIMEPersonalizedLearning, isFalse);
    await tester.pumpWidget(const SizedBox());
    await _pumpChat(tester, incognitoKeyboard: false);
    expect(field().enableIMEPersonalizedLearning, isTrue);
  });

  testWidgets('without a server address the chat says so', (tester) async {
    await _pumpChat(tester);
    expect(find.text(_noServer), findsOneWidget);
    expect(
      find.text('Meddelanden är krypterade. Bara du och Jonas kan läsa dem.'),
      findsOneWidget,
    );
    expect(find.text('Skriv ett meddelande'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
  });

  testWidgets('the server texts of 0004 §10, and none when all is well', (
    tester,
  ) async {
    final container = await _pumpChat(
      tester,
      server: Uri.parse('https://server.example.se'),
    );
    expect(find.text(_noServer), findsNothing, reason: 'review S1');
    expect(find.text(NoticeTexts.serverBusy), findsNothing);

    container.read(serverStatusProvider.notifier).set(ServerStatus.busy);
    await tester.pump();
    expect(
      find.text('Servern är upptagen. Appen försöker igen om en stund.'),
      findsOneWidget,
    );

    // "Full" is shown only in a chat with a message waiting: none here.
    container.read(serverStatusProvider.notifier).set(ServerStatus.full);
    await tester.pump();
    expect(find.text(NoticeTexts.serverFull), findsNothing);

    container.read(serverStatusProvider.notifier).set(ServerStatus.unavailable);
    await tester.pump();
    expect(find.text(NoticeTexts.serverFull), findsNothing);
  });

  testWidgets('the header states verified in person with the date', (
    tester,
  ) async {
    await _pumpChat(tester);
    expect(find.text('Verifierad i person · Möttes 12 okt'), findsOneWidget);
    // The AppBar title merges its children into one spoken header, so the
    // badge and the tag are read as parts of the same label.
    final handle = tester.ensureSemantics();
    final header = _label(tester.getSemantics(find.byType(AppBar)));
    handle.dispose();
    expect(header, contains('Verifierad i person, möttes 12 okt'));
    expect(
      RegExp('Verifierad i person').allMatches(header),
      hasLength(2),
      reason: 'badge + tag: $header',
    );
  });

  testWidgets('"Teknisk information" says what the app lock does and does '
      'not do, and lists what does not exist yet', (tester) async {
    await _pumpChat(tester);
    await tester.tap(find.text('Teknisk information'));
    await tester.pumpAndSettle();
    const lockLimit =
        'Låset döljer skärmen. Nyckeln i Android Keystore kräver ännu inte '
        'att du har låst upp appen.';
    await tester.scrollUntilVisible(
      find.text(lockLimit),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('App-låset'), findsOneWidget);
    expect(find.text(lockLimit), findsOneWidget);
    // The time is the user's choice (F17, 0011 2026-11-30).
    expect(
      find.textContaining(
        'bakgrunden så länge du har valt under Inställningar › Integritet, '
        'från början 5 minuter.',
      ),
      findsOneWidget,
    );
    const backup =
        'Ingen säkerhetskopia. Tappar du telefonen måste ni träffas och '
        'skanna varandras QR-koder på nytt.';
    await tester.scrollUntilVisible(
      find.text(backup),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Finns inte än'), findsOneWidget);
    expect(find.text('Inget app-lås med biometri eller PIN.'), findsNothing);
  });
}

/// All labels in a semantics subtree, depth first.
String _label(SemanticsNode node) {
  final parts = <String>[node.label];
  node.visitChildren((child) {
    parts.add(_label(child));
    return true;
  });
  return parts.where((p) => p.isNotEmpty).join('\n');
}
