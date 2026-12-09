import 'dart:math';

/// One round of requests: each at its own time (0004 §9 (b)).
final class FetchRound<T> {
  const FetchRound(this.length, this.requests);

  /// When the next round starts.
  final Duration length;

  /// In time order.
  final List<({T item, Duration at})> requests;
}

/// The most calls a minute the app makes: under the server's 120 per IP
/// address (`relay/limits.go`), with room for sending.
const int fetchesPerMinute = 100;

/// Plans a round: every item (a mailbox) is fetched once, at a random time,
/// in a random order (0004 §9 (b)).
///
/// The round is split into one slot per item, and each item gets a random
/// time inside its slot. So no minute has more than [perMinute] + 1
/// requests, and many contacts stay under the server's limit of 120 per
/// minute (relay/limits.go): the round is made longer instead.
FetchRound<T> planRound<T>(
  List<T> items,
  Duration interval,
  Random random, {
  int perMinute = fetchesPerMinute,
}) {
  final shuffled = [...items]..shuffle(random);
  final needed = Duration(
    microseconds: (shuffled.length * Duration.microsecondsPerMinute / perMinute)
        .ceil(),
  );
  final length = needed > interval ? needed : interval;
  if (shuffled.isEmpty) return FetchRound(length, const []);
  final slot = length.inMicroseconds ~/ shuffled.length;
  return FetchRound(length, [
    for (final (i, item) in shuffled.indexed)
      (
        item: item,
        at: Duration(microseconds: i * slot) + _within(slot, random),
      ),
  ]);
}

/// A random time in the first [slot] microseconds, to the millisecond.
///
/// `Random.nextInt` takes at most 2^32, about 71 minutes in microseconds,
/// and a custom interval may be a day: with few contacts the planning threw
/// and the app stopped fetching while open (kodgranskningen 2026-12-07,
/// fynd 2). A day is under 2^27 milliseconds. A slot under a millisecond
/// gives 0, as a slot of 0 did before.
Duration _within(int slot, Random random) {
  final ms = slot ~/ Duration.microsecondsPerMillisecond;
  return Duration(milliseconds: ms < 1 ? 0 : random.nextInt(min(ms, 1 << 32)));
}
