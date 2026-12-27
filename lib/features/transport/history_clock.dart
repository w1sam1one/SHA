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
/// clock is then taken as it is, also one that was not trusted before: a
/// phone that is turned off every night would otherwise never get through
/// [settles], and its history would never be removed (review of #177).
class HistoryClock {
  const HistoryClock({
    required this.at,
    required this.boot,
    required this.elapsed,
    this.jumped,
  });

  /// [note] as [HistoryClock.note] wrote it; null for anything else.
  static HistoryClock? parse(String? note) {
    final parts = note?.split(':').map(int.tryParse).toList();
    if (parts == null || parts.length < 3 || parts.length > 4) return null;
    if (parts.contains(null)) return null;
    return HistoryClock(
      at: DateTime.fromMillisecondsSinceEpoch(parts[0]!, isUtc: true),
      boot: parts[1]!,
      elapsed: Duration(milliseconds: parts[2]!),
      jumped: parts.length == 4 ? Duration(milliseconds: parts[3]!) : null,
    );
  }

  static const Duration tolerance = Duration(hours: 1);
  static const Duration settles = Duration(hours: 24);

  /// How old the saved comparison may get before it is made anew, so that
  /// it is not saved in every round.
  static const Duration renew = Duration(hours: 12);

  /// A time that is trusted, which of the phone's starts it was read in
  /// ([PhoneUptime.boot]), and the time since that start.
  final DateTime at;
  final int boot;
  final Duration elapsed;

  /// The phone's time since it started when the clock was first seen to
  /// have jumped, while it is not trusted.
  final Duration? jumped;

  String get note => [
    at.millisecondsSinceEpoch,
    boot,
    elapsed.inMilliseconds,
    ?jumped?.inMilliseconds,
  ].join(':');

  /// The time to remove by, now that the clock says [now] and the phone
  /// has been on for [phone], and what to compare with next time. The same
  /// [before] comes back when nothing needs to be saved.
  static ({DateTime time, HistoryClock next}) read(
    HistoryClock? before,
    DateTime now,
    PhoneUptime phone,
  ) {
    final (:boot, :elapsed) = phone;
    final trusted = HistoryClock(at: now, boot: boot, elapsed: elapsed);
    // The first time, or the phone has been restarted.
    if (before == null || boot != before.boot || elapsed < before.elapsed) {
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
            boot: before.boot,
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

/// How many times the phone has been started, and the time since the last.
typedef PhoneUptime = ({int boot, Duration elapsed});

/// [PhoneUptime], or null if the phone does not say.
final phoneUptimeProvider = Provider<Future<PhoneUptime?> Function()>(
  (ref) => () async {
    try {
      final phone = ref.read(appLockPlatformProvider);
      return (boot: await phone.boots(), elapsed: await phone.elapsed());
    } on Object {
      return null;
    }
  },
);
