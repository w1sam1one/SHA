// The app's TLS client never resumes a TLS session (owner's question
// 2026-11-30). A resumed session would let the server tie two requests to
// the same app even across IP addresses, which a new connection for every
// request (0004 §9 (b)) is meant to avoid. relay/tlsprobe hands out session
// tickets like a real server and counts resumed sessions; its Go test shows
// that it does see one when a client resumes.
//
// The probe is a Go server, so only tickets (and TLS 1.3 PSK) are seen;
// resumption by session ID is not, as Go has no server session cache. A
// client that keeps sessions offers tickets too.
//
// Runs dart:io on this computer, not on Android: the same BoringSSL code in
// the Dart runtime, but not measured on a phone.
//
// The last test pins the key-exchange groups the app offers (0025, T0).
//
// Needs build/relay/tlsprobe (tool/build_relay.sh, or SHA_TLSPROBE_BIN).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/transport/relay_client.dart';

Future<(Process, int, String)> startProbe(List<String> flags) async {
  final bin =
      Platform.environment['SHA_TLSPROBE_BIN'] ?? 'build/relay/tlsprobe';
  if (!File(bin).existsSync()) {
    fail('No TLS probe at $bin. Run tool/build_relay.sh first.');
  }
  final process = await Process.start(bin, flags);
  addTearDown(() async {
    process.kill();
    await process.exitCode;
  });
  process.stderr.drain<void>().ignore();
  final lines = process.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter());
  var port = 0;
  final pem = StringBuffer();
  await for (final line in lines.timeout(const Duration(seconds: 20))) {
    if (line.startsWith('port ')) {
      port = int.parse(line.substring(5));
    } else if (line == 'ready') {
      break;
    } else {
      pem.writeln(line);
    }
  }
  if (port == 0) fail('The TLS probe stopped before it was ready.');
  return (process, port, pem.toString());
}

void main() {
  for (final (name, flags) in [
    ('TLS 1.3', <String>[]),
    ('TLS 1.2', ['-tls12']),
  ]) {
    test('$name: no request resumes a TLS session', () async {
      final (_, port, pem) = await startProbe(flags);
      // One context for all clients, as SecurityContext.defaultContext is
      // shared in the app: a session cache would live there.
      final context = SecurityContext(withTrustedRoots: false)
        ..setTrustedCertificatesBytes(utf8.encode(pem));
      final server = Uri.parse('https://localhost:$port');
      final client = HttpRelayClient(
        server,
        newClient: () => HttpClient(context: context),
      );
      final mailbox = Uint8List(16);
      for (var i = 0; i < 4; i++) {
        expect(await client.fetch(mailbox), isEmpty);
      }
      await client.drop(mailbox, Uint8List(10));

      final http = HttpClient(context: context);
      addTearDown(() => http.close(force: true));
      final response = await (await http.getUrl(server.replace(path: '/stats')))
          .close();
      final stats = await response.transform(utf8.decoder).join();
      expect(stats, startsWith('requests=5 resumed=0 '));
      expect(stats, endsWith(name));
    });
  }

  // 0025 (T0, owner's decision 2026-12-03): the app waited for Dart to
  // offer hybrid TLS (X25519MLKEM768) instead of taking a new HTTP library,
  // and Dart 3.13.7 does. This test pins the key-exchange groups that the
  // app's client offers, so that a Flutter upgrade that changes them (or
  // drops the hybrid group) fails here. Then update the list below, F32 in
  // docs/ROADMAP.md and 0025, and check what the relay (nginx,
  // relay/README.md) picks.
  test('the app offers the key-exchange groups known in 0025', () async {
    final (_, port, pem) = await startProbe([]);
    final context = SecurityContext(withTrustedRoots: false)
      ..setTrustedCertificatesBytes(utf8.encode(pem));
    final server = Uri.parse('https://localhost:$port');
    final client = HttpRelayClient(
      server,
      newClient: () => HttpClient(context: context),
    );
    expect(await client.fetch(Uint8List(16)), isEmpty);

    final http = HttpClient(context: context);
    addTearDown(() => http.close(force: true));
    final response = await (await http.getUrl(server.replace(path: '/groups')))
        .close();
    final groups = await response.transform(utf8.decoder).join();
    // Dart 3.13.7 (Flutter 3.47.9) offers X25519MLKEM768 first. Dart 3.13.5
    // (Flutter 3.47.7) offered only X25519, P-256 and P-384.
    expect(groups, 'groups=X25519MLKEM768,X25519,CurveP256,CurveP384');
  });
}
