import 'dart:convert';
import 'dart:typed_data';

import 'meeting_key.dart';
import 'types.dart';

/// OGRANSKAT (0029): the text of a code at a meeting, in a QR code or over
/// NFC:
///
///     shaid:3:<base64url without "=" of 104 bytes>
///
/// The 104 bytes are `I || O || S || R`: the Olm identity key, a one-time
/// key, the meeting's secret and the reply mark (eight zeros, or the mark
/// of the code this one answers). 8 + 139 = 147 characters.
///
/// The text holds the secret `S`. It is never logged.
final class MeetingCodeText {
  MeetingCodeText({required this.code, required List<int> replyMark})
    : replyMark = Uint8List.fromList(replyMark) {
    if (this.replyMark.length != MeetingKey.replyMarkLength) {
      throw const CryptoException('Bad reply mark');
    }
  }

  /// Reads a `shaid:3` text. Throws [CryptoException] with
  /// [CryptoErrorKind.corrupt] for anything else.
  factory MeetingCodeText.parse(String raw) {
    final text = raw.trim();
    if (text.length != textLength || !text.startsWith(prefix)) {
      throw _damaged;
    }
    final Uint8List bytes;
    try {
      bytes = base64Url.decode(base64Url.normalize(text.substring(8)));
    } on FormatException {
      throw _damaged;
    }
    if (bytes.length != _bytes) throw _damaged;
    // One spelling per code: the unused bits of the last character are 0.
    final again = base64Url.encode(bytes).replaceAll('=', '');
    if (again != text.substring(8)) throw _damaged;
    try {
      return MeetingCodeText(
        code: MeetingCode.fromBytes(bytes.sublist(0, MeetingCode.length)),
        replyMark: bytes.sublist(MeetingCode.length),
      );
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  static const String prefix = 'shaid:3:';
  static const int _bytes = MeetingCode.length + MeetingKey.replyMarkLength;
  static const int textLength = 147;
  static const _damaged = CryptoException(
    'Not a meeting code',
    CryptoErrorKind.corrupt,
  );

  final MeetingCode code;
  final Uint8List replyMark;

  /// True when the code answers no other code.
  bool get isFirst => replyMark.every((b) => b == 0);

  String get text {
    final bytes = Uint8List.fromList([...code.bytes, ...replyMark]);
    try {
      return '$prefix${base64Url.encode(bytes).replaceAll('=', '')}';
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}
