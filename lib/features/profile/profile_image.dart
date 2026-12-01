import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The user's own picture as it is kept and sent (F24b, 0015 (D1)): a JPEG
/// of 256 x 256 that the phone made from the pixels of the chosen picture,
/// at most 11 000 bytes, so that the profile fits in one packet of the
/// size 16 384.
///
/// [check] is the app's own control of what the phone made. The app says
/// that place and other information in the file do not follow, so a file
/// with any block but those a plain picture needs is refused here,
/// whatever a phone's own code writes. It cannot see into the picture data
/// or the tables themselves: those come from the phone's own writer, which
/// is given pixels only.
abstract final class ProfileImage {
  static const int side = 256;
  static const int maxBytes = 11000;

  /// [bytes] if they are a picture as described above, else null.
  static Uint8List? check(Uint8List bytes) => _isClean(bytes) ? bytes : null;

  /// Walks the whole JPEG, block by block. Allowed: one APP0 that is a
  /// JFIF header without a thumbnail, the tables, one frame header with
  /// the right size, the scans with their picture data, and the end mark
  /// as the last two bytes. Refused: APP1 (Exif with place, time and
  /// camera, and XMP), APP13 (IPTC and Photoshop), every other APPn (also
  /// a colour profile), comments, a second picture, and anything between
  /// the blocks or after the end.
  static bool _isClean(Uint8List b) {
    if (b.length > maxBytes || b.length < 4) return false;
    if (b[0] != 0xFF || b[1] != 0xD8) return false;
    var i = 2;
    var frames = 0;
    var headers = 0;
    var scans = 0;
    while (true) {
      if (i + 2 > b.length || b[i] != 0xFF) return false;
      final marker = b[i + 1];
      if (marker == 0xD9) {
        // The end: after a scan, and nothing behind it.
        return scans > 0 && i + 2 == b.length;
      }
      if (i + 4 > b.length) return false;
      final length = (b[i + 2] << 8) | b[i + 3];
      if (length < 2 || i + 2 + length > b.length) return false;
      final next = i + 2 + length;
      if (marker == 0xE0) {
        if (++headers > 1 || scans > 0 || !_isJfif(b, i + 4, length - 2)) {
          return false;
        }
        i = next;
      } else if (_isFrame(marker)) {
        if (++frames > 1 || scans > 0 || length < 8) return false;
        final height = (b[i + 5] << 8) | b[i + 6];
        final width = (b[i + 7] << 8) | b[i + 8];
        if (width != side || height != side) return false;
        i = next;
      } else if (marker == 0xDA) {
        if (frames != 1) return false;
        scans++;
        // The picture data: up to the next mark that is not a stuffed
        // 0xFF or a restart mark.
        i = next;
        while (true) {
          if (i + 2 > b.length) return false;
          if (b[i] != 0xFF) {
            i++;
          } else if (b[i + 1] == 0x00 || (b[i + 1] & 0xF8) == 0xD0) {
            i += 2;
          } else {
            break;
          }
        }
      } else if (_tables.contains(marker)) {
        i = next;
      } else {
        return false;
      }
    }
  }

  static bool _isFrame(int marker) =>
      marker >= 0xC0 &&
      marker <= 0xCF &&
      marker != 0xC4 && // Huffman tables
      marker != 0xC8 &&
      marker != 0xCC; // arithmetic conditioning

  /// "JFIF", a version, a density and a thumbnail of 0 x 0: 14 bytes.
  static bool _isJfif(Uint8List b, int at, int length) =>
      length == 14 &&
      b[at] == 0x4A &&
      b[at + 1] == 0x46 &&
      b[at + 2] == 0x49 &&
      b[at + 3] == 0x46 &&
      b[at + 4] == 0 &&
      b[at + 12] == 0 &&
      b[at + 13] == 0;

  static const Set<int> _tables = {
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
