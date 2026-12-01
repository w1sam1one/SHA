// F24a in docs/ROADMAP.md, 0015: the profile (a name of one's own choice)
// and how it travels inside an Olm message.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/crypto/crypto.dart';
import 'package:sha/features/chat/message_payload.dart';
import 'package:sha/features/profile/profile.dart';
import 'package:sha/features/profile/profile_image.dart';

import '../support/test_jpeg.dart';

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
    // A number over nine digits would make the packet larger.
    expect(
      ProfilePayload.decode(
        jsonEncode(good()..['p'] = {'n': 'Sara', 'r': Profile.maxSerial + 1}),
      ),
      isNull,
    );
    expect(
      ProfilePayload.decode(
        jsonEncode(good()..['p'] = {'n': 'Sara', 'r': Profile.maxSerial}),
      ),
      isNotNull,
    );
    // No name is a profile: the person has chosen none, or removed it.
    final none = ProfilePayload.decode(jsonEncode(good()..['p'] = {'r': 4}))!;
    expect(none.profile.name, '');
    expect(none.profile.serial, 4);
  });

  // Review of #117: the smallest integer is its own absolute value, so it
  // passed the check and DateTime threw. A message read by Olm with such a
  // time then stopped every start of the app.
  test('a time DateTime cannot hold is not a payload, for a profile or a '
      'message', () {
    for (final t in [
      '-9223372036854775808',
      '9223372036854775807',
      '8640000000000000001',
      '-8640000000000000001',
    ]) {
      expect(
        ProfilePayload.decode('{"v":3,"id":"a","t":$t,"p":{"n":"S","r":1}}'),
        isNull,
        reason: t,
      );
      expect(
        MessagePayload.decode('{"v":3,"id":"a","t":$t,"m":"hej"}'),
        isNull,
        reason: t,
      );
    }
    for (final t in ['8640000000000000000', '-8640000000000000000', '0']) {
      expect(
        ProfilePayload.decode('{"v":3,"id":"a","t":$t,"p":{"n":"S","r":1}}'),
        isNotNull,
        reason: t,
      );
      expect(
        MessagePayload.decode('{"v":3,"id":"a","t":$t,"m":"hej"}'),
        isNotNull,
        reason: t,
      );
    }
  });

  // Review of #117: a name must not look empty, and half a character
  // would be kept differently before and after a restart.
  test('characters that do not show, and halves of characters, are '
      'removed; the joiners that emoji and some alphabets need stay', () {
    for (final code in [
      0x00ad,
      0x200b,
      0x2060,
      0x2064,
      0x206a,
      0x206f,
      0x3164,
      0xfff9,
      0xfffb,
      0xe0001,
      0xe007f,
    ]) {
      expect(
        Profile.cleanName('a${String.fromCharCode(code)}b'),
        'ab',
        reason: 'U+${code.toRadixString(16)}',
      );
    }
    // Half a character alone, from JSON or from a text field.
    expect(Profile.cleanName('a${String.fromCharCode(0xd83d)}b'), 'ab');
    expect(Profile.cleanName('a${String.fromCharCode(0xde42)}b'), 'ab');
    expect(Profile.fromJson(jsonDecode(r'{"n":"a\ud83db","r":1}'))!.name, 'ab');
    expect(Profile.cleanName(String.fromCharCode(0x200b) * 5), '');
    // A family emoji is joined with U+200D, and Persian uses U+200C.
    final family = String.fromCharCodes([0x1f468, 0x200d, 0x1f469]);
    expect(Profile.cleanName(family), family);
    final persian = String.fromCharCodes([0x645, 0x6cc, 0x200c, 0x62e]);
    expect(Profile.cleanName(persian), persian);
  });

  // 0015, item 9.
  test('the name is cleaned: no control characters, no characters that '
      'turn the direction of the text, no spaces at the ends', () {
    expect(Profile.cleanName('  Sara  '), 'Sara');
    expect(Profile.cleanName('Sa\nra\t\r'), 'Sara');
    expect(Profile.cleanName('Sara\u0000\u001b\u007f\u0085'), 'Sara');
    // U+202E turns the text around: "Sara\u202earas" would read "Sarasara".
    expect(Profile.cleanName('Sara\u202earas'), 'Saraaras');
    for (final c in [
      '\u061c',
      '\u200e',
      '\u200f',
      '\u2028',
      '\u2029',
      '\u202a',
      '\u202b',
      '\u202c',
      '\u202d',
      '\u202e',
      '\u2066',
      '\u2067',
      '\u2068',
      '\u2069',
      '\ufeff',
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
        'p': {'n': ' Sara\u202e${'x' * 60}', 'r': 2},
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

  // F24b: the picture travels in `b`, as base64.
  test('a picture reads back, and without one there is no `b`', () {
    final picture = testJpeg(padding: 500);
    final encoded = ProfilePayload(
      id: 'abc',
      sentAt: sentAt,
      profile: Profile(serial: 2, name: 'Sara', image: picture),
    ).encode();
    final p = (jsonDecode(encoded) as Map<String, Object?>)['p']! as Map;
    expect(p['b'], base64.encode(picture));
    final back = ProfilePayload.decode(encoded)!.profile;
    expect(back.image, picture);
    expect(back.name, 'Sara');
    expect(back.serial, 2);
    // As kept in the vault.
    expect(Profile.decode(back.encode())!.image, picture);

    const none = Profile(serial: 3, name: 'Sara');
    expect(none.toJson().containsKey('b'), isFalse);
    expect(Profile.decode(none.encode())!.image, isNull);
  });

  test('a picture that the app would not send itself is dropped; the name '
      'and the number still count', () {
    Profile read(Object? b) => Profile.fromJson({'n': 'Sara', 'r': 4, 'b': b})!;
    final withExif = testJpeg(extra: jpegSegment(0xE1, [1, 2, 3]));
    final tooBig = testJpeg(padding: ProfileImage.maxBytes);
    for (final b in <Object?>[
      base64.encode(withExif),
      base64.encode(testJpeg(frame: jpegFrame(width: 512, height: 512))),
      base64.encode(tooBig),
      base64.encode(utf8.encode('inte en bild')),
      'inte base64 !',
      '',
      7,
      ['x'],
    ]) {
      final profile = read(b);
      expect(
        profile.image,
        isNull,
        reason: '$b'.substring(0, '$b'.length.clamp(0, 20)),
      );
      expect(profile.name, 'Sara');
      expect(profile.serial, 4);
    }
    expect(read(base64.encode(testJpeg())).image, isNotNull);
  });

  // 0015 (D1): the largest picture and the longest name fit in one packet
  // of the size 16 384, and the receiver reads it back. A small picture
  // is in a smaller size (1 024 or 4 096): the size shows that there is a
  // picture and roughly how big (question 16 in docs/granskning/fragor.md).
  test('a profile with the largest picture is padded to 16 384', () {
    final most = testJpeg(padding: ProfileImage.maxBytes - testJpeg().length);
    expect(most, hasLength(ProfileImage.maxBytes));
    final largest = ProfilePayload(
      id: 'f' * 32,
      sentAt: sentAt,
      profile: Profile(
        serial: 999999999,
        name: '"' * Profile.maxNameLength, // two bytes each in JSON
        image: most,
      ),
    ).encode();
    expect(utf8.encode(largest).length, lessThan(16384));
    // On the limit: the receiver keeps a picture of exactly the largest
    // size (mutation: a limit one step lower in `Profile._image`).
    expect(ProfilePayload.decode(largest)!.profile.image, most);
    expect(utf8.encode(OlmPadding.pad(largest)).length, 16383);
    final wide = ProfilePayload(
      id: 'f' * 32,
      sentAt: sentAt,
      profile: Profile(
        serial: 999999999,
        name: '🙂' * Profile.maxNameLength,
        image: most,
      ),
    ).encode();
    expect(utf8.encode(OlmPadding.pad(wide)).length, 16383);
  });
}
