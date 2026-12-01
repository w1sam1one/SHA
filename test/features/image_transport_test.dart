// F26b part 2 in docs/ROADMAP.md, 0017: a picture is sent in pieces, kept
// whole on both phones as the history is, and is one message in each
// chat. Needs the native library (tool/build_native_host.sh).
// OGRANSKAT (0017).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/chat_files.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/test_jpeg.dart';
import '../support/two_apps.dart';

/// A clean JPEG of [length] bytes, as the phone makes them.
Uint8List pictureOf(int length, {int seed = 0}) {
  final frame = jpegFrame(width: 1600, height: 900 + seed);
  final plain = testJpeg(frame: frame).length;
  return testJpeg(frame: frame, padding: length - plain);
}

extension on App {
  ChatFiles get files => container.read(chatFilesProvider);

  Future<ChatMessage> sendImage(Uint8List image) async {
    final (_, message) = await messaging.sendImage(contact: peer, image: image);
    container.read(messageStoreProvider.notifier).add(peer.id, message);
    await transport.sendPending();
    return message;
  }

  Future<void> keepHistory(HistoryLength length) async {
    final store = container.read(transportSettingsProvider.notifier);
    await store.change((s) => s.copyWith(history: length));
  }

  /// The chat is opened, shows what is there, and is closed again.
  Future<void> openChat() async {
    final sub = container.listen(chatProvider(peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    // The chat is gone before anything more arrives.
    await container.pump();
  }

  /// Texts encrypted as pieces without the app's own check, as another
  /// app could send them.
  Future<void> sendRaw(Uint8List bytes, {String whole = 'rå'}) async {
    var n = 0;
    final texts = [
      for (final piece in Pieces.split(
        bytes: bytes,
        kind: PieceKind.image,
        wholeId: whole,
        sentAt: now,
        hash: await crypto.sha256(bytes),
        newId: () => '$whole-${n++}',
      ))
        piece.encode(),
    ];
    await crypto.olm.encryptAll(peer.olm!.identityKey, texts);
    await transport.sendPending();
  }
}

void main() {
  test('a picture goes Alice → server → Bob in three pieces: one message '
      'in each chat, kept whole on both phones', () async {
    final (alice, bob) = await met();
    final image = pictureOf(100000);
    final sent = await alice.sendImage(image);
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.relay.dropped.map((p) => p.length).toSet(), hasLength(1));
    expect(await alice.crypto.olm.outbox(), isEmpty);
    final own = alice.messages.single;
    expect(own.id, sent.id);
    expect(own.id, startsWith('file:out:'));
    expect(own.outgoing, isTrue);
    expect(own.pending, isFalse);
    expect(own.keptAt, isNotNull);
    expect(own.text, isNull);
    expect(await alice.files.bytes(alice.peer, own), image);
    final kept = (await alice.crypto.olm.files()).single;
    expect(kept.outgoing, isTrue);
    expect(kept.keptAt, isNotNull);
    // The pieces are not history.
    expect(await alice.crypto.olm.history(), isEmpty);

    await bob.fetchAll();
    final got = bob.messages.single;
    expect(got.id, 'file:in:${own.file!.id}');
    expect(got.outgoing, isFalse);
    expect(got.shown, isFalse);
    expect(got.file!.problem, isNull);
    expect(got.sentAt, own.sentAt);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect((await bob.crypto.olm.files()).single.keptAt, isNull);
    expect(await bob.files.bytes(bob.peer, got), image);

    await bob.openChat();
    expect(bob.messages.single.shown, isTrue);
    expect(bob.messages.single.keptAt, bob.now);
    expect((await bob.crypto.olm.files()).single.keptAt, isNotNull);
    expect(await bob.files.bytes(bob.peer, bob.messages.single), image);
  });

  test(
    'the largest picture, 960 000 bytes in 20 pieces, arrives whole',
    () async {
      final (alice, bob) = await met();
      final image = pictureOf(ChatImage.maxBytes);
      await alice.sendImage(image);
      expect(alice.relay.dropped, hasLength(20));
      await bob.fetchAll();
      expect(await bob.files.bytes(bob.peer, bob.messages.single), image);
    },
  );

  test('a picture the app would not make is refused before anything is '
      'written', () async {
    final (alice, _) = await met();
    for (final bad in [
      testJpeg(extra: jpegSegment(0xE1, [1, 2, 3])),
      testJpeg(frame: jpegFrame(width: 1601, height: 100)),
      Uint8List.fromList([1, 2, 3]),
    ]) {
      await expectLater(
        alice.messaging.sendImage(contact: alice.peer, image: bad),
        throwsA(isA<ChatImageException>()),
      );
    }
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(await alice.crypto.olm.files(), isEmpty);
  });

  test('while the server does not take the pieces the picture waits, and '
      'is found again as waiting when the app starts', () async {
    final (alice, bob) = await met();
    alice.relay.failDrop = const RelayUnavailable();
    final image = pictureOf(100000);
    await alice.sendImage(image);
    expect(alice.messages.single.pending, isTrue);

    await alice.restart();
    await alice.transport.restoreSaved();
    final waiting = alice.messages.single;
    expect(waiting.pending, isTrue);
    expect(waiting.keptAt, isNull);
    expect(waiting.file, isNotNull);
    expect(await alice.files.bytes(alice.peer, waiting), image);

    await alice.transport.sendPending();
    expect(alice.messages.single.pending, isFalse);
    expect(alice.messages.single.keptAt, isNotNull);
    await bob.fetchAll();
    expect(await bob.files.bytes(bob.peer, bob.messages.single), image);
  });

  test('a received picture that was not shown, and one that was, are both '
      'found again when the app starts', () async {
    final (alice, bob) = await met();
    final first = pictureOf(60000, seed: 1);
    final second = pictureOf(60000, seed: 2);
    await alice.sendImage(first);
    await bob.fetchAll();
    await bob.openChat();
    alice.now = alice.now.add(const Duration(minutes: 1));
    await alice.sendImage(second);
    await bob.fetchAll();

    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.messages.map((m) => m.shown), [true, false]);
    expect(bob.messages.first.keptAt, isNotNull);
    expect(bob.messages.last.keptAt, isNull);
    expect(await bob.files.bytes(bob.peer, bob.messages.first), first);
    expect(await bob.files.bytes(bob.peer, bob.messages.last), second);
    // Read again changes nothing.
    await bob.transport.reloadSaved();
    expect(bob.messages, hasLength(2));
  });

  test(
    'with no history kept, the picture leaves the vault when it is '
    'sent or shown, and the chat still has it until the app is closed',
    () async {
      final (alice, bob) = await met();
      await alice.keepHistory(HistoryLength.none);
      await bob.keepHistory(HistoryLength.none);
      final image = pictureOf(100000);
      await alice.sendImage(image);
      expect(alice.messages.single.pending, isFalse);
      expect(await alice.crypto.olm.files(), isEmpty);
      expect(await alice.files.bytes(alice.peer, alice.messages.single), image);

      await bob.fetchAll();
      // Not shown yet: it waits in the vault, like a message in the inbox.
      expect(await bob.crypto.olm.files(), hasLength(1));
      await bob.openChat();
      expect(bob.messages.single.shown, isTrue);
      expect(await bob.crypto.olm.files(), isEmpty);
      expect(await bob.files.bytes(bob.peer, bob.messages.single), image);

      await bob.restart();
      await bob.transport.restoreSaved();
      expect(bob.messages, isEmpty);
      await alice.restart();
      await alice.transport.restoreSaved();
      expect(alice.messages, isEmpty);
    },
  );

  test(
    'a file from a contact that is not a clean JPEG, or has a side over '
    '2 048, is not kept: the chat says once that it could not be shown',
    () async {
      for (final bad in [
        testJpeg(extra: jpegSegment(0xE1, [1, 2, 3]), padding: 50000),
        testJpeg(frame: jpegFrame(width: 2049, height: 100), padding: 50000),
      ]) {
        final (alice, bob) = await met();
        await alice.sendRaw(bad);
        await bob.fetchAll();
        final notice = bob.messages.single;
        expect(notice.file!.problem, ChatFileProblem.unreadable);
        expect(notice.shown, isTrue);
        expect(await bob.crypto.olm.files(), isEmpty);
        expect(await bob.crypto.olm.inbox(), isEmpty);
        expect(await bob.files.bytes(bob.peer, notice), isNull);
      }
    },
  );

  test('a picture from a contact up to 2 048 on a side is kept, though '
      'this app makes none over 1 600', () async {
    final (alice, bob) = await met();
    final image = testJpeg(
      frame: jpegFrame(width: 2048, height: 2048),
      padding: 50000,
    );
    await alice.sendRaw(image);
    await bob.fetchAll();
    expect(bob.messages.single.file!.problem, isNull);
    expect(await bob.files.bytes(bob.peer, bob.messages.single), image);
  });

  test('"Radera alla chattar" removes the pictures: sent, received, shown '
      'or not, from the chats, the vault and the memory', () async {
    final (alice, bob) = await met();
    await alice.sendImage(pictureOf(60000, seed: 1));
    await bob.fetchAll();
    await bob.openChat();
    alice.now = alice.now.add(const Duration(minutes: 1));
    await alice.sendImage(pictureOf(60000, seed: 2));
    await bob.fetchAll();
    await bob.sendImage(pictureOf(60000, seed: 3));
    bob.relay.failDrop = const RelayUnavailable();
    await bob.sendImage(pictureOf(60000, seed: 4));
    expect(bob.messages, hasLength(4));
    expect(await bob.crypto.olm.files(), hasLength(4));
    final shown = bob.messages.first;

    await bob.transport.deleteAllChats();
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.files(), isEmpty);
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(await bob.files.bytes(bob.peer, shown), isNull);
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.messages, isEmpty);
  });

  test('a removed contact takes its pictures with it', () async {
    final (alice, bob) = await met();
    await alice.sendImage(pictureOf(60000));
    await bob.fetchAll();
    final peer = bob.peer;
    final got = bob.messages.single;
    await bob.transport.deleteContact(peer);
    expect(await bob.crypto.olm.files(), isEmpty);
    expect(await bob.files.bytes(peer, got), isNull);
  });

  test('a picture older than the history keeps is not put back in the '
      'chat when the app starts', () async {
    final relay = FakeRelay();
    final alice = await App(relay, null, null, true).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    await alice.keepHistory(HistoryLength.week);
    await alice.sendImage(pictureOf(60000));
    expect(alice.messages, hasLength(1));
    alice.now = alice.now.add(const Duration(days: 8));
    await alice.restart();
    await alice.transport.restoreSaved();
    expect(alice.messages, isEmpty);
  });
}
