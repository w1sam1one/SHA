import 'dart:typed_data';

/// A voice message of [frames] frames that `VoiceClip.check` accepts: 64
/// milliseconds and 320 bytes a frame. No decoder can play it.
Uint8List testClip(int frames) {
  const length = 320;
  final bytes = Uint8List(frames * length);
  for (var i = 0; i < frames; i++) {
    bytes.setAll(i * length, [
      0xFF,
      0xF1,
      0x60,
      0x40 | (length >> 11),
      (length >> 3) & 0xFF,
      ((length & 7) << 5) | 0x1F,
      0xFC,
    ]);
    for (var j = 7; j < length; j++) {
      bytes[i * length + j] = (i + j) & 0xFF;
    }
  }
  return bytes;
}
