import 'dart:convert';
import 'dart:typed_data';

import '../../crypto/crypto.dart';

/// What a file sent in pieces is (0017, `k`).
enum PieceKind {
  image('bild'),

  /// A voice message (0018).
  voice('röst');

  const PieceKind(this.wire);

  /// The value of `k`.
  final String wire;

  static PieceKind? of(Object? wire) {
    for (final kind in values) {
      if (kind.wire == wire) return kind;
    }
    return null;
  }
}

/// A file that is too large for one packet, sent as pieces (0017, (M1),
/// (S1), (H2)). Each piece is an ordinary Olm message on the contact's
/// session: no new cryptography.
///
/// OGRANSKAT (0017): the format of the pieces and the checks are new, and
/// wait for the crypto expert (`docs/granskning/ogranskat.md`).
abstract final class Pieces {
  /// The file's bytes in every piece but the last: 64 000 characters of
  /// base64, which fit in the largest packet with the rest of the JSON.
  static const int pieceBytes = 48000;

  /// (M1): Olm keeps 40 skipped keys per chain, and this leaves half.
  static const int maxPieces = 20;

  /// The largest file: 960 000 bytes.
  static const int maxBytes = pieceBytes * maxPieces;

  /// How many pieces a file of [bytes] bytes is.
  static int countFor(int bytes) => (bytes + pieceBytes - 1) ~/ pieceBytes;

  /// [bytes] as pieces, in order. [hash] is SHA-256 of [bytes], from
  /// `CryptoService.sha256`. Every piece gets an ID of its own from
  /// [newId], and [wholeId] holds them together. The pieces are views of
  /// [bytes], which must not be changed while they are in use.
  ///
  /// Throws [ArgumentError] for an empty file, one larger than [maxBytes]
  /// or a [hash] that is not 32 bytes.
  static List<PiecePayload> split({
    required Uint8List bytes,
    required PieceKind kind,
    required String wholeId,
    required DateTime sentAt,
    required List<int> hash,
    required String Function() newId,
    bool asksReceipt = false,
  }) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw ArgumentError.value(bytes.length, 'bytes', 'Not 1 to $maxBytes');
    }
    if (hash.length != 32) {
      throw ArgumentError.value(hash.length, 'sum', 'Not 32 bytes');
    }
    final count = countFor(bytes.length);
    return [
      for (var i = 0; i < count; i++)
        PiecePayload(
          id: newId(),
          sentAt: sentAt,
          kind: kind,
          whole: wholeId,
          index: i,
          count: count,
          data: Uint8List.sublistView(
            bytes,
            i * pieceBytes,
            i == count - 1 ? bytes.length : (i + 1) * pieceBytes,
          ),
          size: i == 0 ? bytes.length : null,
          hash: i == 0 ? _hex(hash) : null,
          asksReceipt: i == 0 && asksReceipt,
        ),
    ];
  }

  static String _hex(List<int> bytes) =>
      [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();
}

/// One piece inside an Olm message (0017):
///
///     {"v":3,"id":…,"t":…,"k":"bild","b":…,"i":0,"n":20,"d":"<base64>",
///      "s":960000,"h":"<SHA-256 of the whole file, hex>"}
///
/// The same `v`, `id` and `t` as a `MessagePayload`. `b` is the ID of the
/// whole file, `i` the piece's number from 0 and `n` how many there are.
/// Only the first piece has `s` (the file's size) and `h`, and `"q":1`
/// if the one who sent the file asks to be told when it has been shown
/// (0031).
///
/// OGRANSKAT (0017).
final class PiecePayload {
  const PiecePayload({
    required this.id,
    required this.sentAt,
    required this.kind,
    required this.whole,
    required this.index,
    required this.count,
    required this.data,
    this.size,
    this.hash,
    this.asksReceipt = false,
  });

  static const int version = 3;

  /// The longest ID of a whole file, in characters. The app's own are 32.
  static const int maxWholeIdLength = 64;

  /// The largest time DateTime can hold, in microseconds.
  static const int _maxMicroseconds = 8640000000000000000;

  static final RegExp _hash = RegExp(r'^[0-9a-f]{64}$');

  /// The piece's own ID. Never the ID of a message in the chat.
  final String id;

  /// In UTC after [decode]. The same for every piece of a file.
  final DateTime sentAt;
  final PieceKind kind;

  /// The ID of the whole file (`b`).
  final String whole;

  /// From 0.
  final int index;
  final int count;
  final Uint8List data;

  /// The whole file's size in bytes. Only in the first piece.
  final int? size;

  /// SHA-256 of the whole file, 64 hex digits. Only in the first piece.
  final String? hash;

  /// The one who sent the file has read receipts on (0031). Only in the
  /// first piece.
  final bool asksReceipt;

  /// Filled with spaces to the largest packet size (S1), so that the
  /// server sees only how many pieces there are, also for the last one.
  /// JSON allows spaces after the value, and `OlmPadding.unpad` removes
  /// them again.
  String encode() {
    final json = jsonEncode({
      'v': version,
      'id': id,
      't': sentAt.toUtc().microsecondsSinceEpoch,
      'k': kind.wire,
      'b': whole,
      'i': index,
      'n': count,
      'd': base64.encode(data),
      if (size != null) 's': size,
      if (hash != null) 'h': hash,
      if (asksReceipt) 'q': 1,
    });
    final fill = OlmPadding.maxBytes - utf8.encode(json).length;
    if (fill < 0) throw StateError('A piece larger than a packet');
    return json + ' ' * fill;
  }

  /// The file ID of a text that says it is a piece (it has `k`, `i`, `n`
  /// and a usable `b`, and is no message or profile) for which [decode]
  /// gave null: a piece that breaks the rules. Null for any other text.
  /// The file it names is thrown away (0017, "Mottagaren" 7); a contact
  /// can only spoil files of its own that way.
  static String? brokenWhole(String json) {
    final Object? value;
    try {
      value = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, Object?> || value['v'] != version) return null;
    if (value.containsKey('m') || value.containsKey('p')) return null;
    for (final field in const ['k', 'i', 'n']) {
      if (!value.containsKey(field)) return null;
    }
    final b = value['b'];
    if (b is! String || b.isEmpty || b.length > maxWholeIdLength) return null;
    return b;
  }

  /// Null for anything that breaks the rules of a piece: a contact's app
  /// is never trusted to follow the format ([brokenWhole] tells whose
  /// file such a piece spoils). Spaces after the JSON (the padding),
  /// unknown fields and the other base64 alphabet are allowed.
  static PiecePayload? decode(String json) {
    final Object? value;
    try {
      value = jsonDecode(json);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, Object?>) return null;
    final (v, id, t) = (value['v'], value['id'], value['t']);
    if (v is! int || v != version || id is! String || t is! int) return null;
    if (id.isEmpty) return null;
    // Never also a message or a profile: one payload has one meaning.
    if (value.containsKey('m') || value.containsKey('p')) return null;
    if (t < -_maxMicroseconds || t > _maxMicroseconds) return null;
    final kind = PieceKind.of(value['k']);
    final (b, i, n, d) = (value['b'], value['i'], value['n'], value['d']);
    if (kind == null || b is! String || i is! int || n is! int) return null;
    if (b.isEmpty || b.length > maxWholeIdLength) return null;
    if (n < 1 || n > Pieces.maxPieces || i < 0 || i >= n) return null;
    // Longer than a full piece as base64: not decoded at all.
    if (d is! String || d.length > Pieces.pieceBytes ~/ 3 * 4) return null;
    final Uint8List data;
    try {
      data = base64.decode(d);
    } on FormatException {
      return null;
    }
    // Every piece but the last is full, and no piece is empty. The bound
    // on the base64 above already keeps it to a full piece at most.
    if (data.isEmpty || data.length > Pieces.pieceBytes) return null;
    if (i < n - 1 && data.length != Pieces.pieceBytes) return null;
    final (s, h) = (value['s'], value['h']);
    if (i != 0) {
      if (value.containsKey('s') || value.containsKey('h')) return null;
    } else {
      if (s is! int || s < 1 || s > Pieces.maxBytes) return null;
      if (Pieces.countFor(s) != n) return null;
      if (n == 1 && data.length != s) return null;
      if (h is! String || !_hash.hasMatch(h)) return null;
    }
    return PiecePayload(
      id: id,
      sentAt: DateTime.fromMicrosecondsSinceEpoch(t, isUtc: true),
      kind: kind,
      whole: b,
      index: i,
      count: n,
      data: data,
      size: i == 0 ? s as int : null,
      hash: i == 0 ? h as String : null,
      asksReceipt: i == 0 && value['q'] == 1,
    );
  }
}

/// What [PieceSet.add] did with a piece.
enum PieceAdded {
  /// New, and it fits the others.
  kept,

  /// The same piece as one already here. Nothing changed.
  duplicate,

  /// It does not fit the others. The whole file is thrown away.
  mismatch,
}

/// The pieces of one file as they arrive, in any order (0017, "Mottagaren",
/// 3 and 7). Pieces that do not fit each other spoil the set for good: the
/// file is never shown.
///
/// OGRANSKAT (0017).
final class PieceSet {
  final Map<int, PiecePayload> _pieces = {};
  bool _spoiled = false;

  /// True once a piece did not fit, or the whole file failed its check.
  bool get spoiled => _spoiled;

  /// True when every piece is here and none has spoiled the set.
  bool get complete =>
      !_spoiled && _pieces.isNotEmpty && _pieces.length == _any.count;

  /// How many different pieces are here.
  int get length => _pieces.length;

  /// The first piece is here and asks for a receipt (0031).
  bool get asksReceipt => _pieces[0]?.asksReceipt ?? false;

  PiecePayload get _any => _pieces.values.first;

  PieceAdded add(PiecePayload piece) {
    if (_spoiled) return PieceAdded.mismatch;
    if (piece.index < 0 || piece.index >= piece.count) return _spoil();
    if (_pieces.isNotEmpty &&
        (piece.whole != _any.whole ||
            piece.kind != _any.kind ||
            piece.count != _any.count)) {
      return _spoil();
    }
    final old = _pieces[piece.index];
    if (old != null) {
      if (!_same(old, piece)) return _spoil();
      return PieceAdded.duplicate;
    }
    _pieces[piece.index] = piece;
    return PieceAdded.kept;
  }

  PieceAdded _spoil() {
    _spoiled = true;
    _pieces.clear();
    return PieceAdded.mismatch;
  }

  static bool _same(PiecePayload a, PiecePayload b) {
    if (a.size != b.size || a.hash != b.hash) return false;
    if (a.data.length != b.data.length) return false;
    for (var i = 0; i < a.data.length; i++) {
      if (a.data[i] != b.data[i]) return false;
    }
    return true;
  }

  /// The whole file, once [complete] and only if its size is the first
  /// piece's `s` and its SHA-256 (from `CryptoService.sha256`, as [sha256])
  /// is the first piece's `h`. Null while pieces are missing. A failed
  /// check spoils the set and gives null.
  Future<Uint8List?> whole(
    Future<Uint8List> Function(List<int> data) sha256,
  ) async {
    if (!complete) return null;
    final first = _pieces[0]!;
    final bytes = BytesBuilder();
    for (var i = 0; i < first.count; i++) {
      bytes.add(_pieces[i]!.data);
    }
    final file = bytes.takeBytes();
    if (file.length != first.size) {
      _spoil();
      return null;
    }
    final sum = Pieces._hex(await sha256(file));
    // A piece that did not fit may have come meanwhile.
    if (_spoiled) return null;
    if (sum != first.hash) {
      _spoil();
      return null;
    }
    return file;
  }
}
