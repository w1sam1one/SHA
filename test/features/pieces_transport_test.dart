// F26a part 3 in docs/ROADMAP.md, 0017: the pieces of a file travel as
// ordinary Olm messages through the server, are never messages in the
// chat, and wait in the inbox until the file is whole. Needs the native
// library (tool/build_native_host.sh). OGRANSKAT (0017).
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/transport/incoming_pieces.dart';
import 'package:sha/features/transport/transport.dart';

import '../support/two_apps.dart';

Uint8List fileOf(int length) {
  final random = Random(5);
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

extension on App {
  Future<List<String>> pieces(Uint8List bytes, {String whole = 'whole'}) async {
    var n = 0;
    return [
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
  }

  Future<void> sendAll(List<String> texts) async {
    await crypto.olm.encryptAll(peer.olm!.identityKey, texts);
    await transport.sendPending();
  }

  /// Notes the files that end, in place of the app's own handling.
  List<ReceivedFile> noteFiles() {
    final files = <ReceivedFile>[];
    onFile = (file) async => files.add(file);
    return files;
  }
}

void main() {
  test('a file in three pieces goes Alice → server → Bob: handed over '
      'whole, no message in either chat, nothing left in the inbox or the '
      'outbox', () async {
    final (alice, bob) = await met();
    final files = bob.noteFiles();
    final bytes = fileOf(100000);
    await alice.sendAll(await alice.pieces(bytes));
    expect(alice.relay.dropped, hasLength(3));
    expect(alice.relay.dropped.map((p) => p.length).toSet(), hasLength(1));
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(alice.messages, isEmpty);

    final ticks = bob.container.read(failureTickProvider);
    await bob.fetchAll();
    expect(files.single.outcome, FileOutcome.whole);
    expect(files.single.bytes, bytes);
    expect(files.single.contactId, bob.peer.id);
    expect(files.single.wholeId, 'whole');
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.container.read(failureTickProvider), ticks);
  });

  test('a whole file that is no picture the app shows: the chat says once '
      'that it could not be shown, and nothing is kept', () async {
    final (alice, bob) = await met();
    await alice.sendAll(await alice.pieces(fileOf(100000)));
    await bob.fetchAll();
    expect(bob.messages.single.text, isNull);
    expect(bob.messages.single.id, 'file:in:whole');
    expect(bob.messages.single.file!.problem, ChatFileProblem.unreadable);
    expect(bob.messages.single.shown, isTrue);
    expect(bob.messages.single.savedId, isNull);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(await bob.crypto.olm.files(), isEmpty);
  });

  test('pieces that wait are found again when the app starts, and the '
      'file is whole when the rest comes', () async {
    final (alice, bob) = await met();
    final bytes = fileOf(100000);
    final texts = await alice.pieces(bytes);
    await alice.sendAll(texts.sublist(0, 2));
    await bob.fetchAll();
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.inbox(), hasLength(2));
    // The chat can say that a file is on its way in (F26b part 3).
    expect(bob.container.read(incomingFilesProvider), {bob.peer.id: 1});
    expect(bob.container.read(incomingVoiceProvider), isEmpty);

    await bob.restart();
    final files = bob.noteFiles();
    await bob.transport.restoreSaved();
    expect(files, isEmpty);
    expect(bob.messages, isEmpty);
    expect(await bob.crypto.olm.inbox(), hasLength(2));
    expect(bob.container.read(incomingFilesProvider), {bob.peer.id: 1});

    await alice.sendAll(texts.sublist(2));
    await bob.fetchAll();
    expect(files.single.bytes, bytes);
    expect(bob.container.read(incomingFilesProvider), isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
  });

  test('pieces still missing after 72 hours: those that came go, also '
      'after a restart in between', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bob = await App(relay, null, null, true).start();
    await exchange(alice, bob);
    final texts = await alice.pieces(fileOf(100000));
    await alice.sendAll(texts.sublist(0, 2));
    await bob.fetchAll();
    expect(await bob.crypto.olm.inbox(), hasLength(2));

    bob.now = bob.now.add(const Duration(hours: 71, minutes: 59));
    await bob.restart();
    final files = bob.noteFiles();
    await bob.transport.restoreSaved();
    await bob.fetchAll();
    expect(files, isEmpty);
    expect(await bob.crypto.olm.inbox(), hasLength(2));

    // Only once a mailbox has been read: the rest may have waited there.
    bob.now = bob.now.add(const Duration(minutes: 1));
    await bob.transport.reloadSaved();
    expect(files, isEmpty);
    await bob.fetchAll();
    expect(files.single.outcome, FileOutcome.expired);
    expect(files.single.bytes, isNull);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.messages, isEmpty);
  });

  test('a piece that breaks the rules spoils the file, and nothing is '
      'left in the inbox', () async {
    final (alice, bob) = await met();
    final files = bob.noteFiles();
    final texts = await alice.pieces(fileOf(100000));
    final broken = jsonDecode(texts[2]) as Map<String, Object?>..['n'] = 21;
    await alice.sendAll([texts[0], jsonEncode(broken)]);
    await bob.fetchAll();
    expect(files.single.outcome, FileOutcome.spoiled);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.messages, isEmpty);
    // The rest of it, coming later, goes too.
    await alice.sendAll([texts[1]]);
    await bob.fetchAll();
    expect(files, hasLength(1));
    expect(await bob.crypto.olm.inbox(), isEmpty);
  });

  test('"Radera alla chattar" takes the pieces that wait too', () async {
    final (alice, bob) = await met();
    final files = bob.noteFiles();
    final texts = await alice.pieces(fileOf(100000));
    await alice.sendAll(texts.sublist(0, 2));
    await bob.fetchAll();
    await bob.transport.deleteAllChats();
    expect(await bob.crypto.olm.inbox(), isEmpty);
    // The last piece alone is a new file that waits, not the old one.
    await alice.sendAll(texts.sublist(2));
    await bob.fetchAll();
    expect(files, isEmpty);
    expect(await bob.crypto.olm.inbox(), hasLength(1));
  });

  test('an ordinary message between the pieces is shown as usual', () async {
    final (alice, bob) = await met();
    final files = bob.noteFiles();
    final texts = await alice.pieces(fileOf(100000));
    await alice.sendAll(texts.sublist(0, 2));
    await alice.send('hej');
    await alice.sendAll(texts.sublist(2));
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
    expect(files.single.outcome, FileOutcome.whole);
  });
}
