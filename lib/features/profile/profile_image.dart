import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The user's own picture as it is kept and sent (F24b, 0015 (D1)): a JPEG
/// of 256 x 256 that the phone made from the pixels of the chosen picture,
/// at most 11 000 bytes, so that the profile fits in one packet of the
/// size 16 384.
///
/// [check] is the app's own control of what the phone made. The app says
/// that place and other information in the file do not follow, so a file
/// that holds anything but the picture is refused here, whatever a phone's
/// own code writes.
abstract final class ProfileImage {
  static const int side = 256;
  static const int maxBytes = 11000;

  /// [bytes] if they are a picture as described above, else null.
  static Uint8List? check(Uint8List bytes) => _isClean(bytes) ? bytes : null;

  /// Walks the JPEG's segments up to the picture data. Allowed before it:
  /// APP0 (JFIF), APP2 (a colour profile), the tables and one frame header
  /// with the right size. Refused: APP1 (Exif with place, time and camera,
  /// and XMP), APP13 (IPTC and Photoshop), every other APPn, and comments.
  static bool _isClean(Uint8List b) {
    if (b.length > maxBytes || b.length < 4) return false;
    if (b[0] != 0xFF || b[1] != 0xD8) return false;
    if (b[b.length - 2] != 0xFF || b[b.length - 1] != 0xD9) return false;
    var i = 2;
    var frames = 0;
    while (true) {
      if (i + 4 > b.length || b[i] != 0xFF) return false;
      final marker = b[i + 1];
      final length = (b[i + 2] << 8) | b[i + 3];
      if (length < 2 || i + 2 + length > b.length) return false;
      final isFrame =
          marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 && // Huffman tables
          marker != 0xC8 &&
          marker != 0xCC; // arithmetic conditioning
      if (isFrame) {
        if (length < 8) return false;
        final height = (b[i + 5] << 8) | b[i + 6];
        final width = (b[i + 7] << 8) | b[i + 8];
        if (width != side || height != side) return false;
        frames++;
      } else if (marker == 0xDA) {
        // Start of scan: the picture data follows.
        return frames == 1;
      } else if (!_allowed.contains(marker)) {
        return false;
      }
      i += 2 + length;
    }
  }

  static const Set<int> _allowed = {
    0xE0, // APP0, JFIF
    0xE2, // APP2, a colour profile
    0xDB, // quantisation tables
    0xC4, // Huffman tables
    0xDD, // restart interval
  };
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
