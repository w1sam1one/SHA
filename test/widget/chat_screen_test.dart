import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/theme.dart';
import 'package:sha/core/providers.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_files.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/chat/chat_image_draft.dart';
import 'package:sha/features/chat/chat_picture.dart';
import 'package:sha/features/chat/chat_screen.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/messaging_service.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/chat/voice_clip.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';
import 'package:sha/ui/receipt_rings.dart';

import '../support/fake_voice.dart';
import '../support/in_memory_vault.dart';
import '../support/test_clip.dart';
import '../support/test_jpeg.dart';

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

  @override
  Future<void> change(TransportSettings Function(TransportSettings) to) async =>
      save(to(await future));
}

/// The phone's chooser: gives [next] when [done] completes, or at once.
final class _Chooser implements ChatImagePlatform {
  Uint8List? next;
  Object? fail;
  Completer<void>? done;
  int opened = 0;

  @override
  Future<Uint8List?> pick() async {
    opened++;
    await done?.future;
    final fail = this.fail;
    if (fail != null) throw fail;
    return next;
  }

  @override
  Future<Uint8List> remake(Uint8List original) => throw UnimplementedError();
}

/// Takes the pictures the chat sends, with no Olm.
final class _Messaging extends MessagingService {
  _Messaging() : super(ShaCryptoService(vault: InMemoryVault()));

  final List<Uint8List> sent = [];
  final List<Uint8List> voices = [];
  bool refuse = false;

  /// The texts sent. While [gate] is set a text waits for it, and then
  /// fails if [refuse] is set.
  final List<String> texts = [];
  Completer<void>? gate;

  @override
  Future<(OlmOutgoing, ChatMessage)> send({
    required Contact contact,
    required String text,
    String? id,
    bool asksReceipt = false,
  }) async {
    await gate?.future;
    if (refuse) throw const CryptoException('nej');
    texts.add(text);
    return (
      OlmOutgoing(
        id: 'o${texts.length}',
        peer: Uint8List(32),
        text: text,
        packet: Uint8List(0),
      ),
      ChatMessage(
        id: id!,
        outgoing: true,
        sentAt: DateTime(2026, 12, 1, 12),
        text: text,
        pending: true,
      ),
    );
  }

  @override
  Future<(List<OlmOutgoing>, ChatMessage)> sendVoice({
    required Contact contact,
    required Uint8List clip,
    bool asksReceipt = false,
  }) async {
    if (refuse) throw const VoiceException();
    voices.add(clip);
    final id = 'v${voices.length}';
    return (
      const <OlmOutgoing>[],
      ChatMessage(
        id: ChatMessage.fileMessageId(id, outgoing: true),
        outgoing: true,
        sentAt: DateTime(2026, 12, 1, 12),
        text: null,
        pending: true,
        file: ChatFile(id, kind: PieceKind.voice),
      ),
    );
  }

  @override
  Future<(List<OlmOutgoing>, ChatMessage)> sendImage({
    required Contact contact,
    required Uint8List image,
    bool asksReceipt = false,
  }) async {
    if (refuse) throw const ChatImageException();
    sent.add(image);
    final id = 'f${sent.length}';
    return (
      const <OlmOutgoing>[],
      ChatMessage(
        id: ChatMessage.fileMessageId(id, outgoing: true),
        outgoing: true,
        sentAt: DateTime(2026, 12, 1, 12),
        text: null,
        pending: true,
        file: ChatFile(id),
      ),
    );
  }
}

/// The files the chat may show, by the message's ID.
final class _Files implements ChatFiles {
  final Map<String, Uint8List> byMessage = {};
  final List<String> asked = [];

  @override
  Future<Uint8List?> bytes(Contact contact, ChatMessage message) async {
    asked.add(message.id);
    return byMessage[message.id];
  }

  @override
  Future<void> hold(
    Contact contact,
    String fileId, {
    required bool outgoing,
  }) async {}

  @override
  void forgetContact(String contactId) {}

  @override
  void forgetAll() {}
}

final class _QuietTransport extends Transport {
  _QuietTransport(super.ref);

  int sendSoons = 0;

  @override
  void sendSoon() => sendSoons++;

  @override
  Future<void> reloadSaved() async {}
}

Future<ProviderContainer> _pumpChat(
  WidgetTester tester, {
  ServerStatus status = ServerStatus.ok,
  Uri? server,
  bool incognitoKeyboard = true,
  Set<String> monochromeChats = const {},
  Set<String> blockedChats = const {},
  ChatImagePlatform? chooser,
  MessagingService? messaging,
  ChatFiles? files,
  FakeVoice? voice,
}) async {
  final container = ProviderContainer(
    overrides: [
      if (voice != null) ...[
        voiceRecorderPlatformProvider.overrideWithValue(voice),
        voicePlayerPlatformProvider.overrideWithValue(voice),
      ],
      keyVaultProvider.overrideWithValue(InMemoryVault()),
      if (chooser != null) chatImagePlatformProvider.overrideWithValue(chooser),
      if (messaging != null) ...[
        messagingServiceProvider.overrideWithValue(messaging),
        transportProvider.overrideWith(_QuietTransport.new),
      ],
      if (files != null) chatFilesProvider.overrideWithValue(files),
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
  await _show(tester, container);
  return container;
}

/// Shows the chat with Jonas from [container], as when it is opened.
Future<void> _show(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildShaTheme(),
        home: ChatScreen(contactId: _peerId),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _remade =
    'Appen gör om bilden innan den skickas. Den blir mindre, och '
    'platsuppgifter och annan information i bildfilen följer inte med.';

ChatMessage _fileMessage(
  String id, {
  bool outgoing = false,
  ChatFileProblem? problem,
  PieceKind kind = PieceKind.image,
}) => ChatMessage(
  id: ChatMessage.fileMessageId(id, outgoing: outgoing),
  outgoing: outgoing,
  sentAt: DateTime(2026, 12, 1, 12),
  text: null,
  file: ChatFile(id, problem: problem, kind: kind),
);

final _peerId = PublicIdentity(List.generate(32, (i) => i + 1)).hash.hex;

void main() {
  testWidgets('a sent message that the server has deleted without a sign '
      'from the contact says so, with one explanation; one that was refused '
      'can be removed (granskningen 2026-12-27)', (tester) async {
    // Room for every message: what is above the screen is not built.
    tester.view.physicalSize = const Size(1200, 3600);
    addTearDown(tester.view.resetPhysicalSize);
    final container = await _pumpChat(tester);
    final store = container.read(messageStoreProvider.notifier);
    final now = DateTime.now();
    ChatMessage sent(String id, Duration ago, {bool read = false}) =>
        ChatMessage(
          id: id,
          outgoing: true,
          sentAt: now.subtract(ago),
          keptAt: now.subtract(ago),
          text: 'text $id',
          read: read,
        );
    store.add(_peerId, sent('a', const Duration(hours: 60)));
    store.add(_peerId, sent('b', const Duration(hours: 50)));
    store.add(_peerId, sent('c', const Duration(hours: 49), read: true));
    store.add(_peerId, sent('d', const Duration(hours: 40)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kom kanske inte fram'), findsNWidgets(2));
    final why = find.textContaining('om Jonas hann hämta');
    expect(why, findsOneWidget);
    expect(
      tester.getTopLeft(why).dy,
      inExclusiveRange(
        tester.getTopLeft(find.text('text b')).dy,
        tester.getTopLeft(find.text('text c')).dy,
      ),
    );

    // The contact writes again: what was lost is still marked, and the
    // explanation goes.
    store.add(
      _peerId,
      ChatMessage(id: 'e', outgoing: false, sentAt: now, text: 'text e'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Kom kanske inte fram'), findsNWidgets(2));
    expect(why, findsNothing);
    expect(find.text('Ta bort'), findsNothing);

    store.add(
      _peerId,
      ChatMessage(
        id: 'f',
        outgoing: true,
        sentAt: now,
        text: 'text f',
        pending: true,
        refused: true,
        savedId: 'o1',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Servern tog inte emot det'), findsOneWidget);
    await tester.tap(find.text('Ta bort'));
    await tester.pumpAndSettle();
    expect(find.text('Ta bort meddelandet?'), findsOneWidget);
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(find.text('text f'), findsOneWidget);
  });

  testWidgets('the rings beside a sent message (0031): none before the '
      'server has it, one when it has, two when the contact has read it, '
      'and never beside a received message', (tester) async {
    final container = await _pumpChat(tester);
    final store = container.read(messageStoreProvider.notifier);
    ChatMessage text(
      String id, {
      bool outgoing = true,
      bool pending = false,
      bool read = false,
    }) => ChatMessage(
      id: id,
      outgoing: outgoing,
      sentAt: DateTime(2026, 12, 1, 12, id.codeUnitAt(0) % 50),
      text: 'text $id',
      pending: pending,
      read: read,
    );
    store.add(_peerId, text('a', pending: true));
    store.add(_peerId, text('b'));
    store.add(_peerId, text('c', read: true));
    store.add(_peerId, text('d', outgoing: false));
    await tester.pumpAndSettle();

    ReceiptRings? ringsOf(String id) {
      final bubble = find.ancestor(
        of: find.text('text $id'),
        matching: find.byType(Align),
      );
      final rings = find.descendant(
        of: bubble.first,
        matching: find.byType(ReceiptRings),
      );
      return rings.evaluate().isEmpty
          ? null
          : tester.widget<ReceiptRings>(rings);
    }

    expect(ringsOf('a'), isNull);
    expect(find.textContaining('Inte skickat än'), findsOneWidget);
    expect(ringsOf('b')!.read, isFalse);
    expect(ringsOf('c')!.read, isTrue);
    expect(ringsOf('d'), isNull);
    expect(find.byType(ReceiptRings), findsNWidgets(2));
    // What a screen reader hears, and how they are drawn: two rings are
    // wider than one, and stand out from the time beside them.
    expect(ringsOf('b')!.label, 'Skickat');
    expect(ringsOf('c')!.label, 'Läst');
    Size drawn(String id) => tester.getSize(
      find.descendant(
        of: find.byWidget(ringsOf(id)!),
        matching: find.byType(CustomPaint),
      ),
    );
    expect(drawn('c').width, greaterThan(drawn('b').width * 1.5));
    expect(drawn('c').height, drawn('b').height);
    expect(ringsOf('c')!.readColor, isNot(ringsOf('c')!.sentColor));
  });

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
    expect(find.byTooltip('Skicka bild'), findsNothing);
  });

  // Kodgranskningen 2026-12-07, finding 7.
  testWidgets('the field is emptied at once: what is written while a message '
      'is saved stays, and is not sent with it', (tester) async {
    final messaging = _Messaging()..gate = Completer();
    await _pumpChat(tester, messaging: messaging);
    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    await tester.enterText(find.byType(TextField), 'ett');
    await tester.tap(find.byTooltip('Skicka'));
    await tester.pump();
    expect(field(), isEmpty);
    await tester.enterText(find.byType(TextField), 'två');
    messaging.gate!.complete();
    await tester.pumpAndSettle();
    expect(messaging.texts, ['ett']);
    expect(field(), 'två');
  });

  testWidgets('a text that could not be saved comes back in the field, before '
      'what was written meanwhile', (tester) async {
    final messaging = _Messaging()
      ..gate = Completer()
      ..refuse = true;
    await _pumpChat(tester, messaging: messaging);
    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    await tester.enterText(find.byType(TextField), 'ett');
    await tester.tap(find.byTooltip('Skicka'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'två');
    messaging.gate!.complete();
    await tester.pumpAndSettle();
    expect(field(), 'ett\ntvå');
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('the field stops where a text is too long to send, also with '
      'emojis', (tester) async {
    await _pumpChat(tester);
    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    const family = '👨‍👩‍👧'; // one character to the eye, 8 units
    expect(family.length, 8);
    await tester.enterText(find.byType(TextField), 'x${family * 1000}');
    // Never half an emoji.
    expect(field(), 'x${family * 499}');
    expect(field().length, lessThanOrEqualTo(MessagingService.maxTextLength));
    // Full: one more changes nothing, and it can be made shorter.
    await tester.enterText(find.byType(TextField), 'y' * 4000);
    await tester.enterText(find.byType(TextField), 'y' * 4001);
    expect(field(), 'y' * 4000);
    await tester.enterText(find.byType(TextField), 'y' * 10);
    expect(field(), 'y' * 10);
  });

  testWidgets('"Skicka bild" (0017): the chosen picture is shown with what '
      'the app has done to it, and is sent only when the user says so', (
    tester,
  ) async {
    final chooser = _Chooser()..next = testJpeg();
    final messaging = _Messaging();
    final files = _Files();
    final container = await _pumpChat(
      tester,
      chooser: chooser,
      messaging: messaging,
      files: files,
    );
    expect(find.text(_remade), findsNothing);

    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    expect(chooser.opened, 1);
    expect(find.text(_remade), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(messaging.sent, isEmpty, reason: 'nothing is sent by choosing');

    // The user changes their mind: the picture is dropped.
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(find.text(_remade), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(container.read(chatImageDraftProvider(_peerId)).image, isNull);
    expect(messaging.sent, isEmpty);

    final second = testJpeg(frame: jpegFrame(width: 1600, height: 900));
    chooser.next = second;
    files.byMessage['file:out:f1'] = second;
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Skicka'));
    await tester.pumpAndSettle();
    expect(messaging.sent, [second]);
    expect(find.text(_remade), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(container.read(chatImageDraftProvider(_peerId)).image, isNull);
    final transport = container.read(transportProvider) as _QuietTransport;
    expect(transport.sendSoons, 1);
    // The picture is a message in the chat, not sent yet.
    expect(find.byType(ChatPicture), findsOneWidget);
    expect(find.textContaining('Inte skickat än'), findsOneWidget);
    expect(find.text('Meddelandet kunde inte läsas.'), findsNothing);
  });

  testWidgets('a picture the app refuses to send says so, and is dropped', (
    tester,
  ) async {
    final chooser = _Chooser()..next = testJpeg();
    final messaging = _Messaging()..refuse = true;
    final container = await _pumpChat(
      tester,
      chooser: chooser,
      messaging: messaging,
    );
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Skicka'));
    await tester.pumpAndSettle();
    expect(
      find.text('Det gick inte att använda bilden. Välj en annan.'),
      findsOneWidget,
    );
    expect(container.read(chatImageDraftProvider(_peerId)).image, isNull);
    expect(container.read(messageStoreProvider), isEmpty);
  });

  testWidgets('nothing chosen changes nothing; a picture that cannot be '
      'used, or another failure, is said until the chat is opened again', (
    tester,
  ) async {
    final chooser = _Chooser();
    final container = await _pumpChat(tester, chooser: chooser);
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    expect(chooser.opened, 1);
    expect(find.text(_remade), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    chooser.fail = const ChatImageException();
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    expect(
      find.text('Det gick inte att använda bilden. Välj en annan.'),
      findsOneWidget,
    );

    chooser.fail = StateError('/sdcard/hemlig.jpg');
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pumpAndSettle();
    expect(find.text(const SvTexts().errorGeneric), findsOneWidget);
    expect(find.textContaining('hemlig'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _show(tester, container);
    expect(find.text(const SvTexts().errorGeneric), findsNothing);
  });

  testWidgets('the chooser is opened once at a time, and a picture chosen '
      'while the chat was closed is there when it is opened again', (
    tester,
  ) async {
    final chooser = _Chooser()
      ..next = testJpeg()
      ..done = Completer();
    final container = await _pumpChat(tester, chooser: chooser);
    await tester.tap(find.byTooltip('Skicka bild'));
    await tester.pump();
    final button = find.ancestor(
      of: find.byTooltip('Skicka bild'),
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(button).onPressed, isNull);
    // The app locks while the chooser is open: the page is closed.
    await tester.pumpWidget(const SizedBox());
    chooser.done!.complete();
    await tester.pump();
    await _show(tester, container);
    expect(chooser.opened, 1);
    expect(find.text(_remade), findsOneWidget);
  });

  testWidgets('a picture in the chat is read through ChatFiles, drawn no '
      'larger than the bubble, and opens on a page of its own', (tester) async {
    final files = _Files();
    final wide = testJpeg(frame: jpegFrame(width: 1600, height: 900));
    files.byMessage['file:in:a'] = wide;
    final container = await _pumpChat(tester, files: files);
    final store = container.read(messageStoreProvider.notifier);
    // A file that is gone says so, and nothing is decoded.
    store.add(_peerId, _fileMessage('gone', outgoing: true));
    await tester.pumpAndSettle();
    expect(find.text('Bilden kan inte visas.'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    // (The test's picture is no picture a decoder can show, so it too
    // ends as that text, inside its `Image`.)
    store.add(_peerId, _fileMessage('a'));
    await tester.pumpAndSettle();
    expect(files.asked.toSet(), {'file:in:a', 'file:out:gone'});
    expect(find.text('Meddelandet kunde inte läsas.'), findsNothing);

    final picture = tester.widget<Image>(find.byType(Image));
    expect(picture.width, 252);
    expect(picture.height, closeTo(252 * 900 / 1600, 0.01));
    expect((picture.image as ResizeImage).width, isNotNull);
    // A screen reader is told that it is a picture that can be opened.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == 'Bild' &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('a voice message in the chat is read through ChatFiles, says '
      'how long it is, and is played and stopped from its button (0018)', (
    tester,
  ) async {
    final files = _Files();
    final phone = FakeVoice();
    final clip = testClip(200);
    files.byMessage['file:in:v'] = clip;
    final container = await _pumpChat(tester, files: files, voice: phone);
    final store = container.read(messageStoreProvider.notifier);
    store.add(_peerId, _fileMessage('v', kind: PieceKind.voice));
    await tester.pumpAndSettle();
    expect(files.asked, ['file:in:v']);
    expect(find.text('0:12'), findsOneWidget);
    expect(find.byType(ChatPicture), findsNothing);
    expect(find.text('Meddelandet kunde inte läsas.'), findsNothing);
    // Nothing is played before the button is pressed.
    expect(phone.calls, isEmpty);

    await tester.tap(find.byTooltip('Spela upp'));
    await tester.pumpAndSettle();
    expect(phone.played.single, clip);
    expect(find.byTooltip('Stoppa'), findsOneWidget);
    phone.sayPlayer(VoicePlayerSignal.played);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Spela upp'), findsOneWidget);

    await tester.tap(find.byTooltip('Spela upp'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Stoppa'));
    await tester.pumpAndSettle();
    expect(phone.calls, ['play', 'play', 'stopPlaying']);
    expect(find.byTooltip('Spela upp'), findsOneWidget);

    // One the phone cannot play says so.
    await tester.tap(find.byTooltip('Spela upp'));
    await tester.pumpAndSettle();
    phone.sayPlayer(VoicePlayerSignal.failed);
    await tester.pumpAndSettle();
    expect(find.text('Röstmeddelandet kan inte spelas upp.'), findsOneWidget);
    expect(find.byTooltip('Spela upp'), findsNothing);
  });

  testWidgets('a voice message whose file is gone, or is no voice message, '
      'says so and has no button', (tester) async {
    final files = _Files();
    files.byMessage['file:in:bad'] = testJpeg();
    final container = await _pumpChat(tester, files: files, voice: FakeVoice());
    final store = container.read(messageStoreProvider.notifier);
    store.add(_peerId, _fileMessage('gone', kind: PieceKind.voice));
    store.add(_peerId, _fileMessage('bad', kind: PieceKind.voice));
    await tester.pumpAndSettle();
    expect(find.text('Röstmeddelandet kan inte spelas upp.'), findsNWidgets(2));
    expect(find.byTooltip('Spela upp'), findsNothing);
    expect(find.byType(ChatPicture), findsNothing);
  });

  testWidgets('what is being played stops when the chat is closed', (
    tester,
  ) async {
    final files = _Files();
    final phone = FakeVoice();
    files.byMessage['file:in:v'] = testClip(20);
    final container = await _pumpChat(tester, files: files, voice: phone);
    container
        .read(messageStoreProvider.notifier)
        .add(_peerId, _fileMessage('v', kind: PieceKind.voice));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Spela upp'));
    await tester.pumpAndSettle();
    expect(phone.calls, ['play']);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(phone.calls, ['play', 'stopPlaying']);
  });

  testWidgets('the microphone button: a short press says how it is used; '
      'held without the permission, the app explains before Android asks, '
      'and a no is said (0018, "Texter i appen")', (tester) async {
    final phone = FakeVoice()..permitted = false;
    await _pumpChat(tester, voice: phone);
    final button = find.byKey(const ValueKey('voice-button'));
    await tester.tap(button);
    await tester.pump();
    expect(
      find.text('Håll in knappen för att spela in ett röstmeddelande.'),
      findsOneWidget,
    );
    expect(phone.calls, isEmpty);

    await tester.longPress(button);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'SHA behöver mikrofonen för att spela in röstmeddelanden. Den '
        'används bara medan du håller in knappen. Ljudet skickas och sparas '
        'bara krypterat.',
      ),
      findsOneWidget,
    );
    expect(phone.calls, ['hasPermission']);
    // "Avbryt": Android is not asked.
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(phone.calls, ['hasPermission']);

    await tester.longPress(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fortsätt'));
    await tester.pumpAndSettle();
    expect(phone.calls.last, 'requestPermission');
    expect(phone.calls, isNot(contains('start')));
    expect(
      find.text(
        'Mikrofonen är avstängd för SHA. Du kan ge behörighet i telefonens '
        'inställningar.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('held: "Spelar in …" with the time and a bar for what is '
      'left; let go: the voice message is shown and sent or dropped', (
    tester,
  ) async {
    final phone = FakeVoice();
    final messaging = _Messaging();
    await _pumpChat(tester, voice: phone, messaging: messaging);
    final button = find.byKey(const ValueKey('voice-button'));

    Future<TestGesture> hold() async {
      final gesture = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      await tester.pump();
      return gesture;
    }

    // A short press first: the text it shows leaves when the button is
    // held, and the finger must still be followed.
    await tester.tap(button);
    await tester.pump();
    expect(
      find.text('Håll in knappen för att spela in ett röstmeddelande.'),
      findsOneWidget,
    );
    var gesture = await hold();
    expect(
      find.text('Håll in knappen för att spela in ett röstmeddelande.'),
      findsNothing,
    );
    expect(phone.calls, ['hasPermission', 'start']);
    expect(find.text('Spelar in … 0:00'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    phone.say(VoiceRecorderSignal.progress, VoiceClip.maxBytes ~/ 2);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Spelar in … 0:02'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.5);
    phone.say(VoiceRecorderSignal.full);
    await tester.pump();
    expect(
      find.text('Längre än så kan ett röstmeddelande inte bli. Släpp knappen.'),
      findsOneWidget,
    );

    phone.recorded = testClip(200);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(phone.calls.last, 'stop', reason: 'let go: the microphone is off');
    expect(find.text('Röstmeddelande 0:12'), findsOneWidget);
    expect(button, findsNothing);
    expect(messaging.voices, isEmpty, reason: 'not sent before "Skicka"');
    await tester.tap(find.text('Skicka'));
    await tester.pumpAndSettle();
    expect(messaging.voices.single, phone.recorded);
    expect(find.text('Röstmeddelande 0:12'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    // "Avbryt" drops it.
    gesture = await hold();
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avbryt'));
    await tester.pumpAndSettle();
    expect(messaging.voices, hasLength(1));
    expect(find.byType(TextField), findsOneWidget);

    // The app left the front while the button was held.
    gesture = await hold();
    expect(find.text('Spelar in … 0:00'), findsOneWidget);
    phone.say(VoiceRecorderSignal.discarded);
    await tester.pump();
    expect(find.text('Inspelningen avbröts och slängdes.'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(phone.calls.where((c) => c == 'stop'), hasLength(2));
    expect(find.text('Röstmeddelande 0:12'), findsNothing);
  });

  testWidgets('what the chat says about voice messages that did not come '
      'through, and while one is on its way in (0018)', (tester) async {
    final container = await _pumpChat(tester);
    final store = container.read(messageStoreProvider.notifier);
    store.add(
      _peerId,
      _fileMessage(
        'late',
        problem: ChatFileProblem.incomplete,
        kind: PieceKind.voice,
      ),
    );
    store.add(
      _peerId,
      _fileMessage(
        'bad',
        problem: ChatFileProblem.unreadable,
        kind: PieceKind.voice,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Ett röstmeddelande från Jonas kom inte fram helt.'),
      findsOneWidget,
    );
    expect(
      find.text('Ett röstmeddelande från Jonas kunde inte spelas upp.'),
      findsOneWidget,
    );
    expect(find.textContaining('En bild'), findsNothing);

    container.read(incomingFilesProvider.notifier).set({_peerId: 3});
    container.read(incomingVoiceProvider.notifier).set({_peerId: 1});
    await tester.pumpAndSettle();
    expect(find.text('Röstmeddelandet tas emot …'), findsOneWidget);
    expect(find.text('2 bilder tas emot …'), findsOneWidget);
    container.read(incomingVoiceProvider.notifier).set({_peerId: 3});
    await tester.pumpAndSettle();
    expect(find.text('3 röstmeddelanden tas emot …'), findsOneWidget);
    expect(find.textContaining('bilder'), findsNothing);
  });

  testWidgets('a small picture is not drawn larger than it is, and a tall '
      'one keeps within the height', (tester) async {
    final files = _Files();
    files.byMessage['file:in:small'] = testJpeg(
      frame: jpegFrame(width: 64, height: 48),
    );
    files.byMessage['file:in:tall'] = testJpeg(
      frame: jpegFrame(width: 400, height: 1600),
    );
    final container = await _pumpChat(tester, files: files);
    final store = container.read(messageStoreProvider.notifier);
    store.add(_peerId, _fileMessage('small'));
    await tester.pumpAndSettle();
    final small = tester.widget<Image>(find.byType(Image));
    expect((small.width, small.height), (64, 48));

    store.removeChat(_peerId);
    store.add(_peerId, _fileMessage('tall'));
    await tester.pumpAndSettle();
    final tall = tester.widget<Image>(find.byType(Image));
    expect(tall.width, closeTo(84, 0.01));
    expect(tall.height, closeTo(336, 0.01));
  });

  testWidgets('what the chat says about pictures that did not come '
      'through, and while one is on its way in (0017)', (tester) async {
    final container = await _pumpChat(tester);
    expect(find.textContaining('tas emot'), findsNothing);
    final store = container.read(messageStoreProvider.notifier);
    store.add(
      _peerId,
      _fileMessage('late', problem: ChatFileProblem.incomplete),
    );
    await tester.pumpAndSettle();
    expect(find.text('En bild från Jonas kom inte fram helt.'), findsOneWidget);
    expect(find.text('En bild från Jonas kunde inte visas.'), findsNothing);
    store.add(
      _peerId,
      _fileMessage('bad', problem: ChatFileProblem.unreadable),
    );
    await tester.pumpAndSettle();
    expect(find.text('En bild från Jonas kunde inte visas.'), findsOneWidget);
    expect(find.byType(ChatPicture), findsNothing);
    expect(find.text('Meddelandet kunde inte läsas.'), findsNothing);

    final incoming = container.read(incomingFilesProvider.notifier);
    incoming.set({'ab' * 32: 1});
    await tester.pumpAndSettle();
    expect(find.textContaining('tas emot'), findsNothing, reason: 'not Jonas');
    incoming.set({_peerId: 1});
    await tester.pumpAndSettle();
    expect(find.text('Bilden tas emot …'), findsOneWidget);
    incoming.set({_peerId: 2});
    await tester.pumpAndSettle();
    expect(find.text('2 bilder tas emot …'), findsOneWidget);
    incoming.set(const {});
    await tester.pumpAndSettle();
    expect(find.textContaining('tas emot'), findsNothing);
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
    expect(find.text(const SvTexts().serverBusy), findsNothing);

    container.read(serverStatusProvider.notifier).set(ServerStatus.busy);
    await tester.pump();
    expect(
      find.text('Servern är upptagen. Appen försöker igen om en stund.'),
      findsOneWidget,
    );

    // "Full" is shown only in a chat with a message waiting: none here.
    container.read(serverStatusProvider.notifier).set(ServerStatus.full);
    await tester.pump();
    expect(find.text(const SvTexts().serverFull), findsNothing);

    container.read(serverStatusProvider.notifier).set(ServerStatus.unavailable);
    await tester.pump();
    expect(find.text(const SvTexts().serverFull), findsNothing);
    expect(find.text(const SvTexts().torNoOrbot), findsNothing);

    // Tor is chosen and Orbot does not answer (0019): the chat says what
    // to do, since nothing is sent or fetched until then.
    container.read(serverStatusProvider.notifier).set(ServerStatus.noTor);
    await tester.pump();
    expect(
      find.text(
        'Appen når inte Orbot. Starta Orbot, eller stäng av Tor under '
        'Inställningar.',
      ),
      findsOneWidget,
    );
    container.read(serverStatusProvider.notifier).set(ServerStatus.ok);
    await tester.pump();
    expect(find.text(const SvTexts().torNoOrbot), findsNothing);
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
