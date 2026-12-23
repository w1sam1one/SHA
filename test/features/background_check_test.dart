// F37 (0030): one check in the background, "kolla, inte hämta". The relay
// is a fake; nothing here needs the native library.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/background/background_check.dart';
import 'package:sha/features/background/background_state.dart';
import 'package:sha/features/transport/relay_client.dart';

String boxId(int n) => n.toRadixString(16).padLeft(32, '0');
String hexOf(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

final class Relay implements RelayClient {
  /// Mailboxes the server never answers about.
  final Set<String> silent = {};

  final Map<String, int> packets = {};
  final List<(String, RelayCursor?)> asked = [];
  final Map<String, RelayException> fail = {};
  String instance = '00000000000000aa';

  @override
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) async {
    final id = hexOf(mailboxId);
    asked.add((id, after));
    if (silent.contains(id)) return Completer<RelayFetch>().future;
    final e = fail[id];
    if (e != null) throw e;
    final all = packets[id] ?? 0;
    final from = after == null || after.instance != instance
        ? 0
        : int.parse(after.cursor, radix: 16).clamp(0, all);
    return RelayFetch([
      for (var i = from; i < all; i++) Uint8List.fromList([i]),
    ], RelayCursor.tryParse(instance, all.toRadixString(16).padLeft(16, '0')));
  }

  @override
  Future<void> drop(Uint8List mailboxId, Uint8List packet) =>
      throw StateError('the check never leaves anything');

  @override
  Future<List<Uint8List>> fetch(Uint8List mailboxId) =>
      throw StateError('the check asks with its marker');

  @override
  Future<RelayFetchMany> fetchMany(
    List<RelayAsk> asks, {
    String? instance,
    Duration wait = Duration.zero,
    Future<void>? abort,
  }) => throw StateError('never the fast mode in the background (0030)');
}

void main() {
  final day = DateTime.utc(2026, 12, 23);
  final now = day.add(const Duration(hours: 9));
  final server = Uri.parse('https://server.test');

  BackgroundBox box(int n, {int from = 0, RelayCursor? cursor}) =>
      BackgroundBox(
        id: boxId(n),
        from: day.add(Duration(days: from)),
        until: day.add(Duration(days: from + 3)),
        cursor: cursor,
      );

  late Relay relay;
  late List<(Uri, int?)> made;
  var clock = now;

  Future<BackgroundResult> check(BackgroundState state) => runBackgroundCheck(
    state,
    now: () => clock,
    client: (server, torPort) {
      made.add((server, torPort));
      return relay;
    },
    random: Random(3),
    sleep: (d) async => clock = clock.add(d),
    answer: const Duration(milliseconds: 50),
  );

  setUp(() {
    relay = Relay();
    made = [];
    clock = now;
  });

  BackgroundState stateOf(List<BackgroundBox> boxes, {int? torPort}) =>
      BackgroundState(server: server, torPort: torPort, boxes: boxes);

  test('nothing new: every open mailbox is asked once, nothing is shown, '
      'and the markers stay', () async {
    final r = await check(stateOf([box(1), box(2), box(3, from: -2)]));
    expect(r.outcome, BackgroundOutcome.nothing);
    expect(
      {for (final (id, _) in relay.asked) id},
      {boxId(1), boxId(2), boxId(3)},
    );
    expect(relay.asked, hasLength(3));
    expect([for (final b in r.state.boxes) b.cursor], [null, null, null]);
    expect(made.single, (server, null));
  });

  test('a packet gives "something new" once: the marker is kept, and the '
      'next check asks from it', () async {
    relay.packets[boxId(2)] = 1;
    final first = await check(stateOf([box(1), box(2)]));
    expect(first.outcome, BackgroundOutcome.somethingNew);
    final kept = first.state.boxes.firstWhere((b) => b.id == boxId(2)).cursor;
    expect(kept?.cursor, '0000000000000001');

    relay.asked.clear();
    final second = await check(first.state);
    expect(second.outcome, BackgroundOutcome.nothing);
    expect(
      relay.asked.firstWhere((a) => a.$1 == boxId(2)).$2,
      kept,
      reason: 'asked from the background\'s own marker',
    );

    relay.packets[boxId(2)] = 2;
    expect((await check(second.state)).outcome, BackgroundOutcome.somethingNew);
  });

  test('a mailbox for a coming day is kept but not asked about, and one '
      'whose days have passed is dropped', () async {
    final r = await check(stateOf([box(1, from: 1), box(2, from: -3), box(3)]));
    expect([for (final (id, _) in relay.asked) id], [boxId(3)]);
    expect({for (final b in r.state.boxes) b.id}, {boxId(1), boxId(3)});
  });

  test('every mailbox has run out: the app is asked to be opened, once, '
      'and the server is not asked', () async {
    final r = await check(stateOf([box(1, from: -3), box(2, from: -5)]));
    expect(r.outcome, BackgroundOutcome.ranOut);
    expect(r.state.boxes, isEmpty);
    expect(made, isEmpty);
    expect(relay.asked, isEmpty);
    // The next check says nothing more, also through the saved text.
    final again = await check(BackgroundState.decode(r.state.encode())!);
    expect(again.outcome, BackgroundOutcome.nothing);
  });

  test('no mailbox for today: "ran out" on the first such day, once, while '
      'the older mailboxes are still asked about', () async {
    // Saved four days ago: the last day covered was yesterday.
    final old = stateOf([box(1, from: -1), box(2, from: -2), box(3, from: -3)]);
    final first = await check(old);
    expect(first.outcome, BackgroundOutcome.ranOut);
    expect({for (final (id, _) in relay.asked) id}, {boxId(1), boxId(2)});
    expect(first.state.warned, isTrue);
    final second = await check(first.state);
    expect(second.outcome, BackgroundOutcome.nothing);

    // Something new in an older mailbox is told first; the reminder comes
    // at the next check.
    relay.packets[boxId(1)] = 1;
    final found = await check(old);
    expect(found.outcome, BackgroundOutcome.somethingNew);
    expect(found.state.warned, isFalse);
    expect((await check(found.state)).outcome, BackgroundOutcome.ranOut);
  });

  test('today covered is never "ran out", and a state without mailboxes '
      '(no contacts) says nothing', () async {
    expect(
      (await check(stateOf([box(1), box(2, from: -1)]))).outcome,
      BackgroundOutcome.nothing,
    );
    made.clear();
    final none = await check(stateOf([]));
    expect(none.outcome, BackgroundOutcome.nothing);
    expect(made, isEmpty);
    relay.asked.clear();
    // Only coming days cannot happen from the app, but is no reminder loop.
    final ahead = await check(stateOf([box(1, from: 1)]));
    expect(ahead.outcome, BackgroundOutcome.ranOut);
    expect((await check(ahead.state)).outcome, BackgroundOutcome.nothing);
    expect(relay.asked, isEmpty);
  });

  test('with Tor the client gets Orbot\'s port, and when Orbot does not '
      'answer the check stops: nothing more is asked', () async {
    for (var i = 1; i <= 5; i++) {
      relay.fail[boxId(i)] = const RelayNoProxy();
    }
    final r = await check(
      stateOf([for (var i = 1; i <= 5; i++) box(i)], torPort: 8118),
    );
    expect(made.single, (server, 8118));
    expect(relay.asked, hasLength(1));
    expect(r.outcome, BackgroundOutcome.nothing);
  });

  test(
    '429 stops the check; another failure only skips that mailbox',
    () async {
      relay.fail[boxId(1)] = const RelayUnavailable();
      relay.packets[boxId(2)] = 1;
      final r = await check(stateOf([box(1), box(2)]));
      expect(relay.asked, hasLength(2));
      expect(r.outcome, BackgroundOutcome.somethingNew);

      relay
        ..asked.clear()
        ..fail.clear();
      for (var i = 1; i <= 4; i++) {
        relay.fail[boxId(i)] = const RelayBusy(Duration(seconds: 60));
      }
      await check(stateOf([for (var i = 1; i <= 4; i++) box(i)]));
      expect(relay.asked, hasLength(1));
    },
  );

  test('the requests are spread over time, and never more than 100 a '
      'minute', () async {
    final boxes = [for (var i = 1; i <= 250; i++) box(i)];
    final times = <DateTime>[];
    await runBackgroundCheck(
      stateOf(boxes),
      now: () => clock,
      client: (_, _) => relay,
      random: Random(5),
      sleep: (d) async {
        clock = clock.add(d);
        times.add(clock);
      },
    );
    expect(relay.asked, hasLength(250));
    expect(clock.difference(now), greaterThan(const Duration(minutes: 2)));
    expect(clock.difference(now), lessThan(const Duration(minutes: 3)));
  });

  test('a check that takes too long stops asking; the rest waits for the '
      'next one', () async {
    final boxes = [for (var i = 1; i <= 1000; i++) box(i)];
    await check(stateOf(boxes));
    expect(relay.asked.length, lessThan(1000));
    expect(relay.asked.length, greaterThan(600));
    expect(clock.difference(now), lessThan(const Duration(minutes: 8)));
  });

  group('the saved state', () {
    test('comes back as it was written', () {
      final cursor = RelayCursor.tryParse(
        '00000000000000aa',
        '0000000000000007',
      );
      final s = stateOf([box(1, cursor: cursor), box(2, from: 2)], torPort: 9);
      final back = BackgroundState.decode(s.encode())!;
      expect(back.server, server);
      expect(back.torPort, 9);
      expect(back.boxes, hasLength(2));
      expect(back.boxes.first.id, boxId(1));
      expect(back.boxes.first.cursor, cursor);
      expect(back.boxes.first.from, day);
      expect(back.boxes.first.until, day.add(const Duration(days: 3)));
      expect(back.boxes.last.cursor, isNull);
    });

    test('holds only the server, the port, mailbox IDs, days and markers', () {
      final text = stateOf([box(1)], torPort: 8118).encode();
      expect(
        text,
        '{"v":1,"server":"https://server.test","torPort":8118,"boxes":'
        '[{"id":"${boxId(1)}","from":${day.millisecondsSinceEpoch ~/ 1000},'
        '"until":${day.add(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000}}]}',
      );
    });

    test('anything else is no state: nothing is asked', () {
      expect(BackgroundState.decode(null), isNull);
      expect(BackgroundState.decode(''), isNull);
      expect(BackgroundState.decode('{'), isNull);
      expect(BackgroundState.decode('{"v":2}'), isNull);
      // Never plain http to another machine, and never a port out of range.
      expect(
        BackgroundState.decode(
          '{"v":1,"server":"http://server.test","boxes":[]}',
        ),
        isNull,
      );
      expect(
        BackgroundState.decode(
          '{"v":1,"server":"https://server.test","torPort":0,"boxes":[]}',
        ),
        isNull,
      );
      final bad = BackgroundState.decode(
        '{"v":1,"server":"https://server.test","boxes":[{"id":"xyz",'
        '"from":1,"until":2},{"id":"${boxId(1)}","from":5,"until":5}]}',
      );
      expect(bad!.boxes, isEmpty);
    });
  });

  test('a server that never answers about one mailbox does not hold the '
      'check: the others are still asked, and what they have gives the '
      'notice', () async {
    final state = stateOf([box(1), box(2), box(3)]);
    relay.silent.add(state.boxes[0].id);
    relay.packets[state.boxes[2].id] = 1;
    final r = await check(state);
    expect(relay.asked, hasLength(3));
    expect(r.outcome, BackgroundOutcome.somethingNew);
    expect(r.state.boxes[0].cursor, isNull);
  });
}
