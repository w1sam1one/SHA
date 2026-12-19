import 'dart:convert';

/// The packet that confirms a meeting (0029, "Bekräftelsen"): an Olm
/// message with nothing in it, sent with the new meeting's key so that the
/// other phone sees the key work. It is never shown and never kept.
///
/// OGRANSKAT (0029).
final class ConfirmationPayload {
  const ConfirmationPayload({
    required this.id,
    required this.sentAt,
    this.asks = false,
  });

  static const int version = 3;

  /// The largest time DateTime can hold, in microseconds.
  static const int _maxMicroseconds = 8640000000000000000;

  final String id;

  /// In UTC after [decode].
  final DateTime sentAt;

  /// True when the sender's own meeting was not confirmed when it wrote
  /// this: it has not seen a packet of ours open with the new key, and
  /// asks for our confirmation (again).
  final bool asks;

  /// Ends with `}`, so the padding's spaces can be removed again.
  String encode() => jsonEncode({
    'v': version,
    'id': id,
    't': sentAt.toUtc().microsecondsSinceEpoch,
    'c': asks ? 2 : 1,
  });

  /// Null for anything else: a message has `m`, a profile `p`.
  static ConfirmationPayload? decode(String json) {
    final Object? value;
    try {
      value = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, Object?>) return null;
    final (v, id, t) = (value['v'], value['id'], value['t']);
    final c = value['c'];
    if (v != version || id is! String || t is! int || (c != 1 && c != 2)) {
      return null;
    }
    if (value.containsKey('m') || value.containsKey('p')) return null;
    if (t < -_maxMicroseconds || t > _maxMicroseconds) return null;
    return ConfirmationPayload(
      id: id,
      sentAt: DateTime.fromMicrosecondsSinceEpoch(t, isUtc: true),
      asks: c == 2,
    );
  }
}
