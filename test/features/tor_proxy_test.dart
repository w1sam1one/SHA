// The app's connection through Orbot (0019 (T2), F28), with the proxy
// played by the test: what it is asked, and that nothing ever goes
// another way. That Orbot and Tor do their part is for a real phone.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';

/// Listens where Orbot would, reads what it is asked, and hangs up.
final class FakeProxy {
  FakeProxy._(this._server);

  final ServerSocket _server;

  /// The head of each request: the request line and the headers.
  final List<String> asked = [];

  int get port => _server.port;

  static Future<FakeProxy> start() async {
    final proxy = FakeProxy._(await ServerSocket.bind('127.0.0.1', 0));
    proxy._server.listen((socket) {
      final head = BytesBuilder();
      socket.listen(
        (chunk) {
          head.add(chunk);
          final text = latin1.decode(head.toBytes());
          if (!text.contains('\r\n\r\n')) return;
          proxy.asked.add(text);
          socket.destroy();
        },
        onError: (Object _) {},
        cancelOnError: true,
      );
    });
    return proxy;
  }

  Future<void> close() => _server.close();
}

/// A port on this computer where nothing listens.
Future<int> _deadPort() async {
  final socket = await ServerSocket.bind('127.0.0.1', 0);
  final port = socket.port;
  await socket.close();
  return port;
}

final mailbox = Uint8List(16);

void main() {
  late FakeProxy proxy;

  setUp(() async => proxy = await FakeProxy.start());
  tearDown(() => proxy.close());

  HttpRelayClient client(
    String server, {
    int? port,
    String Function()? isolation,
  }) => HttpRelayClient(
    Uri.parse(server),
    timeout: const Duration(seconds: 5),
    tor: TorProxy(port: port ?? proxy.port, isolation: isolation ?? () => 'a1'),
  );

  test('the proxy is asked for a tunnel to the server by its name, not an '
      'address, with the name for Tor', () async {
    // The name is in no DNS: if the app looked it up, the call would fail
    // before the proxy heard of it.
    await expectLater(
      client('https://relay.example.invalid').fetch(mailbox),
      throwsA(isA<RelayUnavailable>()),
    );
    final head = proxy.asked.single;
    expect(head, startsWith('CONNECT relay.example.invalid:443 HTTP/1.1\r\n'));
    final auth = 'Basic ${base64.encode(utf8.encode('a1:a1'))}';
    expect(
      head.toLowerCase(),
      contains('proxy-authorization: ${auth.toLowerCase()}'),
    );
    // Nothing about the request itself is told to the proxy.
    expect(head, isNot(contains('/v1/mailbox')));
    expect(head.toLowerCase(), isNot(contains('user-agent')));
  });

  test(
    'a port of its own for the server is in what the proxy is asked',
    () async {
      await expectLater(
        client('https://relay.example.invalid:8443')
            .drop(mailbox, Uint8List(9)),
        throwsA(isA<RelayUnavailable>()),
      );
      expect(
        proxy.asked.single,
        startsWith('CONNECT relay.example.invalid:8443 HTTP/1.1\r\n'),
      );
    },
  );

  test('never directly: without the proxy the call fails as "no Orbot", '
      'and the server hears nothing', () async {
    // A server on this computer that a direct connection would reach.
    final server = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(server.close);
    var reached = 0;
    server.listen((socket) {
      reached++;
      socket.destroy();
    });
    final dead = await _deadPort();
    await expectLater(
      client('https://localhost:${server.port}', port: dead).fetch(mailbox),
      throwsA(isA<RelayNoProxy>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(reached, 0);
    expect(proxy.asked, isEmpty);

    // With the proxy there, the same call asks it, and still not the
    // server.
    await expectLater(
      client('https://localhost:${server.port}').fetch(mailbox),
      throwsA(
        isA<RelayUnavailable>().having(
          (e) => e,
          'not',
          isNot(isA<RelayNoProxy>()),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(reached, 0);
    expect(proxy.asked.single, startsWith('CONNECT localhost:${server.port} '));
  });

  test('only https through Tor: a request without TLS is not made', () async {
    final server = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(server.close);
    var reached = 0;
    server.listen((socket) {
      reached++;
      socket.destroy();
    });
    await expectLater(
      client('http://127.0.0.1:${server.port}').fetch(mailbox),
      throwsA(isA<RelayUnavailable>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(reached, 0);
    expect(proxy.asked, isEmpty);
  });

  test('each request gives the proxy the name it is told to (0019 (I1), '
      '(I2)), and a name that is not letters and digits is not sent', () async {
    var n = 0;
    final each = client(
      'https://relay.example.invalid',
      isolation: () => 'n${n++}',
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(each.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
    }
    String auth(String head) => head
        .split('\r\n')
        .firstWhere((l) => l.toLowerCase().startsWith('proxy-authorization:'));
    expect(auth(proxy.asked[0]), isNot(auth(proxy.asked[1])));

    final same = client(
      'https://relay.example.invalid',
      isolation: () => 'same',
    );
    for (var i = 0; i < 2; i++) {
      await expectLater(same.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
    }
    expect(auth(proxy.asked[2]), auth(proxy.asked[3]));

    final bad = client(
      'https://relay.example.invalid',
      isolation: () => 'a:b@c',
    );
    await expectLater(bad.fetch(mailbox), throwsA(isA<RelayUnavailable>()));
    expect(proxy.asked, hasLength(4));
  });

  test('the time limit is longer through Tor, and the port must be one', () {
    final direct = HttpRelayClient(Uri.parse('https://relay.example.invalid'));
    expect(direct.timeout, const Duration(seconds: 30));
    final tor = HttpRelayClient(
      Uri.parse('https://relay.example.invalid'),
      tor: TorProxy(port: TorProxy.defaultPort, isolation: () => 'a'),
    );
    expect(tor.timeout, const Duration(seconds: 60));
    expect(TorProxy.defaultPort, 8118);
    for (final port in [0, -1, 65536]) {
      expect(TorProxy.isAllowedPort(port), isFalse);
      expect(
        () => HttpRelayClient(
          Uri.parse('https://relay.example.invalid'),
          tor: TorProxy(port: port, isolation: () => 'a'),
        ),
        throwsArgumentError,
      );
    }
    expect(TorProxy.isAllowedPort(1), isTrue);
    expect(TorProxy.isAllowedPort(65535), isTrue);
  });
}
