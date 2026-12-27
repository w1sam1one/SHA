import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../transport/relay_client.dart';
import 'background_state.dart';

/// What one check in the background found (F37, 0030).
enum BackgroundOutcome {
  /// Nothing new, or the server could not be asked.
  nothing,

  /// A packet has come to one of the mailboxes: the notice "Nytt
  /// meddelande" is shown.
  somethingNew,

  /// No mailbox is saved for today: the app has not been opened for too
  /// many days, and what comes now goes to mailboxes the check does not
  /// know. The notice "Öppna SHA för att fortsätta få notiser", once.
  ranOut,
}

/// The answer to [runBackgroundCheck]: what to show, and the state to save.
typedef BackgroundResult = ({BackgroundOutcome outcome, BackgroundState state});

/// How the check reaches the server. Swapped in tests.
typedef BackgroundClientFactory = RelayNewsClient Function(
  Uri server,
  int? torPort,
);

/// A name for Tor of its own for each request (0019 (I2)).
String _isolationName() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// The same client as the app's own fetching: its own connection for every
/// request, and with [torPort] through Orbot or not at all (0019 (T2)).
RelayNewsClient backgroundHttpClient(Uri server, int? torPort) =>
    HttpRelayClient(
      server,
      tor: torPort == null
          ? null
          : TorProxy(port: torPort, isolation: _isolationName),
    );

/// The longest one check spreads its requests over when there are few
/// mailboxes.
const Duration backgroundSpread = Duration(seconds: 30);

/// The most requests a minute, as the app's own fetching
/// (`fetchesPerMinute`): under the server's 120 per address.
const int backgroundPerMinute = 100;

/// A check stops asking after this long; Android gives a job about ten
/// minutes. The mailboxes that were not reached are asked about next time,
/// and the order is random each time.
const Duration backgroundDeadline = Duration(minutes: 7);

/// How long one answer may take. Android gives a job about ten minutes,
/// and a server that never answers must not use them up.
const Duration backgroundAnswer = Duration(seconds: 45);

/// One check in the background (F37, 0030, "kolla, inte hämta").
///
/// - Every mailbox that is open now is asked about once, with the
///   background's own marker, one request at a time with its own
///   connection, in a random order and at random times.
/// - A packet in the answer means "something new". The connection is closed
///   as soon as it begins to come: nothing is decrypted, nothing is saved,
///   and the vault is not touched. The marker is kept so the same packet gives no second notice.
/// - With Tor chosen and no answer from Orbot ([RelayNoProxy]) the check
///   stops: nothing goes another way.
/// - `429` stops the check too. Other failures skip that mailbox.
/// - Mailboxes whose days have passed are dropped from the state.
/// - When no mailbox is saved for today, the answer is "ran out", once
///   for a state, unless something new was found in an older mailbox.
///   A state that never had a mailbox (no contacts) says nothing.
///
/// OGRANSKAT (0030).
Future<BackgroundResult> runBackgroundCheck(
  BackgroundState state, {
  required DateTime Function() now,
  BackgroundClientFactory client = backgroundHttpClient,
  Random? random,
  Future<void> Function(Duration)? sleep,
  Duration answer = backgroundAnswer,
}) async {
  final rng = random ?? Random.secure();
  final wait = sleep ?? (d) => Future<void>.delayed(d);
  final started = now();
  // What has run out goes; what is for a coming day stays untouched.
  final kept = [
    for (final b in state.boxes)
      if (started.isBefore(b.until)) b,
  ];
  final open = [
    for (final b in kept)
      if (b.isOpenAt(started)) b,
  ]..shuffle(rng);
  final ranOut =
      state.boxes.isNotEmpty && !state.warned && !state.coversDayOf(started);
  if (open.isEmpty) {
    return (
      outcome: ranOut ? BackgroundOutcome.ranOut : BackgroundOutcome.nothing,
      state: state.withBoxes(kept, warned: ranOut ? true : null),
    );
  }
  final relay = client(state.server, state.torPort);
  // Room for [backgroundPerMinute] a minute, and never tighter than the
  // spread for a few mailboxes.
  final needed = Duration(
    microseconds:
        (open.length * Duration.microsecondsPerMinute / backgroundPerMinute)
            .ceil(),
  );
  final length = needed > backgroundSpread ? needed : backgroundSpread;
  final slot = length.inMicroseconds ~/ open.length;
  final cursors = <String, RelayCursor>{};
  var found = false;
  for (final (i, box) in open.indexed) {
    final at = Duration(
      microseconds: i * slot + (slot < 1 ? 0 : rng.nextInt(min(slot, 1 << 31))),
    );
    final passed = now().difference(started);
    if (at > passed) await wait(at - passed);
    if (now().difference(started) > backgroundDeadline) break;
    // Closes the connection when the time is up: it stayed open, and went
    // on loading beside the next one (granskningen 2026-12-27).
    final giveUp = Completer<void>();
    try {
      final got = await relay
          .hasNew(_unhex(box.id), box.cursor, abort: giveUp.future)
          .timeout(answer);
      if (got.found) {
        found = true;
        cursors[box.id] = got.cursor;
      }
    } on RelayNoProxy {
      break;
    } on RelayBusy {
      break;
    } on RelayException {
      continue;
    } on TimeoutException {
      continue;
    } finally {
      giveUp.complete();
    }
  }
  final outcome = found
      ? BackgroundOutcome.somethingNew
      : ranOut
      ? BackgroundOutcome.ranOut
      : BackgroundOutcome.nothing;
  return (
    outcome: outcome,
    state: state.withBoxes([
      for (final b in kept) b.withCursor(cursors[b.id] ?? b.cursor),
    ], warned: outcome == BackgroundOutcome.ranOut ? true : null),
  );
}

Uint8List _unhex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);
