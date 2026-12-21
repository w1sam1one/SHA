// F35 (0024): the app's registration against the real relay (relay/), and
// the empty signal the relay then sends to a stand-in for ntfy on this
// computer. Needs the relay binary (tool/build_relay.sh, or SHA_RELAY_BIN).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';

import 'relay_chain_test.dart' show RelayProcess;

const base = 'https://push.test/';
const topic = 'upAbCdEf012345';
const endpoint = '$base$topic?up=1';

Uint8List box(int n) => Uint8List.fromList(List.generate(16, (i) => n + i));

String hex(List<int> b) =>
    [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();

void main() {
  late HttpServer ntfy;
  late StreamController<(String, String, int, String?)> signals;

  setUp(() async {
    signals = StreamController();
    ntfy = await HttpServer.bind('127.0.0.1', 0);
    ntfy.listen((req) async {
      final body = await req.fold<int>(0, (n, chunk) => n + chunk.length);
      signals.add((
        req.method,
        req.uri.toString(),
        body,
        req.headers.value('cache'),
      ));
      await req.response.close();
    });
    addTearDown(() => ntfy.close(force: true));
  });

  Future<HttpRelayClient> relay() async {
    final r = await RelayProcess.start([
      '-push-base',
      base,
      '-push-local',
      'http://127.0.0.1:${ntfy.port}',
    ]);
    return HttpRelayClient(r.uri, timeout: const Duration(seconds: 5));
  }

  test('a packet to a registered mailbox gives one empty signal to the '
      'push address\'s topic, and nothing after unregistering', () async {
    final client = await relay();
    final got = signals.stream.asBroadcastStream();
    expect(
      await client.registerPush(endpoint, [
        (mailbox: box(1), days: 0),
        (mailbox: box(2), days: 3),
      ]),
      0,
    );
    await client.drop(box(2), Uint8List(300));
    final (method, path, length, cache) = await got.first.timeout(
      const Duration(seconds: 5),
    );
    expect((method, path, length, cache), ('POST', '/$topic', 0, 'no'));
    // Not one of the mailboxes: nothing.
    await client.unregisterPush(endpoint);
    final more = <Object>[];
    final sub = got.listen(more.add);
    await client.drop(box(1), Uint8List(300));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await sub.cancel();
    expect(more, isEmpty);
  });

  test('another server\'s address is refused, and a relay without push '
      'says so', () async {
    final client = await relay();
    await expectLater(
      client.registerPush('https://ntfy.sh/$topic', [
        (mailbox: box(1), days: 0),
      ]),
      throwsA(isA<RelayPushWrongServer>()),
    );
    final plain = await RelayProcess.start();
    await expectLater(
      HttpRelayClient(plain.uri)
          .registerPush(endpoint, [(mailbox: box(1), days: 0)]),
      throwsA(isA<RelayPushOff>()),
    );
  });

  test('a mailbox takes at most 4 phones; a fifth is refused, not swapped '
      'in', () async {
    final client = await relay();
    for (var i = 0; i < 4; i++) {
      expect(
        await client.registerPush('$base${topic}x$i', [
          (mailbox: box(1), days: 1),
        ]),
        0,
      );
    }
    expect(
      await client.registerPush(endpoint, [
        (mailbox: box(1), days: 1),
        (mailbox: box(9), days: 1),
      ]),
      1,
    );
  });

  test('the app refuses what the relay would refuse, before sending', () {
    final client = HttpRelayClient(Uri.parse('https://relay.test'));
    expect(() => client.registerPush(endpoint, const []), throwsArgumentError);
    expect(
      () => client.registerPush(endpoint, [(mailbox: box(1), days: 4)]),
      throwsArgumentError,
    );
    expect(
      () => client.registerPush(endpoint, [(mailbox: Uint8List(15), days: 0)]),
      throwsArgumentError,
    );
    expect(
      () => client.unregisterPush('https://push.test/${'u' * 1000}'),
      throwsArgumentError,
    );
  });
}
