import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../crypto/crypto.dart';

/// Why the server did not take or give packets. A fixed type: the HTTP
/// library's own error text can contain the address and the mailbox ID, and
/// is never kept, shown or logged.
sealed class RelayException implements Exception {
  const RelayException();
}

/// `429`: too many requests from this address. Wait [retryAfter].
final class RelayBusy extends RelayException {
  const RelayBusy(this.retryAfter);

  final Duration retryAfter;
}

/// `507`: the mailbox or the server is full. The packet stays in the outbox.
final class RelayFull extends RelayException {
  const RelayFull();
}

/// `413`: the server takes the packet neither now nor if it is sent again
/// as it is, since the server's size limit is lower than the app's. Only
/// from [RelayClient.drop]. Not `400`: the relay also said that when a slow
/// line did not get the packet there in time (review of #177).
final class RelayRefused extends RelayException {
  const RelayRefused();
}

/// No answer, a timeout, or an answer the app cannot use.
base class RelayUnavailable extends RelayException {
  const RelayUnavailable();
}

/// With Tor chosen (0019 (T2)): nothing answers where Orbot should listen
/// on this phone. Nothing was sent, and nothing went another way.
final class RelayNoProxy extends RelayUnavailable {
  const RelayNoProxy();
}

/// How the app reaches the server through Orbot (0019 (T2)): Tor's HTTP
/// CONNECT port on this phone. The app cannot check that it is Orbot that
/// listens there.
final class TorProxy {
  const TorProxy({required this.port, required this.isolation});

  /// On this phone only.
  static const String host = '127.0.0.1';

  /// Orbot's port for HTTP CONNECT, unless the user has changed it.
  static const int defaultPort = 8118;

  static bool isAllowedPort(int port) => port >= 1 && port <= 65535;

  final int port;

  /// The name and the password the proxy is given for one request. Tor
  /// puts requests with different ones on different circuits (0019 (I1)
  /// and (I2), `IsolateSOCKSAuth`). Letters and digits only.
  final String Function() isolation;
}

/// The server's two functions (relay/README.md, 0002): leave a packet in a
/// mailbox, and fetch what is in a mailbox.
abstract interface class RelayClient {
  /// `POST /v1/mailbox/{id}`. Returns when the server answered `204`.
  Future<void> drop(Uint8List mailboxId, Uint8List packet);

  /// `GET /v1/mailbox/{id}`: every packet in the mailbox. Fetching deletes
  /// nothing, so the same packets come back until they expire.
  Future<List<Uint8List>> fetch(Uint8List mailboxId);

  /// `GET /v1/mailbox/{id}` from the marker [after] (0016, F25a): only
  /// packets that came after it, or all of them if [after] is null or from
  /// an earlier start of the relay. The answer has the marker to fetch from
  /// next time, or null from a relay without markers. When [abort]
  /// completes, the call is given up as in [fetchMany].
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  });

  /// `POST /v2/fetch` (0016 (B4), F25b): the new packets of several
  /// mailboxes in one call. If nothing is new, the relay holds the answer
  /// for up to [wait], until a packet comes to one of them. The answer has
  /// the mailboxes with new packets, in the order of [asks].
  ///
  /// When [abort] completes, the call is given up at once (the app is no
  /// longer in front), and throws [RelayUnavailable].
  ///
  /// [instance] is the start of the relay the markers are from (16 hex
  /// digits); markers from another start are not sent. Without it, the
  /// first marker's is used.
  Future<RelayFetchMany> fetchMany(
    List<RelayAsk> asks, {
    String? instance,
    Duration wait = Duration.zero,
    Future<void>? abort,
  });
}

/// One mailbox in [RelayClient.fetchMany], and the marker to fetch from.
typedef RelayAsk = ({Uint8List mailbox, RelayCursor? after});

/// One mailbox with new packets, and the marker to fetch from next time.
typedef RelayBox = ({
  Uint8List mailbox,
  RelayCursor cursor,
  List<Uint8List> packets,
});

/// The answer to [RelayClient.fetchMany].
final class RelayFetchMany {
  const RelayFetchMany(
    this.boxes, {
    required this.instance,
    required this.waited,
  });

  final List<RelayBox> boxes;

  /// This start of the relay (16 hex digits), also in an empty answer.
  final String instance;

  /// False if a wait was asked for and the relay answered at once anyway
  /// (too many are waiting, or it is shutting down). After an empty answer
  /// like that the app pauses before it asks again.
  final bool waited;
}

/// The relay's marker for one mailbox (relay/README.md, 0016 F25a): the
/// relay's instance and the marker, 16 hex digits each.
final class RelayCursor {
  const RelayCursor._(this.instance, this.cursor);

  /// Null unless both are exactly 16 hex digits.
  static RelayCursor? tryParse(String? instance, String? cursor) {
    if (instance == null || cursor == null) return null;
    if (!_hex16.hasMatch(instance) || !_hex16.hasMatch(cursor)) return null;
    return RelayCursor._(instance.toLowerCase(), cursor.toLowerCase());
  }

  /// From [stored]; null for anything else.
  static RelayCursor? fromStored(String? stored) {
    final parts = stored?.split(':');
    if (parts == null || parts.length != 2) return null;
    return tryParse(parts[0], parts[1]);
  }

  static final _hex16 = RegExp(r'^[0-9a-fA-F]{16}$');

  final String instance;
  final String cursor;

  /// How it is saved (OlmService.saveRelayCursor).
  String get stored => '$instance:$cursor';

  @override
  bool operator ==(Object other) =>
      other is RelayCursor &&
      other.instance == instance &&
      other.cursor == cursor;

  @override
  int get hashCode => Object.hash(instance, cursor);
}

/// The answer to [RelayClient.fetchAfter].
final class RelayFetch {
  const RelayFetch(this.packets, this.cursor);

  final List<Uint8List> packets;

  /// Null from a relay without markers.
  final RelayCursor? cursor;
}

/// [RelayClient] over `dart:io` (no new dependency, P6).
///
/// Whether a mailbox has packets after a marker, and the marker after them.
typedef RelayNews = ({bool found, RelayCursor cursor});

/// What the check in the background asks the relay (0030, "kolla, inte
/// hämta").
abstract interface class RelayNewsClient {
  /// The same request as [RelayClient.fetchAfter], but the connection is
  /// closed as soon as the first packet has begun to come: what it is is
  /// not read. A mailbox with a picture took longer than a check has on a
  /// slow line, and then nothing was ever said about it (granskningen
  /// 2026-12-27).
  Future<RelayNews> hasNew(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  });
}

/// - Every request has its own connection (0004 §9 (b)): a new
///   [HttpClient] that is closed afterwards.
/// - No `User-Agent` header, and no cookies or other state.
/// - `https` only, except `http` to this device itself outside release
///   builds (for tests). `dart:io` does not follow Android's
///   `network_security_config.xml`, so the check is made here.
/// - Responses are not decompressed, so the size limit counts what is
///   read.
/// - With [tor] (0019 (T2)), every connection is made to Orbot on this
///   phone, which is asked to open a tunnel to the server by its name
///   (`CONNECT`); TLS to the server runs inside the tunnel as before. Never
///   directly: if Orbot does not answer, the call fails ([RelayNoProxy]).
///   Only `https`.
final class HttpRelayClient implements RelayClient, RelayNewsClient {
  HttpRelayClient(
    this.server, {
    Duration? timeout,
    this.tor,
    this.maxTransfer = longestTransfer,
    HttpClient Function()? newClient,
  }) : timeout = timeout ?? (tor == null ? directTimeout : torTimeout),
       _newClient = newClient ?? HttpClient.new {
    if (!isAllowedServer(server)) {
      throw ArgumentError.value(server, 'server', 'not an allowed address');
    }
    final tor = this.tor;
    if (tor != null && !TorProxy.isAllowedPort(tor.port)) {
      throw ArgumentError.value(tor.port, 'port');
    }
  }

  /// A circuit through Tor takes a while to build (0019).
  static const Duration directTimeout = Duration(seconds: 30);
  static const Duration torTimeout = Duration(seconds: 60);

  final Uri server;

  /// How long the server may be silent: until it starts to answer, and then
  /// between two parts of the answer. Not for the whole answer, which may
  /// be 8 MiB: on a slow line it was cut off, and the same packets were
  /// asked for again and again until they expired (kodgranskningen
  /// 2026-12-07, finding 3).
  final Duration timeout;

  /// How much longer a request may take that sends [bytes]: at the slowest
  /// line that is waited for, 8 kbit/s, a full packet takes 66 seconds.
  static Duration uploadTime(int bytes) =>
      Duration(milliseconds: bytes < 1024 ? 0 : bytes);

  /// The longest time for a whole answer, however well it comes: the same
  /// as the relay's (relay/limits.go, `maxWriteTime`).
  final Duration maxTransfer;
  static const Duration longestTransfer = Duration(minutes: 10);

  final TorProxy? tor;
  final HttpClient Function() _newClient;

  /// The largest `GET` answer read: the relay's 8 MiB per mailbox plus four
  /// bytes per packet (relay/limits.go).
  static const int maxResponseBytes = (8 << 20) + 4 * 1000;

  /// The most mailboxes in one [fetchMany], and the longest wait
  /// (relay/fetch.go).
  static const int maxFetchMailboxes = 256;
  static const Duration maxFetchWait = Duration(seconds: 25);

  /// The largest answer to [fetchMany] read (relay/fetch.go).
  static const int maxFetchManyBytes = 8 << 20;

  /// Used when `429` has no usable `Retry-After`.
  static const Duration defaultRetryAfter = Duration(seconds: 60);
  static const Duration maxRetryAfter = Duration(hours: 1);

  /// `https` with a host and nothing else, or `http` to this device itself
  /// in debug and test builds only.
  static bool isAllowedServer(Uri uri) {
    if (uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.path.isNotEmpty && uri.path != '/')) {
      return false;
    }
    if (uri.scheme == 'https') return true;
    return !_release &&
        uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' ||
            uri.host == '::1' ||
            uri.host == 'localhost');
  }

  @override
  Future<void> drop(Uint8List mailboxId, Uint8List packet) =>
      _request('POST', mailboxId, packet, (response) async {
        await response.drain<void>().timeout(timeout);
        switch (response.statusCode) {
          case HttpStatus.noContent:
            return;
          case HttpStatus.requestEntityTooLarge:
            throw const RelayRefused();
          default:
            // Also 404: most often the address is not a relay's.
            throw const RelayUnavailable();
        }
      });

  @override
  Future<List<Uint8List>> fetch(Uint8List mailboxId) async =>
      (await fetchAfter(mailboxId, null)).packets;

  @override
  Future<RelayFetch> fetchAfter(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) => _request(
    'GET',
    mailboxId,
    null,
    (response) async {
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>().timeout(timeout);
        throw const RelayUnavailable();
      }
      final packets = _frames(await _readAll(response));
      return RelayFetch(
        packets,
        RelayCursor.tryParse(
          response.headers.value(instanceHeader),
          response.headers.value(cursorHeader),
        ),
      );
    },
    query: after == null
        ? null
        : {'after': after.cursor, 'instance': after.instance},
    abort: abort,
  );

  @override
  Future<RelayNews> hasNew(
    Uint8List mailboxId,
    RelayCursor? after, {
    Future<void>? abort,
  }) => _request(
    'GET',
    mailboxId,
    null,
    (response) async {
      if (response.statusCode != HttpStatus.ok) {
        throw const RelayUnavailable();
      }
      // On every answer from a relay (relay/README.md): without it this is
      // something else, such as the login page of a wireless network.
      final cursor = RelayCursor.tryParse(
        response.headers.value(instanceHeader),
        response.headers.value(cursorHeader),
      );
      if (cursor == null) throw const RelayUnavailable();
      final head = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        head.add(chunk);
        if (head.length >= 4) break;
      }
      if (head.isEmpty) return (found: false, cursor: cursor);
      final start = head.takeBytes();
      if (start.length < 4) throw const RelayUnavailable();
      final length = ByteData.sublistView(start).getUint32(0);
      if (length == 0 || length > PacketV4.maxPacketSize) {
        throw const RelayUnavailable();
      }
      return (found: true, cursor: cursor);
    },
    query: after == null
        ? null
        : {'after': after.cursor, 'instance': after.instance},
    abort: abort,
  );

  @override
  Future<RelayFetchMany> fetchMany(
    List<RelayAsk> asks, {
    String? instance,
    Duration wait = Duration.zero,
    Future<void>? abort,
  }) async {
    if (asks.isEmpty ||
        asks.length > maxFetchMailboxes ||
        wait.isNegative ||
        wait > maxFetchWait) {
      throw ArgumentError.value(asks.length, 'asks');
    }
    // One instance for the whole call. A marker from another start of the
    // relay means nothing, and is sent as 0.
    instance ??= asks
        .map((a) => a.after?.instance)
        .firstWhere((i) => i != null, orElse: () => null);
    if (instance != null && RelayCursor.tryParse(instance, _zero) == null) {
      throw ArgumentError.value(instance.length, 'instance');
    }
    final body = BytesBuilder(copy: false)
      ..addByte(1)
      ..addByte(wait.inSeconds)
      ..addByte(asks.length >> 8)
      ..addByte(asks.length & 0xff)
      ..add(_unhex(instance ?? _zero));
    for (final ask in asks) {
      if (ask.mailbox.length != PacketV3.mailboxIdLength) {
        throw ArgumentError.value(ask.mailbox.length, 'mailbox');
      }
      final after = ask.after;
      body
        ..add(ask.mailbox)
        ..add(
          _unhex(
            after != null && after.instance == instance ? after.cursor : _zero,
          ),
        );
    }
    return _send(
      'POST',
      '/v2/fetch',
      body.takeBytes(),
      (response) async {
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>().timeout(timeout);
          throw const RelayUnavailable();
        }
        return _many(await _readAll(response, maxFetchManyBytes), {
          for (final a in asks) _hex(a.mailbox),
        });
      },
      // The relay may hold the answer for the whole wait.
      timeout: timeout + wait,
      abort: abort,
    );
  }

  static const _zero = '0000000000000000';

  /// The answer to `POST /v2/fetch` (relay/README.md): the instance (8),
  /// whether the relay waited (1), and for each mailbox with new packets
  /// its ID (16), marker (8), count (2) and the packets as in `GET`. Only
  /// mailboxes that were asked for, each at most once.
  static RelayFetchMany _many(Uint8List body, Set<String> asked) {
    if (body.length < 9 || body[8] > 1) throw const RelayUnavailable();
    final data = ByteData.sublistView(body);
    final instance = _hex(Uint8List.sublistView(body, 0, 8));
    final boxes = <RelayBox>[];
    var at = 9;
    while (at < body.length) {
      const head = PacketV3.mailboxIdLength + 8 + 2;
      if (body.length - at < head) throw const RelayUnavailable();
      final mailbox = body.sublist(at, at + PacketV3.mailboxIdLength);
      final cursor = RelayCursor.tryParse(
        instance,
        _hex(Uint8List.sublistView(body, at + 16, at + 24)),
      );
      final count = data.getUint16(at + 24);
      at += head;
      if (cursor == null || count == 0 || !asked.remove(_hex(mailbox))) {
        throw const RelayUnavailable();
      }
      final packets = <Uint8List>[];
      for (var i = 0; i < count; i++) {
        if (body.length - at < 4) throw const RelayUnavailable();
        final length = data.getUint32(at);
        at += 4;
        if (length == 0 ||
            length > PacketV4.maxPacketSize ||
            length > body.length - at) {
          throw const RelayUnavailable();
        }
        packets.add(body.sublist(at, at + length));
        at += length;
      }
      boxes.add((mailbox: mailbox, cursor: cursor, packets: packets));
    }
    return RelayFetchMany(boxes, instance: instance, waited: body[8] == 1);
  }

  /// The relay's headers for the marker (relay/README.md).
  static const cursorHeader = 'sha-cursor';
  static const instanceHeader = 'sha-instance';

  Future<T> _request<T>(
    String method,
    Uint8List mailboxId,
    Uint8List? body,
    Future<T> Function(HttpClientResponse) read, {
    Map<String, String>? query,
    Future<void>? abort,
  }) async {
    if (mailboxId.length != PacketV3.mailboxIdLength) {
      throw ArgumentError.value(mailboxId.length, 'mailboxId');
    }
    return _send(
      method,
      '/v1/mailbox/${_hex(mailboxId)}',
      body,
      read,
      query: query,
      timeout: timeout,
      abort: abort,
    );
  }

  Future<T> _send<T>(
    String method,
    String path,
    Uint8List? body,
    Future<T> Function(HttpClientResponse) read, {
    Map<String, String>? query,
    required Duration timeout,
    Future<void>? abort,
  }) async {
    final client = _newClient()
      ..userAgent = null
      ..connectionTimeout = this.timeout
      ..idleTimeout = Duration.zero
      ..autoUncompress = false;
    final tor = this.tor;
    var noProxy = false;
    // Given up: the connection is closed, and the call ends as any other
    // that got no answer. Closing the client does not stop a request that
    // is still connecting, so that one is stopped when it is open.
    var gone = false;
    if (tor != null) {
      final String token;
      try {
        token = tor.isolation();
      } catch (_) {
        client.close(force: true);
        throw const RelayUnavailable();
      }
      if (!_token.hasMatch(token)) {
        client.close(force: true);
        throw const RelayUnavailable();
      }
      // No `DIRECT` here, ever: without Orbot nothing is sent (0019 (T2)).
      client.findProxy = (_) =>
          'PROXY $token:$token@${TorProxy.host}:${tor.port}';
      // The one connection that is made is the one to Orbot. Anything
      // else is refused here, whatever the line above says.
      client.connectionFactory = (url, proxyHost, proxyPort) async {
        if (proxyHost != TorProxy.host || proxyPort != tor.port) {
          throw const RelayUnavailable();
        }
        try {
          final task = await Socket.startConnect(TorProxy.host, tor.port);
          return ConnectionTask.fromSocket(
            task.socket.then(
              (socket) => socket,
              onError: (Object error, StackTrace stack) {
                noProxy = true;
                Error.throwWithStackTrace(error, stack);
              },
            ),
            task.cancel,
          );
        } catch (_) {
          noProxy = true;
          rethrow;
        }
      };
    }
    HttpClientRequest? open;
    abort?.then((_) {
      gone = true;
      open?.abort();
      client.close(force: true);
    }).ignore();
    try {
      // A request without TLS would be handed to the proxy as it is, not
      // through a tunnel, and Tor's port does not take that.
      if (tor != null && server.scheme != 'https') {
        throw const RelayUnavailable();
      }
      final response = await () async {
        final request = await client.openUrl(
          method,
          server.replace(path: path, queryParameters: query),
        );
        if (gone) {
          request.abort();
          throw const RelayUnavailable();
        }
        open = request;
        request
          ..persistentConnection = false
          ..followRedirects = false
          // Ask for the packets as they are: nothing to decompress.
          ..headers.removeAll(HttpHeaders.acceptEncodingHeader);
        if (body != null) {
          request.headers.contentType = ContentType.binary;
          request.contentLength = body.length;
          request.add(body);
        }
        final response = await request.close();
        if (response.statusCode == HttpStatus.tooManyRequests) {
          await response.drain<void>();
          throw RelayBusy(_retryAfter(response.headers));
        }
        if (response.statusCode == 507) {
          await response.drain<void>();
          throw const RelayFull();
        }
        return response;
        // The answer comes only after the whole packet has gone up, so a
        // large one gets more time: on a slow line it was cut off each
        // time, and never sent (granskningen 2026-12-27).
      }().timeout(timeout + uploadTime(body?.length ?? 0));
      return await read(response).timeout(maxTransfer);
    } on RelayException {
      rethrow;
    } catch (_) {
      // Socket, TLS, timeout or format errors: the text is dropped here.
      // A call that was given up is not "no Orbot", though giving up may
      // have stopped the connection to it.
      throw noProxy && !gone ? const RelayNoProxy() : const RelayUnavailable();
    } finally {
      client.close(force: true);
    }
  }

  static Duration _retryAfter(HttpHeaders headers) {
    final seconds = int.tryParse(headers.value('retry-after') ?? '');
    if (seconds == null || seconds < 1) return defaultRetryAfter;
    final wait = Duration(seconds: seconds);
    return wait > maxRetryAfter ? maxRetryAfter : wait;
  }

  Future<Uint8List> _readAll(
    HttpClientResponse response, [
    int most = maxResponseBytes,
  ]) async {
    if (response.contentLength > most) {
      throw const RelayUnavailable();
    }
    final out = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(timeout)) {
      out.add(chunk);
      if (out.length > most) throw const RelayUnavailable();
    }
    return out.takeBytes();
  }

  /// The answer to `GET`: for each packet, 4 bytes of length (big-endian)
  /// and then the packet (relay/README.md).
  static List<Uint8List> _frames(Uint8List body) {
    final packets = <Uint8List>[];
    final data = ByteData.sublistView(body);
    var at = 0;
    while (at < body.length) {
      if (body.length - at < 4) throw const RelayUnavailable();
      final length = data.getUint32(at);
      at += 4;
      if (length == 0 ||
          length > PacketV4.maxPacketSize ||
          length > body.length - at) {
        throw const RelayUnavailable();
      }
      packets.add(body.sublist(at, at + length));
      at += length;
    }
    return packets;
  }

  static const bool _release = bool.fromEnvironment('dart.vm.product');

  static final _token = RegExp(r'^[0-9a-zA-Z]{1,64}$');

  static String _hex(Uint8List bytes) =>
      [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

  /// 16 hex digits as 8 bytes.
  static Uint8List _unhex(String hex) => Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}
