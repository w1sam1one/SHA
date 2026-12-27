// Granskningen 2026-12-27: what could lose a message or stop the outbox.
// Needs the native library (tool/build_native_host.sh).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/sha_olm_service.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/transport/history_clock.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';

import '../support/test_jpeg.dart';
import '../support/two_apps.dart';

/// A relay whose answer for some mailboxes takes a while, or fails, and
/// that refuses what is dropped in others.
final class PickyRelay implements RelayClient {
  PickyRelay(this.inner);
  final FakeRelay inner;
  final Map<String, Completer<void>> slow = {};
  final Set<String> failing = {};
  final Set<String> refusing = {};
  int refused = 0;

  @override
  Future<void> drop(Uint8List mailboxId, Uint8List packet) async {
    if (refusing.contains(hex(mailboxId))) {
      refused++;
      throw const RelayRefused();
    }
    return inner.drop(mailboxId, packet);
  }

  @override
  Future<List<Uint8List>> fetch(Uint8List mailboxId) => inner.fetch(mailboxId);

  @override
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) async {
    await slow[hex(mailboxId)]?.future;
    if (failing.contains(hex(mailboxId))) throw const RelayUnavailable();
    return inner.fetchAfter(mailboxId, after, abort: abort);
  }

  @override
  Future<RelayFetchMany> fetchMany(
    List<RelayAsk> asks, {
    String? instance,
    Duration wait = Duration.zero,
    Future<void>? abort,
  }) => inner.fetchMany(asks, instance: instance, wait: wait, abort: abort);
}

Map<String, Object?> stateOf(App app) =>
    jsonDecode(utf8.decode(app.vault.values[ShaOlmService.stateName]!))
        as Map<String, Object?>;

/// A picture of two pieces.
Uint8List twoPieces() {
  final frame = jpegFrame(width: 1600, height: 900);
  return testJpeg(
    frame: frame,
    padding: 100000 - testJpeg(frame: frame).length,
  );
}

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await pumpEventQueue();
  }
}

/// Fires the fetches of the round that has just been planned.
Future<void> fireFetches(App app) async {
  final fetches = [
    for (final t in app.timers)
      if (t.isActive && t.after < Transport.openingWindow) t,
  ]..sort((a, b) => a.after.compareTo(b.after));
  for (final t in fetches) {
    t.fire();
    await pumpEventQueue();
  }
}

void main() {
  group('the oldest mailbox is read first', () {
    late PickyRelay relay;
    late App alice, bob;
    late String today, yesterday;

    setUp(() async {
      final inner = FakeRelay();
      relay = PickyRelay(inner);
      alice = await App(inner, null, null, false, true).start();
      bob = await App(inner, null, (_) => relay, false, true).start();
      await exchange(alice, bob);
      await alice.send('hej');
      await bob.fetchAll();
      await bob.send('hej själv');
      await alice.fetchAll();
      for (var i = 1; i <= 45; i++) {
        await alice.send('igår $i');
      }
      alice.now = bob.now = alice.now.add(const Duration(days: 1));
      await alice.send('idag');
      final boxes = await bob.messaging.inboxMailboxes(bob.peer);
      today = hex(boxes[0]);
      yesterday = hex(boxes[1]);
    });

    Iterable<String?> old() =>
        bob.texts.where((t) => t != null && t.startsWith('igår'));

    test('also when its answer comes last: nothing is lost', () async {
      relay.slow[yesterday] = Completer<void>();
      bob.transport.resume();
      await pumpEventQueue();
      await fireFetches(bob);
      // Today's has been asked for and has answered, and waits.
      expect(relay.inner.fetched, contains(today));
      expect(bob.texts, isNot(contains('idag')));
      relay.slow[yesterday]!.complete();
      await settle();
      expect(old(), hasLength(45));
      expect(bob.texts.last, 'idag');
      bob.transport.pause();
    });

    test('if it fails, the newer one waits for the next round', () async {
      relay.failing.add(yesterday);
      bob.transport.resume();
      await pumpEventQueue();
      await fireFetches(bob);
      await settle();
      expect(bob.texts, isNot(contains('idag')));
      relay.failing.clear();
      bob.transport.pause();
      bob.now = bob.now.add(const Duration(minutes: 1));
      bob.transport.resume();
      await pumpEventQueue();
      await fireFetches(bob);
      await settle();
      expect(old(), hasLength(45));
      expect(bob.texts.last, 'idag');
      bob.transport.pause();
    });
  });

  group('a packet the server refuses', () {
    late PickyRelay relay;
    late App alice, bob, carol;
    late Contact toBob, toCarol;

    setUp(() async {
      final inner = FakeRelay();
      relay = PickyRelay(inner);
      alice = await App(inner, null, (_) => relay, true, true).start();
      bob = await App(inner, null, null, true, true).start();
      carol = await App(inner, null, null, true, true).start();
      await exchange(alice, bob);
      toBob = alice.contacts.single;
      await exchange(alice, carol);
      toCarol = alice.contacts.firstWhere((c) => c.id != toBob.id);
      relay.refusing.add(hex(await alice.messaging.outgoingMailbox(toBob)));
    });

    MessageStore store() => alice.container.read(messageStoreProvider.notifier);

    Future<void> write(Contact to, String text) async {
      final (_, m) = await alice.messaging.send(contact: to, text: text);
      store().add(to.id, m);
    }

    test('stops neither other contacts nor the server status', () async {
      await write(toBob, 'nekas');
      await write(toCarol, 'till Carol');
      await alice.transport.sendPending();
      await carol.fetchAll();
      expect(carol.texts, ['till Carol']);
      final m = store().forContact(toBob.id).single;
      expect((m.pending, m.refused), (true, true));
      expect(alice.status, ServerStatus.ok);
      // Not sent over and over.
      await alice.transport.sendPending();
      await alice.transport.sendPending();
      expect(relay.refused, 1);
    });

    test(
      'is not sent later: nothing goes past it that cannot be read',
      () async {
        // More than the 40 skipped keys Olm keeps.
        for (var i = 0; i < 45; i++) {
          await write(toBob, 'nekas $i');
        }
        await alice.transport.sendPending();
        relay.refusing.clear();
        await write(toBob, 'efter');
        await alice.transport.sendPending();
        alice.now = alice.now.add(const Duration(hours: 2));
        await alice.restart();
        alice.transport.resume();
        await settle();
        alice.transport.pause();
        await bob.fetchAll();
        expect(bob.texts, ['efter']);
        final shown = store().forContact(toBob.id);
        expect(shown.where((m) => m.pending && m.refused), hasLength(45));
      },
    );

    test('a refused receipt leaves the outbox', () async {
      await alice.messaging.sendReceipt(toBob, texts: ['a' * 32]);
      expect(await alice.crypto.olm.outbox(), hasLength(1));
      await alice.transport.sendPending();
      expect(await alice.crypto.olm.outbox(), isEmpty);
    });

    test('can be removed, a picture with all its pieces', () async {
      final (pieces, picture) = await alice.messaging.sendImage(
        contact: toBob,
        image: twoPieces(),
      );
      expect(pieces.length, greaterThan(1));
      store().add(toBob.id, picture);
      await write(toBob, 'text');
      await write(toCarol, 'kvar');
      relay.inner.full.add(hex(await alice.messaging.outgoingMailbox(toCarol)));
      await alice.transport.sendPending();
      expect(relay.refused, 2, reason: 'one piece, and the text');
      expect((await alice.crypto.olm.outbox()).map((o) => o.refused), [
        for (final _ in pieces) true,
        true,
        false,
      ], reason: 'every piece, the text, and not the one to Carol');
      // Both can still be removed after a restart (review of #177).
      await alice.restart();
      await alice.transport.restoreSaved();
      expect(store().forContact(toBob.id).map((m) => (m.pending, m.refused)), [
        (true, true),
        (true, true),
      ]);
      final [p, t] = store().forContact(toBob.id);
      expect([p.refused, t.refused], [true, true]);

      await alice.transport.removeRefused(toBob.id, p);
      expect(store().forContact(toBob.id).single.text, 'text');
      expect(await alice.crypto.olm.files(), isEmpty);
      expect(await alice.crypto.olm.outbox(), hasLength(2));
      await alice.transport.removeRefused(toBob.id, t);
      expect(store().forContact(toBob.id), isEmpty);
      expect((await alice.crypto.olm.outbox()).single.file, isNull);
      expect(store().forContact(toCarol.id), hasLength(1));

      // What is written after it can still be read.
      relay.refusing.clear();
      await write(toBob, 'efteråt');
      await alice.transport.sendPending();
      await bob.fetchAll();
      expect(bob.texts, ['efteråt']);
    });
  });

  group('a removed contact does not come back', () {
    test('by a packet that was on its way', () async {
      final (alice, bob) = await met();
      await alice.send('hemligt');
      final key = bob.peer.olm!.identityKey;
      final inner = PacketV3.unwrap(alice.relay.dropped.single);
      await bob.transport.deleteContact(bob.peer);
      for (final packet in [
        inner,
        Uint8List.fromList([9, 9, 9]),
      ]) {
        await expectLater(
          bob.crypto.olm.receive(key, packet, onlySaved: true),
          throwsA(isA<CryptoException>()),
        );
      }
      expect(stateOf(bob)['contacts'], isEmpty);
      expect(stateOf(bob)['inbox'], isEmpty);
    });

    test('removed at any moment while its packet is read', () async {
      // Each time a little later: before, during and after the reading.
      for (var steps = 0; steps < 60; steps += 2) {
        final (alice, bob) = await met();
        await alice.send('hemligt');
        final contact = bob.peer;
        final box = (await bob.messaging.inboxMailboxes(contact)).first;
        Future<void>? removal;
        bob.relay.duringFetch = () async {
          removal = () async {
            for (var i = 0; i < steps; i++) {
              await null;
            }
            await bob.transport.deleteContact(contact);
          }();
        };
        try {
          await bob.transport.fetch(contact, box);
        } on CryptoException {
          // The packet was refused: the contact is no longer there.
        }
        await removal;
        await pumpEventQueue();
        expect(bob.contacts, isEmpty, reason: '$steps');
        expect(stateOf(bob)['contacts'], isEmpty, reason: '$steps');
        expect(stateOf(bob)['inbox'], isEmpty, reason: '$steps');
      }
    });

    test('by a list that was being read, but by a new meeting', () async {
      final (alice, bob) = await twoOnAppClock();
      await meet(alice, bob);
      final contacts = bob.container.read(contactsProvider.notifier);
      final peer = bob.peer;
      final reading = contacts.reload();
      await bob.transport.deleteContact(peer);
      await reading;
      expect(bob.contacts, isEmpty);
      expect(contacts.isRemoved(peer.id), isTrue);

      final shown = await alice.crypto.olm.showMeetingCode(fresh: true);
      final pending = await bob.crypto.olm.scanMeetingCode(shown.text);
      await bob.crypto.olm.acceptMeeting(
        pending,
        name: 'Alice',
        metAt: bob.now,
      );
      await contacts.reload();
      expect(bob.contacts, isEmpty);
      await contacts.reload(metAgain: peer.id);
      expect(bob.contacts, hasLength(1));
      expect(contacts.isRemoved(peer.id), isFalse);
    });
  });

  test('blocked between two packets: the rest is not read', () async {
    final (alice, bob) = await met();
    final all = [for (var i = 1; i <= 8; i++) 'nr $i'];
    for (final text in all) {
      await alice.send(text);
    }
    final settings = bob.container.read(transportSettingsProvider.notifier);
    final id = bob.peer.id;
    final sub = bob.container.listen(messageStoreProvider, (_, now) {
      if ((now[id] ?? const []).length == 1) {
        unawaited(settings.change((s) => s.withBlocked(id, true)));
      }
    });
    addTearDown(sub.close);
    final box = (await bob.messaging.inboxMailboxes(bob.peer)).first;
    await bob.transport.fetch(bob.peer, box);
    await settle();
    expect(bob.texts, isNot(contains('nr 8')));
    sub.close();
    await settings.change((s) => s.withBlocked(id, false));
    await bob.fetchAll();
    expect(bob.texts, all);
  });

  group('the clock', () {
    /// Alice with two kept messages, and the phone's time since it started.
    Future<(App, void Function(Duration))> kept() async {
      final (alice, bob) = await twoOnAppClock();
      var on = const Duration(hours: 5);
      alice.elapsed = () => on;
      await alice.restart();
      await meet(alice, bob);
      await alice.container
          .read(transportSettingsProvider.notifier)
          .change((s) => s.copyWith(history: HistoryLength.month));
      await alice.send('ett');
      await bob.fetchAll();
      await bob.send('två');
      await alice.fetchAll();
      for (final m in await alice.crypto.olm.inbox()) {
        await alice.crypto.olm.markShown(m.id, keep: true);
      }
      expect(await alice.crypto.olm.history(), hasLength(2));
      return (alice, (Duration d) => on += d);
    }

    Future<void> round(App app) async {
      app.transport.resume();
      await settle();
      app.transport.pause();
    }

    test('40 days ahead for a while removes nothing', () async {
      final (alice, pass) = await kept();
      await round(alice);
      final right = alice.now;
      alice.now = right.add(const Duration(days: 40));
      pass(const Duration(minutes: 5));
      await round(alice);
      // Also if the app starts while it is wrong.
      await alice.restart();
      await round(alice);
      expect(await alice.crypto.olm.history(), hasLength(2));
      expect(alice.messages, hasLength(2));
      alice.now = right.add(const Duration(minutes: 10));
      pass(const Duration(minutes: 5));
      await round(alice);
      expect(await alice.crypto.olm.history(), hasLength(2));
    });

    test('40 days that have passed remove what is old', () async {
      final (alice, pass) = await kept();
      await round(alice);
      alice.now = alice.now.add(const Duration(days: 40));
      pass(const Duration(days: 40));
      await round(alice);
      expect(await alice.crypto.olm.history(), isEmpty);
    });

    test('a phone that is turned off every night still removes', () async {
      final (alice, _) = await kept();
      for (var day = 0; day < 40; day++) {
        alice.boots++;
        alice.now = alice.now.add(const Duration(days: 1));
        final on = Duration(minutes: 2 + day * 5);
        alice.elapsed = () => on;
        await alice.restart();
        await round(alice);
      }
      expect(await alice.crypto.olm.history(), isEmpty);
    });

    test('a new time counts after a day, and at once after a restart of '
        'the phone', () {
      final at = DateTime.utc(2026, 12, 1);
      const start = Duration(hours: 5);
      final ahead = at.add(const Duration(days: 40));
      final first = HistoryClock.read(null, at, (boot: 1, elapsed: start));
      expect(first.time, at);
      final jumped = HistoryClock.read(first.next, ahead, (
        boot: 1,
        elapsed: start + const Duration(hours: 1),
      ));
      expect(jumped.time, at.add(const Duration(hours: 1)));
      final note = HistoryClock.parse(jumped.next.note)!;
      final later = HistoryClock.read(
        note,
        ahead.add(const Duration(hours: 23)),
        (boot: 1, elapsed: start + const Duration(hours: 24)),
      );
      expect(later.time, at.add(const Duration(hours: 24)));
      expect(identical(later.next, note), isTrue);
      final settled = ahead.add(const Duration(hours: 24));
      expect(
        HistoryClock.read(note, settled, (
          boot: 1,
          elapsed: start + const Duration(hours: 25),
        )).time,
        settled,
      );
      // Also when the phone has been on longer than at the last reading.
      for (final on in const [Duration(minutes: 1), Duration(hours: 15)]) {
        final restarted = HistoryClock.read(note, ahead, (
          boot: 2,
          elapsed: on,
        ));
        expect(restarted.time, ahead);
        expect(restarted.next.jumped, isNull);
      }
      // Nothing to save round after round.
      final same = HistoryClock.read(
        first.next,
        at.add(const Duration(minutes: 5)),
        (boot: 1, elapsed: start + const Duration(minutes: 5)),
      );
      expect(identical(same.next, first.next), isTrue);
      expect(HistoryClock.parse('nonsense'), isNull);
      expect(HistoryClock.parse('1:x'), isNull);
    });

    test('set back while the call waits: the next one is not late', () async {
      final (_, bob) = await met();
      await bob.container
          .read(transportSettingsProvider.notifier)
          .change((s) => s.copyWith(interval: FetchInterval.direct));
      bob.relay.duringFetch = () async {
        bob.now = bob.now.subtract(const Duration(hours: 1));
      };
      bob.transport.resume();
      await pumpEventQueue();
      expect(
        bob.timers.where((t) => t.isActive).single.after,
        Transport.fastGap,
      );
      bob.transport.pause();
    });

    test('set back after a 429: the server is asked again', () async {
      final (_, bob) = await met();
      bob.relay.failFetch = const RelayBusy(Duration(seconds: 60));
      await bob.container
          .read(transportSettingsProvider.notifier)
          .change((s) => s.copyWith(interval: FetchInterval.direct));
      bob.transport.resume();
      await pumpEventQueue();
      final before = bob.relay.dropped.length;
      await bob.send('för tidigt');
      expect(bob.relay.dropped.length, before);
      bob.now = bob.now.subtract(const Duration(days: 1));
      await bob.send('hej');
      expect(bob.relay.dropped.length, before + 2);
      bob.transport.pause();
    });

    test("a contact's fast clock does not keep its message below what is "
        'written after it', () async {
      final (alice, bob) = await twoOnAppClock();
      await meet(alice, bob);
      alice.now = alice.now.add(const Duration(minutes: 20));
      await alice.send('fråga');
      await bob.fetchAll();
      bob.now = bob.now.add(const Duration(minutes: 1));
      await bob.send('svar');
      expect(bob.texts, ['fråga', 'svar']);
    });
  });

  test('"Radera alla chattar" that fails does not stop what the app sends on '
      'its own', () async {
    final vault = FailingVault();
    final relay = FakeRelay();
    final alice = await App(relay, vault).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    // Large enough for a vault entry of its own, which is read again after
    // a new start. The phone is locked just then.
    await alice.messaging.sendImage(contact: alice.peer, image: twoPieces());
    await alice.restart();
    vault.failNextRead = true;
    await expectLater(alice.transport.deleteAllChats(), throwsA(anything));
    expect(alice.transport.clearingOutbox, isFalse);
  });

  test('"Prova anslutningen" asks about a mailbox that is nobody\'s, and '
      'changes nothing', () async {
    final (alice, _) = await twoOnAppClock();
    final fetched = <String>[];
    final relay = _Asked(alice.relay, fetched);
    final app = await App(alice.relay, null, (_) => relay, true, true).start();
    final server = Uri.parse('https://annan.example.se');
    expect(await app.transport.tryServer(server), ServerStatus.ok);
    expect(await app.transport.tryServer(server), ServerStatus.ok);
    expect(fetched.toSet(), hasLength(2), reason: 'a new one each time');
    relay.answers = false;
    expect(
      await app.transport.tryServer(server),
      ServerStatus.unavailable,
      reason: 'an answer that is not from a relay',
    );
    expect(app.status, ServerStatus.ok);
  });
}

final class _Asked extends PickyRelay {
  _Asked(super.inner, this.asked);
  final List<String> asked;
  bool answers = true;

  @override
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) async {
    asked.add(hex(mailboxId));
    if (!answers) return const RelayFetch([], null);
    return super.fetchAfter(mailboxId, after, abort: abort);
  }
}
