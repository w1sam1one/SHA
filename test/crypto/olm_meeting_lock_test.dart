// F33, 0029 "Bekräftelsen", "Paketet, version 4", "Mottagning" and
// "Befintliga kontakter": which key a packet goes out with, when a meeting
// is confirmed, what waits in the outbox, and when what the contact had
// before is closed. OGRANSKAT (0029). Needs the native library
// (tool/build_native_host.sh).
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';

import 'olm_service_cases.dart';

final class _Clock {
  DateTime now = DateTime.utc(2026, 12, 18, 12);
  DateTime call() => now;
  void pass(Duration d) => now = now.add(d);
}

Future<Person> _person(_Clock clock) => Person(null, clock.call).start();

final _met = DateTime.utc(2026, 12, 18);

/// [a] shows, [b] scans and accepts, [b] shows the reply, [a] scans and
/// accepts: both have the same unconfirmed meeting.
Future<void> _meet(Person a, Person b, {String? aName, String? bName}) async {
  final shown = await a.olm.showMeetingCode(fresh: true);
  await b.olm.acceptMeeting(
    await b.olm.scanMeetingCode(shown.text),
    name: aName,
    metAt: _met,
  );
  final reply = await b.olm.showMeetingCode();
  await a.olm.acceptMeeting(
    await a.olm.scanMeetingCode(reply.text),
    name: bName,
    metAt: _met,
  );
}

/// Only [b] scans [a]'s code.
Future<void> _halfMeet(Person a, Person b, {String? aName}) async {
  final shown = await a.olm.showMeetingCode(fresh: true);
  await b.olm.acceptMeeting(
    await b.olm.scanMeetingCode(shown.text),
    name: aName,
    metAt: _met,
  );
}

/// Two contacts from before the meeting's key (`shaid:2`), with sessions
/// both ways.
Future<void> _oldContacts(Person a, Person b) async {
  await a.olm.addContact(
    bundle: await b.olm.publishBundle(),
    addressingKey: List.generate(32, (i) => i + 1),
    name: 'B',
    metAt: DateTime.utc(2026, 11),
  );
  await b.olm.addContact(
    bundle: await a.olm.publishBundle(),
    addressingKey: List.generate(32, (i) => i + 2),
    name: 'A',
    metAt: DateTime.utc(2026, 11),
  );
}

/// Encrypts, locks for the relay and marks as sent. The packet is null
/// when the message goes with version 3.
Future<(Uint8List?, OlmOutgoing)> _send(
  Person from,
  Person to,
  String text,
  _Clock clock, {
  bool confirmation = false,
}) async {
  final out = await from.olm.encrypt(
    to.key,
    jsonEncode({'m': text}),
    confirmation: confirmation,
  );
  final packet = await from.olm.sealForRelay(out, now: clock.now);
  await from.olm.markSent(out.id);
  return (packet, out);
}

/// Opens a version 4 packet as the transport will: the mailbox must be one
/// the receiver fetches.
Future<(String?, OlmOpened?)> _open(
  Person to,
  Person from,
  Uint8List packet,
  _Clock clock,
) async {
  final mailbox = Uint8List.fromList(packet.sublist(1, 17));
  final fetched = await to.olm.meetingMailboxes(from.key, now: clock.now);
  if (!fetched.any((m) => _same(m.mailbox, mailbox))) return (null, null);
  final opened = await to.olm.openFromRelay(from.key, mailbox, packet);
  if (opened == null) return (null, null);
  final result = await to.olm.receive(from.key, opened.olmPacket);
  final text = result.message?.text;
  return (
    text == null ? null : (jsonDecode(text) as Map)['m'] as String,
    opened,
  );
}

bool _same(List<int> a, List<int> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

Future<OlmContact> _contact(Person me, Person peer) async =>
    (await me.olm.contacts()).singleWhere(
      (c) => _same(c.identityKey, peer.key),
    );

List<Map<String, Object?>> _savedOutbox(Person me) =>
    (me.savedState['outbox']! as List).cast<Map<String, Object?>>().toList();

void main() {
  test('new contacts: the first packet that opens confirms the meeting, and '
      'what was sent waits until then', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    final (packet, _) = await _send(bob, alice, 'hej', clock);
    expect(packet![0], 4);
    // Sent, not in the outbox to send again, but kept for a new meeting.
    expect(await bob.olm.outbox(), isEmpty);
    expect(_savedOutbox(bob).single['held'], isNotNull);
    expect(_savedOutbox(bob).single['text'], '');

    final (text, opened) = await _open(alice, bob, packet, clock);
    expect(text, 'hej');
    expect(opened!.newest, isTrue);
    expect((await _contact(alice, bob)).meeting, OlmMeetingState.confirmed);
    expect((await _contact(bob, alice)).meeting, OlmMeetingState.unconfirmed);

    final (back, _) = await _send(alice, bob, 'hej själv', clock);
    // Alice is confirmed: nothing of hers is held.
    expect(_savedOutbox(alice), isEmpty);
    expect((await _open(bob, alice, back!, clock)).$1, 'hej själv');
    expect((await _contact(bob, alice)).meeting, OlmMeetingState.confirmed);
    // Bob's held packet is let go, and so is his bound code.
    expect(_savedOutbox(bob), isEmpty);
    expect(bob.savedState['codes'], isEmpty);
  });

  test('the lock is laid at every sending: a new nonce, and the mailbox of '
      'the day', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    final out = await bob.olm.encrypt(alice.key, jsonEncode({'m': 'x'}));
    final first = (await bob.olm.sealForRelay(out, now: clock.now))!;
    final again = (await bob.olm.sealForRelay(out, now: clock.now))!;
    expect(first.sublist(1, 17), again.sublist(1, 17));
    expect(first.sublist(17, 29), isNot(again.sublist(17, 29)));
    clock.pass(const Duration(days: 1));
    final nextDay = (await bob.olm.sealForRelay(out, now: clock.now))!;
    expect(nextDay.sublist(1, 17), isNot(first.sublist(1, 17)));
    // Sent after midnight, it opens: the same Olm packet inside.
    expect((await _open(alice, bob, nextDay, clock)).$1, 'x');
    // The one from yesterday is the same message: a duplicate, not new.
    final opened = await alice.olm.openFromRelay(
      bob.key,
      Uint8List.fromList(first.sublist(1, 17)),
      first,
    );
    final result = await alice.olm.receive(bob.key, opened!.olmPacket);
    expect(result.failure, OlmReceiveFailure.duplicate);
  });

  test('new contacts with different keys: what was sent goes out again, in '
      'order, after the meeting that works', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _halfMeet(alice, bob, aName: 'Alice');
    final lost = <Uint8List>[];
    for (final text in ['ett', 'två', 'tre']) {
      lost.add((await _send(bob, alice, text, clock)).$1!);
    }
    clock.pass(const Duration(minutes: 11));
    // Alice scans a new code of Bob's: another key on her phone.
    final late = await bob.olm.showMeetingCode();
    expect(late.isReply, isFalse);
    await alice.olm.acceptMeeting(
      await alice.olm.scanMeetingCode(late.text),
      name: 'Bob',
      metAt: _met,
    );
    for (final packet in lost) {
      expect((await _open(alice, bob, packet, clock)).$1, isNull);
    }
    expect(await bob.olm.outbox(), isEmpty);
    // Bob scans Alice's reply: now they have one key.
    final reply = await alice.olm.showMeetingCode();
    await bob.olm.acceptMeeting(
      await bob.olm.scanMeetingCode(reply.text),
      metAt: _met,
    );
    final again = await bob.olm.outbox();
    expect(again, hasLength(3));
    final texts = <String?>[];
    for (final out in again) {
      final packet = (await bob.olm.sealForRelay(out, now: clock.now))!;
      await bob.olm.markSent(out.id, keep: true);
      texts.add((await _open(alice, bob, packet, clock)).$1);
    }
    expect(texts, ['ett', 'två', 'tre']);
    // Sent again is not history a second time.
    expect(await bob.olm.history(), isEmpty);
  });

  test(
    'what waits for a meeting nobody confirms is let go after 48 hours',
    () async {
      final clock = _Clock();
      final alice = await _person(clock);
      final bob = await _person(clock);
      await _halfMeet(alice, bob, aName: 'Alice');
      await _send(bob, alice, 'ett', clock);
      clock.pass(const Duration(hours: 47));
      await bob.olm.removeOldSessions();
      expect(_savedOutbox(bob), hasLength(1));
      clock.pass(const Duration(hours: 2));
      await bob.olm.removeOldSessions();
      expect(_savedOutbox(bob), isEmpty);
    },
  );

  test('old contacts, only one scans: everything goes as before, and only '
      'the confirmation packet has the new key', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _oldContacts(alice, bob);
    expect((await _contact(bob, alice)).confirmationDue, isFalse);
    await _halfMeet(alice, bob);
    final contact = await _contact(bob, alice);
    expect(contact.meeting, OlmMeetingState.unconfirmed);
    expect(contact.receivesV3, isTrue);
    expect(contact.confirmationDue, isTrue);
    // An ordinary message: version 3, and nothing is held.
    final (ordinary, out) = await _send(bob, alice, 'som förut', clock);
    expect(ordinary, isNull);
    expect(_savedOutbox(bob), isEmpty);
    expect(await deliver(alice, bob, out), contains('som förut'));
    // The confirmation packet: version 4, to a mailbox Alice does not read.
    final (confirm, _) = await _send(bob, alice, '', clock, confirmation: true);
    expect(confirm![0], 4);
    expect(await alice.olm.meetingMailboxes(bob.key, now: clock.now), isEmpty);
    expect((await _contact(bob, alice)).confirmationDue, isFalse);
    // Once a day while the meeting is unconfirmed.
    clock.pass(const Duration(hours: 23));
    expect((await _contact(bob, alice)).confirmationDue, isFalse);
    clock.pass(const Duration(hours: 2));
    expect((await _contact(bob, alice)).confirmationDue, isTrue);
  });

  test('old contacts, both scan: each switches when it has seen the key '
      'work, and version 3 is closed 48 hours after the other is seen to '
      'have switched', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _oldContacts(alice, bob);
    await _meet(alice, bob);
    // Bob's confirmation packet confirms the meeting at Alice.
    final (confirm, _) = await _send(bob, alice, '', clock, confirmation: true);
    final (_, opened) = await _open(alice, bob, confirm!, clock);
    expect(opened!.newest, isTrue);
    expect((await _contact(alice, bob)).meeting, OlmMeetingState.confirmed);
    // Bob has seen nothing yet: his ordinary messages are version 3.
    expect((await _send(bob, alice, 'gammalt', clock)).$1, isNull);
    // Alice sends with the new key now, and still reads version 3.
    final (fromAlice, _) = await _send(alice, bob, 'nytt', clock);
    expect(fromAlice![0], 4);
    expect((await _contact(alice, bob)).receivesV3, isTrue);
    expect((await _open(bob, alice, fromAlice, clock)).$1, 'nytt');
    expect((await _contact(bob, alice)).meeting, OlmMeetingState.confirmed);
    expect((await _send(bob, alice, 'nytt', clock)).$1![0], 4);

    // Bob saw an ordinary message with the new key: Alice has switched.
    await bob.olm.contactHasSwitched(alice.key);
    clock.pass(const Duration(hours: 47));
    expect(await bob.olm.closeOldLocks(alice.key, fetchedAt: clock.now), false);
    expect((await _contact(bob, alice)).receivesV3, isTrue);
    clock.pass(const Duration(hours: 2));
    // A fetch from before the time ran out does not count.
    expect(
      await bob.olm.closeOldLocks(
        alice.key,
        fetchedAt: clock.now.subtract(const Duration(hours: 3)),
      ),
      false,
    );
    expect(await bob.olm.closeOldLocks(alice.key, fetchedAt: clock.now), true);
    expect((await _contact(bob, alice)).receivesV3, isFalse);
    // Alice has not seen Bob switch: she still reads version 3.
    expect(await alice.olm.closeOldLocks(bob.key, fetchedAt: clock.now), false);
    expect((await _contact(alice, bob)).receivesV3, isTrue);
  });

  test('without a sign that the other has switched nothing is closed, '
      'however long it takes', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _oldContacts(alice, bob);
    await _meet(alice, bob);
    final (confirm, _) = await _send(bob, alice, '', clock, confirmation: true);
    await _open(alice, bob, confirm!, clock);
    clock.pass(const Duration(days: 30));
    expect(await alice.olm.closeOldLocks(bob.key, fetchedAt: clock.now), false);
    expect((await _contact(alice, bob)).receivesV3, isTrue);
  });

  test('a packet with what the contact had before asks for the '
      'confirmation again, at most once a day', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _oldContacts(alice, bob);
    await _meet(alice, bob);
    final (confirm, _) = await _send(bob, alice, '', clock, confirmation: true);
    await _open(alice, bob, confirm!, clock);
    // Alice sends her own confirmation packet; it is lost on the way.
    await _send(alice, bob, '', clock, confirmation: true);
    expect((await _contact(alice, bob)).confirmationDue, isFalse);
    // Bob still writes with version 3.
    await alice.olm.contactUsedOldLock(bob.key);
    expect((await _contact(alice, bob)).confirmationDue, isFalse);
    clock.pass(const Duration(hours: 25));
    expect((await _contact(alice, bob)).confirmationDue, isTrue);
    final (again, _) = await _send(alice, bob, '', clock, confirmation: true);
    expect((await _contact(alice, bob)).confirmationDue, isFalse);
    await _open(bob, alice, again!, clock);
    expect((await _contact(bob, alice)).meeting, OlmMeetingState.confirmed);
  });

  test('contacts with a key meet again: the old key works until the new is '
      'confirmed, and is erased after the switch', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    await _open(alice, bob, (await _send(bob, alice, '1', clock)).$1!, clock);
    await _open(bob, alice, (await _send(alice, bob, '2', clock)).$1!, clock);
    final oldBox = (await _send(bob, alice, '3', clock)).$1!.sublist(1, 17);

    clock.pass(const Duration(hours: 1));
    await _meet(alice, bob);
    expect(
      await alice.olm.meetingMailboxes(bob.key, now: clock.now),
      hasLength(6),
    );
    // Ordinary messages still go with the old key, to the old mailbox.
    final (ordinary, _) = await _send(bob, alice, '4', clock);
    expect(ordinary!.sublist(1, 17), oldBox);
    final (text, opened) = await _open(alice, bob, ordinary, clock);
    expect(text, '4');
    expect(opened!.newest, isTrue); // nothing newer is confirmed yet
    // The confirmation packets confirm the new meeting on both phones.
    final (c1, _) = await _send(bob, alice, '', clock, confirmation: true);
    expect(c1!.sublist(1, 17), isNot(oldBox));
    await _open(alice, bob, c1, clock);
    final (c2, _) = await _send(alice, bob, '', clock, confirmation: true);
    await _open(bob, alice, c2!, clock);
    // A late packet with the old key is still read, and noted.
    final lateOut = await alice.olm.encrypt(bob.key, jsonEncode({'m': 'x'}));
    expect((await _contact(bob, alice)).confirmationDue, isFalse);
    // Bob now sends with the new key.
    final (fresh, _) = await _send(bob, alice, '5', clock);
    expect(fresh!.sublist(1, 17), isNot(oldBox));
    final (_, viaNew) = await _open(alice, bob, fresh, clock);
    expect(viaNew!.newest, isTrue);
    await alice.olm.markSent(lateOut.id);

    await alice.olm.contactHasSwitched(bob.key);
    clock.pass(const Duration(hours: 49));
    expect(await alice.olm.closeOldLocks(bob.key, fetchedAt: clock.now), true);
    expect(
      await alice.olm.meetingMailboxes(bob.key, now: clock.now),
      hasLength(3),
    );
    // A packet locked with the erased key no longer opens.
    expect(
      await alice.olm.openFromRelay(
        bob.key,
        Uint8List.fromList(ordinary.sublist(1, 17)),
        ordinary,
      ),
      isNull,
    );
  });

  test('the newest meeting is the one accepted last, also when the clock '
      'has been set back', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    await _open(alice, bob, (await _send(bob, alice, '1', clock)).$1!, clock);
    await _open(bob, alice, (await _send(alice, bob, '2', clock)).$1!, clock);
    final oldBox = (await _send(bob, alice, '3', clock)).$1!.sublist(1, 17);
    clock.pass(const Duration(days: -1));
    await _meet(alice, bob);
    final (c1, _) = await _send(bob, alice, '', clock, confirmation: true);
    await _open(alice, bob, c1!, clock);
    final (c2, _) = await _send(alice, bob, '', clock, confirmation: true);
    await _open(bob, alice, c2!, clock);
    final (fresh, _) = await _send(bob, alice, '4', clock);
    expect(fresh!.sublist(1, 17), c1.sublist(1, 17));
    expect(fresh.sublist(1, 17), isNot(oldBox));
    final (text, opened) = await _open(alice, bob, fresh, clock);
    expect(text, '4');
    expect(opened!.newest, isTrue);
  });

  test('a packet locked with a meeting that is replaced before the server '
      'has answered is not counted as sent', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _halfMeet(alice, bob, aName: 'Alice');
    final out = await bob.olm.encrypt(alice.key, jsonEncode({'m': 'ett'}));
    final lost = (await bob.olm.sealForRelay(out, now: clock.now))!;
    // Before the answer: a new meeting, with another key.
    clock.pass(const Duration(minutes: 11));
    final late = await bob.olm.showMeetingCode();
    await alice.olm.acceptMeeting(
      await alice.olm.scanMeetingCode(late.text),
      name: 'Bob',
      metAt: _met,
    );
    final reply = await alice.olm.showMeetingCode();
    await bob.olm.acceptMeeting(
      await bob.olm.scanMeetingCode(reply.text),
      metAt: _met,
    );
    await bob.olm.markSent(out.id, keep: true);
    expect((await _open(alice, bob, lost, clock)).$1, isNull);
    // Still to be sent, and not history yet.
    final again = (await bob.olm.outbox()).single;
    expect(again.id, out.id);
    expect(await bob.olm.history(), isEmpty);
    final packet = (await bob.olm.sealForRelay(again, now: clock.now))!;
    await bob.olm.markSent(again.id, keep: true);
    expect((await _open(alice, bob, packet, clock)).$1, 'ett');
    expect(await bob.olm.history(), hasLength(1));
    // Held until the meeting is confirmed.
    expect(await bob.olm.outbox(), isEmpty);
    expect(_savedOutbox(bob), hasLength(1));
  });

  test('a packet opened with an older key than the newest confirmed asks '
      'for the confirmation again', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    await _open(alice, bob, (await _send(bob, alice, '1', clock)).$1!, clock);
    await _open(bob, alice, (await _send(alice, bob, '2', clock)).$1!, clock);
    await _meet(alice, bob);
    // Only Alice gets the new meeting confirmed.
    final (c1, _) = await _send(bob, alice, '', clock, confirmation: true);
    await _open(alice, bob, c1!, clock);
    await _send(alice, bob, '', clock, confirmation: true); // lost
    clock.pass(const Duration(hours: 25));
    await bob.olm.markSent('none');
    // Bob, unconfirmed, still sends with the old key.
    final (old, _) = await _send(bob, alice, '3', clock);
    final contactBefore = await _contact(alice, bob);
    final (text, opened) = await _open(alice, bob, old!, clock);
    expect(text, '3');
    expect(opened!.newest, isFalse);
    expect(contactBefore.confirmationDue, isFalse);
    expect((await _contact(alice, bob)).confirmationDue, isTrue);
  });

  test('what does not open: another mailbox, a changed byte, version 3, '
      'the key of someone else', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    await _meet(alice, carol, aName: 'Alice', bName: 'Carol');
    final (packet, _) = await _send(bob, alice, 'hej', clock);
    final mailbox = Uint8List.fromList(packet!.sublist(1, 17));
    final other = Uint8List.fromList(mailbox)..[0] ^= 1;
    expect(await alice.olm.openFromRelay(bob.key, other, packet), isNull);
    final changed = Uint8List.fromList(packet)..[40] ^= 1;
    expect(await alice.olm.openFromRelay(bob.key, mailbox, changed), isNull);
    final v3 = Uint8List.fromList(packet)..[0] = 3;
    expect(await alice.olm.openFromRelay(bob.key, mailbox, v3), isNull);
    expect(await alice.olm.openFromRelay(carol.key, mailbox, packet), isNull);
    // None of it confirmed anything.
    expect((await _contact(alice, bob)).meeting, OlmMeetingState.unconfirmed);
    expect((await _open(alice, bob, packet, clock)).$1, 'hej');
  });

  test('who has scanned is known for the unconfirmed meeting, also after a '
      'restart', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    // Bob scanned a first code; Alice scanned his reply.
    expect((await _contact(bob, alice)).awaitsConfirmation, isTrue);
    expect((await _contact(bob, alice)).peerHasScanned, isFalse);
    expect((await _contact(alice, bob)).peerHasScanned, isTrue);
    alice.restart();
    expect((await _contact(alice, bob)).peerHasScanned, isTrue);
    // Confirmed: nothing is waited for.
    await _open(alice, bob, (await _send(bob, alice, '1', clock)).$1!, clock);
    expect((await _contact(alice, bob)).awaitsConfirmation, isFalse);
    expect((await _contact(alice, bob)).peerHasScanned, isFalse);
  });

  test('the confirmation of a meeting survives a restart', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await _meet(alice, bob, aName: 'Alice', bName: 'Bob');
    final (packet, _) = await _send(bob, alice, 'hej', clock);
    await _open(alice, bob, packet!, clock);
    alice.restart();
    expect((await _contact(alice, bob)).meeting, OlmMeetingState.confirmed);
  });
}
