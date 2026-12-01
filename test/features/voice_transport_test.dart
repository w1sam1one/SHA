// F27 part 2 in docs/ROADMAP.md, 0018 ("Så skulle det fungera" 5 and 7): a
// voice message is sent in pieces with the kind "röst", kept whole on
// both phones as the history is, and is one message in each chat. Only a
// file the app's own check accepts is sent, kept or given out. Needs the
// native library (tool/build_native_host.sh).
// OGRANSKAT (0017).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/chat_files.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/chat/voice_clip.dart';
import 'package:sha/features/transport/transport.dart';

import '../support/test_jpeg.dart';
import '../support/two_apps.dart';

/// [frames] ADTS frames of 320 bytes, as the phone records them.
Uint8List clipOf(int frames, {int seed = 0}) {
  const length = 320;
  final bytes = Uint8List(frames * length);
  for (var i = 0; i < frames; i++) {
    bytes.setAll(i * length, [
      0xFF,
      0xF1,
      0x60,
      0x40 | (length >> 11),
      (length >> 3) & 0xFF,
      ((length & 7) << 5) | 0x1F,
      0xFC,
    ]);
    for (var j = 7; j < length; j++) {
      bytes[i * length + j] = (i + j + seed) & 0xFF;
    }
  }
  return bytes;
}

extension on App {
  ChatFiles get files => container.read(chatFilesProvider);

  Future<ChatMessage> sendVoice(Uint8List clip) async {
    final (_, message) = await messaging.sendVoice(contact: peer, clip: clip);
    container.read(messageStoreProvider.notifier).add(peer.id, message);
    await transport.sendPending();
    return message;
  }

  /// [bytes] sent as pieces that say they are [kind], without the app's
  /// own check, as another app could send them.
  Future<void> sendRaw(
    Uint8List bytes,
    PieceKind kind, {
    String whole = 'rå',
    int? first,
  }) async {
    var n = 0;
    final texts = [
      for (final piece in Pieces.split(
        bytes: bytes,
        kind: kind,
        wholeId: whole,
        sentAt: now,
        hash: await crypto.sha256(bytes),
        newId: () => '$whole-${n++}',
      ))
        piece.encode(),
    ];
    await crypto.olm.encryptAll(
      peer.olm!.identityKey,
      // Only the [first] pieces, if given: the rest never come.
      first == null ? texts : texts.sublist(0, first),
    );
    await transport.sendPending();
  }
}

void main() {
  test('a voice message goes Alice → server → Bob in three pieces: one '
      'message in each chat, kept whole on both phones, and still a voice '
      'message after a restart', () async {
    final (alice, bob) = await met();
    final clip = clipOf(313);
    expect(VoiceClip.check(clip), isNotNull);
    final sent = await alice.sendVoice(clip);
    expect(sent.file!.kind, PieceKind.voice);
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.relay.dropped.map((p) => p.length).toSet(), hasLength(1));
    expect(alice.messages.single.pending, isFalse);
    expect((await alice.crypto.olm.files()).single.kind, 'röst');
    expect(await alice.files.bytes(alice.peer, alice.messages.single), clip);

    await bob.fetchAll();
    final got = bob.messages.single;
    expect(got.file!.kind, PieceKind.voice);
    expect(got.file!.problem, isNull);
    expect(got.text, isNull);
    expect(got.shown, isFalse);
    expect((await bob.crypto.olm.files()).single.kind, 'röst');
    expect(await bob.files.bytes(bob.peer, got), clip);

    for (final app in [alice, bob]) {
      await app.restart();
      await app.transport.restoreSaved();
      final again = app.messages.single;
      expect(again.file!.kind, PieceKind.voice);
      expect(await app.files.bytes(app.peer, again), clip);
    }
  });

  test('the longest voice message, 960 000 bytes in 20 pieces, arrives '
      'whole', () async {
    final (alice, bob) = await met();
    final clip = clipOf(3000);
    expect(clip.length, VoiceClip.maxBytes);
    await alice.sendVoice(clip);
    expect(alice.relay.dropped, hasLength(20));
    await bob.fetchAll();
    expect(await bob.files.bytes(bob.peer, bob.messages.single), clip);
  });

  test('a file the app would not record is refused before anything is '
      'written', () async {
    final (alice, _) = await met();
    for (final bad in [
      Uint8List.fromList([...clipOf(3), 0]),
      Uint8List.fromList([1, 2, 3]),
      Uint8List(0),
      // A clean picture is no voice message.
      testJpeg(),
    ]) {
      await expectLater(
        alice.messaging.sendVoice(contact: alice.peer, clip: bad),
        throwsA(isA<VoiceException>()),
      );
    }
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(await alice.crypto.olm.files(), isEmpty);
  });

  test('while pieces of a voice message wait, the chat can say that a '
      'voice message is on its way in (F27 part 3)', () async {
    final (alice, bob) = await met();
    await alice.sendRaw(clipOf(313), PieceKind.voice, whole: 'v', first: 2);
    await bob.fetchAll();
    expect(bob.messages, isEmpty);
    expect(bob.container.read(incomingFilesProvider), {bob.peer.id: 1});
    expect(bob.container.read(incomingVoiceProvider), {bob.peer.id: 1});
    // Pieces of a picture too: one of the two files is a voice message.
    await alice.sendRaw(
      Uint8List(100000),
      PieceKind.image,
      whole: 'p',
      first: 1,
    );
    await bob.fetchAll();
    expect(bob.container.read(incomingFilesProvider), {bob.peer.id: 2});
    expect(bob.container.read(incomingVoiceProvider), {bob.peer.id: 1});
  });

  test('what a contact sends is checked by what it says it is: a picture '
      'sent as a voice message, and a voice message sent as a picture, '
      'are not kept', () async {
    final (alice, bob) = await met();
    await alice.sendRaw(testJpeg(), PieceKind.voice, whole: 'a');
    await bob.fetchAll();
    await alice.sendRaw(clipOf(10), PieceKind.image, whole: 'b');
    await bob.fetchAll();
    expect(bob.messages.map((m) => m.file!.problem), [
      ChatFileProblem.unreadable,
      ChatFileProblem.unreadable,
    ]);
    expect(bob.messages.map((m) => m.file!.kind).toSet(), {
      PieceKind.voice,
      PieceKind.image,
    });
    expect(await bob.crypto.olm.files(), isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    // The same files under their own names are kept.
    await alice.sendRaw(clipOf(10), PieceKind.voice, whole: 'c');
    await bob.fetchAll();
    expect((await bob.crypto.olm.files()).single.id, 'c');
  });

  test('a kept file that is not what its message says is not given out to '
      'be decoded', () async {
    final (alice, bob) = await met();
    final key = bob.peer.olm!.identityKey;
    // Kept without the app's own check, as a fault or another app could.
    await bob.crypto.olm.keepFile(
      key,
      id: 'x',
      kind: PieceKind.voice.wire,
      sentAt: bob.now,
      bytes: testJpeg(),
    );
    await bob.crypto.olm.keepFile(
      key,
      id: 'y',
      kind: PieceKind.image.wire,
      sentAt: bob.now,
      bytes: clipOf(4),
    );
    ChatMessage message(String id, PieceKind kind) => ChatMessage(
      id: ChatMessage.fileMessageId(id, outgoing: false),
      outgoing: false,
      sentAt: bob.now,
      text: null,
      file: ChatFile(id, kind: kind),
    );
    expect(
      await bob.files.bytes(bob.peer, message('x', PieceKind.voice)),
      isNull,
    );
    expect(
      await bob.files.bytes(bob.peer, message('y', PieceKind.image)),
      isNull,
    );
    // Each is there for the kind it really is.
    expect(
      await bob.files.bytes(bob.peer, message('x', PieceKind.image)),
      isNotNull,
    );
    expect(
      await bob.files.bytes(bob.peer, message('y', PieceKind.voice)),
      isNotNull,
    );
    expect(alice.messages, isEmpty);
  });

  test('the chat sends a voice message as it sends a text', () async {
    final (alice, bob) = await met();
    final clip = clipOf(313);
    final sub = alice.container.listen(chatProvider(alice.peer.id), (_, _) {});
    final controller = alice.container.read(
      chatProvider(alice.peer.id).notifier,
    );
    await controller.sendVoice(clip);
    expect(alice.messages.single.pending, isTrue);
    expect(alice.messages.single.file!.kind, PieceKind.voice);
    // Sent in the background, right away: this joins that send.
    await alice.transport.sendPending();
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.messages.single.pending, isFalse);
    await expectLater(
      controller.sendVoice(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<VoiceException>()),
    );
    expect(alice.messages, hasLength(1));
    sub.close();
    await alice.container.pump();
    await bob.fetchAll();
    expect(await bob.files.bytes(bob.peer, bob.messages.single), clip);
  });
}
