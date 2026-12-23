import 'dart:typed_data';

import '../../crypto/crypto.dart';
import '../chat/pieces.dart';

/// How a file that came in pieces ended (0017, "Mottagaren").
enum FileOutcome {
  /// Every piece came, and the size and the sum were right.
  whole,

  /// Pieces that did not fit each other, or a piece that broke the rules:
  /// everything was thrown away.
  spoiled,

  /// Pieces were still missing after 72 hours: those that came were
  /// thrown away.
  expired,
}

/// A file from a contact, or what is left to say about one.
final class ReceivedFile {
  const ReceivedFile({
    required this.contactId,
    required this.wholeId,
    required this.outcome,
    this.kind,
    this.sentAt,
    this.bytes,
    this.asksReceipt = false,
  });

  final String contactId;

  /// The ID the pieces shared (`b`).
  final String wholeId;
  final FileOutcome outcome;

  /// Null if no piece that could be read has come.
  final PieceKind? kind;

  /// By the contact's clock, in UTC. Null as [kind].
  final DateTime? sentAt;

  /// Only with [FileOutcome.whole].
  final Uint8List? bytes;

  /// The contact asked to be told when the file is shown (0031): its
  /// first piece said so.
  final bool asksReceipt;
}

/// The pieces of files that are on their way in (0017, "Mottagaren" 2, 3,
/// 6 and 7). A piece is never a message in the chat: it waits in the inbox,
/// in a vault entry of its own, until its file is whole, spoiled or too
/// old. What waits is found again from the inbox when the app starts.
///
/// OGRANSKAT (0017).
final class IncomingPieces {
  IncomingPieces({
    required this.sha256,
    required this.markShown,
    required this.onFile,
    required this.now,
    this.onChange,
  });

  /// How long the pieces of a file wait for the rest, from when the first
  /// was read: as long as the hashes of handled packets are kept.
  static const Duration keep = Duration(hours: 72);

  /// `CryptoService.sha256`.
  final Future<Uint8List> Function(List<int> data) sha256;

  /// Takes a piece off the inbox (`OlmService.markShown`, never kept in
  /// the history).
  final Future<void> Function(String inboxId) markShown;

  /// Called once a file has ended, before its pieces leave the inbox: a
  /// whole file must be saved by the time this returns.
  ///
  /// - After a crash in between it is called again for the same file at
  ///   the next start, so it must take the same file twice.
  /// - If it throws for a whole file, the pieces stay in the inbox, and
  ///   the file is put together and handed over again the next time the
  ///   inbox is read.
  /// - It must not wait for anything that waits for this object, such as
  ///   reading the inbox again.
  final Future<void> Function(ReceivedFile file) onFile;

  final DateTime Function() now;

  /// Called after each piece of work, when [waitingByContact] may have
  /// changed. What it throws is not kept.
  final void Function()? onChange;

  final Map<(String, String), _Waiting> _waiting = {};

  /// Files that have ended since the app started: a piece of one that
  /// comes later is taken off the inbox at once.
  final Set<(String, String)> _ended = {};

  Future<void> _tail = Future.value();

  /// One at a time: two pieces of the same file never work on it at once.
  Future<T> _serial<T>(Future<T> Function() action) {
    final run = _tail.then((_) => action()).whenComplete(_changed);
    _tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// How many files wait for more pieces.
  int get waiting => _waiting.length;

  /// How many files wait for more pieces, per contact that has any.
  Map<String, int> get waitingByContact => _count(null);

  /// As [waitingByContact], of the voice messages only (0018).
  Map<String, int> get voiceWaitingByContact => _count(PieceKind.voice);

  Map<String, int> _count(PieceKind? only) {
    final counts = <String, int>{};
    for (final MapEntry(key: (contactId, _), value: file) in _waiting.entries) {
      if (only != null && file.kind != only) continue;
      counts[contactId] = (counts[contactId] ?? 0) + 1;
    }
    return counts;
  }

  void _changed() {
    try {
      onChange?.call();
    } catch (_) {
      // The one who listens is gone, as when the app closes.
    }
  }

  /// Takes [m] if it is a piece, from [contactId]. False for anything
  /// else, which is then a message or a profile as before. The same inbox
  /// entry may be given again, as when the inbox is read once more.
  Future<bool> add(String contactId, OlmIncoming m) {
    final piece = PiecePayload.decode(m.text);
    final whole = piece?.whole ?? PiecePayload.brokenWhole(m.text);
    if (whole == null) return Future.value(false);
    return _serial(() async {
      await _add((contactId, whole), piece, m);
      return true;
    });
  }

  Future<void> _add(
    (String, String) key,
    PiecePayload? piece,
    OlmIncoming m,
  ) async {
    var file = _waiting[key];
    if (file != null && file.inboxIds.contains(m.id)) return;
    if (_ended.contains(key)) {
      await markShown(m.id);
      return;
    }
    if (piece == null) {
      // It says it is a piece of this file but breaks the rules: the
      // whole file goes (0017, "Mottagaren" 7).
      await _end(key, FileOutcome.spoiled, also: m.id);
      return;
    }
    file ??= _waiting[key] = _Waiting(piece.kind, piece.sentAt, m.receivedAt);
    switch (file.pieces.add(piece)) {
      case PieceAdded.kept:
        file.inboxIds.add(m.id);
        if (m.receivedAt.isBefore(file.first)) file.first = m.receivedAt;
      case PieceAdded.duplicate:
        await markShown(m.id);
        return;
      case PieceAdded.mismatch:
        await _end(key, FileOutcome.spoiled, also: m.id);
        return;
    }
    if (!file.pieces.complete) return;
    final bytes = await file.pieces.whole(sha256);
    await _end(
      key,
      bytes == null ? FileOutcome.spoiled : FileOutcome.whole,
      bytes: bytes,
    );
  }

  /// Ends the files whose first piece was read [keep] ago or more.
  Future<void> expire() => _serial(() async {
    final limit = now().toUtc().subtract(keep);
    final old = [
      for (final MapEntry(:key, :value) in _waiting.entries)
        if (!value.first.isAfter(limit)) key,
    ];
    for (final key in old) {
      await _end(key, FileOutcome.expired);
    }
  });

  /// Forgets what waits from [contactId]: the contact was removed, and
  /// its inbox with it.
  Future<void> forget(String contactId) => _serial(() async {
    _waiting.removeWhere((key, _) => key.$1 == contactId);
    _ended.removeWhere((key) => key.$1 == contactId);
  });

  /// Forgets the files that have a piece among [inboxIds]: those entries
  /// were taken off the inbox by someone else. A piece of such a file that
  /// is still in the inbox starts the file again when it is next read.
  Future<void> forgetEntries(Set<String> inboxIds) => _serial(() async {
    _waiting.removeWhere((_, file) => file.inboxIds.any(inboxIds.contains));
  });

  Future<void> _end(
    (String, String) key,
    FileOutcome outcome, {
    String? also,
    Uint8List? bytes,
  }) async {
    final file = _waiting.remove(key);
    // Read now: only a whole file has its pieces left to ask.
    final asks =
        outcome == FileOutcome.whole && (file?.pieces.asksReceipt ?? false);
    try {
      await onFile(
        ReceivedFile(
          contactId: key.$1,
          wholeId: key.$2,
          outcome: outcome,
          kind: file?.kind,
          sentAt: file?.sentAt,
          bytes: bytes,
          asksReceipt: asks,
        ),
      );
    } catch (_) {
      // A whole file that could not be handed over is not lost: its
      // pieces stay in the inbox, and it is not counted as ended, so the
      // next reading of the inbox builds it again. For a file that is
      // thrown away there is nothing to keep.
      if (outcome == FileOutcome.whole) return;
    }
    _ended.add(key);
    for (final id in [...?file?.inboxIds, ?also]) {
      await markShown(id);
    }
  }
}

final class _Waiting {
  _Waiting(this.kind, this.sentAt, this.first);

  final PieceKind kind;
  final DateTime sentAt;

  /// When the first of the pieces was read, by this phone's clock.
  DateTime first;
  final PieceSet pieces = PieceSet();
  final List<String> inboxIds = [];
}
