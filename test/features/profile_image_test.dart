// F24b, 0015 (D1): the app's own check of the picture the phone made. The
// app says that place and other information in the file do not follow, so
// anything but a plain JPEG of 256 x 256 and at most 11 000 bytes is
// refused. The remaking itself is tested on the emulator
// (integration_test/profile_image_test.dart).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/profile/profile_image.dart';

import '../support/test_jpeg.dart';

void main() {
  test('a plain JPEG of 256 x 256 passes, also with several scans and with '
      'restart marks', () {
    final plain = testJpeg();
    expect(ProfileImage.check(plain), same(plain));
    expect(
      ProfileImage.check(testJpeg(extra: jpegSegment(0xDD, [0, 8]))),
      isNotNull,
    );
    // A second scan with tables of its own, and a restart mark in the data.
    final more = [
      ...jpegSegment(0xC4, List.filled(20, 0)),
      ...jpegScan,
      0xFF,
      0xD3,
      9,
    ];
    expect(ProfileImage.check(testJpeg(afterScan: more)), isNotNull);
  });

  test('every kind of frame but the ordinary one (baseline, 0xC0) is refused '
      '(kodgranskningen 2026-12-07, finding 9)', () {
    for (var marker = 0xC0; marker <= 0xCF; marker++) {
      if (marker == 0xC4) continue; // Huffman tables, no frame
      expect(
        ProfileImage.check(testJpeg(frame: jpegFrame(marker: marker))),
        marker == 0xC0 ? isNotNull : isNull,
        reason: marker.toRadixString(16),
      );
    }
  });

  test('Exif, XMP, IPTC, a colour profile, any other application block and '
      'a comment are refused, before the picture data and after it', () {
    for (final marker in [
      0xE1, // Exif and XMP
      0xED, // IPTC
      0xE2, // a colour profile
      0xE3, 0xE4, 0xE5, 0xE6, 0xE7, 0xE8, 0xE9, 0xEA, 0xEB, 0xEC, 0xEE, 0xEF,
      0xFE, // a comment
    ]) {
      final block = jpegSegment(marker, [1, 2, 3]);
      final reason = marker.toRadixString(16);
      expect(
        ProfileImage.check(testJpeg(extra: block)),
        isNull,
        reason: reason,
      );
      expect(
        ProfileImage.check(testJpeg(afterScan: block)),
        isNull,
        reason: '$reason after the scan',
      );
      expect(
        ProfileImage.check(testJpeg(afterScan: [...block, ...jpegScan])),
        isNull,
        reason: '$reason between two scans',
      );
    }
  });

  test('nothing may follow the end, and the first block is a JFIF header '
      'without a thumbnail, once', () {
    // The end mark, then more, then an end mark again.
    expect(
      ProfileImage.check(
        testJpeg(end: const [0xFF, 0xD9, 1, 2, 3, 0xFF, 0xD9]),
      ),
      isNull,
    );
    expect(
      ProfileImage.check(testJpeg(extra: jpegJfif)),
      isNull,
      reason: 'twice',
    );
    expect(ProfileImage.check(testJpeg(afterScan: jpegJfif)), isNull);
    final jfxx = jpegSegment(0xE0, [
      0x4A,
      0x46,
      0x58,
      0x58,
      0,
      ...List.filled(9, 0),
    ]);
    expect(ProfileImage.check(testJpeg(header: jfxx)), isNull);
    final thumbnail = jpegSegment(0xE0, [
      0x4A, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 1, 1, 9, 9, 9, //
    ]);
    expect(ProfileImage.check(testJpeg(header: thumbnail)), isNull);
    final long = jpegSegment(0xE0, [
      0x4A, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0, 9, 9, 9, //
    ]);
    expect(ProfileImage.check(testJpeg(header: long)), isNull);
    // A second picture after the first.
    expect(ProfileImage.check(testJpeg(afterScan: jpegFrame())), isNull);
    // Fill bytes between the blocks.
    expect(ProfileImage.check(testJpeg(extra: const [0xFF])), isNull);
  });

  test('the size is 256 x 256 and at most 11 000 bytes', () {
    expect(ProfileImage.check(testJpeg(frame: jpegFrame(width: 257))), isNull);
    expect(ProfileImage.check(testJpeg(frame: jpegFrame(height: 255))), isNull);
    expect(
      ProfileImage.check(testJpeg(frame: jpegFrame(width: 4000, height: 3000))),
      isNull,
    );
    final plain = testJpeg().length;
    final most = testJpeg(padding: ProfileImage.maxBytes - plain);
    expect(most, hasLength(ProfileImage.maxBytes));
    expect(ProfileImage.check(most), isNotNull);
    expect(
      ProfileImage.check(testJpeg(padding: ProfileImage.maxBytes - plain + 1)),
      isNull,
    );
  });

  test('what is not a whole JPEG is refused', () {
    expect(ProfileImage.check(Uint8List(0)), isNull);
    expect(
      ProfileImage.check(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9])),
      isNull,
    );
    expect(ProfileImage.check(testJpeg(end: const [])), isNull);
    expect(ProfileImage.check(testJpeg(end: const [0xFF])), isNull);
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, ...testJpeg()]);
    expect(ProfileImage.check(png), isNull);
    // No frame, two frames, and a block that says it is longer than the file.
    expect(ProfileImage.check(testJpeg(frame: const [])), isNull);
    expect(
      ProfileImage.check(testJpeg(frame: [...jpegFrame(), ...jpegFrame()])),
      isNull,
    );
    expect(
      ProfileImage.check(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDB, 0xFF, 0xFF, 1, 0xFF, 0xD9]),
      ),
      isNull,
    );
    // A block with a length under two would never end.
    expect(
      ProfileImage.check(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDB, 0, 1, 0, 0, 0xFF, 0xD9]),
      ),
      isNull,
    );
  });
}
