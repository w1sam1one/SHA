import 'message_store.dart';

/// How long the server keeps a packet that nobody fetches (relay/README.md,
/// and 0004 §3).
const Duration serverKeeps = Duration(hours: 48);

/// The IDs of the sent messages in [messages] that may never have come
/// (granskningen 2026-12-27; the owner's yes the same day): the server took
/// them more than 48 hours ago and has deleted them, and nothing says that
/// the contact fetched them in time.
///
/// "May", since the app does not know. The server cannot say whether a
/// packet was fetched, and the phones do not tell each other that a message
/// has come, only that it was read, and only if both have chosen that
/// (0031). What says that it came:
///
/// - the contact has read it ([ChatMessage.read]), or
/// - the contact wrote something within the 48 hours, by the contact's
///   clock: the app was open then, and it fetches when it is.
Set<String> maybeLost(List<ChatMessage> messages, DateTime now) {
  final heard = [
    for (final m in messages)
      if (!m.outgoing && (m.text != null || m.file != null)) m.sentAt,
  ]..sort();
  return {
    for (final m in messages)
      if (_gone(m, now) && !_heardWithin(heard, m.keptAt!)) m.id,
  };
}

bool _gone(ChatMessage m, DateTime now) {
  final taken = m.keptAt;
  return m.outgoing &&
      !m.pending &&
      !m.read &&
      taken != null &&
      now.difference(taken) >= serverKeeps;
}

/// Whether any of the times in [sorted] is within [serverKeeps] after
/// [taken].
bool _heardWithin(List<DateTime> sorted, DateTime taken) {
  var (low, high) = (0, sorted.length);
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (sorted[middle].isBefore(taken)) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low < sorted.length && sorted[low].difference(taken) <= serverKeeps;
}
