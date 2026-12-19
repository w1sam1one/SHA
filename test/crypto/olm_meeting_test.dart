// F33, 0029 "Mötets kod på telefonen": the phone's own codes, free and
// bound, and the key from the meeting saved with the contact. OGRANSKAT
// (0029). Needs the native library (tool/build_native_host.sh).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/crypto/src/meeting_code_text.dart';
import 'package:sha/crypto/src/meeting_key.dart';

import 'olm_service_cases.dart';

/// A clock the test moves.
final class _Clock {
  DateTime now = DateTime.utc(2026, 12, 18, 12);
  DateTime call() => now;
  void pass(Duration d) => now = now.add(d);
}

Future<Person> _person(_Clock clock) => Person(null, clock.call).start();

/// The saved meetings [me] has with [peer].
List<Map<String, Object?>> _meetings(Person me, Person peer) {
  final contacts = me.savedState['contacts']! as Map<String, Object?>;
  final c = contacts[base64.encode(peer.key)] as Map<String, Object?>?;
  return ((c?['meetings'] as List?) ?? const [])
      .cast<Map<String, Object?>>()
      .toList();
}

List<Map<String, Object?>> _codes(Person me) =>
    ((me.savedState['codes'] as List?) ?? const [])
        .cast<Map<String, Object?>>()
        .toList();

/// Both phones hold the same key, from opposite sides.
void _expectSameKey(Person a, Person b) {
  final ma = _meetings(a, b).last;
  final mb = _meetings(b, a).last;
  expect(ma['ikm'], mb['ikm']);
  expect(ma['t'], mb['t']);
  expect(ma['low'], isNot(mb['low']));
}

void _expectOtherKeys(Person a, Person b) {
  expect(_meetings(a, b).last['t'], isNot(_meetings(b, a).last['t']));
}

Future<OlmPendingMeeting> _scan(Person me, String text, {String? sent}) =>
    me.olm.scanMeetingCode(text, sentText: sent);

Future<OlmContact> _accept(Person me, OlmPendingMeeting m, [String? name]) =>
    me.olm.acceptMeeting(m, name: name, metAt: DateTime.utc(2026, 12, 18));

/// The same 104 bytes with one of the two unused bits of the last
/// character set.
String _otherSpelling(String text) {
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
  final last = alphabet.indexOf(text[text.length - 1]);
  expect(last % 4, 0);
  return text.substring(0, text.length - 1) + alphabet[last + 1];
}

Matcher _refused(OlmMeetingProblem problem) => throwsA(
  isA<OlmMeetingException>().having((e) => e.problem, 'problem', problem),
);

void main() {
  test('a shown code is shaid:3, new every time, and saved first', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final first = await alice.olm.showMeetingCode();
    final second = await alice.olm.showMeetingCode();
    expect(first.text, startsWith('shaid:3:'));
    expect(first.text, hasLength(147));
    expect(first.isReply, isFalse);
    expect(first.verificationCode, isNull);
    final a = MeetingCodeText.parse(first.text);
    final b = MeetingCodeText.parse(second.text);
    expect(a.isFirst, isTrue);
    expect(a.code.identityKey, alice.key);
    expect(a.code.oneTimeKey, isNot(b.code.oneTimeKey));
    expect(a.code.secret, isNot(b.code.secret));
    expect(_codes(alice), hasLength(2));
    expect(_codes(alice).first['secret'], base64.encode(a.code.secret));
    expect(_codes(alice).first['boundTo'], isNull);
  });

  test('A shows, B scans, B shows the reply, A scans: one key', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final shown = await alice.olm.showMeetingCode();
    final atBob = await _scan(bob, shown.text);
    expect(atBob.identityKey, alice.key);
    expect(atBob.peerHasOurCode, isFalse);
    expect(atBob.knownContact, isFalse);
    expect(atBob.verificationCode, hasLength(20));
    // Nothing of the meeting is saved before the user accepts.
    expect(_codes(bob), isEmpty);
    expect(await bob.olm.contacts(), isEmpty);
    final contact = await _accept(bob, atBob, 'Alice');
    expect(contact.addressingKey, isNull);
    expect(contact.meeting, OlmMeetingState.unconfirmed);

    final reply = await bob.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    expect(reply.verificationCode, atBob.verificationCode);
    final parsed = MeetingCodeText.parse(reply.text);
    expect(
      parsed.replyMark,
      await MeetingKey().replyMark(MeetingCodeText.parse(shown.text).code),
    );
    // The same code again while the meeting is not confirmed.
    expect((await bob.olm.showMeetingCode()).text, reply.text);

    final atAlice = await _scan(alice, reply.text);
    expect(atAlice.peerHasOurCode, isTrue);
    expect(atAlice.verificationCode, atBob.verificationCode);
    await _accept(alice, atAlice, 'Bob');
    _expectSameKey(alice, bob);
    // Alice's code was bound by a reply: the other has it, never shown again.
    final next = await alice.olm.showMeetingCode();
    expect(next.isReply, isFalse);
    expect(next.text, isNot(shown.text));
  });

  test('both show first and then scan each other: one key', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    final atAlice = await _scan(alice, b.text);
    final atBob = await _scan(bob, a.text);
    expect(atAlice.verificationCode, atBob.verificationCode);
    await _accept(alice, atAlice, 'Bob');
    await _accept(bob, atBob, 'Alice');
    _expectSameKey(alice, bob);
  });

  test('both show, A scans, A shows the reply, B scans it: one key', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    await _accept(alice, await _scan(alice, b.text), 'Bob');
    final reply = await alice.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    // The reply is the code Alice showed, now with the mark.
    expect(
      MeetingCodeText.parse(reply.text).code.oneTimeKey,
      MeetingCodeText.parse(a.text).code.oneTimeKey,
    );
    final atBob = await _scan(bob, reply.text);
    expect(atBob.peerHasOurCode, isTrue);
    await _accept(bob, atBob, 'Alice');
    _expectSameKey(alice, bob);
  });

  test('B scans A and then C: the reply is for C, and A refuses it', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    clock.pass(const Duration(minutes: 1));
    final c = await carol.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, c.text), 'Carol');
    final reply = await bob.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    await expectLater(
      _scan(alice, reply.text),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    await _accept(carol, await _scan(carol, reply.text), 'Bob');
    _expectSameKey(bob, carol);
    // Two own codes at Bob, each bound to one code (rule 4).
    final bound = _codes(bob).where((x) => x['boundTo'] != null).toList();
    expect(bound, hasLength(2));
    expect(bound[0]['boundTo'], isNot(bound[1]['boundTo']));
    expect(bound[0]['secret'], isNot(bound[1]['secret']));
  });

  test('"Ny kod" gives a free code although a reply is waiting', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    await _accept(
      bob,
      await _scan(bob, (await alice.olm.showMeetingCode()).text),
      'Alice',
    );
    final fresh = await bob.olm.showMeetingCode(fresh: true);
    expect(fresh.isReply, isFalse);
    expect(MeetingCodeText.parse(fresh.text).isFirst, isTrue);
    // Carol can meet Bob with it.
    await _accept(carol, await _scan(carol, fresh.text), 'Bob');
    final reply = await carol.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, reply.text), 'Carol');
    _expectSameKey(bob, carol);
  });

  test('A scans B after more than 10 minutes: other keys, then one more '
      'scan gives one key', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    clock.pass(const Duration(minutes: 11));
    final late = await bob.olm.showMeetingCode();
    expect(late.isReply, isFalse);
    await _accept(alice, await _scan(alice, late.text), 'Bob');
    _expectOtherKeys(alice, bob);
    expect((await alice.olm.contacts()).single.meeting.name, 'unconfirmed');
    // Alice bound a new code by scanning: she shows it as a reply, and Bob
    // finds his code on the mark (made 11 minutes ago, under 30).
    final reply = await alice.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    await _accept(bob, await _scan(bob, reply.text));
    _expectSameKey(alice, bob);
    // The unconfirmed meeting was replaced, not kept beside.
    expect(_meetings(bob, alice), hasLength(1));
    // And the code of the replaced meeting is erased with it.
    expect(_codes(bob).where((c) => c['boundTo'] != null), hasLength(1));
  });

  test(
    'a closed sheet saves nothing, and the next scan binds one code',
    () async {
      final clock = _Clock();
      final alice = await _person(clock);
      final bob = await _person(clock);
      final a = await alice.olm.showMeetingCode();
      final first = await _scan(bob, a.text);
      await bob.olm.cancelMeeting(first);
      expect(_codes(bob), isEmpty);
      expect(await bob.olm.contacts(), isEmpty);
      await expectLater(_accept(bob, first, 'Alice'), throwsA(anything));
      await _accept(bob, await _scan(bob, a.text), 'Alice');
      expect(_codes(bob), hasLength(1));
      // Scanning the same code again uses the same own code.
      final again = await _scan(bob, a.text);
      await _accept(bob, again);
      expect(_codes(bob), hasLength(1));
      expect(_meetings(bob, alice), hasLength(1));
      final reply = await bob.olm.showMeetingCode();
      await _accept(alice, await _scan(alice, reply.text), 'Bob');
      _expectSameKey(alice, bob);
    },
  );

  test('a shown code closed without a scan stays free for the scan', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    final pending = await _scan(alice, b.text);
    await alice.olm.cancelMeeting(pending);
    expect(_codes(alice).single['boundTo'], isNull);
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    await _accept(alice, await _scan(alice, b.text), 'Bob');
    _expectSameKey(alice, bob);
  });

  test('the own code, a damaged code and shaid:2 are refused', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final own = await alice.olm.showMeetingCode();
    await expectLater(
      _scan(alice, own.text),
      _refused(OlmMeetingProblem.ownCode),
    );
    for (final bad in [
      '',
      'shaid:2:${own.text.substring(8)}',
      own.text.substring(0, 146),
      '${own.text}A',
      '${own.text.substring(0, 146)}!',
      // Another spelling of the last character (an unused bit set).
      _otherSpelling(own.text),
    ]) {
      await expectLater(_scan(alice, bad), _refused(OlmMeetingProblem.damaged));
    }
  });

  test('a reply to a code the phone does not have is refused', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    final c = await carol.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, c.text), 'Carol');
    final reply = await bob.olm.showMeetingCode();
    await alice.olm.showMeetingCode();
    await expectLater(
      _scan(alice, reply.text),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    expect(await alice.olm.contacts(), isEmpty);
  });

  test('a free code is answered for 30 minutes and then erased', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    clock.pass(const Duration(minutes: 25));
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    final reply = await bob.olm.showMeetingCode();
    clock.pass(const Duration(minutes: 4));
    final pending = await _scan(alice, reply.text);
    await alice.olm.cancelMeeting(pending);
    clock.pass(const Duration(minutes: 2));
    await expectLater(
      _scan(alice, reply.text),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    // The next showing cleans it out of the vault.
    await alice.olm.showMeetingCode();
    expect(_codes(alice), hasLength(1));
    expect(
      _codes(alice).single['secret'],
      isNot(base64.encode(MeetingCodeText.parse(a.text).code.secret)),
    );
  });

  test('the own code shown more than 10 minutes ago is not paired with a '
      'first code', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    clock.pass(const Duration(minutes: 11));
    final b = await bob.olm.showMeetingCode();
    await _accept(alice, await _scan(alice, b.text), 'Bob');
    final bound = _codes(alice).singleWhere((c) => c['boundTo'] != null);
    expect(
      bound['secret'],
      isNot(base64.encode(MeetingCodeText.parse(a.text).code.secret)),
    );
  });

  test('NFC: the sent code is paired with the received one', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    // An older free code must not be picked instead of the sent one.
    await alice.olm.showMeetingCode();
    final a = await alice.olm.showMeetingCode(fresh: true);
    final b = await bob.olm.showMeetingCode(fresh: true);
    await bob.olm.showMeetingCode(fresh: true);
    final atAlice = await _scan(alice, b.text, sent: a.text);
    final atBob = await _scan(bob, a.text, sent: b.text);
    expect(atAlice.peerHasOurCode, isTrue);
    expect(atAlice.verificationCode, atBob.verificationCode);
    await _accept(alice, atAlice, 'Bob');
    await _accept(bob, atBob, 'Alice');
    _expectSameKey(alice, bob);
    expect((await alice.olm.showMeetingCode()).isReply, isFalse);
    // A sent code this phone never made is refused.
    final carol = await _person(clock);
    final c = await carol.olm.showMeetingCode();
    await expectLater(
      _scan(carol, a.text, sent: b.text),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    expect(c.isReply, isFalse);
  });

  test('a contact from shaid:2 meets again: the key is saved beside the '
      'addressing key, without a new name', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final addressing = List.generate(32, (i) => i + 3);
    await alice.olm.addContact(
      bundle: await bob.olm.publishBundle(),
      addressingKey: addressing,
      name: 'Bob',
      metAt: DateTime.utc(2026, 11),
    );
    expect((await alice.olm.contacts()).single.meeting, OlmMeetingState.none);
    final b = await bob.olm.showMeetingCode();
    final pending = await _scan(alice, b.text);
    expect(pending.knownContact, isTrue);
    final contact = await _accept(alice, pending);
    expect(contact.name, 'Bob');
    expect(contact.addressingKey, addressing);
    expect(contact.metAt, DateTime.utc(2026, 11));
    expect(contact.meeting, OlmMeetingState.unconfirmed);
  });

  test('a new contact needs a name, and Olm works with it', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final pending = await _scan(bob, a.text);
    await expectLater(_accept(bob, pending, '  '), throwsA(anything));
    await _accept(bob, pending, 'Alice');
    final out = await bob.olm.encrypt(alice.key, 'hej');
    expect(await deliver(alice, bob, out), 'hej');
  });

  test('everything survives a restart', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    bob.restart();
    alice.restart();
    final reply = await bob.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    await _accept(alice, await _scan(alice, reply.text), 'Bob');
    _expectSameKey(alice, bob);
  });

  test('a removed contact takes its bound code along', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    expect(_codes(bob), hasLength(1));
    await bob.olm.removeContact(alice.key);
    expect(_codes(bob), isEmpty);
    expect((await bob.olm.showMeetingCode()).isReply, isFalse);
  });

  test('scanning the same first code again keeps the reply already '
      'shown', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    final reply = await bob.olm.showMeetingCode();
    // Bob scans Alice's code once more before she has scanned his.
    await _accept(bob, await _scan(bob, a.text));
    expect((await bob.olm.showMeetingCode()).text, reply.text);
    await _accept(alice, await _scan(alice, reply.text), 'Bob');
    _expectSameKey(alice, bob);
  });

  test('a code bound by scanning is not shown again once the reply to it '
      'has been scanned', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    await _accept(alice, await _scan(alice, b.text), 'Bob');
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    // Both bound by scanning a first code: each would show a reply.
    final reply = await alice.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    final atBob = await _scan(bob, reply.text);
    expect(atBob.peerHasOurCode, isTrue);
    await _accept(bob, atBob);
    // Bob now knows Alice has his code.
    expect((await bob.olm.showMeetingCode()).isReply, isFalse);
    _expectSameKey(alice, bob);
  });

  test('NFC: a sent code that is bound to another code is refused', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final c = await carol.olm.showMeetingCode();
    await _accept(alice, await _scan(alice, c.text), 'Carol');
    final b = await bob.olm.showMeetingCode();
    await expectLater(
      _scan(alice, b.text, sent: a.text),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
  });

  test('a reply is paired with the own code whose mark it carries, also '
      'when another own code is bound to the same code', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final p = await bob.olm.showMeetingCode();
    final y = await alice.olm.showMeetingCode();
    clock.pass(const Duration(minutes: 1));
    final x = await alice.olm.showMeetingCode(fresh: true);
    // Alice scans p: her last shown code x is bound to it.
    await _accept(alice, await _scan(alice, p.text), 'Bob');
    expect(
      _codes(alice).singleWhere((c) => c['boundTo'] != null)['secret'],
      base64.encode(MeetingCodeText.parse(x.text).code.secret),
    );
    // Bob scans Alice's older code y, and shows p as the reply to y.
    await _accept(bob, await _scan(bob, y.text), 'Alice');
    final reply = await bob.olm.showMeetingCode();
    expect(reply.isReply, isTrue);
    // The mark is y's, so y is used, not x.
    await _accept(alice, await _scan(alice, reply.text));
    _expectSameKey(alice, bob);
  });

  test('a bound code is never used with another code (rule 4)', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final carol = await _person(clock);
    await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    final c = await carol.olm.showMeetingCode();
    // Both scans are paired with Alice's one free code.
    final withBob = await _scan(alice, b.text);
    final withCarol = await _scan(alice, c.text);
    await _accept(alice, withBob, 'Bob');
    await expectLater(
      _accept(alice, withCarol, 'Carol'),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    expect((await alice.olm.contacts()).map((x) => x.name), ['Bob']);
    expect(_codes(alice).where((x) => x['boundTo'] != null), hasLength(1));
  });

  test('a second scan of the same person drops the first open one', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    final first = await _scan(bob, a.text);
    final second = await _scan(bob, a.text);
    await expectLater(_accept(bob, first, 'Alice'), throwsA(anything));
    await _accept(bob, second, 'Alice');
    expect(_meetings(bob, alice), hasLength(1));
  });

  test('a free code that became too old while the sheet was open is '
      'refused', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await alice.olm.showMeetingCode();
    final b = await bob.olm.showMeetingCode();
    final pending = await _scan(alice, b.text);
    clock.pass(const Duration(minutes: 31));
    await expectLater(
      _accept(alice, pending, 'Bob'),
      _refused(OlmMeetingProblem.notThisMeeting),
    );
    expect(await alice.olm.contacts(), isEmpty);
  });

  test('old codes are cleaned without the QR screen: a free one after 30 '
      'minutes, a bound one after 30 days', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    final a = await alice.olm.showMeetingCode();
    await _accept(bob, await _scan(bob, a.text), 'Alice');
    clock.pass(const Duration(minutes: 31));
    await alice.olm.removeOldSessions();
    expect(_codes(alice), isEmpty);
    await bob.olm.removeOldSessions();
    expect(_codes(bob), hasLength(1));
    clock.pass(const Duration(days: 30));
    await bob.olm.removeOldSessions();
    expect(_codes(bob), isEmpty);
    // The meeting's key itself stays with the contact.
    expect(_meetings(bob, alice), hasLength(1));
  });

  test(
    'a crash in the write when the code is accepted saves nothing',
    () async {
      final clock = _Clock();
      final alice = await _person(clock);
      final bob = await _person(clock);
      final a = await alice.olm.showMeetingCode();
      final pending = await _scan(bob, a.text);
      final before = bob.vault.values[stateName]!.toList();
      bob.vault.failNextWrite = true;
      await expectLater(_accept(bob, pending, 'Alice'), throwsA(anything));
      expect(bob.vault.values[stateName], before);
      bob.restart();
      expect(await bob.olm.contacts(), isEmpty);
      expect(_codes(bob), isEmpty);
    },
  );

  test('a state saved before the meeting key still loads', () async {
    final clock = _Clock();
    final alice = await _person(clock);
    final bob = await _person(clock);
    await alice.olm.addContact(
      bundle: await bob.olm.publishBundle(),
      addressingKey: List.generate(32, (i) => i + 9),
      name: 'Bob',
      metAt: DateTime.utc(2026, 11),
    );
    final old = alice.savedState..remove('codes');
    for (final c in (old['contacts']! as Map).values) {
      (c as Map).remove('meetings');
    }
    alice.vault.values[stateName] = utf8.encode(jsonEncode(old));
    alice.restart();
    final contact = (await alice.olm.contacts()).single;
    expect(contact.name, 'Bob');
    expect(contact.addressingKey, List.generate(32, (i) => i + 9));
    expect(contact.meeting, OlmMeetingState.none);
  });

  test(
    'the secret is 32 bytes from the mixed source, different per code',
    () async {
      final clock = _Clock();
      final alice = await _person(clock);
      final secrets = <String>{};
      for (var i = 0; i < 5; i++) {
        final shown = await alice.olm.showMeetingCode(fresh: true);
        final code = MeetingCodeText.parse(shown.text).code;
        expect(code.secret, hasLength(32));
        expect(code.secret.toSet().length, greaterThan(8));
        secrets.add(base64.encode(code.secret));
      }
      expect(secrets, hasLength(5));
    },
  );
}
