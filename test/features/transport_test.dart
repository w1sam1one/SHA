// P6: two apps, a fake server and fake timers. The messages, the outbox,
// 507 and 429, duplicates, failures (0004 §10), restarting, and the
// rounds of 0004 §9 (b). Needs the native library
// (tool/build_native_host.sh).
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/chat_controller.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/chat/message_store.dart';
import 'package:sha/features/chat/messaging_service.dart';
import 'package:sha/features/contacts/contacts_store.dart';
import 'package:sha/features/transport/relay_client.dart';
import 'package:sha/features/transport/transport.dart';
import 'package:sha/features/transport/transport_settings.dart';
import 'package:sha/l10n/texts_sv.dart';

import '../support/in_memory_vault.dart';
import '../support/two_apps.dart';

void main() {
  test('a message goes Alice → server → Bob, and back', () async {
    final (alice, bob) = await met();
    await alice.send('Hej Bob');
    expect(alice.relay.dropped, hasLength(1));
    expect(alice.relay.dropped.single[0], 3, reason: 'packet format 3');
    expect(alice.messages.single.pending, isFalse);
    expect(await alice.crypto.olm.outbox(), isEmpty);
    expect(alice.status, ServerStatus.ok);

    await bob.fetchAll();
    expect(bob.texts, ['Hej Bob']);
    expect(bob.messages.single.shown, isFalse);

    await bob.send('Hej Alice');
    await alice.fetchAll();
    expect(alice.texts, ['Hej Bob', 'Hej Alice']);
  });

  // Kryptogranskningen 2026-12-07, fynd 9: the padding inside Olm is spaces
  // at the end, and OlmPadding.unpad removes every space at the end. The
  // user's own spaces must not go with them: the text is inside JSON
  // (MessagePayload), which ends with "}".
  test('the user\'s own spaces and line breaks at the ends come through Olm '
      'and its padding unchanged', () async {
    final (alice, bob) = await met();
    const texts = ['slut  ', '  början', 'rad\n', ' \n ', 'a  b ', ' '];
    for (final text in texts) {
      await alice.send(text);
    }
    await bob.fetchAll();
    expect(bob.texts, texts);
    expect(alice.texts, texts, reason: 'the sender\'s own copy too');
    // And the other way, in a session that has had a reply (Olm type 1).
    await bob.send('svar   ');
    await alice.fetchAll();
    expect(alice.texts.last, 'svar   ');
  });

  test(
    'the same packet fetched again gives one message and no failure',
    () async {
      final (alice, bob) = await met();
      await alice.send('en gång');
      final ticks = bob.container.read(failureTickProvider);
      await bob.fetchAll();
      // Another instance: the relay hands out the same packet again.
      bob.relay.instance = '0000000000000002';
      await bob.fetchAll();
      expect(bob.relay.handedOut, 2);
      expect(bob.texts, ['en gång']);
      expect(bob.container.read(failureTickProvider), ticks);
      expect((await bob.crypto.olm.inbox()), hasLength(1));
    },
  );

  test(
    '507: the message waits and is sent again with the same bytes',
    () async {
      final (alice, bob) = await met();
      alice.relay.failDrop = const RelayFull();
      await alice.send('vänta');
      expect(alice.status, ServerStatus.full);
      expect(alice.messages.single.pending, isTrue);
      final saved = (await alice.crypto.olm.outbox()).single.packet;

      await alice.transport.sendPending();
      expect(alice.status, ServerStatus.ok);
      expect(alice.relay.dropped.single.sublist(17), saved);
      expect(alice.messages.single.pending, isFalse);
      await bob.fetchAll();
      expect(bob.texts, ['vänta']);
    },
  );

  test(
    '429: nothing is sent or fetched until Retry-After has passed',
    () async {
      final (alice, bob) = await met();
      alice.relay.failDrop = const RelayBusy(Duration(seconds: 30));
      await alice.send('upptagen');
      expect(alice.status, ServerStatus.busy);

      alice.now = alice.now.add(const Duration(seconds: 29));
      final fetches = alice.relay.fetches;
      await alice.transport.sendPending();
      await alice.fetchAll();
      expect(alice.relay.dropped, isEmpty);
      expect(alice.relay.fetches, fetches);

      alice.now = alice.now.add(const Duration(seconds: 2));
      await alice.transport.sendPending();
      expect(alice.relay.dropped, hasLength(1));
      await bob.fetchAll();
      expect(bob.texts, ['upptagen']);
    },
  );

  test('no answer: the message waits in the outbox', () async {
    final (alice, _) = await met();
    alice.relay.failDrop = const RelayUnavailable();
    await alice.send('nätet');
    expect(alice.status, ServerStatus.unavailable);
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.messages.single.pending, isTrue);
  });

  test('Tor chosen and no answer from Orbot: the status says so, the '
      'message waits, and the next answer clears it (F28, 0019)', () async {
    final (alice, bob) = await met();
    alice.relay.failDrop = const RelayNoProxy();
    await alice.send('utan Orbot');
    expect(alice.status, ServerStatus.noTor);
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.messages.single.pending, isTrue);
    expect(alice.relay.dropped, isEmpty);

    // The same when fetching.
    final contact = bob.contacts.single;
    final box = (await bob.messaging.inboxMailboxes(contact)).first;
    bob.relay.failFetch = const RelayNoProxy();
    await bob.transport.fetch(contact, box);
    expect(bob.status, ServerStatus.noTor);

    await alice.transport.sendPending();
    expect(alice.status, ServerStatus.ok);
    expect(alice.messages.single.pending, isFalse);
    await bob.fetchAll();
    expect(bob.status, ServerStatus.ok);
    expect(bob.texts, ['utan Orbot']);
  });

  test('what was said about Orbot is taken back when Tor is turned off or '
      'the port is changed, and not by another change (F28)', () async {
    final (alice, _) = await met();
    // The transport listens to the settings from when it is made.
    expect(alice.transport, isNotNull);
    final store = alice.container.read(transportSettingsProvider.notifier);
    final first = await alice.container.read(transportSettingsProvider.future);
    await store.save(first.copyWith(tor: true));
    for (final next in [
      first.copyWith(tor: false),
      first.copyWith(tor: true, torPort: 9050),
    ]) {
      alice.container
          .read(serverStatusProvider.notifier)
          .set(ServerStatus.noTor);
      // Another setting: Orbot is still not there.
      await store.save(
        first.copyWith(tor: true, interval: FetchInterval.sixty),
      );
      await pumpEventQueue();
      expect(alice.status, ServerStatus.noTor);
      await store.save(next);
      await pumpEventQueue();
      expect(alice.status, ServerStatus.ok, reason: '$next');
      await store.save(first.copyWith(tor: true));
    }
  });

  test('a changed packet is counted and shown once in the open chat', () async {
    final (alice, bob) = await met();
    await alice.send('original');
    final box = bob.relay.boxes.values.single;
    box[0] = Uint8List.fromList(box[0])..[box[0].length - 1] ^= 1;
    await bob.fetchAll();
    expect(bob.texts, isEmpty);
    expect(
      (await bob.crypto.olm.failureCounts(bob.peer.olm!.identityKey))
          .unreadable,
      1,
    );

    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(const SvTexts().failureNotices('Alice', sub.read().failures), [
      'Ett meddelande från Alice kunde inte läsas. Händer det igen, träffas '
          'och skanna varandras QR-koder på nytt.',
    ]);
    // Taken off the saved counter once shown.
    expect(
      (await bob.crypto.olm.failureCounts(bob.peer.olm!.identityKey))
          .unreadable,
      0,
    );
  });

  test('a packet that is not format 3 is counted as malformed and shows '
      'nothing', () async {
    final (alice, bob) = await met();
    await alice.send('x');
    final box = bob.relay.boxes.values.single;
    // Version bytes 2, 0 and 1: 0 and 1 are also Olm types.
    for (final v in [2, 0, 1]) {
      box.add(Uint8List.fromList([v, ...box[0].sublist(1)]));
    }
    final ticks = bob.container.read(failureTickProvider);
    await bob.fetchAll();
    // Another instance: the relay hands out all four packets again.
    bob.relay.instance = '0000000000000002';
    await bob.fetchAll();
    expect(bob.relay.handedOut, 8);
    expect(bob.texts, ['x']);
    expect(bob.container.read(failureTickProvider), ticks);
    final counts = await bob.crypto.olm.failureCounts(
      bob.peer.olm!.identityKey,
    );
    expect(counts.malformed, 3, reason: 'counted once each, not per fetch');
    expect(counts.unreadable, 0);
  });

  test('an open chat marks messages shown; until then they survive a '
      'restart, and so does the outbox', () async {
    final (alice, bob) = await met();
    await alice.send('läs mig');
    await bob.fetchAll();
    alice.relay.failDrop = const RelayUnavailable();
    await alice.send('inte skickat');

    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.texts, ['läs mig']);
    await alice.restart();
    await alice.transport.restoreSaved();
    // The sent one from the history (30 days by default), the other from
    // the outbox.
    expect(alice.texts, ['läs mig', 'inte skickat']);
    expect(alice.messages.map((m) => m.pending), [false, true]);

    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    addTearDown(sub.close);
    await pumpEventQueue();
    expect(sub.read().messages.single.text, 'läs mig');
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.messages.single.shown, isTrue);

    await alice.transport.sendPending();
    await bob.fetchAll();
    expect(bob.texts, ['läs mig', 'inte skickat']);
  });

  test('with history, sent and shown messages are there after a restart; '
      'with "Spara inte" they are not, and the history is removed '
      '(0010 (B))', () async {
    final (alice, bob) = await met();
    await alice.send('hej Bob');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    expect(await bob.crypto.olm.inbox(), isEmpty);
    await bob.send('hej Alice');
    await alice.fetchAll();

    for (final app in [alice, bob]) {
      await app.restart();
      await app.transport.restoreSaved();
      expect(app.texts, ['hej Bob', 'hej Alice']);
    }

    // "Spara inte": the history goes at once, and nothing is kept after.
    for (final app in [alice, bob]) {
      final now = await app.container.read(transportSettingsProvider.future);
      await app.container
          .read(transportSettingsProvider.notifier)
          .save(now.copyWith(history: HistoryLength.none));
      expect(await app.crypto.olm.history(), isEmpty);
    }
    await alice.send('inte sparat');
    await bob.fetchAll();
    final again = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    again.close();
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(await alice.crypto.olm.history(), isEmpty);
    for (final app in [alice, bob]) {
      await app.restart();
      await app.transport.restoreSaved();
    }
    expect(bob.texts, isEmpty);
    // Alice never opened the chat: "hej Alice" has not been shown, so it is
    // still in the inbox (0005 (i)). "inte sparat" was sent and not kept.
    expect(alice.texts, ['hej Alice']);
  });

  test('a cold start prunes by the saved choice, not the default, even if '
      'the settings are not read yet (review of #46)', () async {
    final (alice, bob) = await met();
    await alice.send('ett år');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    final now = await bob.container.read(transportSettingsProvider.future);
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.year));
    // 60 days later the app starts again, and the transport starts before
    // anything has read the settings.
    bob.now = DateTime.now().toUtc().add(const Duration(days: 60));
    bob.container.dispose();
    bob.newContainer();
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    expect(await bob.crypto.olm.history(), hasLength(1));
    expect(bob.texts, ['ett år']);
  });

  test('"Radera alla chattar" removes the history, what is read but not '
      'shown, what waits to be sent, and the chats (F17, G15)', () async {
    final (alice, bob) = await met();
    await alice.send('visat');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    await bob.send('skickat');
    // A new start, so no chat is open: the next one stays in the inbox.
    await bob.restart();
    await bob.transport.restoreSaved();
    await alice.send('inte visat');
    await bob.fetchAll();
    bob.relay.failDrop = const RelayUnavailable();
    await bob.send('väntar');
    expect(bob.texts, ['visat', 'skickat', 'inte visat', 'väntar']);
    expect(await bob.crypto.olm.history(), hasLength(2));
    expect(await bob.crypto.olm.inbox(), hasLength(1));
    expect(await bob.crypto.olm.outbox(), hasLength(1));

    // One that arrives while it runs: in the chat, not in the inbox read.
    bob.container
        .read(messageStoreProvider.notifier)
        .add(
          bob.peer.id,
          ChatMessage(
            id: 'under',
            outgoing: false,
            sentAt: DateTime.now().toUtc(),
            text: 'under raderingen',
            savedId: 'inte-läst-än',
            shown: false,
          ),
        );
    await bob.transport.deleteAllChats();
    expect(bob.texts, ['under raderingen']);
    bob.container
        .read(messageStoreProvider.notifier)
        .removeWhere((m) => m.id == 'under');
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(await bob.crypto.olm.contacts(), hasLength(1));
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.texts, isEmpty);

    // What waited is not sent. The contact and the session stay: both
    // ways still work, past the packet that was never sent.
    final dropped = bob.relay.dropped.length;
    await bob.transport.sendPending();
    expect(bob.relay.dropped, hasLength(dropped));
    await bob.send('nytt');
    await alice.fetchAll();
    expect(alice.texts, ['visat', 'skickat', 'inte visat', 'nytt']);
    await alice.send('efteråt');
    await bob.fetchAll();
    expect(bob.texts, ['nytt', 'efteråt']);
  });

  test('"Radera alla chattar" while the outbox is being sent: the packet on '
      'its way goes, the rest is not sent, and nothing is kept (F17, '
      'G15)', () async {
    final (alice, bob) = await met();
    for (final text in ['ett', 'två']) {
      final (_, m) = await bob.messaging.send(contact: bob.peer, text: text);
      bob.container.read(messageStoreProvider.notifier).add(bob.peer.id, m);
    }
    bob.relay.duringDrop = () => bob.transport.deleteAllChats();
    await bob.transport.sendPending();
    expect(bob.relay.dropped, hasLength(1));
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(bob.texts, isEmpty);
    // What is written after it is sent as usual.
    await bob.send('tre');
    await alice.fetchAll();
    expect(alice.texts, ['ett', 'tre']);
  });

  test('"Radera en kontakt" removes the contact, the chat, the history, '
      'what waits to be sent and what the settings keep; nothing is sent '
      'after, and a new meeting starts over (F17, G15)', () async {
    final (alice, bob) = await met();
    await alice.send('visat');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    bob.relay.failDrop = const RelayUnavailable();
    await bob.send('väntar');
    final contact = bob.peer;
    final store = bob.container.read(transportSettingsProvider.notifier);
    await store.save(
      (await bob.container.read(transportSettingsProvider.future))
          .withBlocked(contact.id, true)
          .withChatTheme(contact.id, ChatTheme.monochrome),
    );
    expect(await bob.crypto.olm.history(), hasLength(1));
    expect(await bob.crypto.olm.outbox(), hasLength(1));
    expect(
      utf8.decode(bob.vault.values['olm.state.v1']!),
      contains(contact.id),
    );

    await bob.transport.deleteContact(contact);
    expect(bob.contacts, isEmpty);
    expect(await bob.crypto.olm.contacts(), isEmpty);
    expect(await bob.crypto.olm.outbox(), isEmpty);
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(bob.container.read(messageStoreProvider)[contact.id], isNull);
    final settings = await bob.container.read(transportSettingsProvider.future);
    expect(settings.blockedChats, isEmpty);
    expect(settings.monochromeChats, isEmpty);
    expect(settings.server, bob.server);
    // Nothing about the contact is left in what is saved: not its key, and
    // not its ID in the settings.
    final saved = utf8.decode(bob.vault.values['olm.state.v1']!);
    expect(saved, isNot(contains(contact.id)));
    expect(saved, isNot(contains(base64.encode(contact.olm!.identityKey))));
    expect(bob.vault.values.keys.where((n) => n.startsWith('h.')), isEmpty);

    final dropped = bob.relay.dropped.length;
    await bob.transport.sendPending();
    expect(bob.relay.dropped, hasLength(dropped));
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.contacts, isEmpty);
    expect(bob.container.read(messageStoreProvider)[contact.id], isNull);

    // They meet again: a new contact, an empty chat, not blocked.
    await exchange(alice, bob);
    expect(
      bob.container.read(contactsProvider.notifier).isRemoved(contact.id),
      isFalse,
    );
    await alice.send('igen');
    await bob.fetchAll();
    expect(bob.texts, ['igen']);
    await bob.send('svar');
    await alice.fetchAll();
    expect(alice.texts.last, 'svar');
  });

  test('a contact removed while a fetch is on its way: nothing is read, and '
      'the contact is not saved again by its packets (F17, G15)', () async {
    final (alice, bob) = await met();
    await alice.send('på väg');
    final contact = bob.peer;
    final mailboxes = await bob.messaging.inboxMailboxes(contact);
    bob.relay.duringFetch = () => bob.transport.deleteContact(contact);
    final fetches = bob.relay.fetches;
    for (final m in mailboxes) {
      await bob.transport.fetch(contact, m);
    }
    // Only the fetch that was on its way reached the server.
    expect(bob.relay.fetches, fetches + 1);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(bob.container.read(messageStoreProvider)[contact.id], isNull);
    final saved = jsonDecode(
      utf8.decode(bob.vault.values['olm.state.v1']!),
    ) as Map<String, Object?>;
    expect(saved['contacts'], isEmpty);
    expect(saved['cursors'] ?? const {}, isEmpty);
  });

  test('"Radera en kontakt" that cannot be saved: the error is passed on '
      'and the contact is listed again (F17)', () async {
    final relay = FakeRelay();
    final vault = FailingVault();
    final alice = await App(relay).start();
    final bob = await App(relay, vault).start();
    await exchange(alice, bob);
    final contact = bob.peer;
    vault.failWrites = true;
    await expectLater(
      bob.transport.deleteContact(contact),
      throwsA(isA<CryptoException>()),
    );
    vault.failWrites = false;
    expect(bob.contacts.map((c) => c.id), [contact.id]);
    expect(
      bob.container.read(contactsProvider.notifier).isRemoved(contact.id),
      isFalse,
    );
    await alice.send('kvar');
    await bob.fetchAll();
    expect(bob.texts, ['kvar']);
  });

  test(
    'a blocked contact: its mailboxes are not fetched, not even in a '
    'round, and nothing is sent to it; after unblocking both work (F17)',
    () async {
      final (alice, bob) = await met();
      Future<void> block(bool on) => setBlocked(bob, on);

      await block(true);
      await alice.send('blockerad');
      await bob.fetchAll();
      expect(bob.texts, isEmpty);
      final before = bob.relay.fetches;
      var planned = bob.timers.length;
      bob.transport.resume();
      await pumpEventQueue();
      bob.transport.pause();
      // The round plans no fetch of Alice's three mailboxes, only the next
      // round (review of #98: before, this part tested nothing).
      expect(bob.timers.length - planned, 1, reason: 'only the next round');
      expect(bob.relay.fetches, before, reason: 'no mailbox of Alice fetched');
      final dropped = bob.relay.dropped.length;
      await bob.send('väntar på avblockering');
      await bob.transport.sendPending();
      expect(bob.relay.dropped.length, dropped);
      expect(await bob.crypto.olm.outbox(), hasLength(1));

      await block(false);
      planned = bob.timers.length;
      bob.transport.resume();
      await pumpEventQueue();
      bob.transport.pause();
      expect(
        bob.timers.length - planned,
        1 + (await bob.messaging.inboxMailboxes(bob.peer)).length,
        reason: 'unblocked: her mailboxes and the next round',
      );
      await bob.fetchAll();
      expect(bob.texts, contains('blockerad'));
      await bob.transport.sendPending();
      expect(await bob.crypto.olm.outbox(), isEmpty);
      await alice.fetchAll();
      expect(alice.texts, contains('väntar på avblockering'));
    },
  );

  test('blocked while a fetch or a send is on its way: nothing fetched is '
      'shown and the rest is not sent; after unblocking all of it comes '
      '(review of #98)', () async {
    final (alice, bob) = await met();
    await alice.send('på väg');
    bob.relay.duringFetch = () => setBlocked(bob, true);
    await bob.fetchAll();
    expect(bob.texts, isEmpty);

    await setBlocked(bob, false);
    await bob.fetchAll();
    expect(bob.texts, ['på väg']);

    // Two messages wait; the block comes while the first is sent.
    for (final text in ['ett', 'två']) {
      final (_, m) = await bob.messaging.send(contact: bob.peer, text: text);
      bob.container.read(messageStoreProvider.notifier).add(bob.peer.id, m);
    }
    final dropped = bob.relay.dropped.length;
    bob.relay.duringDrop = () => setBlocked(bob, true);
    await bob.transport.sendPending();
    expect(bob.relay.dropped.length, dropped + 1);
    expect(await bob.crypto.olm.outbox(), hasLength(1));

    await setBlocked(bob, false);
    await bob.transport.sendPending();
    expect(await bob.crypto.olm.outbox(), isEmpty);
    await alice.fetchAll();
    expect(alice.texts, containsAllInOrder(['ett', 'två']));
  });

  test('"För alltid" removes nothing by time: ten years on, a round and a '
      'start still show it (the owner\'s decision 2026-11-30, 0010)', () async {
    final (alice, bob) = await met();
    await alice.send('för alltid');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    final now = await bob.container.read(transportSettingsProvider.future);
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.forever));
    expect(await bob.crypto.olm.history(), hasLength(1));
    bob.now = DateTime.now().toUtc().add(const Duration(days: 3650));
    // Saved again ten years on, a round, and a new start.
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.forever));
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(await bob.crypto.olm.history(), hasLength(1));
    expect(bob.texts, ['för alltid']);
  });

  test('a shorter time takes effect when it is saved, and the history shown '
      'at start follows the choice (0010 (B))', () async {
    final (alice, bob) = await met();
    await alice.send('gammalt');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    final now = await bob.container.read(transportSettingsProvider.future);
    // Shown with 7 days chosen, and read back 8 days later without a round.
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.week));
    expect(await bob.crypto.olm.history(), hasLength(1));
    await bob.restart();
    bob.now = DateTime.now().toUtc().add(const Duration(days: 8));
    await bob.transport.restoreSaved();
    expect(bob.texts, isEmpty);
    // Saved again with the clock 8 days on: it goes at once.
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.week));
    expect(await bob.crypto.olm.history(), isEmpty);
  });

  test('what the history no longer keeps leaves the open chat too, not only '
      'the disk (helhetsgranskningen 2026-11, d-A1)', () async {
    // Olm on the app's clock too, so the disk and the chat prune by the
    // same time (review of #62).
    final relay = FakeRelay();
    final alice = await App(relay, null, null, true).start();
    final bob = await App(relay, null, null, true).start();
    await exchange(alice, bob);
    await alice.send('gammalt');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    expect(bob.texts, ['gammalt']);
    final settings = await bob.container.read(transportSettingsProvider.future);
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(settings.copyWith(history: HistoryLength.week));
    expect(await bob.crypto.olm.history(), hasLength(1));
    // Eight days later, without a restart: a round prunes the disk and the
    // chat, while the app stays open.
    bob.now = bob.now.add(const Duration(days: 8));
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(bob.texts, isEmpty, reason: 'the chat still showed it');
    sub.close();
    // The chat and the disk agree: nothing comes back after a restart.
    await bob.restart();
    await bob.transport.restoreSaved();
    expect(bob.texts, isEmpty);
    // Alice's own copy: she sent it on her clock, which has not moved.
    expect(alice.texts, ['gammalt']);
  });

  test('the history counts from when a message was kept, not from when it '
      'was written: a message shown today stays (review of #62)', () async {
    // Olm and the messaging service on the app's clock: the text's own time
    // (t), the time kept on disk and the chat's clock are all the test's.
    final relay = FakeRelay();
    final alice = await App(relay, null, null, true, true).start();
    final bob = await App(relay, null, null, true, true).start();
    await exchange(alice, bob);
    await alice.send('skrivet för länge sedan'); // t = 2026-11-16
    await bob.fetchAll(); // waits in the inbox, unread
    final settings = await bob.container.read(transportSettingsProvider.future);
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(settings.copyWith(history: HistoryLength.week));
    // Bob opens the chat 20 days later: kept today, t is 20 days old.
    bob.now = bob.now.add(const Duration(days: 20));
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    expect(bob.texts, ['skrivet för länge sedan']);
    expect(await bob.crypto.olm.history(), hasLength(1), reason: 'kept');
    // Two rounds the same day: kept today, so it stays in the chat and on
    // disk. Pruned by t it would go in the first round, come back from the
    // history in the same round, and go for good in the second.
    for (var round = 0; round < 2; round++) {
      bob.transport.resume();
      await pumpEventQueue();
      bob.transport.pause();
      expect(bob.texts, ['skrivet för länge sedan'], reason: 'round $round');
    }
    expect(await bob.crypto.olm.history(), hasLength(1));
    sub.close();
    // Eight days after it was shown, it goes from both.
    bob.now = bob.now.add(const Duration(days: 8));
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    expect(bob.texts, isEmpty);
    expect(await bob.crypto.olm.history(), isEmpty);
  });

  test('a message still waiting in the outbox is not removed from the chat '
      'by the history time', () async {
    final (alice, _) = await met();
    alice.relay.failDrop = const RelayUnavailable();
    await alice.send('väntar på servern');
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.texts, ['väntar på servern']);
    final settings = await alice.container.read(
      transportSettingsProvider.future,
    );
    alice.now = alice.now.add(const Duration(days: 8));
    await alice.container
        .read(transportSettingsProvider.notifier)
        .save(settings.copyWith(history: HistoryLength.week));
    expect(alice.texts, ['väntar på servern']);
    expect(await alice.crypto.olm.outbox(), hasLength(1));
  });

  test('a message still waiting in the inbox or the outbox is not removed '
      'from the chat by the history time', () async {
    final (alice, bob) = await met();
    await alice.send('väntar');
    await bob.fetchAll(); // in Bob's inbox, not shown: no chat is open
    expect(bob.texts, ['väntar']);
    final settings = await bob.container.read(transportSettingsProvider.future);
    bob.now = bob.now.add(const Duration(days: 8));
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(settings.copyWith(history: HistoryLength.week));
    expect(bob.texts, ['väntar']);
    expect(await bob.crypto.olm.inbox(), hasLength(1));
  });

  test('a history entry the vault cannot read does not stop the rounds '
      '(review of #46)', () async {
    final relay = FakeRelay();
    final vault = _UnreadableHistoryVault();
    final alice = await App(relay).start();
    final bob = await App(relay, vault).start();
    await exchange(alice, bob);
    await alice.send('först');
    await bob.fetchAll();
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    sub.close();
    expect(await bob.crypto.olm.history(), hasLength(1));
    vault.historyUnreadable = true;
    await bob.restart();
    await alice.send('sedan');
    final fetches = relay.fetches;
    bob.transport.resume();
    await pumpEventQueue();
    for (final t in [...bob.timers]) {
      t.fire();
    }
    await pumpEventQueue();
    bob.transport.pause();
    expect(relay.fetches, greaterThan(fetches));
    expect(bob.texts, ['sedan']);
  });

  test(
    'a round removes what is older than the chosen time (0010 (B))',
    () async {
      final (alice, bob) = await met();
      await alice.send('gammalt');
      await bob.fetchAll();
      final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
      await pumpEventQueue();
      sub.close();
      final now = await bob.container.read(transportSettingsProvider.future);
      await bob.container
          .read(transportSettingsProvider.notifier)
          .save(now.copyWith(history: HistoryLength.week));
      expect(await bob.crypto.olm.history(), hasLength(1));
      // The history is pruned by the transport's clock.
      bob.now = DateTime.now().toUtc().add(const Duration(days: 8));
      bob.transport.resume();
      await pumpEventQueue();
      bob.transport.pause();
      expect(await bob.crypto.olm.history(), isEmpty);
    },
  );

  test('rounds: every mailbox once inside the interval, then a new round; '
      'pause stops every timer', () async {
    final (alice, _) = await met();
    alice.transport.resume();
    await pumpEventQueue();
    // Three mailboxes for the one contact, and the next round. The first
    // round after the app opens is short (the owner, 2026-11-29).
    expect(alice.timers, hasLength(4));
    final opening = alice.timers.last;
    expect(opening.after, Transport.openingWindow);
    for (final t in alice.timers.take(3)) {
      expect(t.after, lessThan(Transport.openingWindow));
    }
    final fetches = alice.relay.fetches;
    for (final t in alice.timers.take(3)) {
      t.fire();
    }
    await pumpEventQueue();
    expect(alice.relay.fetches, fetches + 3);

    opening.fire();
    await pumpEventQueue();
    expect(alice.timers, hasLength(8));
    // Then the chosen interval, each mailbox at its own time inside it.
    final round = alice.timers.last;
    expect(round.after, FetchInterval.five.duration!);
    for (final t in alice.timers.skip(4).take(3)) {
      expect(t.after, lessThan(FetchInterval.five.duration!));
    }
    round.fire();
    await pumpEventQueue();
    expect(alice.timers, hasLength(12));

    alice.transport.pause();
    expect(alice.timers.where((t) => t.isActive), isEmpty);
    expect(alice.transport.running, isFalse);
  });

  test('the first round after a start waits for the saved contacts', () async {
    final (alice, _) = await met();
    alice.container.dispose();
    alice.newContainer();
    await alice.container.read(transportSettingsProvider.future);
    alice.transport.resume(); // contacts not read yet
    await pumpEventQueue();
    expect(alice.timers, hasLength(4), reason: 'three mailboxes and a round');
  });

  test('a new interval starts a new round with it', () async {
    final (alice, _) = await met();
    alice.transport.resume();
    await pumpEventQueue();
    await alice.container
        .read(transportSettingsProvider.notifier)
        .save(
          TransportSettings(
            server: Uri.parse('https://server.test'),
            interval: FetchInterval.sixty,
          ),
        );
    await pumpEventQueue();
    expect(
      alice.timers.where((t) => t.isActive).last.after,
      FetchInterval.sixty.duration!,
    );
    expect(alice.timers.take(4).where((t) => t.isActive), isEmpty);
  });

  test('a value of its own from a minute sets the round (F19)', () async {
    final (alice, _) = await met();
    alice.transport.resume();
    await pumpEventQueue();
    for (final (settings, every) in [
      (
        TransportSettings(
          server: Uri.parse('https://server.test'),
          interval: FetchInterval.custom,
          customInterval: const Duration(seconds: 90),
        ),
        const Duration(seconds: 90),
      ),
      (
        TransportSettings(
          server: Uri.parse('https://server.test'),
          interval: FetchInterval.one,
        ),
        const Duration(minutes: 1),
      ),
    ]) {
      await alice.container
          .read(transportSettingsProvider.notifier)
          .save(settings);
      await pumpEventQueue();
      expect(alice.timers.where((t) => t.isActive).last.after, every);
    }
  });

  // Kodgranskningen 2026-12-07, fynd 2: one contact and four hours. The
  // opening round was fetched, then nothing while the app was open.
  test('a value of its own of four hours with one contact: the round after '
      'the opening one fetches every mailbox too', () async {
    final (alice, bob) = await met();
    await bob.container
        .read(transportSettingsProvider.notifier)
        .save(
          TransportSettings(
            server: bob.server,
            interval: FetchInterval.custom,
            customInterval: const Duration(hours: 4),
          ),
        );
    bob.transport.resume();
    await pumpEventQueue();
    expect(bob.timers.where((t) => t.isActive), hasLength(4));
    final opening = bob.timers.last;
    expect(opening.after, Transport.openingWindow);
    for (final t in bob.timers.take(3)) {
      t.fire();
    }
    await pumpEventQueue();
    await alice.send('efter öppningen');
    opening.fire();
    await pumpEventQueue();
    final round = [
      for (final t in bob.timers)
        if (t.isActive) t,
    ];
    expect(round, hasLength(4), reason: 'three mailboxes and the next round');
    expect(round.last.after, const Duration(hours: 4));
    for (final t in round.take(3)) {
      expect(t.after, lessThan(const Duration(hours: 4)));
      t.fire();
    }
    await pumpEventQueue();
    expect(bob.texts, ['efter öppningen']);
    bob.transport.pause();
  });

  test(
    'a message dropped late on day D is still fetched on day D + 2, '
    "within the relay's 48 hours (helhetsgranskningen 2026-11, b-A1)",
    () async {
      final relay = FakeRelay();
      final alice = await App(relay, null, null, false, true).start();
      final bob = await App(relay, null, null, false, true).start();
      await exchange(alice, bob);
      // 23:00 UTC on day D. The relay keeps the packet until 23:00 on D + 2.
      alice.now = DateTime.utc(2026, 11, 16, 23);
      await alice.send('kl 23');
      expect(relay.dropped, hasLength(1));
      // Bob first opens the app 25.5 hours later, on day D + 2. With only
      // today's and yesterday's mailbox the message was never fetched.
      bob.now = DateTime.utc(2026, 11, 18, 0, 30);
      await bob.fetchAll();
      expect(bob.texts, ['kl 23']);
      // Three mailboxes per contact, no more (0004 §9: the spam limit).
      expect(await bob.messaging.inboxMailboxes(bob.peer), hasLength(3));
    },
  );

  test('a failed save while fetching is not lost: the next round reads the '
      'packet again (0004 §6)', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    await alice.send('viktigt');

    bob.transport.resume();
    await pumpEventQueue();
    bobVault.failWrites = true;
    for (final t in [...bob.timers.take(3)]) {
      t.fire(); // must not throw out of the timer
    }
    await pumpEventQueue();
    expect(bob.texts, isEmpty);

    bobVault.failWrites = false;
    await bob.fetchAll();
    expect(bob.texts, ['viktigt']);
  });

  test('a round that fails still plans the next one, and the saved '
      'messages are restored then (review S2)', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    await alice.send('sparat');
    await bob.fetchAll(); // in Bob's inbox, not shown
    await bob.restart();

    // The round's first vault read (the mailbox keys) fails.
    bobVault.failNextRead = true;
    bob.transport.resume();
    await pumpEventQueue();
    final active = bob.timers.where((t) => t.isActive).toList();
    expect(active, hasLength(1), reason: 'no fetches, but the next round');
    expect(bob.texts, ['sparat'], reason: 'restored before the failure');

    active.single.fire(); // the next round works
    await pumpEventQueue();
    expect(bob.timers.where((t) => t.isActive), hasLength(4));
  });

  test('contacts that could not be read are read again', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    bob.container.dispose();
    bob.newContainer();
    bobVault.failNextRead = true;
    final store = bob.container.read(contactsProvider.notifier);
    await expectLater(store.ready, throwsA(isA<CryptoException>()));
    await store.ready;
    expect(bob.contacts.single.name, 'Alice');
  });

  test('the app opens: one round within seconds, then the interval; a '
      'pause and resume within 30 s does not start another opening round '
      '(ägaren 2026-11-29, b-B3)', () async {
    final (alice, _) = await met();
    alice.transport.resume();
    await pumpEventQueue();
    expect(alice.timers.last.after, Transport.openingWindow);
    // The opening round's fetches fire; then the screen turns off and on
    // 10 s later: no new opening round, the normal round continues.
    for (final t in alice.timers.take(3)) {
      t.fire();
    }
    await pumpEventQueue();
    alice.transport.pause();
    alice.now = alice.now.add(const Duration(seconds: 10));
    alice.transport.resume();
    await pumpEventQueue();
    expect(
      alice.timers.where((t) => t.isActive).last.after,
      FetchInterval.five.duration!,
    );
    // Opened again after a long pause: an opening round again.
    alice.transport.pause();
    alice.now = alice.now.add(const Duration(minutes: 20));
    alice.transport.resume();
    await pumpEventQueue();
    expect(
      alice.timers.where((t) => t.isActive).last.after,
      Transport.openingWindow,
    );
    // A changed interval starts a normal round at once.
    final settings = await alice.container.read(
      transportSettingsProvider.future,
    );
    await alice.container
        .read(transportSettingsProvider.notifier)
        .save(settings.copyWith(interval: FetchInterval.sixty));
    await pumpEventQueue();
    expect(
      alice.timers.where((t) => t.isActive).last.after,
      FetchInterval.sixty.duration!,
    );
  });

  test('a visit shorter than the opening window, and a return within 30 s: '
      'the opening round is run again, since its fetches never fired '
      '(review of #73)', () async {
    final (alice, _) = await met();
    alice.transport.resume();
    await pumpEventQueue();
    expect(alice.timers, hasLength(4));
    expect(alice.timers.last.after, Transport.openingWindow);
    // One of the three fetches fires, then the app is left for 10 s.
    final fetches = alice.relay.fetches;
    alice.timers.first.fire();
    await pumpEventQueue();
    expect(alice.relay.fetches, fetches + 1);
    alice.transport.pause();
    alice.now = alice.now.add(const Duration(seconds: 10));
    alice.transport.resume();
    await pumpEventQueue();
    final again = alice.timers.where((t) => t.isActive).toList();
    expect(again, hasLength(4));
    expect(again.last.after, Transport.openingWindow);
    // Once every fetch has fired, the guard holds.
    for (final t in again.take(3)) {
      t.fire();
    }
    await pumpEventQueue();
    expect(alice.relay.fetches, fetches + 4);
    alice.transport.pause();
    alice.now = alice.now.add(const Duration(seconds: 10));
    alice.transport.resume();
    await pumpEventQueue();
    expect(
      alice.timers.where((t) => t.isActive).last.after,
      FetchInterval.five.duration!,
    );
  });

  test('a pause and resume during a round gives one set of timers', () async {
    final (alice, _) = await met();
    alice.transport
      ..resume()
      ..pause()
      ..resume();
    await pumpEventQueue();
    expect(alice.timers.where((t) => t.isActive), hasLength(4));
  });

  test('a full mailbox for one contact does not stop the others', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bob = await App(relay).start();
    final carol = await App(relay).start();
    await exchange(alice, bob);
    // Alice meets Carol too.
    final aliceCode = await alice.crypto.olm.publishBundle();
    final carolCode = await carol.crypto.olm.publishBundle();
    await alice.container
        .read(contactsProvider.notifier)
        .addScanned(
          bundle: carolCode,
          addressingKey: carol.identity,
          name: 'Carol',
          metAt: alice.now,
        );
    await carol.container
        .read(contactsProvider.notifier)
        .addScanned(
          bundle: aliceCode,
          addressingKey: alice.identity,
          name: 'Alice',
          metAt: carol.now,
        );
    final toBob = alice.contacts.firstWhere((c) => c.name == 'Bob');
    final toCarol = alice.contacts.firstWhere((c) => c.name == 'Carol');
    relay.full.add(hex(await alice.messaging.outgoingMailbox(toBob)));

    for (final (c, text) in [(toBob, 'b1'), (toBob, 'b2'), (toCarol, 'c1')]) {
      final (_, m) = await alice.messaging.send(contact: c, text: text);
      alice.container.read(messageStoreProvider.notifier).add(c.id, m);
    }
    await alice.transport.sendPending();
    expect(alice.status, ServerStatus.full);
    expect(
      (await alice.crypto.olm.outbox()).map((o) => o.text.length),
      hasLength(2),
      reason: 'both of Bob\'s wait, in order',
    );
    await carol.fetchAll();
    expect(carol.texts, ['c1']);
  });

  test('a second message with the same ID is not kept on disk', () async {
    final (alice, bob) = await met();
    final json = MessagePayload(
      id: 'same',
      sentAt: alice.now,
      text: 'två gånger',
    ).encode();
    for (var i = 0; i < 2; i++) {
      final out = await alice.crypto.olm.encrypt(
        alice.peer.olm!.identityKey,
        json,
      );
      await alice.transport.sendPending();
      expect(out.packet, isNotEmpty);
    }
    await bob.fetchAll();
    expect(bob.texts, ['två gånger']);
    expect(await bob.crypto.olm.inbox(), hasLength(1));
  });

  test('the contact\'s time reaches the session rule, and a round removes '
      'the old session (0009 (iv))', () async {
    final relay = FakeRelay();
    final alice = App(relay, null, null, true);
    final bob = App(relay, null, null, true);
    // The payload's time comes from the computer's clock (MessagingService).
    for (final app in [alice, bob]) {
      app.now = DateTime.now().toUtc();
    }
    await alice.start();
    await bob.start();
    await exchange(alice, bob);
    List<Map<String, Object?>> bobsSessions() {
      final state =
          jsonDecode(utf8.decode(bob.vault.values['olm.state.v1']!)) as Map;
      final c =
          (state['contacts'] as Map)[base64.encode(bob.peer.olm!.identityKey)]
              as Map;
      return (c['sessions'] as List).cast<Map<String, Object?>>();
    }

    // Bob scanned Alice, so he has a session of his own. Alice writes on
    // hers, which becomes his newest.
    await alice.send('hej');
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
    expect(bobsSessions().map((s) => s['qualified']), [null, null]);

    // Three days later Alice writes again, and the payload's time says so.
    for (final app in [alice, bob]) {
      app.now = app.now.add(const Duration(hours: 73));
    }
    final json = MessagePayload(
      id: 'senare',
      sentAt: alice.now,
      text: 'tre dagar senare',
    ).encode();
    await alice.crypto.olm.encrypt(alice.peer.olm!.identityKey, json);
    await alice.transport.sendPending();
    await bob.fetchAll();
    expect(bob.texts, ['hej', 'tre dagar senare']);
    expect(bobsSessions().first['qualified'], isA<int>());
    // A first round shows the saved messages; it is too early to remove.
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    expect(bobsSessions(), hasLength(2));

    // 72 h later a round removes Bob's own, unused session, with nothing
    // else to save.
    bob.now = bob.now.add(const Duration(hours: 72));
    bob.transport.resume();
    await pumpEventQueue();
    bob.transport.pause();
    expect(bobsSessions(), hasLength(1));
  });

  test('a text that is too long is refused before anything is saved', () async {
    final (alice, _) = await met();
    await expectLater(
      alice.messaging.send(
        contact: alice.peer,
        text: 'x' * (MessagingService.maxTextLength + 1),
      ),
      throwsA(isA<MessageTooLongException>()),
    );
    expect(await alice.crypto.olm.outbox(), isEmpty);
  });

  test('the status is neutral until the server answers', () async {
    final (alice, _) = await met();
    await alice.restart();
    expect(alice.status, ServerStatus.ok);
  });

  test('without a server address nothing is sent or fetched', () async {
    final relay = FakeRelay();
    final alice = App(relay);
    await alice.crypto.createIdentity();
    await alice.crypto.olm.ensureAccount();
    await alice.container.read(transportSettingsProvider.future);
    alice.transport.resume();
    await pumpEventQueue();
    expect(alice.timers, isEmpty);
    expect(alice.status, ServerStatus.notConfigured);
    await alice.transport.sendPending();
    expect(relay.dropped, isEmpty);
  });
  // F16 a-5 (helhetsgranskningen 2026-11): a call that threw may still have
  // saved (olm_service.dart). What it saved is read back and shown now.
  test('a receive that saved but threw: the message is shown now, not at '
      'the next start (a-5)', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    await alice.send('landade');
    bobVault.throwAfterNextWrite = true;
    await expectLater(bob.fetchAll(), throwsA(isA<CryptoException>()));
    expect(await bob.crypto.olm.inbox(), hasLength(1), reason: 'it landed');
    expect(bob.texts, ['landade']);
  });

  test('the same inbox entry read again is no duplicate: it stays until '
      'the chat has shown it, and is kept then (a-5, review of #62)', () async {
    final (alice, bob) = await met();
    await alice.send('en gång');
    await bob.fetchAll(); // in the inbox and in the chat
    await bob.transport.reloadSaved();
    expect(await bob.crypto.olm.inbox(), hasLength(1), reason: 'not taken');
    expect(bob.texts, ['en gång']);
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    await pumpEventQueue();
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(await bob.crypto.olm.history(), hasLength(1), reason: 'kept');
    sub.close();
  });

  test('"restored" is false until what was saved is read, and stays true '
      'while it is read again (F36: what comes then is new)', () async {
    final (alice, bob) = await met();
    expect(bob.transport.restored, isFalse);
    await bob.transport.restoreSaved();
    expect(bob.transport.restored, isTrue);
    await alice.send('ny');
    await bob.fetchAll();
    final again = bob.transport.reloadSaved();
    expect(bob.transport.restored, isTrue);
    await again;
    expect(bob.transport.restored, isTrue);
  });

  test('an encrypt that saved but threw: the message is shown and sent '
      'anyway (a-5)', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    final chat = bob.container.read(chatProvider(bob.peer.id).notifier);
    bobVault.throwAfterNextWrite = true;
    // No error either, since the message was saved: the text would come back
    // in the field and could be sent twice (kodgranskningen 2026-12-07,
    // finding 7). The next test has the error when nothing was saved.
    await chat.send('landade ändå');
    await pumpEventQueue();
    expect(bob.texts, ['landade ändå'], reason: 'read back from the outbox');
    // Sent at once (sendSoon), not in the next round: no round is started.
    await alice.fetchAll();
    expect(alice.texts, ['landade ändå']);
    sub.close();
  });

  test('an encrypt that threw before saving: the error is passed on, and '
      'nothing is shown or sent', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    await exchange(alice, bob);
    final sub = bob.container.listen(chatProvider(bob.peer.id), (_, _) {});
    addTearDown(sub.close);
    final chat = bob.container.read(chatProvider(bob.peer.id).notifier);
    bobVault.failWrites = true;
    await expectLater(chat.send('nej'), throwsA(isA<CryptoException>()));
    bobVault.failWrites = false;
    await pumpEventQueue();
    expect(bob.texts, isEmpty);
    expect(relay.dropped, isEmpty);
    await chat.send('ja');
    await pumpEventQueue();
    await alice.fetchAll();
    expect(alice.texts, ['ja']);
  });

  test('a mailbox that is still on its way is not asked for again '
      '(kodgranskningen 2026-12-07, finding 3)', () async {
    final (alice, bob) = await met();
    await alice.send('hej');
    final box = (await bob.messaging.inboxMailboxes(bob.peer)).first;
    final gate = Completer<void>();
    bob.relay.duringFetch = () => gate.future;
    final first = bob.transport.fetch(bob.peer, box);
    await pumpEventQueue();
    await bob.transport.fetch(bob.peer, box);
    expect(bob.relay.fetches, 1);
    gate.complete();
    await first;
    expect(bob.texts, ['hej']);
    await bob.transport.fetch(bob.peer, box);
    expect(bob.relay.fetches, 2, reason: 'asked for again when it has ended');
    // Also after one that failed.
    bob.relay.failFetch = const RelayUnavailable();
    await bob.transport.fetch(bob.peer, box);
    await bob.transport.fetch(bob.peer, box);
    expect(bob.relay.fetches, 4);
  });

  test('a markSent that saved but threw: the message is shown as sent now, '
      'not at the next start (a-5, review of #78)', () async {
    final relay = FakeRelay();
    final aliceVault = FailingVault();
    final alice = await App(relay, aliceVault).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    // "Spara inte": markSent saves once, the outbox without the message.
    final now = await alice.container.read(transportSettingsProvider.future);
    await alice.container
        .read(transportSettingsProvider.notifier)
        .save(now.copyWith(history: HistoryLength.none));
    final (_, message) = await alice.messaging.send(
      contact: alice.peer,
      text: 'skickat',
    );
    alice.container
        .read(messageStoreProvider.notifier)
        .add(alice.peer.id, message);
    expect(alice.messages.single.pending, isTrue);

    aliceVault.throwAfterNextWrite = true;
    await expectLater(
      alice.transport.sendPending(),
      throwsA(isA<CryptoException>()),
    );
    expect(await alice.crypto.olm.outbox(), isEmpty, reason: 'it landed');
    expect(alice.messages.single.pending, isFalse);
    await bob.fetchAll();
    expect(bob.texts, ['skickat']);
  });

  test('a markSent that threw before saving: the message still waits '
      '(a-5)', () async {
    final relay = FakeRelay();
    final aliceVault = FailingVault();
    final alice = await App(relay, aliceVault).start();
    final bob = await App(relay).start();
    await exchange(alice, bob);
    final (_, message) = await alice.messaging.send(
      contact: alice.peer,
      text: 'väntar',
    );
    alice.container
        .read(messageStoreProvider.notifier)
        .add(alice.peer.id, message);

    aliceVault.failWrites = true;
    await expectLater(
      alice.transport.sendPending(),
      throwsA(isA<CryptoException>()),
    );
    aliceVault.failWrites = false;
    expect(await alice.crypto.olm.outbox(), hasLength(1));
    expect(alice.messages.single.pending, isTrue);
  });

  test('an addContact that saved but threw: the contact is listed now, not '
      'at the next start (a-5, review of #78)', () async {
    final relay = FakeRelay();
    final alice = await App(relay).start();
    final bobVault = FailingVault();
    final bob = await App(relay, bobVault).start();
    final aliceCode = await alice.crypto.olm.publishBundle();
    // The list is read first, so that only the fix can list Alice below.
    await bob.container.read(contactsProvider.notifier).ready;
    bobVault.throwAfterNextWrite = true;
    await expectLater(
      bob.container
          .read(contactsProvider.notifier)
          .addScanned(
            bundle: aliceCode,
            addressingKey: alice.identity,
            name: 'Alice',
            metAt: bob.now,
          ),
      throwsA(isA<CryptoException>()),
    );
    expect(await bob.crypto.olm.contacts(), hasLength(1), reason: 'saved');
    expect(bob.container.read(contactsProvider).map((c) => c.name), ['Alice']);
  });

  // F25a (0016): the relay's marker per mailbox.
  group('the fast mode (0016 (B4), F25c)', () {
    Future<void> fast(
      App app, [
      FetchInterval interval = FetchInterval.direct,
    ]) => app.container
        .read(transportSettingsProvider.notifier)
        .save(TransportSettings(server: app.server, interval: interval));

    List<FakeTimer> active(App app) => [
      for (final t in app.timers)
        if (t.isActive) t,
    ];

    test('an interval under a minute is the fast mode, a minute is not', () {
      expect(Transport.isFast(FetchInterval.direct.duration!), isTrue);
      expect(Transport.isFast(const Duration(seconds: 59)), isTrue);
      expect(Transport.isFast(FetchInterval.one.duration!), isFalse);
      expect(Transport.isFast(FetchInterval.five.duration!), isFalse);
      // More mailboxes than one call takes: each by itself, as before.
      const s5 = Duration(seconds: 5);
      expect(Transport.isFast(s5, HttpRelayClient.maxFetchMailboxes), isTrue);
      expect(
        Transport.isFast(s5, HttpRelayClient.maxFetchMailboxes + 1),
        isFalse,
      );
      expect(HttpRelayClient.maxFetchMailboxes, 256);
    });

    test("one call with every mailbox, each contact's oldest first, held "
        'for 25 seconds; no call per mailbox', () async {
      final (alice, bob) = await met();
      await fast(bob);
      bob.transport.resume();
      await pumpEventQueue();
      final relay = bob.relay;
      expect(relay.manyAsks, hasLength(1));
      expect(relay.manyWaits, [const Duration(seconds: 25)]);
      expect(relay.fetches, 0);
      final newestFirst = await bob.messaging.inboxMailboxes(bob.peer);
      expect(
        [for (final a in relay.manyAsks.single) hex(a.mailbox)],
        [for (final m in newestFirst.reversed) hex(m)],
      );
      // Only the next call is planned, a second after this one.
      expect(active(bob).single.after, Transport.fastGap);
      expect(bob.status, ServerStatus.ok);

      await alice.send('snabbt');
      active(bob).single.fire();
      await pumpEventQueue();
      expect(relay.manyAsks, hasLength(2));
      expect(bob.texts, ['snabbt']);
      bob.transport.pause();
    });

    test('one call at a time, and pause gives it up without touching the '
        'status', () async {
      final (alice, bob) = await met();
      await fast(bob);
      final relay = bob.relay..hold = Completer<void>();
      bob.transport.resume();
      await pumpEventQueue();
      expect(relay.manyAsks, hasLength(1));
      expect(active(bob), isEmpty, reason: 'nothing more while it is held');
      final status = bob.status;

      await alice.send('medan appen är stängd');
      bob.transport.pause();
      await pumpEventQueue();
      expect(relay.aborted, 1);
      expect(bob.status, status);
      expect(active(bob), isEmpty);
      expect(bob.texts, isEmpty, reason: 'nothing is read after the pause');

      // Back in front: a new call, and the message.
      relay.hold = null;
      bob.transport.resume();
      await pumpEventQueue();
      expect(relay.manyAsks, hasLength(2));
      expect(bob.texts, ['medan appen är stängd']);
      bob.transport.pause();
    });

    test(
      'a held call ends when a packet comes, and the next call follows',
      () async {
        final (alice, bob) = await met();
        await fast(bob);
        final hold = Completer<void>();
        bob.relay.hold = hold;
        bob.transport.resume();
        await pumpEventQueue();
        await alice.send('hej');
        bob.relay.hold = null;
        hold.complete();
        await pumpEventQueue();
        expect(bob.texts, ['hej']);
        expect(bob.relay.aborted, 0);
        expect(active(bob).single.after, Transport.fastGap);
        bob.transport.pause();
      },
    );

    test('an empty answer that the server did not hold gives a pause of 30 '
        'seconds, not a new call at once', () async {
      final (_, bob) = await met();
      await fast(bob);
      bob.relay.waited = false;
      bob.transport.resume();
      await pumpEventQueue();
      expect(bob.relay.manyAsks, hasLength(1));
      expect(active(bob).single.after, const Duration(seconds: 30));
      expect(Transport.fastPause, const Duration(seconds: 30));
      bob.transport.pause();
    });

    test('an answer with packets that the server did not hold is followed '
        'by a call at once', () async {
      final (alice, bob) = await met();
      await fast(bob);
      await alice.send('fanns redan');
      bob.relay.waited = false;
      bob.transport.resume();
      await pumpEventQueue();
      expect(bob.texts, ['fanns redan']);
      expect(active(bob).single.after, Transport.fastGap);
      bob.transport.pause();
    });

    test('a call that took longer than a second is followed at once', () async {
      final (_, bob) = await met();
      await fast(bob);
      bob.relay.duringFetch = () async {
        bob.now = bob.now.add(const Duration(seconds: 25));
      };
      bob.transport.resume();
      await pumpEventQueue();
      expect(active(bob).single.after, Duration.zero);
      bob.transport.pause();
    });

    test(
      'a failed call gives the pause, and 429 waits for Retry-After',
      () async {
        final (_, bob) = await met();
        await fast(bob);
        bob.relay.failFetch = const RelayUnavailable();
        bob.transport.resume();
        await pumpEventQueue();
        expect(bob.status, ServerStatus.unavailable);
        expect(active(bob).single.after, Transport.fastPause);

        bob.relay.failFetch = const RelayBusy(Duration(minutes: 2));
        active(bob).single.fire();
        await pumpEventQueue();
        expect(bob.status, ServerStatus.busy);
        expect(active(bob).single.after, const Duration(minutes: 2));
        // Fired too early (the clock has not moved): no call.
        final calls = bob.relay.manyAsks.length;
        active(bob).single.fire();
        await pumpEventQueue();
        expect(bob.relay.manyAsks, hasLength(calls));
        bob.transport.pause();
      },
    );

    test("yesterday's mailbox is read before today's, whatever order the "
        'server answers in', () async {
      final relay = FakeRelay();
      final alice = await App(relay, null, null, false, true).start();
      final bob = await App(relay, null, null, false, true).start();
      await exchange(alice, bob);
      alice.now = DateTime.utc(2026, 11, 16, 23);
      await alice.send('igår');
      alice.now = DateTime.utc(2026, 11, 17, 1);
      await alice.send('idag');
      bob.now = DateTime.utc(2026, 11, 17, 2);
      await fast(bob);
      final seen = <List<String?>>[];
      bob.container.listen(messageStoreProvider, (_, _) {
        if (seen.isEmpty || seen.last.length != bob.texts.length) {
          seen.add(bob.texts);
        }
      });
      bob.transport.resume();
      await pumpEventQueue();
      expect(relay.manyAsks, hasLength(1));
      expect(bob.texts, unorderedEquals(['igår', 'idag']));
      expect(seen.first, ['igår']);
      bob.transport.pause();
    });

    test('the markers are saved and sent in the next call, and a new start '
        'of the relay gives everything again, once in the chat', () async {
      final (alice, bob) = await met();
      await fast(bob);
      await alice.send('ett');
      bob.transport.resume();
      await pumpEventQueue();
      expect((await bob.crypto.olm.relayCursors()).values, [
        '0000000000000001:0000000000000001',
      ]);
      final handed = bob.relay.handedOut;

      active(bob).single.fire();
      await pumpEventQueue();
      expect(bob.relay.handedOut, handed, reason: 'nothing fetched again');
      expect([
        for (final a in bob.relay.manyAsks.last) a.after?.stored,
      ], contains('0000000000000001:0000000000000001'));

      bob.relay.instance = '0000000000000002';
      active(bob).single.fire();
      await pumpEventQueue();
      expect(bob.relay.handedOut, handed + 1);
      expect(bob.texts, ['ett']);
      expect((await bob.crypto.olm.relayCursors()).values, [
        '0000000000000002:0000000000000001',
      ]);
      bob.transport.pause();
    });

    test('after a new start of the relay an old marker in an emptied '
        'mailbox does not make every call hand out everything again '
        '(review of #124)', () async {
      final relay = FakeRelay();
      final alice = await App(relay, null, null, false, true).start();
      final bob = await App(relay, null, null, false, true).start();
      await exchange(alice, bob);
      alice.now = bob.now = DateTime.utc(2026, 11, 16, 23);
      await alice.send('igår');
      await fast(bob);
      bob.transport.resume();
      await pumpEventQueue();
      expect(bob.texts, ['igår']);

      // The relay starts again: it keeps nothing, and has a new instance.
      relay
        ..boxes.clear()
        ..instance = '0000000000000002';
      alice.now = bob.now = DateTime.utc(2026, 11, 17, 1);
      await alice.send('idag');
      active(bob).single.fire();
      await pumpEventQueue();
      expect(bob.texts, unorderedEquals(['igår', 'idag']));
      final handed = relay.handedOut;

      // Yesterday's mailbox, asked for first, still has its old marker.
      active(bob).single.fire();
      await pumpEventQueue();
      expect(relay.manyInstances.last, '0000000000000002');
      expect(relay.handedOut, handed, reason: 'nothing handed out again');
      bob.transport.pause();
    });

    test(
      'a new contact is asked for at once, not when the held call ends',
      () async {
        final relay = FakeRelay();
        final alice = await App(relay).start();
        final bob = await App(relay).start();
        final carol = await App(relay).start();
        await exchange(alice, bob);
        await fast(bob);
        relay.hold = Completer<void>();
        bob.transport.resume();
        await pumpEventQueue();
        expect(relay.manyAsks.single, hasLength(3));
        await exchange(carol, bob);
        await pumpEventQueue();
        expect(relay.aborted, 1);
        expect(relay.manyAsks.last, hasLength(6));
        bob.transport.pause();
      },
    );

    test('a round that fails while a packet is read waits like after a '
        'failed call, never zero (review of #125)', () async {
      final relay = FakeRelay();
      final alice = await App(relay).start();
      final bobVault = FailingVault();
      final bob = await App(relay, bobVault).start();
      await exchange(alice, bob);
      await alice.send('går inte att spara');
      await fast(bob);
      relay.duringFetch = () async => bobVault.failWrites = true;
      bob.transport.resume();
      await pumpEventQueue();
      expect(relay.manyAsks, hasLength(1));
      expect(active(bob).single.after, Transport.fastPause);
      bobVault.failWrites = false;
      active(bob).single.fire();
      await pumpEventQueue();
      expect(bob.texts, ['går inte att spara']);
      bob.transport.pause();
    });

    // Kodgranskningen 2026-12-07, fynd 1: the relay answers 400 to a call
    // that names a mailbox twice, and then nothing was fetched for anyone.
    // A new contact with a known addressing key is refused now
    // (olm_contacts_test.dart), but a list saved before that may hold one.
    test('two contacts with the same addressing key: each mailbox is asked '
        'for once', () async {
      final (_, bob) = await met();
      final alice = bob.peer;
      bob.container
          .read(contactsProvider.notifier)
          .add(
            Contact(
              identity: alice.identity,
              name: 'Adam',
              verifiedAt: bob.now,
              olm: OlmContact(
                id: 'ad' * 32,
                identityKey: Uint8List(32)..fillRange(0, 32, 0xad),
                addressingKey: alice.identity.publicKey,
                name: 'Adam',
                metAt: bob.now,
              ),
            ),
          );
      expect(bob.contacts, hasLength(2));
      await fast(bob);
      bob.transport.resume();
      await pumpEventQueue();
      final asked = [for (final a in bob.relay.manyAsks.single) hex(a.mailbox)];
      expect(asked, hasLength(3));
      expect(asked.toSet(), hasLength(asked.length));
      bob.transport.pause();
    });

    test('a blocked contact is not asked for', () async {
      final (alice, bob) = await met();
      await fast(bob);
      await setBlocked(bob, true);
      await alice.send('till en som blockerat');
      bob.transport.resume();
      await pumpEventQueue();
      expect(bob.relay.manyAsks, isEmpty);
      expect(bob.texts, isEmpty);
      bob.transport.pause();
    });

    test(
      'a longer interval leaves the fast mode: a call per mailbox again',
      () async {
        final (_, bob) = await met();
        await fast(bob);
        final relay = bob.relay..hold = Completer<void>();
        bob.transport.resume();
        await pumpEventQueue();
        await fast(bob, FetchInterval.five);
        await pumpEventQueue();
        expect(relay.aborted, 1, reason: 'the held call is given up');
        expect(relay.manyAsks, hasLength(1));
        expect(
          active(bob),
          hasLength(4),
          reason: 'three mailboxes and a round',
        );
        bob.transport.pause();
      },
    );
  });

  test("the longer intervals give each contact's mailboxes their times "
      'oldest first (0016, answer 10)', () async {
    final (alice, _) = await met();
    final contact = alice.peer;
    InboxMailbox box(int age) =>
        (contact: contact, mailbox: Uint8List(16)..[0] = age, age: age);
    const s = Duration(seconds: 1);
    final out = Transport.oldestFirst([
      (item: box(0), at: s * 3),
      (item: box(2), at: s * 40),
      (item: box(1), at: s * 20),
    ]);
    expect([for (final r in out) r.item.age], [2, 1, 0]);
    expect([for (final r in out) r.at], [s * 3, s * 20, s * 40]);

    // In the rounds: the timers fire in time order, and the fetches go to
    // the day before yesterday's mailbox first, round after round (each
    // round shuffles again).
    alice.transport.resume();
    await pumpEventQueue();
    final newestFirst = await alice.messaging.inboxMailboxes(contact);
    for (var round = 0; round < 6; round++) {
      final own = [...alice.timers.skip(round * 4).take(3)]
        ..sort((a, b) => a.after.compareTo(b.after));
      final before = alice.relay.fetched.length;
      for (final t in own) {
        t.fire();
        await pumpEventQueue();
      }
      expect(alice.relay.fetched.skip(before), [
        for (final m in newestFirst.reversed) hex(m),
      ], reason: 'round $round');
      alice.timers[round * 4 + 3].fire();
      await pumpEventQueue();
    }
    alice.transport.pause();
  });

  group('the marker', () {
    Future<Map<String, String>> cursors(App app) =>
        app.crypto.olm.relayCursors();

    test('the next fetch asks from the marker and gets only what is new, '
        'also after a restart', () async {
      final (alice, bob) = await met();
      await alice.send('ett');
      await bob.fetchAll();
      expect(bob.texts, ['ett']);
      final saved = await cursors(bob);
      expect(saved.values, ['0000000000000001:0000000000000001']);
      final handed = bob.relay.handedOut;

      await bob.fetchAll();
      expect(bob.relay.handedOut, handed, reason: 'nothing fetched again');
      expect(
        bob.relay.asked.whereType<RelayCursor>().map((c) => c.stored),
        contains('0000000000000001:0000000000000001'),
      );

      await bob.restart();
      await alice.send('två');
      await bob.fetchAll();
      expect(bob.relay.handedOut, handed + 1, reason: 'only the new one');
      expect(bob.texts, contains('två'));
    });

    test('an empty mailbox saves no marker', () async {
      final (_, bob) = await met();
      await bob.fetchAll();
      expect(await cursors(bob), isEmpty);
    });

    test(
      'a new relay start hands out everything again, once in the chat',
      () async {
        final (alice, bob) = await met();
        await alice.send('före');
        await bob.fetchAll();
        final handed = bob.relay.handedOut;
        bob.relay.instance = '0000000000000002';
        await bob.fetchAll();
        expect(bob.relay.handedOut, greaterThan(handed));
        expect(bob.texts, ['före']);
        expect((await cursors(bob)).values, [
          '0000000000000002:0000000000000001',
        ]);
      },
    );

    test('a packet that could not be saved is fetched again: the marker '
        'only moves after everything is saved', () async {
      final relay = FakeRelay();
      final alice = await App(relay).start();
      final bobVault = FailingVault();
      final bob = await App(relay, bobVault).start();
      await exchange(alice, bob);
      await alice.send('sparas sedan');
      bobVault.failWrites = true;
      await expectLater(bob.fetchAll(), throwsA(isA<CryptoException>()));
      bobVault.failWrites = false;
      expect(bob.texts, isEmpty);
      expect(await cursors(bob), isEmpty);
      await bob.fetchAll();
      expect(bob.texts, ['sparas sedan']);
    });
  });
}

/// A vault whose history entries cannot be decrypted once
/// [historyUnreadable] is set, as a damaged file on Android.
final class _UnreadableHistoryVault extends InMemoryVault {
  bool historyUnreadable = false;

  @override
  Future<Uint8List?> read(String name) async {
    if (historyUnreadable && name.startsWith('h.')) {
      throw const CryptoException('damaged', CryptoErrorKind.corrupt);
    }
    return super.read(name);
  }
}

/// Blocks or unblocks [app]'s contact (F17).
Future<void> setBlocked(App app, bool on) async {
  final now = await app.container.read(transportSettingsProvider.future);
  await app.container
      .read(transportSettingsProvider.notifier)
      .save(now.withBlocked(app.peer.id, on));
}
