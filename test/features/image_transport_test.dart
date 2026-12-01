// F26b part 2 in docs/ROADMAP.md, 0017: a picture is sent in pieces, kept
// whole on both phones as the history is, and is one message in each
// chat. Needs the native library (tool/build_native_host.sh).
// OGRANSKAT (0017).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/chat_files.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/chat/chat_image_draft.dart';
import 'package:sha/features/chat/message_payload.dart';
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

  test('a text whose ID looks like a file\'s does not take the place of '
      'the picture: both are in the chat, and the picture is shown and '
      'kept', () async {
    final (alice, bob) = await met();
    final image = pictureOf(60000);
    // As another app could write it: the ID of the message that the
    // picture "x" will be.
    final text = MessagePayload(
      id: ChatMessage.fileMessageId('x', outgoing: false),
      sentAt: alice.now,
      text: 'i vägen',
    );
    await alice.crypto.olm.encrypt(alice.peer.olm!.identityKey, text.encode());
    await alice.transport.sendPending();
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.texts, ['i vägen']);
    expect(bob.messages.single.id, isNot(startsWith('file:')));

    await alice.sendRaw(image, whole: 'x');
    await bob.fetchAll();
    expect(bob.messages, hasLength(2));
    final picture = bob.messages.firstWhere((m) => m.file != null);
    expect(picture.id, 'file:in:x');
    expect(picture.shown, isFalse);
    await bob.openChat();
    expect((await bob.crypto.olm.files()).single.keptAt, isNotNull);

    // And after a restart, from the history and the kept files.
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.messages, hasLength(2));
    expect(bob.messages.where((m) => m.file != null).single.id, 'file:in:x');
    expect(bob.texts.whereType<String>(), ['i vägen']);
  });

  test('the chat sends a picture as it sends a text', () async {
    final (alice, bob) = await met();
    final image = pictureOf(100000);
    final sub = alice.container.listen(chatProvider(alice.peer.id), (_, _) {});
    final controller = alice.container.read(
      chatProvider(alice.peer.id).notifier,
    );
    await controller.sendImage(image);
    expect(alice.messages.single.pending, isTrue);
    // Sent in the background, right away: this joins that send.
    await alice.transport.sendPending();
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.messages.single.pending, isFalse);
    await expectLater(
      controller.sendImage(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<ChatImageException>()),
    );
    expect(alice.messages, hasLength(1));
    sub.close();
    await bob.fetchAll();
    expect(await bob.files.bytes(bob.peer, bob.messages.single), image);
  });

  test('pieces still missing after 72 hours: the chat says once that the '
      'picture did not arrive whole, and nothing is kept', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bob = await App(relay, null, null, true).start();
    await exchange(alice, bob);
    final image = pictureOf(100000);
    var n = 0;
    final pieces = [
      for (final piece in Pieces.split(
        bytes: image,
        kind: PieceKind.image,
        wholeId: 'halv',
        sentAt: alice.now,
        hash: await alice.crypto.sha256(image),
        newId: () => 'halv-${n++}',
      ))
        piece.encode(),
    ];
    await alice.crypto.olm.encryptAll(
      alice.peer.olm!.identityKey,
      pieces.sublist(0, 2),
    );
    await alice.transport.sendPending();
    await bob.fetchAll();
    expect(bob.messages, isEmpty);
    bob.now = bob.now.add(const Duration(hours: 72, minutes: 1));
    await bob.fetchAll();
    final notice = bob.messages.single;
    expect(notice.id, 'file:in:halv');
    expect(notice.file!.problem, ChatFileProblem.incomplete);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(await bob.crypto.olm.files(), isEmpty);
  });

  test('a kept file that is not a picture the app shows is not given out '
      'to be decoded', () async {
    final (_, bob) = await met();
    final peer = bob.peer.olm!.identityKey;
    await bob.crypto.olm.keepFile(
      peer,
      id: 'x',
      kind: PieceKind.image.wire,
      sentAt: bob.now,
      bytes: testJpeg(extra: jpegSegment(0xE1, [1, 2, 3])),
    );
    await bob.transport.reloadSaved();
    final message = bob.messages.single;
    expect(message.file!.id, 'x');
    expect(
      await bob.crypto.olm.fileBytes(peer, 'x', outgoing: false),
      isNotNull,
    );
    expect(await bob.files.bytes(bob.peer, message), isNull);
  });

  test(
    'a kept file of a kind this version does not know is no message',
    () async {
      final (_, bob) = await met();
      await bob.crypto.olm.keepFile(
        bob.peer.olm!.identityKey,
        id: 'x',
        kind: 'okänd',
        sentAt: bob.now,
        bytes: pictureOf(1000),
      );
      await bob.transport.reloadSaved();
      expect(bob.messages, isEmpty);
    },
  );

  test('with no history kept, "Radera alla chattar" and a removed contact '
      'take what the chat held in memory too', () async {
    for (final removeContact in [false, true]) {
      final (alice, bob) = await met();
      await bob.keepHistory(HistoryLength.none);
      await alice.sendImage(pictureOf(60000));
      await bob.fetchAll();
      await bob.openChat();
      final peer = bob.peer;
      final held = bob.messages.single;
      expect(await bob.crypto.olm.files(), isEmpty);
      expect(await bob.files.bytes(peer, held), isNotNull);
      if (removeContact) {
        await bob.transport.deleteContact(peer);
      } else {
        await bob.transport.deleteAllChats();
      }
      expect(await bob.files.bytes(peer, held), isNull);
    }
  });

  test('the same file ID from two contacts is two pictures, one in each '
      'chat, and "Radera alla chattar" removes both', () async {
    final relay = FakeRelay();
    final bob = await App(relay).start();
    final alice = await App(relay).start();
    final carol = await App(relay).start();
    await exchange(alice, bob);
    await exchange(carol, bob);
    final image = pictureOf(60000);
    final first = bob.contacts.first;
    final second = bob.contacts.last;
    for (final c in [first, second]) {
      await bob.crypto.olm.keepFile(
        c.olm!.identityKey,
        id: 'samma',
        kind: PieceKind.image.wire,
        sentAt: bob.now,
        bytes: image,
      );
    }
    await bob.transport.reloadSaved();
    final store = bob.container.read(messageStoreProvider.notifier);
    expect(store.forContact(first.id), hasLength(1));
    expect(store.forContact(second.id), hasLength(1));
    await bob.transport.deleteAllChats();
    expect(store.forContact(first.id), isEmpty);
    expect(store.forContact(second.id), isEmpty);
    expect(await bob.crypto.olm.files(), isEmpty);
  });

  test('a removed contact takes its pictures with it', () async {
    final (alice, bob) = await met();
    await alice.sendImage(pictureOf(60000));
    await bob.fetchAll();
    final peer = bob.peer;
    final got = bob.messages.single;
    // What was chosen for the chat goes too (F26b part 3). There is no
    // chooser in a test, so what is kept here is that it failed.
    final draft = chatImageDraftProvider(peer.id);
    await bob.container.read(draft.notifier).choose();
    expect(bob.container.read(draft).status, ChatImageDraftStatus.failed);
    await bob.transport.deleteContact(peer);
    expect(bob.container.read(draft).status, ChatImageDraftStatus.idle);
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
