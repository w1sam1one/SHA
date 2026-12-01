import 'dart:convert';
import 'dart:typed_data';

import 'profile_image.dart';

/// What a person says about itself (0015): a name and a picture of its
/// own choice. It is shown only in the contact view, marked as the
/// person's own choice and never checked, under the name the user gave.
final class Profile {
  const Profile({required this.serial, required this.name, this.image});

  /// The longest name, in characters (code points).
  static const int maxNameLength = 40;

  /// The highest running number: nine digits, so that a profile with the
  /// longest name still fits in the smallest packet size.
  static const int maxSerial = 999999999;

  /// The sender's running number: the receiver keeps the highest. From 0
  /// to [maxSerial].
  final int serial;

  /// Cleaned ([cleanName]). Empty when the person has chosen none.
  final String name;

  /// A picture that [ProfileImage.check] accepts (F24b): a JPEG of
  /// 256 x 256 and at most 11 000 bytes. Null when the person has none.
  final Uint8List? image;

  /// [raw] without control characters, line breaks, the characters that
  /// turn the direction of the text (such as U+202E), characters that do
  /// not show, and halves of characters; without spaces at the ends, and
  /// at most [maxNameLength] characters (0015, item 9). The joiners that
  /// some alphabets and emoji need (U+200C, U+200D) stay. It does not stop
  /// letters that look alike in different alphabets.
  static String cleanName(String raw) {
    final kept = <int>[];
    for (final rune in raw.runes) {
      if (_removed(rune)) continue;
      kept.add(rune);
    }
    final trimmed = String.fromCharCodes(kept).trim();
    final runes = trimmed.runes;
    if (runes.length <= maxNameLength) return trimmed;
    return String.fromCharCodes(runes.take(maxNameLength)).trim();
  }

  static bool _removed(int rune) =>
      rune < 0x20 || // C0 controls, with tab and line breaks
      (rune >= 0x7f && rune <= 0x9f) || // DEL and C1 controls
      rune == 0x061c || // Arabic letter mark
      rune == 0x200e || // left-to-right mark
      rune == 0x200f || // right-to-left mark
      (rune >= 0x2028 && rune <= 0x202e) || // separators, embeddings, overrides
      (rune >= 0x2060 && rune <= 0x206f) || // invisible, isolates, deprecated
      rune == 0xfeff || // byte order mark
      rune == 0x00ad || // soft hyphen
      rune == 0x200b || // zero width space
      rune == 0x3164 || // Hangul filler
      (rune >= 0xfff9 && rune <= 0xfffb) || // interlinear annotation
      (rune >= 0xe0000 && rune <= 0xe007f) || // tags
      (rune >= 0xd800 && rune <= 0xdfff); // half a character

  /// The `p` field of a [ProfilePayload]. The picture is `b`, as base64,
  /// and left out when there is none.
  Map<String, Object?> toJson() => {
    'n': name,
    'r': serial,
    if (image != null) 'b': base64.encode(image!),
  };

  /// Null for anything that is not a profile. The name is cleaned here
  /// too: what a contact sends is never trusted.
  static Profile? fromJson(Object? value) {
    if (value is! Map<String, Object?>) return null;
    final (n, r) = (value['n'], value['r']);
    if (r is! int || r < 0 || r > maxSerial) return null;
    if (n != null && n is! String) return null;
    return Profile(
      serial: r,
      name: cleanName((n as String?) ?? ''),
      image: _image(value['b']),
    );
  }

  /// The picture in `b`, or null if there is none or it is anything but a
  /// picture the app itself would send: the name and the number still
  /// count then, and the person is shown without a picture.
  static Uint8List? _image(Object? b) {
    // Longer than the largest picture as base64: not decoded at all, to
    // save the work. The check below is what decides.
    if (b is! String || b.length > (ProfileImage.maxBytes + 2) ~/ 3 * 4) {
      return null;
    }
    final Uint8List bytes;
    try {
      bytes = base64.decode(b);
    } on FormatException {
      return null;
    }
    return ProfileImage.check(bytes);
  }

  /// As kept in the vault (`OlmService.keepContactProfile`).
  String encode() => jsonEncode(toJson());

  /// Null if [kept] is not a kept profile.
  static Profile? decode(String kept) {
    try {
      return fromJson(jsonDecode(kept));
    } on FormatException {
      return null;
    }
  }
}

/// A profile inside an Olm message, before padding (0015, item 3):
///
///     {"v":3,"id":…,"t":…,"p":{"n":"Sara","r":7,"b":"<base64>"}}
///
/// The same `v`, `id` and `t` as a `MessagePayload`, with `p` in place of
/// the text `m`. It is an ordinary Olm message on the contact's session,
/// with the same padding: no new cryptography. It is never shown as a
/// message in the chat.
final class ProfilePayload {
  const ProfilePayload({
    required this.id,
    required this.sentAt,
    required this.profile,
  });

  static const int version = 3;

  /// The largest time DateTime can hold, in microseconds.
  static const int _maxMicroseconds = 8640000000000000000;

  final String id;

  /// In UTC after [decode].
  final DateTime sentAt;
  final Profile profile;

  /// Ends with `}`, so the padding's spaces can be removed again.
  String encode() => jsonEncode({
    'v': version,
    'id': id,
    't': sentAt.toUtc().microsecondsSinceEpoch,
    'p': profile.toJson(),
  });

  /// Null for anything that is not a version 3 profile: also for a
  /// payload with a text `m`, which is a message.
  static ProfilePayload? decode(String json) {
    final Object? value;
    try {
      value = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, Object?>) return null;
    final (v, id, t) = (value['v'], value['id'], value['t']);
    if (v != version || id is! String || t is! int) return null;
    if (value.containsKey('m')) return null;
    // Not `t.abs()`: the smallest integer has no positive twin, so it
    // would pass and DateTime would throw (review of #117).
    if (t < -_maxMicroseconds || t > _maxMicroseconds) return null;
    final profile = Profile.fromJson(value['p']);
    if (profile == null) return null;
    return ProfilePayload(
      id: id,
      sentAt: DateTime.fromMicrosecondsSinceEpoch(t, isUtc: true),
      profile: profile,
    );
  }
}
