import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clean_jpeg.dart';

/// The user's own picture as it is kept and sent (F24b, 0015 (D1)): a JPEG
/// of 256 x 256 that the phone made from the pixels of the chosen picture,
/// at most 11 000 bytes, so that the profile fits in one packet of the
/// size 16 384.
///
/// [check] is the app's own control of what the phone made: a file with
/// any block but those a plain picture needs is refused (`CleanJpeg`).
abstract final class ProfileImage {
  static const int side = 256;
  static const int maxBytes = 11000;

  /// [bytes] if they are a picture as described above, else null.
  static Uint8List? check(Uint8List bytes) {
    final size = CleanJpeg.sizeOf(bytes, maxBytes: maxBytes);
    return size == (width: side, height: side) ? bytes : null;
  }
}

/// Thrown when the phone could not make a picture of what was chosen, or
/// made one that [ProfileImage.check] refuses. Says nothing about the file.
final class ProfileImageException implements Exception {
  const ProfileImageException();
}

abstract interface class ProfileImagePlatform {
  /// Lets the user choose a picture with Android's own chooser, and gives
  /// it remade. Null if nothing was chosen.
  Future<Uint8List?> pick();

  /// A picture remade from the bytes of [original].
  Future<Uint8List> remake(Uint8List original);
}

/// [ProfileImagePlatform] on Android (`ProfileImageChannel.kt`).
final class MethodChannelProfileImage implements ProfileImagePlatform {
  const MethodChannelProfileImage();

  /// `ProfileImageChannel.NAME`.
  static const String name = 'se.sha.sha/profile_image';

  static const MethodChannel _channel = MethodChannel(name);

  @override
  Future<Uint8List?> pick() async {
    final Uint8List? made;
    try {
      made = await _channel.invokeMethod<Uint8List>('pick');
    } on PlatformException {
      throw const ProfileImageException();
    }
    return made == null ? null : _checked(made);
  }

  @override
  Future<Uint8List> remake(Uint8List original) async {
    final Uint8List? made;
    try {
      made = await _channel.invokeMethod<Uint8List>('remake', original);
    } on PlatformException {
      throw const ProfileImageException();
    }
    if (made == null) throw const ProfileImageException();
    return _checked(made);
  }

  static Uint8List _checked(Uint8List made) =>
      ProfileImage.check(made) ?? (throw const ProfileImageException());
}

final profileImagePlatformProvider = Provider<ProfileImagePlatform>(
  (ref) => const MethodChannelProfileImage(),
);
