import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../lock/app_lock.dart';

/// The time old history is removed by. It follows the phone's clock, but
/// not a jump forward: a clock that is set wrong for a while would remove
/// messages for good, and they do not come back when it is right again
/// (granskningen 2026-12-27).
///
/// The clock is compared with the time since the phone started, which
/// nobody can set ([AppLockPlatform.elapsed]). When the clock has gone more
/// than [tolerance] further than that, the time goes on from before the
/// jump. After [settles] with the new time it counts as right: a clock that
/// was wrong before may have been put right.
///
/// Not noticed: a clock that was changed while the phone was off or before
/// it was restarted, since the time from the start begins again then. The
/// clock is then taken as it is.
class HistoryClock {
  const HistoryClock({required this.at, required this.elapsed, this.jumped});

  /// [note] as [HistoryClock.note] wrote it; null for anything else.
  static HistoryClock? parse(String? note) {
    final parts = note?.split(':').map(int.tryParse).toList();
    if (parts == null || parts.length < 2 || parts.length > 3) return null;
    if (parts.contains(null)) return null;
    return HistoryClock(
      at: DateTime.fromMillisecondsSinceEpoch(parts[0]!, isUtc: true),
      elapsed: Duration(milliseconds: parts[1]!),
      jumped: parts.length == 3 ? Duration(milliseconds: parts[2]!) : null,
    );
  }

  static const Duration tolerance = Duration(hours: 1);
  static const Duration settles = Duration(hours: 24);

  /// How old the saved comparison may get before it is made anew, so that
  /// it is not saved in every round.
  static const Duration renew = Duration(hours: 12);

  /// A time that is trusted, and the phone's time since it started then.
  final DateTime at;
  final Duration elapsed;

  /// The phone's time since it started when the clock was first seen to
  /// have jumped, while it is not trusted.
  final Duration? jumped;

  String get note => [
    at.millisecondsSinceEpoch,
    elapsed.inMilliseconds,
    ?jumped?.inMilliseconds,
  ].join(':');

  /// The time to remove by, now that the clock says [now] and the phone
  /// started [elapsed] ago, and what to compare with next time. The same
  /// [before] comes back when nothing needs to be saved.
  static ({DateTime time, HistoryClock next}) read(
    HistoryClock? before,
    DateTime now,
    Duration elapsed,
  ) {
    final trusted = HistoryClock(at: now, elapsed: elapsed);
    // The first time, or the phone has been restarted.
    if (before == null || elapsed < before.elapsed) {
      return (time: now, next: trusted);
    }
    final passed = elapsed - before.elapsed;
    final expected = before.at.add(passed);
    final off = now.difference(expected);
    if (off > tolerance) {
      final since = before.jumped;
      if (since == null) {
        return (
          time: expected,
          next: HistoryClock(
            at: before.at,
            elapsed: before.elapsed,
            jumped: elapsed,
          ),
        );
      }
      if (elapsed - since < settles) return (time: expected, next: before);
      return (time: now, next: trusted);
    }
    final keep = before.jumped == null && passed < renew && off > -tolerance;
    return (time: now, next: keep ? before : trusted);
  }
}

/// The phone's time since it started, or null if it does not say.
final phoneElapsedProvider = Provider<Future<Duration?> Function()>(
  (ref) => () async {
    try {
      return await ref.read(appLockPlatformProvider).elapsed();
    } on Object {
      return null;
    }
  },
);
