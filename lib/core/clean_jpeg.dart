import 'dart:typed_data';

/// The app's own reading of a JPEG that holds a picture and nothing else
/// (F24b, F26b). The app says that place and other information in the
/// file do not follow, so a file with any block but those a plain picture
/// needs is refused here, whatever a phone's own code writes. It cannot
/// see into the picture data or the tables themselves.
abstract final class CleanJpeg {
  /// The size the frame header of [b] says, if [b] is a clean JPEG of at
  /// most [maxBytes] bytes, else null. Nothing is decoded.
  ///
  /// Walks the whole JPEG, block by block. Allowed: one APP0 that is a
  /// JFIF header without a thumbnail, the tables, one baseline frame header
  /// with its size, the scans with their picture data, and the end mark
  /// as the last two bytes. Refused: APP1 (Exif with place, time and
  /// camera, and XMP), APP13 (IPTC and Photoshop), every other APPn (also
  /// a colour profile), every other kind of frame, comments, a second picture, and anything between
  /// the blocks or after the end.
  static ({int width, int height})? sizeOf(
    Uint8List b, {
    required int maxBytes,
  }) {
    if (b.length > maxBytes || b.length < 4) return null;
    if (b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    var frames = 0;
    var headers = 0;
    var scans = 0;
    var width = 0;
    var height = 0;
    while (true) {
      if (i + 2 > b.length || b[i] != 0xFF) return null;
      final marker = b[i + 1];
      if (marker == 0xD9) {
        // The end: after a scan, and nothing behind it.
        if (scans == 0 || i + 2 != b.length) return null;
        return (width: width, height: height);
      }
      if (i + 4 > b.length) return null;
      final length = (b[i + 2] << 8) | b[i + 3];
      if (length < 2 || i + 2 + length > b.length) return null;
      final next = i + 2 + length;
      if (marker == 0xE0) {
        if (++headers > 1 || scans > 0 || !_isJfif(b, i + 4, length - 2)) {
          return null;
        }
        i = next;
      } else if (marker == _baseline) {
        if (++frames > 1 || scans > 0 || length < 8) return null;
        height = (b[i + 5] << 8) | b[i + 6];
        width = (b[i + 7] << 8) | b[i + 8];
        // A height of 0 means "said later" (DNL), which is not allowed.
        if (width < 1 || height < 1) return null;
        i = next;
      } else if (marker == 0xDA) {
        if (frames != 1) return null;
        scans++;
        // The picture data: up to the next mark that is not a stuffed
        // 0xFF or a restart mark.
        i = next;
        while (true) {
          if (i + 2 > b.length) return null;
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
        return null;
      }
    }
  }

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

  /// The frame header of an ordinary (baseline) JPEG, the only kind the
  /// phone's own code writes (integration_test/chat_image_test.dart). A
  /// contact's progressive, lossless or arithmetic-coded picture would only
  /// reach less used parts of the decoder (kodgranskningen 2026-12-07,
  /// finding 9).
  static const int _baseline = 0xC0;

  static const Set<int> _tables = {
    0xDB, // quantisation tables
    0xC4, // Huffman tables
    0xDD, // restart interval
  };
}
