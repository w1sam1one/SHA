// F24a in docs/ROADMAP.md, 0015: the profile (a name of one's own choice)
// and how it travels inside an Olm message.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/profile/profile.dart';

void main() {
  final sentAt = DateTime.utc(2026, 11, 30, 12);

  test('the payload has v, id, t and p, and reads back', () {
    final encoded = ProfilePayload(
      id: 'abc',
      sentAt: sentAt,
      profile: const Profile(serial: 7, name: 'Sara'),
    ).encode();
    expect(jsonDecode(encoded), {
      'v': 3,
      'id': 'abc',
      't': sentAt.microsecondsSinceEpoch,
      'p': {'n': 'Sara', 'r': 7},
    });
    expect(encoded, endsWith('}'));
    // With the padding's spaces after it.
    final back = ProfilePayload.decode('$encoded    ')!;
    expect(back.id, 'abc');
    expect(back.sentAt, sentAt);
    expect(back.profile.serial, 7);
    expect(back.profile.name, 'Sara');
  });

  test('a profile is never a message, and a message is never a profile', () {
    final profile = ProfilePayload(
      id: 'abc',
      sentAt: sentAt,
      profile: const Profile(serial: 1, name: 'Sara'),
    ).encode();
    expect(MessagePayload.decode(profile), isNull);
    final message = MessagePayload(
      id: 'abc',
      sentAt: sentAt,
      text: 'hej',
    ).encode();
    expect(ProfilePayload.decode(message), isNull);
    // A text with a profile beside it is a message: the text is shown.
    final both = jsonEncode({
      ...jsonDecode(message) as Map<String, Object?>,
      'p': {'n': 'Sara', 'r': 1},
    });
    expect(ProfilePayload.decode(both), isNull);
    expect(MessagePayload.decode(both)!.text, 'hej');
  });

  test('anything else is not a profile', () {
    Map<String, Object?> good() => {
      'v': 3,
      'id': 'abc',
      't': 1,
      'p': {'n': 'Sara', 'r': 1},
    };
    expect(ProfilePayload.decode(jsonEncode(good())), isNotNull);
    for (final bad in <Object?>[
      good()..['v'] = 2,
      good()..remove('id'),
      good()..['t'] = 'nu',
      good()..['t'] = 9000000000000000000,
      good()..remove('p'),
      good()..['p'] = 'Sara',
      good()..['p'] = {'n': 'Sara'},
      good()..['p'] = {'n': 'Sara', 'r': '1'},
      good()..['p'] = {'n': 'Sara', 'r': -1},
      good()..['p'] = {'n': 7, 'r': 1},
      [good()],
      'text',
    ]) {
      expect(ProfilePayload.decode(jsonEncode(bad)), isNull, reason: '$bad');
    }
    expect(ProfilePayload.decode('{'), isNull);
    // No name is a profile: the person has chosen none, or removed it.
    final none = ProfilePayload.decode(jsonEncode(good()..['p'] = {'r': 4}))!;
    expect(none.profile.name, '');
    expect(none.profile.serial, 4);
  });

  // 0015, item 9.
  test('the name is cleaned: no control characters, no characters that '
      'turn the direction of the text, no spaces at the ends', () {
    expect(Profile.cleanName('  Sara  '), 'Sara');
    expect(Profile.cleanName('Sa\nra\t\r'), 'Sara');
    expect(Profile.cleanName('Sara\u0000\u001b\u007f\u0085'), 'Sara');
    // U+202E turns the text around: "Sara‮aras" would read "Sarasara".
    expect(Profile.cleanName('Sara‮aras'), 'Saraaras');
    for (final c in [
      '؜',
      '‎',
      '‏',
      ' ',
      ' ',
      '‪',
      '‫',
      '‬',
      '‭',
      '‮',
      '⁦',
      '⁧',
      '⁨',
      '⁩',
      '﻿',
    ]) {
      expect(
        Profile.cleanName('a${c}b'),
        'ab',
        reason: 'U+${c.runes.single.toRadixString(16)}',
      );
    }
    // Ordinary letters in any alphabet, spaces inside and emoji stay.
    for (final name in ['Åsa Öberg', 'سارة', 'Сара', '山田 太郎', 'Sara 🙂']) {
      expect(Profile.cleanName(name), name);
    }
    // Not stopped, as 0015 says: Cyrillic "а" looks like Latin "a".
    expect(Profile.cleanName('Sаrа'), isNot('Sara'));
  });

  test('the name is at most 40 characters, counted in whole characters', () {
    expect(Profile.maxNameLength, 40);
    expect(Profile.cleanName('a' * 40), 'a' * 40);
    expect(Profile.cleanName('a' * 41), 'a' * 40);
    // An emoji is two code units and one character: never cut in half.
    final cut = Profile.cleanName('🙂' * 41);
    expect(cut.runes.length, 40);
    expect(cut, '🙂' * 40);
    // No space is left at the end by the cut.
    expect(Profile.cleanName('${'a' * 39} bcd'), 'a' * 39);
  });

  test('what a contact sends is cleaned when it is read, and what is kept '
      'reads back', () {
    final dirty = ProfilePayload.decode(
      jsonEncode({
        'v': 3,
        'id': 'abc',
        't': 1,
        'p': {'n': ' Sara‮${'x' * 60}', 'r': 2},
      }),
    )!;
    expect(dirty.profile.name, 'Sara${'x' * 36}');
    final kept = Profile.decode(dirty.profile.encode())!;
    expect(kept.name, dirty.profile.name);
    expect(kept.serial, 2);
    expect(Profile.decode('inte json'), isNull);
    expect(Profile.decode('"Sara"'), isNull);
  });

  // 0015, "Vad kryptoexperten behöver granska", question 2: with a name
  // only, the packet is in the smallest bucket, also with the longest
  // name in the widest characters (4 bytes each) and a number of nine
  // digits. So a name never shows in the size of the packet.
  test('a profile with the longest name is padded to the smallest bucket', () {
    final longest = ProfilePayload(
      id: 'f' * 32,
      sentAt: sentAt,
      profile: Profile(serial: 999999999, name: '🙂' * Profile.maxNameLength),
    ).encode();
    expect(utf8.encode(longest).length, lessThan(OlmPadding.buckets.first));
    expect(
      utf8.encode(OlmPadding.pad(longest)).length,
      OlmPadding.buckets.first - 1,
    );
  });
}
