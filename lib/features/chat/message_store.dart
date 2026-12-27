import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pieces.dart';

/// What is wrong with a file from a contact (0017, "Mottagaren" 6 and 7).
enum ChatFileProblem {
  /// Pieces were still missing after 72 hours.
  incomplete,

  /// The pieces did not fit, or the file is not one the app shows.
  unreadable,
}

/// The file a message in the chat is (0017, 0018): a picture or a voice
/// message. Its bytes are read through `ChatFiles`, never kept here.
class ChatFile {
  const ChatFile(this.id, {this.problem, this.kind = PieceKind.image});

  /// What the file is. With a [problem]: what its pieces said it was, or
  /// a picture if they did not say.
  final PieceKind kind;

  /// The file's ID (`b`), chosen by the one who sent it.
  final String id;

  /// Null for a file that is kept. Otherwise there is no file, only this
  /// to say about it, once and until the app is closed.
  final ChatFileProblem? problem;
}

/// A message in a conversation, as text.
///
/// Olm cannot read back what this phone sent, so the text is kept in memory
/// while the app runs. On disk a message is in the outbox or the inbox of
/// the Olm state until it has been sent or shown (0005 (i)), and then in the
/// history for as long as the settings say (0010 (B)).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.outgoing,
    required this.sentAt,
    required this.text,
    this.savedId,
    this.pending = false,
    this.refused = false,
    this.shown = true,
    this.keptAt,
    this.file,
    this.read = false,
    this.asksReceipt = false,
    this.historyId,
    this.placedAt,
  });

  /// The [id] of the message that is the file [fileId]. Never the ID of a
  /// text message, and a sent and a received file with the same ID are two
  /// messages: the contact chooses the IDs of its files.
  static String fileMessageId(String fileId, {required bool outgoing}) =>
      '$filePrefix${outgoing ? 'out' : 'in'}:$fileId';

  /// What the ID of every file's message starts with, and no text's
  /// (`MessagingService`).
  static const String filePrefix = 'file:';

  /// The message ID inside the encryption (0004 §5). The same ID is kept
  /// only once. For a file, [fileMessageId].
  final String id;
  final bool outgoing;
  final DateTime sentAt;

  /// Null if Olm read the message but it was not a message from SHA, and
  /// for a file.
  final String? text;

  /// Set if the message is a file (0017). Outgoing: [pending] until its
  /// last piece is taken by the server. Incoming: not [shown] until the
  /// chat has shown it.
  final ChatFile? file;

  /// Its ID in the outbox (outgoing) or the inbox (incoming) while it is
  /// still saved there.
  final String? savedId;

  /// Outgoing: still in the outbox, not yet taken by the server.
  final bool pending;

  /// Outgoing and [pending]: the server answered that it does not take it
  /// (`RelayRefused`). In memory only: tried again when the app starts.
  final bool refused;

  /// Incoming: false until the chat has shown it.
  final bool shown;

  /// When the message was kept in the history, on this phone's clock: when
  /// it was shown (incoming) or taken by the server (outgoing), or the
  /// history entry's own time. Null while it still waits in the inbox or
  /// the outbox. The history is pruned by this time, on disk and here
  /// (0010 (B); review of #62).
  final DateTime? keptAt;

  /// Outgoing: the contact has said that it has shown the message (0031).
  /// Never true while [pending].
  final bool read;

  /// Incoming: the contact asked to be told when the message is shown
  /// (0031). Only then is a receipt sent for it.
  final bool asksReceipt;

  /// Outgoing text: the ID it has in the history on disk
  /// (`OlmHistoryItem.id`), where [read] is saved. Null for a file and
  /// while the message waits in the outbox.
  final String? historyId;

  /// Where the message is in the chat, if that is not [sentAt]: a contact's
  /// message is never placed later than when this phone had it, however fast
  /// the contact's clock is (granskningen 2026-12-27).
  final DateTime? placedAt;

  DateTime get _place => placedAt ?? sentAt;

  ChatMessage copyWith({
    bool? pending,
    bool? refused,
    bool? shown,
    bool clearSavedId = false,
    DateTime? keptAt,
    bool? read,
    String? historyId,
  }) => ChatMessage(
    id: id,
    outgoing: outgoing,
    sentAt: sentAt,
    text: text,
    savedId: clearSavedId ? null : savedId,
    pending: pending ?? this.pending,
    // Taken by the server after all: no longer refused.
    refused: (pending ?? this.pending) && (refused ?? this.refused),
    shown: shown ?? this.shown,
    keptAt: keptAt ?? this.keptAt,
    file: file,
    read: read ?? this.read,
    asksReceipt: asksReceipt,
    historyId: historyId ?? this.historyId,
    placedAt: placedAt,
  );
}

/// The messages in memory, per contact ID, in time order
/// ([ChatMessage.placedAt]).
class MessageStore extends Notifier<Map<String, List<ChatMessage>>> {
  @override
  Map<String, List<ChatMessage>> build() => const {};

  List<ChatMessage> forContact(String contactId) =>
      state[contactId] ?? const [];

  /// Adds [message] unless one with the same ID is there. Returns whether
  /// it was added.
  bool add(String contactId, ChatMessage message) {
    final list = forContact(contactId);
    if (list.any((m) => m.id == message.id)) return false;
    // After all that came before it, or at the same time.
    var at = list.length;
    while (at > 0 && list[at - 1]._place.isAfter(message._place)) {
      at--;
    }
    state = {
      ...state,
      contactId: [...list.take(at), message, ...list.skip(at)],
    };
    return true;
  }

  /// [add] for many messages at once, as when the app starts: the chat is
  /// put in order once, not once for each message.
  void addAll(String contactId, Iterable<ChatMessage> messages) {
    final list = forContact(contactId);
    final known = {for (final m in list) m.id};
    final all = [
      ...list,
      for (final m in messages)
        if (known.add(m.id)) m,
    ];
    if (all.length == list.length) return;
    // Dart's sort may swap two that came at the same time: their order
    // here decides then.
    final order = [for (var i = 0; i < all.length; i++) i]
      ..sort((a, b) {
        final byTime = all[a]._place.compareTo(all[b]._place);
        return byTime != 0 ? byTime : a - b;
      });
    state = {
      ...state,
      contactId: [for (final i in order) all[i]],
    };
  }

  /// Removes the messages kept in the history before [cutoff]: shown
  /// (incoming) or taken by the server (outgoing) before then, so no longer
  /// in the inbox or the outbox. The history on disk is pruned by the same
  /// time, when the message was kept, not when it was written (0010 (B)):
  /// what the settings say is removed must leave the chat too, not only the
  /// disk (helhetsgranskningen 2026-11, d-A1), and the chat and the disk
  /// must agree (review of #62). A message that still waits in the inbox or
  /// the outbox stays.
  void removeFinishedBefore(DateTime cutoff) {
    bool keeps(ChatMessage m) {
      final kept = m.keptAt;
      return m.savedId != null ||
          m.pending ||
          kept == null ||
          !kept.isBefore(cutoff);
    }

    final next = <String, List<ChatMessage>>{};
    var changed = false;
    for (final MapEntry(key: contactId, value: list) in state.entries) {
      final kept = [
        for (final m in list)
          if (keeps(m)) m,
      ];
      if (kept.length != list.length) changed = true;
      next[contactId] = kept;
    }
    if (changed) state = next;
  }

  /// Removes every message for which [remove] is true, in all chats.
  void removeWhere(bool Function(ChatMessage) remove) =>
      removeWhereIn((_, m) => remove(m));

  /// As [removeWhere], with the contact ID of the chat the message is in.
  void removeWhereIn(bool Function(String contactId, ChatMessage) remove) {
    state = {
      for (final MapEntry(key: contactId, value: list) in state.entries)
        contactId: [
          for (final m in list)
            if (!remove(contactId, m)) m,
        ],
    };
  }

  /// Removes the whole chat with [contactId] (F17, a removed contact).
  void removeChat(String contactId) {
    if (!state.containsKey(contactId)) return;
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (key != contactId) key: value,
    };
  }

  /// Changes the message with [id], if there is one.
  void update(
    String contactId,
    String id,
    ChatMessage Function(ChatMessage) change,
  ) {
    final list = forContact(contactId);
    if (!list.any((m) => m.id == id)) return;
    state = {
      ...state,
      contactId: [for (final m in list) m.id == id ? change(m) : m],
    };
  }
}

final messageStoreProvider =
    NotifierProvider<MessageStore, Map<String, List<ChatMessage>>>(
      MessageStore.new,
    );
