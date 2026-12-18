import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'aes_gcm.dart';
import 'types.dart';

/// OGRANSKAT (0029): packet format version 4, the outer lock with the key
/// from the meeting around the Olm packet:
///
///     version 4 (1) || mailbox ID (16) || nonce (12)
///       || AES-256-GCM(Olm type (1) || Olm message) || tag (16)
///
/// - The key is "outer-key" for the direction (`meeting_key.dart`).
/// - The associated data is `version || mailbox ID`, so a packet moved to
///   another mailbox does not open.
/// - The lock is laid every time the packet is sent: a resend gets today's
///   mailbox ID and a new nonce around the same Olm packet.
/// - The relay sees the mailbox ID and the size, and nothing of Olm.
final class PacketV4 {
  PacketV4();

  static const int version = 4;
  static const int mailboxIdLength = 16;

  /// Version and mailbox ID: what is outside the lock.
  static const int headerLength = 1 + mailboxIdLength;

  /// The largest packet: the largest Olm packet of version 3 (65 712 minus
  /// its 17 bytes of header) with this header, the nonce and the tag. The
  /// relay's limit in `relay/limits.go` is raised to this in a later step
  /// (0029); until then nothing in the app sends version 4.
  static const int maxPacketSize = 65740;

  static const int _minOlmPacket = 2;

  final Aes256Gcm _aead = Aes256Gcm();

  /// [olmPacket] is `[Olm type] || Olm message` from [OlmService.encrypt].
  Future<Uint8List> seal(
    SecretKey outerKey,
    Uint8List mailboxId,
    Uint8List olmPacket,
  ) async {
    if (mailboxId.length != mailboxIdLength) {
      throw const CryptoException('Bad mailbox ID');
    }
    if (olmPacket.length < _minOlmPacket || !_knownType(olmPacket[0])) {
      throw const CryptoException('Bad Olm packet');
    }
    if (headerLength + Aes256Gcm.overhead + olmPacket.length > maxPacketSize) {
      throw const CryptoException('Message too long');
    }
    final header = Uint8List.fromList([version, ...mailboxId]);
    final locked = await _aead.encrypt(
      outerKey,
      olmPacket,
      associatedData: header,
    );
    return Uint8List.fromList([...header, ...locked]);
  }

  /// The routing pseudonym the relay delivers on.
  static Uint8List mailboxIdOf(Uint8List packet) {
    _check(packet);
    return Uint8List.fromList(packet.sublist(1, headerLength));
  }

  /// Opens the outer lock and gives `[Olm type] || Olm message`, for
  /// [OlmService.receive]. [fetchedFrom] is the mailbox the packet was
  /// fetched from; the packet must name the same one. Throws
  /// [CryptoException] with [CryptoErrorKind.corrupt] for anything else.
  Future<Uint8List> open(
    SecretKey outerKey,
    Uint8List fetchedFrom,
    Uint8List packet,
  ) async {
    if (fetchedFrom.length != mailboxIdLength) {
      throw const CryptoException('Bad mailbox ID');
    }
    _check(packet);
    var differs = 0;
    for (var i = 0; i < mailboxIdLength; i++) {
      differs |= packet[1 + i] ^ fetchedFrom[i];
    }
    if (differs != 0) {
      throw const CryptoException(
        'Packet from another mailbox',
        CryptoErrorKind.corrupt,
      );
    }
    final olmPacket = await _aead.decrypt(
      outerKey,
      Uint8List.sublistView(packet, headerLength),
      associatedData: Uint8List.sublistView(packet, 0, headerLength),
    );
    if (olmPacket.length < _minOlmPacket || !_knownType(olmPacket[0])) {
      throw const CryptoException(
        'Unknown Olm message type',
        CryptoErrorKind.corrupt,
      );
    }
    return olmPacket;
  }

  static bool _knownType(int type) => type == 0 || type == 1;

  static void _check(Uint8List packet) {
    if (packet.length < headerLength + Aes256Gcm.overhead + _minOlmPacket ||
        packet.length > maxPacketSize) {
      throw const CryptoException('Bad packet size', CryptoErrorKind.corrupt);
    }
    if (packet[0] != version) {
      throw const CryptoException(
        'Unsupported packet version',
        CryptoErrorKind.corrupt,
      );
    }
  }
}
