// F26b, 0017: the app's own check of a picture in a chat, the one the
// phone made before it is sent and the one from a contact before it is
// decoded. The blocks themselves are tested in profile_image_test.dart
// (the same `CleanJpeg`); the remaking is tested on the emulator
// (integration_test/chat_image_test.dart).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/core/clean_jpeg.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/chat/pieces.dart';

import '../support/test_jpeg.dart';

Uint8List _sized(int width, int height) => testJpeg(
  frame: jpegFrame(width: width, height: height),
);

void main() {
  test('the size is what the frame header says', () {
    expect(CleanJpeg.sizeOf(_sized(1600, 900), maxBytes: 100000), (
      width: 1600,
      height: 900,
    ));
    expect(CleanJpeg.sizeOf(_sized(1, 65535), maxBytes: 100000), (
      width: 1,
      height: 65535,
    ));
  });

  test('a side of 0 is refused: the size may not be said later', () {
    expect(CleanJpeg.sizeOf(_sized(0, 10), maxBytes: 100000), isNull);
    expect(CleanJpeg.sizeOf(_sized(10, 0), maxBytes: 100000), isNull);
    expect(ChatImage.checkMade(_sized(10, 0)), isNull);
    expect(ChatImage.checkReceived(_sized(0, 10)), isNull);
  });

  test('a picture to send has no side over 1 600, in any shape', () {
    for (final (width, height) in [
      (1600, 1600),
      (1600, 1),
      (1, 1600),
      (3, 2),
    ]) {
      final picture = _sized(width, height);
      expect(
        ChatImage.checkMade(picture),
        same(picture),
        reason: '$width x $height',
      );
    }
    expect(ChatImage.checkMade(_sized(1601, 100)), isNull);
    expect(ChatImage.checkMade(_sized(100, 1601)), isNull);
  });

  test('a picture from a contact has no side over 2 048', () {
    for (final (width, height) in [(2048, 2048), (1601, 100), (1, 2048)]) {
      final picture = _sized(width, height);
      expect(
        ChatImage.checkReceived(picture),
        same(picture),
        reason: '$width x $height',
      );
    }
    expect(ChatImage.checkReceived(_sized(2049, 100)), isNull);
    expect(ChatImage.checkReceived(_sized(100, 2049)), isNull);
    expect(ChatImage.checkReceived(_sized(10000, 10000)), isNull);
  });

  test('at most 960 000 bytes, the largest file in pieces', () {
    expect(ChatImage.maxBytes, Pieces.maxBytes);
    final plain = testJpeg().length;
    final most = testJpeg(padding: ChatImage.maxBytes - plain);
    expect(most, hasLength(960000));
    expect(ChatImage.checkMade(most), isNotNull);
    expect(ChatImage.checkReceived(most), isNotNull);
    final over = testJpeg(padding: ChatImage.maxBytes - plain + 1);
    expect(ChatImage.checkMade(over), isNull);
    expect(ChatImage.checkReceived(over), isNull);
  });

  test('Exif, a colour profile, a comment and what is no JPEG are refused, '
      'to send and from a contact', () {
    for (final bad in [
      testJpeg(extra: jpegSegment(0xE1, [1, 2, 3])),
      testJpeg(extra: jpegSegment(0xE2, [1, 2, 3])),
      testJpeg(extra: jpegSegment(0xFE, [1, 2, 3])),
      testJpeg(afterScan: jpegSegment(0xE1, [1, 2, 3])),
      testJpeg(end: const [0xFF, 0xD9, 1]),
      testJpeg(end: const []),
      Uint8List(0),
      Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, ...testJpeg()]),
    ]) {
      expect(ChatImage.checkMade(bad), isNull);
      expect(ChatImage.checkReceived(bad), isNull);
    }
  });
}
