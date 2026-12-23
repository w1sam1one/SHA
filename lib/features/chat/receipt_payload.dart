import 'dart:convert';

/// A read receipt (0031): an ordinary Olm message that names what the
/// one who sends it has shown in the open chat.
///
///     {"v":3,"id":…,"t":…,"r":[…],"f":[…]}
///
/// `r` holds the IDs of text messages (`MessagePayload.id`) and `f` the
/// IDs of files (`PiecePayload.whole`), as the contact chose them. It is
/// never shown, never kept and never answered with a receipt.
///
/// A receipt says only that the messages were shown, not when: `t` is
/// when the receipt was written, as in every payload.
///
/// OGRANSKAT (0031): no new cryptography, but what a receipt shows the
/// server and the contact waits for the crypto expert
/// (`docs/granskning/ogranskat.md`).
final class ReceiptPayload {
  ReceiptPayload({
    required this.id,
    required this.sentAt,
    List<String> texts = const [],
    List<String> files = const [],
  }) : texts = List.unmodifiable(texts),
       files = List.unmodifiable(files);

  static const int version = 3;

  /// The most IDs in one receipt, `r` and `f` together. With that many a
  /// receipt still fits the second smallest packet size, and with up to
  /// [smallIds] the smallest.
  static const int maxIds = 24;

  /// The most IDs of the app's own length that fit the smallest packet.
  static const int smallIds = 5;

  /// The longest ID, in characters. The app's own are 32.
  static const int maxIdLength = 64;

  /// The largest time DateTime can hold, in microseconds.
  static const int _maxMicroseconds = 8640000000000000000;

  final String id;

  /// In UTC after [decode].
  final DateTime sentAt;
  final List<String> texts;
  final List<String> files;

  /// Ends with `}`, so the padding's spaces can be removed again.
  String encode() {
    if (texts.isEmpty && files.isEmpty) {
      throw StateError('A receipt for nothing');
    }
    if (texts.length + files.length > maxIds) {
      throw StateError('Too many IDs in a receipt');
    }
    return jsonEncode({
      'v': version,
      'id': id,
      't': sentAt.toUtc().microsecondsSinceEpoch,
      if (texts.isNotEmpty) 'r': texts,
      if (files.isNotEmpty) 'f': files,
    });
  }

  /// Null for anything else: a message has `m`, a profile `p`, a
  /// confirmation `c` and a piece `k`. A contact's app is never trusted to
  /// follow the format: too many IDs, or one that is empty or too long,
  /// is no receipt.
  static ReceiptPayload? decode(String json) {
    final Object? value;
    try {
      value = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, Object?>) return null;
    final (v, id, t) = (value['v'], value['id'], value['t']);
    if (v != version || id is! String || t is! int) return null;
    for (final other in const ['m', 'p', 'c', 'k']) {
      if (value.containsKey(other)) return null;
    }
    if (t < -_maxMicroseconds || t > _maxMicroseconds) return null;
    final texts = _ids(value['r'], present: value.containsKey('r'));
    final files = _ids(value['f'], present: value.containsKey('f'));
    if (texts == null || files == null) return null;
    final count = texts.length + files.length;
    if (count == 0 || count > maxIds) return null;
    return ReceiptPayload(
      id: id,
      sentAt: DateTime.fromMicrosecondsSinceEpoch(t, isUtc: true),
      texts: texts,
      files: files,
    );
  }

  static List<String>? _ids(Object? value, {required bool present}) {
    if (!present) return const [];
    if (value is! List<Object?> || value.length > maxIds) return null;
    final ids = <String>[];
    for (final id in value) {
      if (id is! String || id.isEmpty || id.length > maxIdLength) return null;
      ids.add(id);
    }
    return ids;
  }
}
