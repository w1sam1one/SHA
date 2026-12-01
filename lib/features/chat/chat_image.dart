import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clean_jpeg.dart';
import '../profile/profile_image.dart';
import 'pieces.dart';

/// A picture in a chat as it is sent and kept (F26b, 0017): a JPEG that
/// the phone made from the pixels of the chosen picture, with the long
/// side at most 1 600 and at most 960 000 bytes, so that it fits in 20
/// pieces (`Pieces`).
///
/// The checks read the blocks of the file and decode nothing. A file with
/// any block but those a plain picture needs is refused (`CleanJpeg`):
/// for a picture this phone made, because the app says that place and
/// other information in the file do not follow; for a picture from a
/// contact, so that the decoder is never given Exif, a colour profile or
/// other blocks that the app's own pictures do not hold.
abstract final class ChatImage {
  /// The longest side of a picture this app makes.
  static const int maxSide = 1600;

  /// The longest side of a picture from a contact that is decoded (0017,
  /// "Mottagaren" 4).
  static const int maxReceivedSide = 2048;

  static const int maxBytes = Pieces.maxBytes;

  /// [bytes] if they are a picture this app may send, else null.
  static Uint8List? checkMade(Uint8List bytes) =>
      _within(bytes, maxSide) ? bytes : null;

  /// [bytes] if they are a picture from a contact that may be decoded and
  /// shown, else null.
  static Uint8List? checkReceived(Uint8List bytes) =>
      _within(bytes, maxReceivedSide) ? bytes : null;

  static bool _within(Uint8List bytes, int side) {
    final size = CleanJpeg.sizeOf(bytes, maxBytes: maxBytes);
    return size != null && size.width <= side && size.height <= side;
  }
}

/// Thrown when the phone could not make a picture of what was chosen, or
/// made one that [ChatImage.checkMade] refuses. Says nothing about the
/// file.
final class ChatImageException implements Exception {
  const ChatImageException();
}

abstract interface class ChatImagePlatform {
  /// Lets the user choose a picture with Android's own chooser, and gives
  /// it remade. Null if nothing was chosen.
  Future<Uint8List?> pick();

  /// A picture remade from the bytes of [original].
  Future<Uint8List> remake(Uint8List original);
}

/// [ChatImagePlatform] on Android: the same channel as the user's own
/// picture (`ProfileImageChannel.kt`), with the large shape.
final class MethodChannelChatImage implements ChatImagePlatform {
  const MethodChannelChatImage();

  static const MethodChannel _channel = MethodChannel(
    MethodChannelProfileImage.name,
  );

  @override
  Future<Uint8List?> pick() async {
    final Uint8List? made;
    try {
      made = await _channel.invokeMethod<Uint8List>('pickLarge');
    } on PlatformException {
      throw const ChatImageException();
    }
    return made == null ? null : _checked(made);
  }

  @override
  Future<Uint8List> remake(Uint8List original) async {
    final Uint8List? made;
    try {
      made = await _channel.invokeMethod<Uint8List>('remakeLarge', original);
    } on PlatformException {
      throw const ChatImageException();
    }
    if (made == null) throw const ChatImageException();
    return _checked(made);
  }

  static Uint8List _checked(Uint8List made) =>
      ChatImage.checkMade(made) ?? (throw const ChatImageException());
}

final chatImagePlatformProvider = Provider<ChatImagePlatform>(
  (ref) => const MethodChannelChatImage(),
);
