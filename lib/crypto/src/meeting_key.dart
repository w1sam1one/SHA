import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'hashing.dart';
import 'key_agreement.dart';
import 'sha_olm_service.dart';
import 'types.dart';
import 'wipe.dart';

/// OGRANSKAT (0029): the key from the meeting, exactly as written in
/// `docs/decisions/0029-motets-nyckel-som-den-byggs.md`. Nothing here may
/// change without the owner's decision (`CLAUDE.md`, "Aldrig").
///
/// One code from a meeting: `C = I || O || S` (96 bytes).
///
/// - `I` is Olm's identity key and `O` a one-time key. Both are public.
/// - `S` is the meeting's secret. It is never logged or shown.
final class MeetingCode {
  MeetingCode({
    required List<int> identityKey,
    required List<int> oneTimeKey,
    required List<int> secret,
  }) : identityKey = Uint8List.fromList(identityKey),
       oneTimeKey = Uint8List.fromList(oneTimeKey),
       secret = Uint8List.fromList(secret) {
    if (this.identityKey.length != keyLength ||
        this.oneTimeKey.length != keyLength ||
        this.secret.length != secretLength) {
      throw const CryptoException('Bad meeting code');
    }
  }

  /// Splits the 96 bytes `I || O || S`.
  factory MeetingCode.fromBytes(List<int> bytes) {
    if (bytes.length != length) {
      throw const CryptoException('Bad meeting code');
    }
    return MeetingCode(
      identityKey: bytes.sublist(0, keyLength),
      oneTimeKey: bytes.sublist(keyLength, 2 * keyLength),
      secret: bytes.sublist(2 * keyLength),
    );
  }

  static const int keyLength = 32;
  static const int secretLength = 32;
  static const int length = 2 * keyLength + secretLength;

  final Uint8List identityKey;
  final Uint8List oneTimeKey;
  final Uint8List secret;

  /// `I || O || S`.
  Uint8List get bytes =>
      Uint8List.fromList([...identityKey, ...oneTimeKey, ...secret]);

  /// Overwrites the secret.
  void destroy() => wipe(secret);
}

/// What a contact keeps from a meeting: `ikm`, `T` and which side this
/// phone is. The four keys are derived from it when they are needed.
final class MeetingSecret {
  MeetingSecret({
    required List<int> ikm,
    required List<int> transcript,
    required this.ownIsLow,
  }) : ikm = Uint8List.fromList(ikm),
       transcript = Uint8List.fromList(transcript) {
    if (this.ikm.length != ikmLength ||
        this.transcript.length != transcriptLength) {
      throw const CryptoException('Bad meeting secret');
    }
  }

  static const int ikmLength = 2 * MeetingCode.secretLength;
  static const int transcriptLength = 32;

  /// `S_low || S_high`. Secret.
  final Uint8List ikm;

  /// `T = SHA-256("SHA/v4/meeting" || C_low || C_high)`.
  final Uint8List transcript;

  /// Whether this phone's code has the low block.
  final bool ownIsLow;

  void destroy() => wipe(ikm);
}

/// The calculations of 0029 on two meeting codes. No state.
///
/// Wiping is best effort, as in `wipe.dart`: the copies this class makes of
/// a whole code are zeroed, but the lists handed to the hash functions are
/// left to the garbage collector.
final class MeetingKey {
  MeetingKey();

  static final List<int> _replyLabel = ascii.encode('SHA/v4/reply');
  static final List<int> _secretCheckLabel = ascii.encode(
    'SHA/v4/secret-check',
  );
  static final List<int> _codeLabel = ascii.encode('SHA/v4/verification-code');
  static final List<int> _meetingLabel = ascii.encode('SHA/v4/meeting');
  static final List<int> _mailboxLabel = ascii.encode('SHA/v4/mailbox');

  static const int replyMarkLength = 8;
  static const int mailboxIdLength = 16;

  final Sha256Hasher _hasher = Sha256Hasher();

  /// The reply mark `R` for a code that answers [code]: the first 8 bytes
  /// of `SHA-256("SHA/v4/reply" || C)`.
  Future<Uint8List> replyMark(MeetingCode code) async =>
      Uint8List.fromList((await replyDigest(code)).sublist(0, replyMarkLength));

  /// The whole `SHA-256("SHA/v4/reply" || C)`. The phone keeps it to know
  /// which code one of its own codes is bound to, without keeping the
  /// other code's secret.
  Future<Uint8List> replyDigest(MeetingCode code) async {
    final bytes = code.bytes;
    try {
      return await _hasher.hash([..._replyLabel, ...bytes]);
    } finally {
      wipe(bytes);
    }
  }

  /// `block(X) = I || O || SHA-256("SHA/v4/secret-check" || S)`. Public: the
  /// secret is only in it as a hash with its own label.
  Future<Uint8List> _block(MeetingCode code) async {
    final check = await _hasher.hash([..._secretCheckLabel, ...code.secret]);
    return Uint8List.fromList([
      ...code.identityKey,
      ...code.oneTimeKey,
      ...check,
    ]);
  }

  /// The 20 digits both people compare, over both whole codes ((P2), 0028).
  Future<String> verificationCode(MeetingCode own, MeetingCode peer) async {
    final ownBlock = await _block(own);
    final peerBlock = await _block(peer);
    _refuseSame(own, peer, ownBlock, peerBlock);
    final digest = await _hasher.hash([
      ..._codeLabel,
      ...X25519KeyAgreement.sortedConcat(ownBlock, peerBlock),
    ]);
    return ShaOlmService.verificationDigits(digest);
  }

  /// `ikm`, `T` and the side, from the two codes of one meeting.
  Future<MeetingSecret> combine(MeetingCode own, MeetingCode peer) async {
    final ownBlock = await _block(own);
    final peerBlock = await _block(peer);
    _refuseSame(own, peer, ownBlock, peerBlock);
    final ownIsLow = X25519KeyAgreement.compareBytes(ownBlock, peerBlock) < 0;
    final low = ownIsLow ? own : peer;
    final high = ownIsLow ? peer : own;
    final lowBytes = low.bytes;
    final highBytes = high.bytes;
    try {
      final transcript = await _hasher.hash([
        ..._meetingLabel,
        ...lowBytes,
        ...highBytes,
      ]);
      return MeetingSecret(
        ikm: [...low.secret, ...high.secret],
        transcript: transcript,
        ownIsLow: ownIsLow,
      );
    } finally {
      wipe(lowBytes);
      wipe(highBytes);
    }
  }

  /// The four keys:
  ///
  ///     key(purpose, direction) = HKDF-SHA256(ikm, salt = empty,
  ///         info = "SHA/v4/" || purpose || "/" || direction || T, 32)
  ///
  /// "L2H" is the direction from the phone with the low block. One phone's
  /// send key is the other's receive key.
  Future<SessionSecrets> keys(MeetingSecret secret) async {
    final out = secret.ownIsLow ? 'L2H' : 'H2L';
    final into = secret.ownIsLow ? 'H2L' : 'L2H';
    final ikm = ownedKey(Uint8List.fromList(secret.ikm));
    Future<SecretKeyData> expand(String purpose, String direction) async =>
        takeKey(
          await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
            secretKey: ikm,
            nonce: const <int>[],
            info: [
              ...ascii.encode('SHA/v4/$purpose/$direction'),
              ...secret.transcript,
            ],
          ),
        );
    final made = <SecretKeyData>[];
    Future<SecretKeyData> keep(String purpose, String direction) async {
      final key = await expand(purpose, direction);
      made.add(key);
      return key;
    }

    try {
      return SessionSecrets(
        sendKey: await keep('outer-key', out),
        receiveKey: await keep('outer-key', into),
        sendMailboxKey: await keep('mailbox-key', out),
        receiveMailboxKey: await keep('mailbox-key', into),
      );
    } catch (_) {
      for (final key in made) {
        key.destroy();
      }
      rethrow;
    } finally {
      ikm.destroy();
    }
  }

  /// `HMAC-SHA256(mailbox key, "SHA/v4/mailbox" || day)`, the first 16
  /// bytes. [epoch] is the day number ([WireFormat.epochOf]), written as 8
  /// bytes big-endian.
  Future<Uint8List> mailboxId(SecretKey mailboxKey, int epoch) async {
    if (epoch < 0) {
      throw const CryptoException('Bad day');
    }
    final day = ByteData(8)..setUint64(0, epoch);
    final mac = await _hasher.hmac(mailboxKey, [
      ..._mailboxLabel,
      ...day.buffer.asUint8List(),
    ]);
    return Uint8List.fromList(mac.sublist(0, mailboxIdLength));
  }

  /// A code with the phone's own identity key is refused. Two blocks with
  /// different identity keys cannot be equal; the second check only keeps
  /// "low" and "high" defined if the first is ever changed.
  static void _refuseSame(
    MeetingCode own,
    MeetingCode peer,
    Uint8List ownBlock,
    Uint8List peerBlock,
  ) {
    if (X25519KeyAgreement.compareBytes(own.identityKey, peer.identityKey) ==
            0 ||
        X25519KeyAgreement.compareBytes(ownBlock, peerBlock) == 0) {
      throw const CryptoException('Cannot meet yourself');
    }
  }
}
