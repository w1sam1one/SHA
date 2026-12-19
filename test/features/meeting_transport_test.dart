// F33, 0029: packet version 4 in the transport, the confirmation packet,
// and what a contact had before. Two apps on a fake relay. OGRANSKAT
// (0029). Needs the native library (tool/build_native_host.sh).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import '../support/two_apps.dart';

extension on App {
  List<FakeTimer> get confirmTimers => [
    for (final t in transport.confirmTimers.values)
      if (t.isActive) t as FakeTimer,
  ];

  /// The app is opened: a round starts, and the confirmation is planned.
  Future<void> open() async {
    transport.resume();
    await pumpEventQueue();
  }

  /// Fires the confirmation timers, as if the hour had passed.
  Future<void> passTheHour() async {
    while (confirmTimers.isNotEmpty) {
      confirmTimers.first.fire();
      await pumpEventQueue();
    }
    await transport.sendPending();
  }

  Future<OlmContact> get olmPeer async => (await crypto.olm.contacts()).single;

  void pass(Duration d) => now = now.add(d);
}

void _passBoth(App a, App b, Duration d) {
  a.pass(d);
  b.pass(d);
}

void main() {
  test('new contacts: messages go in version 4 to the mailboxes of '
      'the meeting key, and the first one that arrives confirms', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    expect(alice.peer.olm!.addressingKey, isNull);
    await alice.send('hej');
    final packet = alice.relay.dropped.single;
    expect(packet[0], 4);
    // Shown as sent, although it waits for the confirmation.
    expect(alice.messages.single.pending, isFalse);
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
    expect((await bob.olmPeer).meeting, OlmMeetingState.confirmed);
    expect(bob.peer.olm!.meeting, OlmMeetingState.confirmed);
    await bob.send('hej själv');
    await alice.fetchAll();
    expect(alice.texts, ['hej', 'hej själv']);
    expect((await alice.olmPeer).meeting, OlmMeetingState.confirmed);
    // The server never saw a version 3 packet.
    expect(alice.relay.dropped.every((p) => p[0] == 4), isTrue);
  });

  test('the confirmation packet goes within the hour, confirms the '
      'meeting, and is never shown or kept', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    await alice.open();
    expect(alice.confirmTimers, hasLength(1));
    expect(
      alice.confirmTimers.single.after,
      lessThanOrEqualTo(const Duration(hours: 1)),
    );
    expect(alice.relay.dropped, isEmpty);
    await alice.passTheHour();
    expect(alice.relay.dropped.single[0], 4);
    // Planned once: a new round does not plan another.
    await alice.open();
    expect(alice.confirmTimers, isEmpty);
    await bob.fetchAll();
    expect(bob.texts, isEmpty);
    expect(await bob.crypto.olm.inbox(), isEmpty);
    expect(await bob.crypto.olm.history(), isEmpty);
    expect(await alice.crypto.olm.history(), isEmpty);
    expect((await bob.olmPeer).meeting, OlmMeetingState.confirmed);
    alice.transport.pause();
  });

  test('old contacts, only one has scanned: everything works as before, '
      'both ways', () async {
    final (alice, bob) = await twoOnAppClock();
    await exchange(alice, bob);
    await halfMeet(alice, bob); // only Bob scans
    await bob.send('från Bob');
    expect(bob.relay.dropped.last[0], 3);
    await alice.fetchAll();
    expect(alice.texts, ['från Bob']);
    await alice.send('från Alice');
    await bob.fetchAll();
    expect(bob.texts, ['från Bob', 'från Alice']);
    // Bob's confirmation packet goes to a mailbox Alice does not read.
    await bob.open();
    await bob.passTheHour();
    expect(bob.relay.dropped.last[0], 4);
    await alice.fetchAll();
    // Nothing new: her own message and Bob's first one.
    expect(alice.texts, ['från Bob', 'från Alice']);
    expect((await bob.olmPeer).meeting, OlmMeetingState.unconfirmed);
    bob.transport.pause();
  });

  test('old contacts, both have scanned: the confirmation packets switch '
      'both to version 4, and version 3 is closed after 48 hours', () async {
    final (alice, bob) = await twoOnAppClock();
    await exchange(alice, bob);
    await meet(alice, bob);
    await alice.open();
    await bob.open();
    await alice.passTheHour();
    await bob.passTheHour();
    await alice.fetchAll();
    await bob.fetchAll();
    expect((await alice.olmPeer).meeting, OlmMeetingState.confirmed);
    expect((await bob.olmPeer).meeting, OlmMeetingState.confirmed);
    final before = alice.relay.dropped.length;
    await alice.send('nytt lås');
    await bob.send('här också');
    expect(alice.relay.dropped.skip(before).every((p) => p[0] == 4), isTrue);
    await alice.fetchAll();
    await bob.fetchAll();
    expect(alice.texts, ['nytt lås', 'här också']);
    expect(bob.texts, ['här också', 'nytt lås']);
    // Both have seen an ordinary message with the new key.
    expect((await alice.olmPeer).receivesV3, isTrue);
    _passBoth(alice, bob, const Duration(hours: 49));
    await alice.fetchAll();
    await bob.fetchAll();
    expect((await alice.olmPeer).receivesV3, isFalse);
    expect((await bob.olmPeer).receivesV3, isFalse);
    expect(alice.peer.olm!.receivesV3, isFalse);
    alice.transport.pause();
    bob.transport.pause();
  });

  test('a version 3 packet is not read from a contact that has no version '
      '3, and counts as a broken packet', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    await alice.send('hej');
    await bob.fetchAll();
    // A version 3 packet in one of the mailboxes Bob reads for Alice.
    final box = (await bob.messaging.meetingInbox(bob.peer)).first.mailbox;
    final out = await alice.crypto.olm.encrypt(
      alice.peer.olm!.identityKey,
      '{"v":3,"id":"x","t":1,"m":"nedgraderat"}',
    );
    await bob.relay.drop(box, PacketV3.wrap(box, out.packet));
    await bob.fetchAll();
    expect(bob.texts, ['hej']);
    final counts = await bob.crypto.olm.failureCounts(
      bob.peer.olm!.identityKey,
    );
    expect(counts.malformed, 1);
    // Fetched again, it is counted once.
    await bob.fetchAll();
    expect(
      (await bob.crypto.olm.failureCounts(bob.peer.olm!.identityKey)).malformed,
      1,
    );
  });

  test('a version 4 packet that no key opens shows nothing', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    await alice.send('hej');
    final packet = Uint8List.fromList(alice.relay.dropped.single);
    packet[packet.length - 1] ^= 1;
    final box = Uint8List.fromList(packet.sublist(1, 17));
    alice.relay.boxes.clear();
    await bob.relay.drop(box, packet);
    await bob.fetchAll();
    expect(bob.texts, isEmpty);
    expect((await bob.olmPeer).meeting, OlmMeetingState.unconfirmed);
    // Counted as a broken packet, once.
    await bob.fetchAll();
    expect(
      (await bob.crypto.olm.failureCounts(bob.peer.olm!.identityKey)).malformed,
      1,
    );
  });

  test('a version 3 packet in another mailbox than the one it names is a '
      'broken packet', () async {
    final (alice, bob) = await twoOnAppClock();
    await exchange(alice, bob);
    await alice.send('hej');
    final packet = alice.relay.dropped.single;
    final boxes = await bob.messaging.inboxMailboxes(bob.peer);
    alice.relay.boxes.clear();
    // Moved to yesterday's mailbox, which Bob also reads.
    await bob.relay.drop(boxes[1], packet);
    await bob.fetchAll();
    expect(bob.texts, isEmpty);
    expect(
      (await bob.crypto.olm.failureCounts(bob.peer.olm!.identityKey)).malformed,
      1,
    );
  });

  test('a confirmation that is planned is not sent once the meeting is '
      'confirmed', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    await alice.open();
    expect(alice.confirmTimers, hasLength(1));
    await bob.send('hej');
    await alice.fetchAll();
    expect((await alice.olmPeer).meeting, OlmMeetingState.confirmed);
    final before = alice.relay.dropped.length;
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(before));
    alice.transport.pause();
  });

  test('a confirmed phone that gets a version 3 packet confirms again, a '
      'day after the last time', () async {
    final (alice, bob) = await twoOnAppClock();
    await exchange(alice, bob);
    await meet(alice, bob);
    await bob.open();
    await bob.passTheHour();
    await alice.fetchAll();
    expect((await alice.olmPeer).meeting, OlmMeetingState.confirmed);
    // Alice's confirmation is lost on the way.
    await alice.open();
    await alice.passTheHour();
    alice.relay.boxes.clear();
    expect((await alice.olmPeer).confirmationDue, isFalse);
    // Bob has not seen her key work, so he still sends as before.
    await bob.send('gammalt lås');
    expect(bob.relay.dropped.last[0], 3);
    await alice.fetchAll();
    expect(alice.texts, ['gammalt lås']);
    _passBoth(alice, bob, const Duration(hours: 24));
    expect((await alice.olmPeer).confirmationDue, isTrue);
    final before = alice.relay.dropped.length;
    await alice.open();
    await alice.passTheHour();
    expect(alice.relay.dropped, hasLength(before + 1));
    await bob.fetchAll();
    expect((await bob.olmPeer).meeting, OlmMeetingState.confirmed);
    alice.transport.pause();
    bob.transport.pause();
  });

  test('what a contact had before is closed only when every mailbox has '
      'been fetched once more, and not by confirmations alone', () async {
    final (alice, bob) = await twoOnAppClock();
    await exchange(alice, bob);
    await meet(alice, bob);
    await alice.open();
    await bob.open();
    await alice.passTheHour();
    await bob.passTheHour();
    await alice.fetchAll();
    await bob.fetchAll();
    alice.transport.pause();
    bob.transport.pause();
    // Only confirmations so far: nobody has been seen to switch.
    _passBoth(alice, bob, const Duration(hours: 49));
    await alice.fetchAll();
    await alice.fetchAll();
    expect((await alice.olmPeer).receivesV3, isTrue);
    await bob.send('nytt lås');
    await alice.fetchAll();
    // Five days later every mailbox is a new one, never fetched.
    _passBoth(alice, bob, const Duration(days: 5));
    final c = alice.peer;
    final meeting = await alice.messaging.meetingInbox(c);
    final old = await alice.messaging.inboxMailboxes(c);
    for (final m in meeting) {
      await alice.transport.fetch(c, m.mailbox);
    }
    expect((await alice.olmPeer).receivesV3, isTrue);
    for (final m in old.skip(1)) {
      await alice.transport.fetch(c, m);
    }
    expect((await alice.olmPeer).receivesV3, isTrue);
    await alice.transport.fetch(c, old.first);
    expect((await alice.olmPeer).receivesV3, isFalse);
  });

  test('a message written before midnight and sent after it opens', () async {
    final (alice, bob) = await twoOnAppClock();
    await meet(alice, bob);
    alice.relay.full.addAll([
      for (final m in await bob.messaging.meetingInbox(bob.peer))
        [for (final b in m.mailbox) b.toRadixString(16).padLeft(2, '0')].join(),
    ]);
    await alice.send('sent');
    expect(alice.relay.dropped, isEmpty);
    alice.relay.full.clear();
    _passBoth(alice, bob, const Duration(days: 1));
    await alice.transport.sendPending();
    expect(alice.relay.dropped.single[0], 4);
    await bob.fetchAll();
    expect(bob.texts, ['sent']);
  });
}
