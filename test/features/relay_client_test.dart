// P6: the relay client against a small server on this computer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';

final Uint8List mailbox = Uint8List.fromList(List.generate(16, (i) => i * 17));
const String mailboxHex = '00112233445566778899aabbccddeeff';

/// A fake server: [handle] answers each request; [requests] records them.
final class FakeServer {
  FakeServer._(this._server);

  final HttpServer _server;
  final requests =
      <
        ({
          String method,
          String path,
          Uint8List body,
          HttpHeaders headers,
          int port,
          bool persistent,
        })
      >[];
  Future<void> Function(HttpRequest, Uint8List body)? handle;

  /// Each request's query string, in order.
  final queries = <String>[];

  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}');

  static Future<FakeServer> start() async {
    final s = FakeServer._(await HttpServer.bind('127.0.0.1', 0));
    s._server.listen((req) async {
      final body = BytesBuilder();
      await req.forEach(body.add);
      final bytes = body.takeBytes();
      s.queries.add(req.uri.query);
      s.requests.add((
        method: req.method,
        path: req.uri.path,
        body: bytes,
        headers: req.headers,
        port: req.connectionInfo!.remotePort,
        persistent: req.persistentConnection,
      ));
      final h = s.handle;
      if (h != null) {
        await h(req, bytes);
      } else {
        req.response.statusCode = HttpStatus.noContent;
      }
      await req.response.close();
    });
    return s;
  }

  Future<void> close() => _server.close(force: true);
}

Uint8List frames(List<List<int>> packets) {
  final out = BytesBuilder();
  for (final p in packets) {
    out
      ..add([
        (p.length >> 24) & 0xff,
        (p.length >> 16) & 0xff,
        (p.length >> 8) & 0xff,
        p.length & 0xff,
      ])
      ..add(p);
  }
  return out.takeBytes();
}

void main() {
  late FakeServer server;
  late HttpRelayClient client;

  setUp(() async {
    server = await FakeServer.start();
    client = HttpRelayClient(server.uri, timeout: const Duration(seconds: 2));
  });
  tearDown(() => server.close());

  test('drop posts the packet to the mailbox, with no User-Agent', () async {
    final packet = Uint8List.fromList(List.generate(322, (i) => i & 0xff));
    await client.drop(mailbox, packet);
    final r = server.requests.single;
    expect(r.method, 'POST');
    expect(r.path, '/v1/mailbox/$mailboxHex');
    expect(r.body, packet);
    expect(r.headers.value('user-agent'), isNull);
    expect(r.headers.contentType?.mimeType, 'application/octet-stream');
  });

  test('every request has its own connection (0004 §9 (b))', () async {
    await client.drop(mailbox, Uint8List(10));
    await client.drop(mailbox, Uint8List(10));
    expect(server.requests.map((r) => r.persistent), [false, false]);
    expect(server.requests[0].port, isNot(server.requests[1].port));
  });

  group('a slow line (kodgranskningen 2026-12-07, finding 3)', () {
    test('a large packet gets more time to go up than a small one', () async {
      server.handle = (req, _) async {
        await Future<void>.delayed(const Duration(milliseconds: 700));
        req.response.statusCode = 204;
      };
      final slow = HttpRelayClient(
        server.uri,
        timeout: const Duration(milliseconds: 300),
      );
      await slow.drop(mailbox, Uint8List(2000));
      await expectLater(
        slow.drop(mailbox, Uint8List(200)),
        throwsA(isA<RelayUnavailable>()),
      );
      expect(
        HttpRelayClient.uploadTime(65740),
        const Duration(milliseconds: 65740),
      );
    });

    // Ten parts, 100 ms apart: longer in all than the client's timeout.
    Future<void> slowly(HttpRequest req, List<int> body) async {
      req.response.bufferOutput = false;
      final step = (body.length / 10).ceil();
      for (var at = 0; at < body.length; at += step) {
        final end = at + step > body.length ? body.length : at + step;
        req.response.add(body.sublist(at, end));
        await req.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    test('a whole answer may take longer than the timeout, as long as '
        'something keeps coming', () async {
      final packet = List.generate(1000, (i) => i & 0xff);
      server.handle = (req, _) => slowly(req, frames([packet]));
      final slow = HttpRelayClient(
        server.uri,
        timeout: const Duration(milliseconds: 500),
      );
      final watch = Stopwatch()..start();
      expect(await slow.fetch(mailbox), [packet]);
      expect(watch.elapsed, greaterThan(slow.timeout));
    });

    test('an answer on its way can be given up', () async {
      server.handle = (req, _) async {
        try {
          await slowly(req, frames([List.filled(1000, 1)]));
        } on Object {
          // The client has closed the connection.
        }
      };
      final abort = Completer<void>();
      final watch = Stopwatch()..start();
      final call = client.fetchAfter(mailbox, null, abort: abort.future);
      Timer(const Duration(milliseconds: 250), abort.complete);
      await expectLater(call, throwsA(isA<RelayUnavailable>()));
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 800)));
    });

    test('silence in the middle of an answer ends the call', () async {
      final gate = Completer<void>();
      addTearDown(gate.complete);
      server.handle = (req, _) async {
        req.response
          ..bufferOutput = false
          ..add([0, 0]);
        await req.response.flush();
        await gate.future;
      };
      final slow = HttpRelayClient(
        server.uri,
        timeout: const Duration(milliseconds: 300),
      );
      await expectLater(
        slow.fetch(mailbox).timeout(const Duration(seconds: 5)),
        throwsA(isA<RelayUnavailable>()),
      );
    });

    test(
      'an answer that never ends is given up after the longest time',
      () async {
        server.handle = (req, _) async {
          try {
            await slowly(req, frames([List.filled(1000, 1)]));
          } on Object {
            // The client has closed the connection.
          }
        };
        final slow = HttpRelayClient(
          server.uri,
          timeout: const Duration(milliseconds: 500),
          maxTransfer: const Duration(milliseconds: 300),
        );
        await expectLater(
          slow.fetch(mailbox),
          throwsA(isA<RelayUnavailable>()),
        );
      },
    );
  });

  test('507 is RelayFull', () async {
    server.handle = (req, _) async => req.response.statusCode = 507;
    await expectLater(
      client.drop(mailbox, Uint8List(10)),
      throwsA(isA<RelayFull>()),
    );
  });

  test('429 is RelayBusy with Retry-After, bounded', () async {
    for (final (header, wait) in [
      ('30', const Duration(seconds: 30)),
      (null, HttpRelayClient.defaultRetryAfter),
      ('soon', HttpRelayClient.defaultRetryAfter),
      ('0', HttpRelayClient.defaultRetryAfter),
      ('999999', HttpRelayClient.maxRetryAfter),
    ]) {
      server.handle = (req, _) async {
        req.response.statusCode = HttpStatus.tooManyRequests;
        if (header != null) req.response.headers.set('Retry-After', header);
      };
      for (final call in [
        () => client.drop(mailbox, Uint8List(10)),
        () => client.fetch(mailbox),
      ]) {
        await expectLater(
          call(),
          throwsA(
            isA<RelayBusy>().having((e) => e.retryAfter, 'retryAfter', wait),
          ),
          reason: '$header',
        );
      }
    }
  });

  test('other answers are RelayUnavailable, and 413 is RelayRefused', () async {
    for (final code in [413]) {
      server.handle = (req, _) async => req.response.statusCode = code;
      await expectLater(
        client.drop(mailbox, Uint8List(10)),
        throwsA(isA<RelayRefused>()),
        reason: '$code',
      );
      await expectLater(
        client.fetch(mailbox),
        throwsA(isA<RelayUnavailable>()),
        reason: 'only a packet that is sent can be refused',
      );
    }
    // 400 and 408: a relay says so when a slow line did not get the
    // packet there in time. It is sent again.
    for (final code in [200, 301, 400, 401, 403, 404, 408, 500, 503]) {
      server.handle = (req, _) async {
        req.response.statusCode = code;
        if (code == 301) req.response.headers.set('Location', '/x');
      };
      await expectLater(
        client.drop(mailbox, Uint8List(10)),
        throwsA(isA<RelayUnavailable>()),
        reason: '$code',
      );
    }
    server.handle = (req, _) async => req.response.statusCode = 204;
    await expectLater(client.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
  });

  // F25a (0016): the marker.
  test('fetchAfter sends the marker and reads the next one', () async {
    const instance = '0123456789abcdef';
    server.handle = (req, _) async {
      req.response.headers
        ..set('Sha-Cursor', '00000000000000FF')
        ..set('Sha-Instance', instance);
      req.response.add(frames([List.filled(10, 7)]));
    };
    final first = await client.fetchAfter(mailbox, null);
    expect(first.packets, [List.filled(10, 7)]);
    expect(server.queries.last, isEmpty, reason: 'no marker yet');
    expect(first.cursor, RelayCursor.tryParse(instance, '00000000000000ff'));
    expect(first.cursor!.stored, '$instance:00000000000000ff');

    await client.fetchAfter(mailbox, first.cursor);
    expect(server.requests.last.path, '/v1/mailbox/$mailboxHex');
    expect(Uri.splitQueryString(server.queries.last), {
      'after': '00000000000000ff',
      'instance': instance,
    });
  });

  // F37 (0030), and granskningen 2026-12-27.
  test('hasNew answers when the first packet begins to come, and closes the '
      'connection', () async {
    const instance = '0123456789abcdef';
    // A server by hand: Dart's own does not say when the app hangs up.
    final closed = Completer<void>();
    final slow = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(slow.close);
    slow.listen((socket) {
      var answered = false;
      socket.listen(
        (_) {
          if (answered) return;
          answered = true;
          socket.add([
            ...ascii.encode(
              'HTTP/1.1 200 OK\r\nContent-Length: 1000000\r\n'
              'Sha-Cursor: 00000000000000ff\r\n'
              'Sha-Instance: $instance\r\n\r\n',
            ),
            // The first packet's length and its first byte; no more comes.
            0, 1, 0, 0, 4, //
          ]);
        },
        onDone: closed.complete,
        onError: (_) => closed.complete(),
        cancelOnError: true,
      );
    });
    final got = await HttpRelayClient(
      Uri.parse('http://127.0.0.1:${slow.port}'),
    ).hasNew(mailbox, null).timeout(const Duration(seconds: 5));
    expect(got.found, isTrue);
    expect(got.cursor.stored, '$instance:00000000000000ff');
    await closed.future.timeout(const Duration(seconds: 5));

    void head(HttpRequest req) => req.response.headers
      ..set('Sha-Cursor', '00000000000000ff')
      ..set('Sha-Instance', instance);
    server.handle = (req, _) async => head(req);
    expect((await client.hasNew(mailbox, got.cursor)).found, isFalse);
    expect(Uri.splitQueryString(server.queries.last)['after'], hasLength(16));
  });

  test('hasNew takes nothing but a relay for one', () async {
    for (final (code, headers, body) in [
      (200, false, utf8.encode('<html>Logga in</html>')),
      (200, true, utf8.encode('<html>Logga in</html>')),
      (200, true, [0, 0]),
      (404, true, <int>[]),
      (503, true, <int>[]),
    ]) {
      server.handle = (req, _) async {
        req.response.statusCode = code;
        if (headers) {
          req.response.headers
            ..set('Sha-Cursor', '00000000000000ff')
            ..set('Sha-Instance', '0123456789abcdef');
        }
        req.response.add(body);
      };
      await expectLater(
        client.hasNew(mailbox, null),
        throwsA(isA<RelayUnavailable>()),
        reason: '$code $headers ${body.length}',
      );
    }
  });

  test('without usable marker headers the answer has no marker', () async {
    for (final headers in [
      <String, String>{},
      {'Sha-Cursor': '00000000000000ff'},
      {'Sha-Cursor': 'ff', 'Sha-Instance': '0123456789abcdef'},
      {'Sha-Cursor': 'zz000000000000ff', 'Sha-Instance': '0123456789abcdef'},
    ]) {
      server.handle = (req, _) async {
        headers.forEach(req.response.headers.set);
        req.response.statusCode = 200;
      };
      expect((await client.fetchAfter(mailbox, null)).cursor, isNull);
    }
    expect(RelayCursor.fromStored('a:b'), isNull);
    expect(RelayCursor.fromStored(null), isNull);
    expect(
      RelayCursor.fromStored('0123456789abcdef:00000000000000ff')!.cursor,
      '00000000000000ff',
    );
  });

  test('fetch reads every packet, and an empty mailbox gives none', () async {
    final a = List.generate(322, (i) => 1);
    final b = List.generate(1090, (i) => 2);
    server.handle = (req, _) async => req.response.add(frames([a, b]));
    final got = await client.fetch(mailbox);
    expect(got, [a, b]);
    expect(server.requests.single.method, 'GET');
    expect(server.requests.single.path, '/v1/mailbox/$mailboxHex');

    server.handle = (req, _) async => req.response.statusCode = 200;
    expect(await client.fetch(mailbox), isEmpty);
  });

  test('an answer larger than the limit is refused before it is read, and '
      'nothing asks for compression', () async {
    server.handle = (req, _) async {
      req.response
        ..contentLength = HttpRelayClient.maxResponseBytes + 1
        ..add(Uint8List(HttpRelayClient.maxResponseBytes + 1));
    };
    await expectLater(client.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
    expect(server.requests.last.headers.value('accept-encoding'), isNull);

    server.handle = (req, _) async {
      // No Content-Length: the limit is counted while reading.
      req.response.add(Uint8List(HttpRelayClient.maxResponseBytes + 1));
    };
    await expectLater(client.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
  });

  test('a broken answer to fetch is RelayUnavailable', () async {
    final good = frames([List.filled(10, 1)]);
    for (final body in [
      good.sublist(0, good.length - 1), // cut in the packet
      Uint8List.fromList([...good, 0, 0]), // cut in a length
      frames([<int>[]]), // an empty packet
      Uint8List.fromList([0, 1, 0, 0xb1]), // 65 713 bytes, too large
    ]) {
      server.handle = (req, _) async => req.response.add(body);
      await expectLater(
        client.fetch(mailbox),
        throwsA(isA<RelayUnavailable>()),
        reason: '$body',
      );
    }
  });

  test('no server and no answer are RelayUnavailable', () async {
    final port = server.uri.port;
    await server.close();
    final gone = HttpRelayClient(Uri.parse('http://127.0.0.1:$port'));
    await expectLater(
      gone.drop(mailbox, Uint8List(10)),
      throwsA(isA<RelayUnavailable>()),
    );

    final silent = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(silent.close);
    silent.listen((_) {}); // accepts and never answers
    final slow = HttpRelayClient(
      Uri.parse('http://127.0.0.1:${silent.port}'),
      timeout: const Duration(milliseconds: 300),
    );
    await expectLater(slow.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
  });

  test('only https, or http to this computer, with nothing but a host', () {
    for (final ok in [
      'https://relay.example.se',
      'https://relay.example.se:8443',
      'https://relay.example.se/',
      'http://127.0.0.1:8080',
      'http://localhost:8080',
    ]) {
      expect(
        HttpRelayClient.isAllowedServer(Uri.parse(ok)),
        isTrue,
        reason: ok,
      );
    }
    for (final bad in [
      'http://relay.example.se',
      'ftp://relay.example.se',
      'https://',
      'https://relay.example.se/v1',
      'https://relay.example.se/?a=1',
      'https://relay.example.se/#x',
      'https://user@relay.example.se',
      'relay.example.se',
    ]) {
      expect(
        HttpRelayClient.isAllowedServer(Uri.parse(bad)),
        isFalse,
        reason: bad,
      );
    }
    expect(
      () => HttpRelayClient(Uri.parse('http://relay.example.se')),
      throwsArgumentError,
    );
  });

  test('a wrong mailbox ID length is refused before any request', () async {
    await expectLater(
      client.drop(Uint8List(15), Uint8List(10)),
      throwsArgumentError,
    );
    expect(server.requests, isEmpty);
  });

  group('fetchMany (POST /v2/fetch, F25b)', () {
    final other = Uint8List.fromList(List.generate(16, (i) => 0xf0 + i));
    const instance = [1, 2, 3, 4, 5, 6, 7, 8];
    const instanceHex = '0102030405060708';
    List<int> marker(int n) => [0, 0, 0, 0, 0, 0, 0, n];
    Uint8List answer(
      List<(List<int> id, int marker, List<List<int>> packets)> boxes, {
      int waited = 1,
      int? count,
    }) => Uint8List.fromList([
      ...instance,
      waited,
      for (final (id, m, packets) in boxes) ...[
        ...id,
        ...marker(m),
        (count ?? packets.length) >> 8,
        (count ?? packets.length) & 0xff,
        ...frames(packets),
      ],
    ]);

    test('sends the version, the wait, the instance and each mailbox with '
        'its marker, and reads the answer', () async {
      server.handle = (req, _) async => req.response.add(
        answer([
          (other, 9, [List.filled(10, 7), List.filled(20, 8)]),
        ]),
      );
      final got = await client.fetchMany([
        (mailbox: mailbox, after: null),
        (
          mailbox: other,
          after: RelayCursor.tryParse(instanceHex, '0000000000000005'),
        ),
        // A marker from another start of the relay: sent as zero.
        (
          mailbox: Uint8List(16),
          after: RelayCursor.tryParse('ffffffffffffffff', '0000000000000007'),
        ),
      ], wait: const Duration(seconds: 25));
      final r = server.requests.single;
      expect(r.method, 'POST');
      expect(r.path, '/v2/fetch');
      expect(r.headers.value('user-agent'), isNull);
      expect(r.body, [
        1, 25, 0, 3, ...instance, //
        ...mailbox, ...marker(0),
        ...other, ...marker(5),
        ...Uint8List(16), ...marker(0),
      ]);
      expect(got.waited, isTrue);
      final box = got.boxes.single;
      expect(box.mailbox, other);
      expect(box.cursor.stored, '$instanceHex:0000000000000009');
      expect(box.packets, [List.filled(10, 7), List.filled(20, 8)]);
    });

    test('an empty answer, and the flag for "did not wait"', () async {
      server.handle = (req, _) async => req.response.add(answer([], waited: 0));
      final got = await client.fetchMany([(mailbox: mailbox, after: null)]);
      expect(got.boxes, isEmpty);
      expect(got.waited, isFalse);
      expect(server.requests.single.body.sublist(0, 12), [
        1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, //
      ]);
    });

    test('a broken answer is RelayUnavailable', () async {
      final good = answer([
        (mailbox, 1, [List.filled(10, 1)]),
      ]);
      for (final (why, body) in [
        ('too short', good.sublist(0, 8)),
        ('an unknown flag', answer([], waited: 2)),
        ('cut in a packet', good.sublist(0, good.length - 1)),
        ('cut in a head', good.sublist(0, 20)),
        (
          'a mailbox not asked for',
          answer([
            (
              other,
              1,
              [
                [1],
              ],
            ),
          ]),
        ),
        (
          'the same mailbox twice',
          answer([
            (
              mailbox,
              1,
              [
                [1],
              ],
            ),
            (
              mailbox,
              2,
              [
                [2],
              ],
            ),
          ]),
        ),
        ('a mailbox with no packets', answer([(mailbox, 1, [])])),
        (
          'fewer packets than counted',
          answer([
            (
              mailbox,
              1,
              [
                [1],
              ],
            ),
          ], count: 2),
        ),
        (
          'an empty packet',
          answer([
            (mailbox, 1, [<int>[]]),
          ]),
        ),
      ]) {
        server.handle = (req, _) async => req.response.add(body);
        await expectLater(
          client.fetchMany([(mailbox: mailbox, after: null)]),
          throwsA(isA<RelayUnavailable>()),
          reason: why,
        );
      }
      server.handle = (req, _) async => req.response.add(good);
      expect(
        (await client.fetchMany([(mailbox: mailbox, after: null)])).boxes,
        hasLength(1),
      );
    });

    test('429 is RelayBusy, and other answers RelayUnavailable', () async {
      server.handle = (req, _) async => req.response
        ..statusCode = 429
        ..headers.set('Retry-After', '7');
      await expectLater(
        client.fetchMany([(mailbox: mailbox, after: null)]),
        throwsA(isA<RelayBusy>().having((e) => e.retryAfter.inSeconds, 's', 7)),
      );
      for (final code in [204, 400, 404, 413, 503]) {
        server.handle = (req, _) async => req.response.statusCode = code;
        await expectLater(
          client.fetchMany([(mailbox: mailbox, after: null)]),
          throwsA(isA<RelayUnavailable>()),
          reason: '$code',
        );
      }
    });

    test('a held call is given up at once when asked, and waits longer '
        'than the timeout when the server holds it', () async {
      final release = Completer<void>();
      server.handle = (req, _) => release.future;
      final abort = Completer<void>();
      final watch = Stopwatch()..start();
      final call = client.fetchMany(
        [(mailbox: mailbox, after: null)],
        wait: const Duration(seconds: 25),
        abort: abort.future,
      );
      var done = false;
      final ended = expectLater(
        call.whenComplete(() => done = true),
        throwsA(isA<RelayUnavailable>()),
      );
      // Past the client's own timeout of 2 seconds: still waiting.
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      expect(done, isFalse);
      abort.complete();
      await ended;
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      release.complete();
    });

    test('a call given up before it is connected makes no wait at the '
        'server (review of #124)', () async {
      final release = Completer<void>();
      server.handle = (req, _) => release.future;
      final watch = Stopwatch()..start();
      await expectLater(
        client.fetchMany(
          [(mailbox: mailbox, after: null)],
          wait: const Duration(seconds: 25),
          abort: Future<void>.value(),
        ),
        throwsA(isA<RelayUnavailable>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      release.complete();
    });

    test('the instance given is the one sent, and markers from another '
        'are sent as zero', () async {
      server.handle = (req, _) async => req.response.add(answer([]));
      final got = await client.fetchMany([
        (
          mailbox: mailbox,
          after: RelayCursor.tryParse('ffffffffffffffff', '0000000000000007'),
        ),
        (
          mailbox: other,
          after: RelayCursor.tryParse(instanceHex, '0000000000000005'),
        ),
      ], instance: instanceHex);
      expect(server.requests.single.body, [
        1, 0, 0, 2, ...instance, //
        ...mailbox, ...marker(0),
        ...other, ...marker(5),
      ]);
      expect(got.instance, instanceHex);
      await expectLater(
        client.fetchMany([(mailbox: mailbox, after: null)], instance: 'xyz'),
        throwsArgumentError,
      );
    });

    test('no mailbox, too many, a wrong length or too long a wait is '
        'refused before any request', () async {
      for (final call in <Future<void> Function()>[
        () => client.fetchMany([]),
        () => client.fetchMany([
          for (var i = 0; i < 257; i++) (mailbox: mailbox, after: null),
        ]),
        () => client.fetchMany([(mailbox: Uint8List(15), after: null)]),
        () => client.fetchMany([
          (mailbox: mailbox, after: null),
        ], wait: const Duration(seconds: 26)),
      ]) {
        await expectLater(call(), throwsArgumentError);
      }
      expect(server.requests, isEmpty);
    });
  });
}
