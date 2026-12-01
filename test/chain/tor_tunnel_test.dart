// With Tor chosen (0019 (T2), F28), a request really gets through a proxy
// that opens tunnels, as Tor's HTTP CONNECT port does: the proxy is asked
// for the server by its name, and TLS to the server runs inside the
// tunnel, so the proxy sees nothing of the request.
//
// The proxy here is a few lines of Dart, not Orbot or Tor. Runs dart:io on
// this computer, not on Android.
//
// Needs build/relay/tlsprobe (tool/build_relay.sh, or SHA_TLSPROBE_BIN).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';

import 'tls_resumption_test.dart' show startProbe;

void main() {
  test('a request goes through a tunnel to the server, and the proxy sees '
      'the name of the server and nothing of the request', () async {
    final (_, port, pem) = await startProbe([]);
    final context = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(utf8.encode(pem));

    final heads = <String>[];
    final tunnelled = BytesBuilder();
    final proxy = await ServerSocket.bind('127.0.0.1', 0);
    addTearDown(proxy.close);
    proxy.listen((client) {
      Socket? upstream;
      final head = BytesBuilder();
      late final StreamSubscription<Uint8List> incoming;
      incoming = client.listen(
        (chunk) {
          final up = upstream;
          if (up != null) {
            tunnelled.add(chunk);
            up.add(chunk);
            return;
          }
          head.add(chunk);
          final text = latin1.decode(head.toBytes());
          if (!text.contains('\r\n\r\n')) return;
          heads.add(text);
          final target = text.split(' ')[1].split(':');
          incoming.pause();
          Socket.connect(target[0], int.parse(target[1])).then((socket) {
            upstream = socket;
            socket.listen(
              client.add,
              // Closed, not destroyed: the last of the answer is sent.
              onDone: () => client.close().ignore(),
              onError: (Object _) => client.destroy(),
            );
            client.add(
              latin1.encode('HTTP/1.1 200 Connection established\r\n\r\n'),
            );
            incoming.resume();
          }).ignore();
        },
        onDone: () => upstream?.destroy(),
        onError: (Object _) => upstream?.destroy(),
      );
    });

    final server = Uri.parse('https://localhost:$port');
    final client = HttpRelayClient(
      server,
      tor: TorProxy(port: proxy.port, isolation: () => 'name1'),
      newClient: () => HttpClient(context: context),
    );
    final mailbox = Uint8List(16);
    expect(await client.fetch(mailbox), isEmpty);
    await client.drop(mailbox, Uint8List(10));

    expect(heads, hasLength(2), reason: 'a tunnel for every request');
    for (final head in heads) {
      expect(head, startsWith('CONNECT localhost:$port HTTP/1.1\r\n'));
      expect(head, isNot(contains('mailbox')));
    }
    // What went through the tunnel was TLS: the path is not readable.
    expect(tunnelled.length, greaterThan(100));
    expect(latin1.decode(tunnelled.toBytes()), isNot(contains('/v1/mailbox')));

    // The server got both requests, straight from the test this time.
    final http = HttpClient(context: context);
    addTearDown(() => http.close(force: true));
    final response = await (await http.getUrl(server.replace(path: '/stats')))
        .close();
    final stats = await response.transform(utf8.decoder).join();
    expect(stats, startsWith('requests=2 '));
  });
}
