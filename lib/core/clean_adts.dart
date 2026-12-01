import 'dart:typed_data';

/// Sound as this app records it (F27, 0018 (K1)): AAC LC, one channel,
/// 16 kHz, as ADTS frames with no checksum and one block each, and
/// nothing else in the file.
///
/// The check reads the 7-byte header of every frame and decodes nothing.
/// It is the app's own promise for what it sends, and for sound from a
/// contact it keeps anything but such frames away from the phone's
/// decoder.
abstract final class CleanAdts {
  static const int sampleRate = 16000;

  /// The samples in one frame of AAC LC.
  static const int samplesPerFrame = 1024;

  static const int _header = 7;

  /// How long the sound in [b] is, or null if [b] is empty, longer than
  /// [maxBytes], or anything but whole frames of the kind above.
  static Duration? durationOf(Uint8List b, {required int maxBytes}) {
    if (b.isEmpty || b.length > maxBytes) return null;
    var at = 0;
    var frames = 0;
    while (at < b.length) {
      if (b.length - at < _header) return null;
      // The sync word, MPEG-4, layer 0, no checksum.
      if (b[at] != 0xFF || b[at + 1] != 0xF1) return null;
      // AAC LC, 16 kHz (index 8), the private bit unset, and the high bit
      // of the channel number.
      if (b[at + 2] != 0x60) return null;
      // One channel, and the four bits after it unset.
      if (b[at + 3] & 0xFC != 0x40) return null;
      // One block in the frame.
      if (b[at + 6] & 0x03 != 0) return null;
      final length =
          ((b[at + 3] & 0x03) << 11) | (b[at + 4] << 3) | (b[at + 5] >> 5);
      if (length <= _header || length > b.length - at) return null;
      at += length;
      frames++;
    }
    return Duration(
      microseconds: frames * samplesPerFrame * 1000000 ~/ sampleRate,
    );
  }
}
