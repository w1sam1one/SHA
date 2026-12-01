import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../crypto/crypto.dart';
import '../contacts/contacts_store.dart';
import 'chat_image.dart';
import 'message_store.dart';
import 'pieces.dart';
import 'voice_clip.dart';

/// The bytes of the files in the chats (0017): read from the vault when
/// they are shown.
///
/// A file that is not kept as history (the settings say "Spara inte")
/// leaves the vault when it has been sent or shown. The chat keeps what
/// it shows until the app is closed, so such a file is held here, in
/// memory only, from just before it leaves the vault.
///
/// OGRANSKAT (0017).
class ChatFiles {
  ChatFiles(this._crypto);

  final CryptoService _crypto;
  final Map<String, Map<String, Uint8List>> _held = {};

  /// The bytes of the file that [message] is, or null if they are gone or
  /// cannot be read. A received file is checked again
  /// ([ChatImage.checkReceived], [VoiceClip.check]) before it is given
  /// out to be decoded.
  Future<Uint8List?> bytes(Contact contact, ChatMessage message) async {
    final file = message.file;
    final peer = contact.olm?.identityKey;
    if (file == null || file.problem != null || peer == null) return null;
    final held = _held[contact.id]?[message.id];
    final bytes =
        held ??
        await _crypto.olm.fileBytes(peer, file.id, outgoing: message.outgoing);
    if (bytes == null) return null;
    if (message.outgoing) return bytes;
    return switch (file.kind) {
      PieceKind.image => ChatImage.checkReceived(bytes),
      PieceKind.voice => VoiceClip.check(bytes) == null ? null : bytes,
    };
  }

  /// Reads the file [fileId] into memory, if it is not there, so that the
  /// chat can still show it after it has left the vault.
  Future<void> hold(
    Contact contact,
    String fileId, {
    required bool outgoing,
  }) async {
    final peer = contact.olm?.identityKey;
    if (peer == null) return;
    final id = ChatMessage.fileMessageId(fileId, outgoing: outgoing);
    if (_held[contact.id]?.containsKey(id) ?? false) return;
    final bytes = await _crypto.olm.fileBytes(peer, fileId, outgoing: outgoing);
    if (bytes != null) {
      _held.putIfAbsent(contact.id, () => {})[id] = bytes;
    }
  }

  /// A removed contact's files leave the memory too (F17).
  void forgetContact(String contactId) => _held.remove(contactId);

  /// "Radera alla chattar" (F17).
  void forgetAll() => _held.clear();
}

final chatFilesProvider = Provider<ChatFiles>(
  (ref) => ChatFiles(ref.watch(cryptoServiceProvider)),
);
