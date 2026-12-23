import 'dart:convert';

import '../transport/relay_client.dart';

/// One incoming mailbox the check in the background asks about (F37, 0030).
final class BackgroundBox {
  const BackgroundBox({
    required this.id,
    required this.from,
    required this.until,
    this.cursor,
  });

  /// The mailbox ID as 32 hex digits.
  final String id;

  /// The start of the mailbox's day (UTC). Not asked about before it.
  final DateTime from;

  /// When the relay no longer has anything in it: three days after [from]
  /// (the app fetches today's, yesterday's and the day before's).
  final DateTime until;

  /// The background's own marker (0030, "Egna markörer"): the check asks
  /// for what came after it. It is never written to the vault and never
  /// used by the app's own fetching.
  final RelayCursor? cursor;

  bool isOpenAt(DateTime now) => !now.isBefore(from) && now.isBefore(until);

  BackgroundBox withCursor(RelayCursor? cursor) =>
      BackgroundBox(id: id, from: from, until: until, cursor: cursor);

  Map<String, Object?> toJson() => {
    'id': id,
    'from': from.toUtc().millisecondsSinceEpoch ~/ 1000,
    'until': until.toUtc().millisecondsSinceEpoch ~/ 1000,
    'cursor': ?cursor?.stored,
  };

  static BackgroundBox? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final from = json['from'];
    final until = json['until'];
    final cursor = json['cursor'];
    if (id is! String || !_id.hasMatch(id)) return null;
    if (from is! int || until is! int || until <= from) return null;
    return BackgroundBox(
      id: id,
      from: DateTime.fromMillisecondsSinceEpoch(from * 1000, isUtc: true),
      until: DateTime.fromMillisecondsSinceEpoch(until * 1000, isUtc: true),
      cursor: cursor is String ? RelayCursor.fromStored(cursor) : null,
    );
  }

  static final _id = RegExp(r'^[0-9a-f]{32}$');
}

/// What the check in the background needs, kept in the app's own storage
/// outside the vault so that it works while the phone is locked (F37,
/// 0030): the server, Orbot's port when Tor is chosen, and the incoming
/// mailboxes for the next days with the background's own markers. No keys,
/// no names and no contact IDs. OGRANSKAT (0030).
final class BackgroundState {
  const BackgroundState({
    required this.server,
    required this.torPort,
    required this.boxes,
    this.warned = false,
  });

  final Uri server;

  /// Orbot's port when the user has chosen Tor (0019), else null. With a
  /// port the check goes through Orbot or not at all.
  final int? torPort;

  final List<BackgroundBox> boxes;

  /// The notice "Öppna SHA för att fortsätta få notiser" has been shown
  /// for this state: it is shown once. The app writes a new state, without
  /// it, when it is opened.
  final bool warned;

  /// Whether a mailbox is saved for the day of [now]. When none is, the
  /// app has not been opened for too many days: what comes today goes to
  /// mailboxes the check does not know.
  bool coversDayOf(DateTime now) => boxes.any(
    (b) =>
        !now.isBefore(b.from) &&
        now.isBefore(b.from.add(const Duration(days: 1))),
  );

  BackgroundState withBoxes(List<BackgroundBox> boxes, {bool? warned}) =>
      BackgroundState(
        server: server,
        torPort: torPort,
        boxes: boxes,
        warned: warned ?? this.warned,
      );

  String encode() => jsonEncode({
    'v': 1,
    'server': server.toString(),
    'torPort': ?torPort,
    'boxes': [for (final b in boxes) b.toJson()],
    if (warned) 'warned': true,
  });

  /// Null for anything that is not a state this version wrote.
  static BackgroundState? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (json is! Map || json['v'] != 1) return null;
    final server = json['server'];
    final torPort = json['torPort'];
    final boxes = json['boxes'];
    if (server is! String || boxes is! List) return null;
    final uri = Uri.tryParse(server);
    if (uri == null || !HttpRelayClient.isAllowedServer(uri)) return null;
    if (torPort != null &&
        (torPort is! int || !TorProxy.isAllowedPort(torPort))) {
      return null;
    }
    return BackgroundState(
      server: uri,
      torPort: torPort as int?,
      boxes: [for (final b in boxes) ?BackgroundBox.fromJson(b)],
      warned: json['warned'] == true,
    );
  }
}
