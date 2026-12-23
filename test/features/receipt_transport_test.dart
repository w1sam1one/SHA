// 0031: read receipts. A receipt is an ordinary Olm message that goes
// through the server like any other, is never shown or kept, and marks
// what it names as read on the phone that sent those messages. Needs the
// native library (tool/build_native_host.sh).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/receipt_payload.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/test_jpeg.dart';
import '../support/two_apps.dart';

extension on App {
  Future<void> change(TransportSettings Function(TransportSettings) how) =>
      container.read(transportSettingsProvider.notifier).change(how);

  Future<void> receipts(bool on) => change((s) => s.copyWith(readReceipts: on));

  /// A text as the chat sends it with read receipts on or off.
  Future<ChatMessage> sendText(String text, {bool asks = true}) async {
    final (_, message) = await messaging.send(
      contact: peer,
      text: text,
      asksReceipt: asks,
    );
    container.read(messageStoreProvider.notifier).add(peer.id, message);
    await transport.sendPending();
    return message;
  }

  /// The chat is opened, shows what is there, and is closed again.
  Future<void> openChat() async {
    final sub = container.listen(chatProvider(peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    await container.pump();
  }

  FakeTimer? get receiptTimer => transport.receiptTimers[peer.id] as FakeTimer?;

  /// The wait before the receipt is over: it is written and sent.
  Future<void> receiptDue() async {
    receiptTimer!.fire();
    await pumpEventQueue();
    await transport.sendPending();
  }

  Future<List<String>> get outboxTexts async => [
    for (final o in await crypto.olm.outbox()) o.text,
  ];
}

/// Alice and Bob have met, and both have read receipts on unless told
/// otherwise. Bob's app is in front.
Future<(App, App)> both({bool alice = true, bool bob = true}) async {
  final (a, b) = await met();
  await a.receipts(alice);
  await b.receipts(bob);
  b.transport.resume();
  await pumpEventQueue();
  return (a, b);
}

void main() {
  test('sent, then read: the receipt goes Bob → server → Alice as a packet '
      'of the smallest size, marks the message as read, and is no message '
      'in any chat or history', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    expect(alice.messages.single.pending, isFalse);
    expect(alice.messages.single.read, isFalse, reason: 'one ring');

    await bob.fetchAll();
    expect(bob.receiptTimer, isNull, reason: 'fetched is not read');
    expect(alice.relay.dropped, hasLength(1));
    await bob.openChat();
    expect(alice.relay.dropped, hasLength(1), reason: 'not at once');
    final wait = bob.receiptTimer!.after;
    expect(wait, greaterThanOrEqualTo(Transport.receiptShortest));
    expect(wait, lessThanOrEqualTo(const Duration(seconds: 20)));
    await bob.receiptDue();
    expect(alice.relay.dropped, hasLength(2));
    expect(await bob.crypto.olm.outbox(), isEmpty);
    // The same size on the server as a short answer from Bob.
    await bob.sendText('ok', asks: false);
    expect(alice.relay.dropped[2].length, alice.relay.dropped[1].length);

    final ticks = alice.container.read(failureTickProvider);
    await alice.fetchAll();
    expect(alice.messages.first.read, isTrue, reason: 'two rings');
    expect(alice.texts, ['hej', 'ok'], reason: 'a receipt is no message');
    // Only Bob's "ok" waits to be shown: the receipt is gone.
    expect(
      (await alice.crypto.olm.inbox()).single.id,
      alice.messages.last.savedId,
    );
    expect(alice.container.read(failureTickProvider), ticks);
    // Kept as read, with no time of the reading, and no receipt is kept.
    final kept = (await alice.crypto.olm.history()).single;
    expect(kept.read, isTrue);
    expect(
      [for (final h in await bob.crypto.olm.history()) (h.outgoing, h.read)],
      [(false, false), (true, false)],
    );
    // A receipt gets no receipt, also when Alice's chat is open.
    alice.transport.resume();
    await alice.openChat();
    expect(alice.transport.receiptTimers, isEmpty);
    alice.transport.pause();
    await pumpEventQueue();
    expect(await alice.crypto.olm.outbox(), isEmpty);

    await alice.restart();
    await alice.transport.restoreSaved();
    expect([for (final m in alice.messages) m.read], [true, false]);
  });

  test('the wait is never shorter than two seconds, also with nothing '
      'random to add', () async {
    final (alice, bob) = await met();
    await alice.receipts(true);
    await bob.receipts(true);
    bob.receiptWindow = Transport.receiptShortest;
    await bob.restart();
    bob.transport.resume();
    await pumpEventQueue();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.receiptTimer!.after, Transport.receiptShortest);
    expect(Transport.receiptShortest, const Duration(seconds: 2));
  });

  test('the chat asks for a receipt only with read receipts on', () async {
    final (alice, bob) = await both(alice: false);
    final chat = alice.container.listen(chatProvider(alice.peer.id), (_, _) {});
    final notifier = alice.container.read(chatProvider(alice.peer.id).notifier);
    await notifier.send('utan');
    await alice.receipts(true);
    await notifier.send('med');
    await alice.transport.sendPending();
    chat.close();

    await bob.fetchAll();
    expect([for (final m in bob.messages) m.asksReceipt], [false, true]);
    await bob.openChat();
    await bob.receiptDue();
    await alice.fetchAll();
    expect([for (final m in alice.messages) m.read], [false, true]);
  });

  test('read receipts off on the phone that reads: nothing is written, at '
      'the time or when the app leaves the front', () async {
    final (alice, bob) = await both(bob: false);
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.receiptTimer, isNull);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(alice.relay.dropped, hasLength(1));
    // Turned on afterwards: what was read before gets no receipt.
    await bob.receipts(true);
    bob.transport.resume();
    await bob.openChat();
    expect(bob.receiptTimer, isNull);
  });

  test('turned off between the reading and the writing: no receipt', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    await bob.receipts(false);
    await bob.receiptDue();
    expect(alice.relay.dropped, hasLength(1));
    expect(await bob.crypto.olm.outbox(), isEmpty);
    // And not later either.
    await bob.receipts(true);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
  });

  test('a message that did not ask gets no receipt', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej', asks: false);
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.receiptTimer, isNull);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
  });

  test('read receipts off on the phone that sent: a receipt that comes '
      'anyway shows nothing', () async {
    final (alice, bob) = await both();
    final sent = await alice.sendText('hej');
    await alice.receipts(false);
    await bob.fetchAll();
    await bob.openChat();
    await bob.receiptDue();
    await alice.fetchAll();
    expect(alice.messages.single.read, isFalse);
    expect((await alice.crypto.olm.history()).single.read, isFalse);
    expect(await alice.crypto.olm.inbox(), isEmpty);
    expect(sent.id, alice.messages.single.id);
  });

  test('no receipt for a profile, a confirmation or a message that could '
      'not be read', () async {
    final (alice, bob) = await both();
    await alice.messaging.sendProfile(
      contact: alice.peer,
      profile: const Profile(serial: 1, name: 'Sara'),
    );
    await alice.messaging.sendConfirmation(alice.peer, asks: true);
    // Olm reads it, but it is no payload: shown as one that could not be
    // read, although it says "q":1.
    await alice.crypto.olm.encrypt(
      alice.peer.olm!.identityKey,
      '{"v":9,"id":"x","q":1}',
    );
    await alice.transport.sendPending();
    await bob.fetchAll();
    expect(bob.texts, [null]);
    await bob.openChat();
    expect(bob.messages.single.shown, isTrue);
    expect(bob.receiptTimer, isNull);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
  });

  test('one receipt for everything read together', () async {
    final (alice, bob) = await both();
    for (final t in ['ett', 'två', 'tre']) {
      await alice.sendText(t);
    }
    await bob.fetchAll();
    await bob.openChat();
    await bob.receiptDue();
    expect(alice.relay.dropped, hasLength(4));
    await alice.fetchAll();
    expect([for (final m in alice.messages) m.read], [true, true, true]);
  });

  test('more than one receipt holds is split, and all are marked', () async {
    final (alice, bob) = await both();
    const count = ReceiptPayload.maxIds + 3;
    for (var i = 0; i < count; i++) {
      await alice.sendText('nr $i');
    }
    await bob.fetchAll();
    // So many unread at once also opens (it did not before 0031).
    await bob.openChat();
    expect(bob.messages.every((m) => m.shown), isTrue);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    await bob.receiptDue();
    expect(alice.relay.dropped, hasLength(count + 2));
    await alice.fetchAll();
    expect(alice.messages.where((m) => m.read), hasLength(count));
  });

  test('the same message is never named twice', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    await bob.receiptDue();
    final id = bob.messages.single.id;
    await bob.transport.noteRead(bob.peer.id, texts: [id]);
    expect(bob.receiptTimer, isNull);
    await bob.transport.reloadSaved();
    await bob.openChat();
    expect(bob.receiptTimer, isNull);
    expect(alice.relay.dropped, hasLength(2));
  });

  test('a blocked contact gets no receipt, also when it was blocked after '
      'the reading', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.receiptTimer, isNotNull);
    await bob.change((s) => s.withBlocked(bob.peer.id, true));
    await bob.receiptDue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(alice.relay.dropped, hasLength(1));
    // Read while blocked: nothing is planned.
    await bob.transport.noteRead(bob.peer.id, texts: ['x']);
    expect(bob.receiptTimer, isNull);
  });

  test('"Radera alla chattar" before the receipt is written: no receipt '
      'for what was removed', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    expect(bob.receiptTimer, isNotNull);
    await bob.transport.deleteAllChats();
    expect(bob.transport.receiptTimers, isEmpty);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(alice.relay.dropped, hasLength(1));
  });

  test("a message with an ID longer than the app's own gets no receipt, "
      'so a contact cannot make the receipt larger', () async {
    final (alice, bob) = await both();
    // As another app could write it: a readable message that asks.
    final long = 'a' * (Transport.receiptIdLength + 1);
    await alice.crypto.olm.encrypt(
      alice.peer.olm!.identityKey,
      '{"v":3,"id":"$long","t":0,"m":"hej","q":1}',
    );
    await alice.transport.sendPending();
    await bob.fetchAll();
    expect(bob.messages.single.asksReceipt, isTrue);
    await bob.openChat();
    expect(bob.messages.single.shown, isTrue);
    expect(bob.receiptTimer, isNull);
    bob.transport.pause();
    await pumpEventQueue();
    expect(await bob.crypto.olm.outbox(), isEmpty);
  });

  test('the app leaves the front before the wait is over: the receipt is '
      'written then, and goes when the app is next in front', () async {
    final (alice, bob) = await both();
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    bob.transport.pause();
    await pumpEventQueue();
    expect(bob.transport.receiptTimers, isEmpty);
    final waiting = await bob.outboxTexts;
    expect(ReceiptPayload.decode(waiting.single), isNotNull);
    expect(alice.relay.dropped, hasLength(1), reason: 'not sent while away');

    await bob.transport.sendPending();
    await alice.fetchAll();
    expect(alice.messages.single.read, isTrue);
    // Not written a second time when the app is in front again.
    bob.transport.resume();
    await pumpEventQueue();
    expect(bob.transport.receiptTimers, isEmpty);
  });

  test('a receipt marks only messages that this contact was sent and that '
      'have left the phone', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bob = await App(relay).start();
    final carol = await App(relay).start();
    await exchange(alice, bob);
    // Alice also knows Carol, under the name the helper gives.
    await exchange(alice, carol);
    for (final app in [alice, bob, carol]) {
      await app.change((s) => s.copyWith(readReceipts: true));
    }
    final toBob = alice.contacts.firstWhere((c) => c.identity == bob.identity);
    final toCarol = alice.contacts.firstWhere(
      (c) => c.identity == carol.identity,
    );
    final store = alice.container.read(messageStoreProvider.notifier);
    Future<ChatMessage> write(Contact contact, String text) async {
      final (_, m) = await alice.messaging.send(
        contact: contact,
        text: text,
        asksReceipt: true,
      );
      store.add(contact.id, m);
      return m;
    }

    Future<void> fetchFrom(Contact contact) async {
      for (final m in await alice.messaging.inboxMailboxes(contact)) {
        await alice.transport.fetch(contact, m);
      }
    }

    final sentBob = await write(toBob, 'till Bob');
    final sentCarol = await write(toCarol, 'till Carol');
    await alice.transport.sendPending();
    // Written after that and never sent: it waits in the outbox.
    final waiting = await write(toBob, 'väntar');
    expect(store.forContact(toBob.id).last.pending, isTrue);

    // Carol names Bob's message and one that does not exist.
    await carol.messaging.sendReceipt(
      carol.peer,
      texts: [sentBob.id, 'finns-inte'],
    );
    await carol.transport.sendPending();
    await fetchFrom(toCarol);
    expect(store.forContact(toBob.id).map((m) => m.read), [false, false]);
    expect(store.forContact(toCarol.id).single.read, isFalse);

    // Bob names the one that has not left Alice's phone.
    await bob.messaging.sendReceipt(bob.peer, texts: [waiting.id]);
    await bob.transport.sendPending();
    await fetchFrom(toBob);
    expect(store.forContact(toBob.id).map((m) => m.read), [false, false]);

    // Each one's own message is marked, and only that.
    await carol.messaging.sendReceipt(carol.peer, texts: [sentCarol.id]);
    await carol.transport.sendPending();
    await fetchFrom(toCarol);
    expect(store.forContact(toCarol.id).single.read, isTrue);
    expect(store.forContact(toBob.id).map((m) => m.read), [false, false]);
  });

  test('a picture: the first piece asks, the receipt names the file, and '
      'the file is kept as read', () async {
    final (alice, bob) = await both();
    final frame = jpegFrame(width: 1600, height: 900);
    final image = Uint8List.fromList(testJpeg(frame: frame));
    final (_, message) = await alice.messaging.sendImage(
      contact: alice.peer,
      image: image,
      asksReceipt: true,
    );
    alice.container
        .read(messageStoreProvider.notifier)
        .add(alice.peer.id, message);
    await alice.transport.sendPending();
    expect(alice.messages.single.pending, isFalse);

    await bob.fetchAll();
    await pumpEventQueue();
    expect(bob.messages.single.asksReceipt, isTrue);
    // The ask is kept with the file: it is still there after a restart.
    expect((await bob.crypto.olm.files()).single.asksReceipt, isTrue);
    await bob.openChat();
    await bob.receiptDue();
    await alice.fetchAll();
    expect(alice.messages.single.read, isTrue);
    expect((await alice.crypto.olm.files()).single.read, isTrue);

    await alice.restart();
    await alice.transport.restoreSaved();
    expect(alice.messages.single.read, isTrue);
  });

  test('without history the message is read until the app is closed, and '
      'nothing about it is kept', () async {
    final (alice, bob) = await both();
    await alice.change((s) => s.copyWith(history: HistoryLength.none));
    await alice.sendText('hej');
    await bob.fetchAll();
    await bob.openChat();
    await bob.receiptDue();
    await alice.fetchAll();
    expect(alice.messages.single.read, isTrue);
    expect(await alice.crypto.olm.history(), isEmpty);
  });
}
