// F27 in docs/ROADMAP.md, 0018 (K1), (L1): the app's own check of a voice
// message. Only whole ADTS frames of AAC LC, one channel at 16 kHz, with
// no checksum and one block each, and at most 960 000 bytes.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/clean_adts.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/chat/voice_clip.dart';

/// One frame as `VoiceChannel.kt` writes it, [length] bytes with the
/// header.
List<int> frame([int length = 263]) => [
  0xFF,
  0xF1,
  0x60,
  0x40 | (length >> 11),
  (length >> 3) & 0xFF,
  ((length & 7) << 5) | 0x1F,
  0xFC,
  ...List.filled(length - 7, 0x5A),
];

Uint8List clip(int frames, [int length = 263]) =>
    Uint8List.fromList([for (var i = 0; i < frames; i++) ...frame(length)]);

/// [frames] frames, with byte [at] of the last header changed by [change].
Uint8List changed(int at, int Function(int) change, {int frames = 3}) {
  final bytes = clip(frames);
  final i = (frames - 1) * 263 + at;
  bytes[i] = change(bytes[i]);
  return bytes;
}

void main() {
  test('the limit is the largest file that fits in 20 pieces', () {
    expect(VoiceClip.maxBytes, 960000);
    expect(VoiceClip.maxBytes, Pieces.maxBytes);
  });

  test('whole frames are a voice message, and its length is counted from '
      'the frames: 1 024 samples each at 16 kHz', () {
    expect(VoiceClip.check(clip(1)), const Duration(milliseconds: 64));
    expect(VoiceClip.check(clip(125)), const Duration(seconds: 8));
    // Frames of different lengths, as an encoder writes them.
    final mixed = Uint8List.fromList([
      ...frame(8),
      ...frame(300),
      ...frame(2049),
    ]);
    expect(VoiceClip.check(mixed), const Duration(milliseconds: 192));
  });

  test('nothing, and a file over the limit, are refused', () {
    expect(VoiceClip.check(Uint8List(0)), isNull);
    // 3 000 frames of 320 bytes are exactly 960 000.
    expect(VoiceClip.check(clip(3000, 320)), isNotNull);
    expect(
      VoiceClip.check(Uint8List.fromList([...clip(3000, 320), ...frame(8)])),
      isNull,
    );
    expect(CleanAdts.durationOf(clip(2), maxBytes: 525), isNull);
    expect(CleanAdts.durationOf(clip(2), maxBytes: 526), isNotNull);
  });

  test('anything before, between or after the frames is refused', () {
    expect(VoiceClip.check(Uint8List.fromList([0, ...clip(2)])), isNull);
    expect(VoiceClip.check(Uint8List.fromList([...clip(2), 0])), isNull);
    expect(
      VoiceClip.check(Uint8List.fromList([...frame(), 0, 0, ...frame()])),
      isNull,
    );
    // An ID3 tag, as a music file may start with.
    expect(
      VoiceClip.check(
        Uint8List.fromList([0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0, ...clip(2)]),
      ),
      isNull,
    );
  });

  test('a frame cut short, and a length that is no frame, are refused', () {
    final whole = clip(3);
    for (var cut = 1; cut < 263; cut += 37) {
      expect(
        VoiceClip.check(Uint8List.sublistView(whole, 0, whole.length - cut)),
        isNull,
        reason: '$cut bytes short',
      );
    }
    // A header and nothing after it, and a length shorter than the header.
    expect(VoiceClip.check(Uint8List.fromList(frame(7))), isNull);
    expect(VoiceClip.check(Uint8List.fromList(frame(7).sublist(0, 6))), isNull);
    final short = Uint8List.fromList([...frame(8), ...frame(8)]);
    short[4] = 0; // the length now says 0
    expect(VoiceClip.check(short), isNull);
  });

  test('every other kind of frame is refused: each field of the header '
      'must be the one the app writes', () {
    // The sync word.
    expect(VoiceClip.check(changed(0, (_) => 0xFE)), isNull);
    // MPEG-2, another layer, and a checksum.
    expect(VoiceClip.check(changed(1, (_) => 0xF9)), isNull);
    expect(VoiceClip.check(changed(1, (_) => 0xF3)), isNull);
    expect(VoiceClip.check(changed(1, (_) => 0xF0)), isNull);
    // Another kind of AAC (Main, SSR and LTP), another rate (44,1 and
    // 8 kHz), and the private bit.
    expect(VoiceClip.check(changed(2, (_) => 0x20)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0xA0)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0xE0)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0x50)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0x6C)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0x62)), isNull);
    // Two channels, eight channels, and the channel number given in the
    // sound itself (0).
    expect(VoiceClip.check(changed(3, (b) => (b & 0x3F) | 0x80)), isNull);
    expect(VoiceClip.check(changed(2, (_) => 0x61)), isNull);
    expect(VoiceClip.check(changed(3, (b) => b & 0x3F)), isNull);
    // The four bits after the channel.
    for (final bit in [0x20, 0x10, 0x08, 0x04]) {
      expect(VoiceClip.check(changed(3, (b) => b | bit)), isNull);
    }
    // More than one block in the frame.
    expect(VoiceClip.check(changed(6, (b) => b | 0x01)), isNull);
    expect(VoiceClip.check(changed(6, (b) => b | 0x02)), isNull);
    // The same in the first frame.
    final first = clip(3);
    first[2] = 0x50;
    expect(VoiceClip.check(first), isNull);
  });

  test('the fullness bits may be anything: another phone writes them '
      'differently', () {
    final bytes = clip(2);
    bytes[5] = bytes[5] & 0xE0;
    bytes[6] = 0x00;
    expect(VoiceClip.check(bytes), isNotNull);
  });
}
