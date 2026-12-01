// F24b, 0015 (D1): the app's own check of the picture the phone made. The
// app says that place and other information in the file do not follow, so
// anything but a plain JPEG of 256 x 256 and at most 11 000 bytes is
// refused. The remaking itself is tested on the emulator
// (integration_test/profile_image_test.dart).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/profile/profile_image.dart';

List<int> _segment(int marker, List<int> payload) => [
  0xFF,
  marker,
  (payload.length + 2) >> 8,
  (payload.length + 2) & 0xFF,
  ...payload,
];

List<int> _frame({int width = 256, int height = 256, int marker = 0xC0}) =>
    _segment(marker, [
      8,
      height >> 8,
      height & 0xFF,
      width >> 8,
      width & 0xFF,
      3,
      1,
      0x22,
      0,
      2,
      0x11,
      1,
      3,
      0x11,
      1,
    ]);

final _jfif = _segment(0xE0, [
  0x4A,
  0x46,
  0x49,
  0x46,
  0,
  1,
  1,
  0,
  0,
  1,
  0,
  1,
  0,
  0,
]);
final _tables = [
  ..._segment(0xDB, List.filled(65, 1)),
  ..._segment(0xC4, List.filled(20, 0)),
];
final _scan = [
  ..._segment(0xDA, [3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0]),
  1,
  2,
  3,
  0xFF,
  0x00,
  4,
];

/// A JPEG as the check reads it: the blocks, the picture data, the end.
Uint8List _jpeg({
  List<int>? header,
  List<int> extra = const [],
  List<int>? frame,
  List<int> afterScan = const [],
  List<int> end = const [0xFF, 0xD9],
  int padding = 0,
}) => Uint8List.fromList([
  0xFF,
  0xD8,
  ...header ?? _jfif,
  ...extra,
  ..._tables,
  ...frame ?? _frame(),
  ..._scan,
  ...List.filled(padding, 7),
  ...afterScan,
  ...end,
]);

void main() {
  test('a plain JPEG of 256 x 256 passes, also progressive with several '
      'scans, and with restart marks', () {
    final plain = _jpeg();
    expect(ProfileImage.check(plain), same(plain));
    expect(ProfileImage.check(_jpeg(frame: _frame(marker: 0xC2))), isNotNull);
    expect(ProfileImage.check(_jpeg(extra: _segment(0xDD, [0, 8]))), isNotNull);
    // A second scan with tables of its own, and a restart mark in the data.
    final more = [
      ..._segment(0xC4, List.filled(20, 0)),
      ..._scan,
      0xFF,
      0xD3,
      9,
    ];
    expect(ProfileImage.check(_jpeg(afterScan: more)), isNotNull);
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
      final block = _segment(marker, [1, 2, 3]);
      final reason = marker.toRadixString(16);
      expect(ProfileImage.check(_jpeg(extra: block)), isNull, reason: reason);
      expect(
        ProfileImage.check(_jpeg(afterScan: block)),
        isNull,
        reason: '$reason after the scan',
      );
      expect(
        ProfileImage.check(_jpeg(afterScan: [...block, ..._scan])),
        isNull,
        reason: '$reason between two scans',
      );
    }
  });

  test('nothing may follow the end, and the first block is a JFIF header '
      'without a thumbnail, once', () {
    // The end mark, then more, then an end mark again.
    expect(
      ProfileImage.check(_jpeg(end: const [0xFF, 0xD9, 1, 2, 3, 0xFF, 0xD9])),
      isNull,
    );
    expect(ProfileImage.check(_jpeg(extra: _jfif)), isNull, reason: 'twice');
    expect(ProfileImage.check(_jpeg(afterScan: _jfif)), isNull);
    final jfxx = _segment(0xE0, [
      0x4A,
      0x46,
      0x58,
      0x58,
      0,
      ...List.filled(9, 0),
    ]);
    expect(ProfileImage.check(_jpeg(header: jfxx)), isNull);
    final thumbnail = _segment(0xE0, [
      0x4A, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 1, 1, 9, 9, 9, //
    ]);
    expect(ProfileImage.check(_jpeg(header: thumbnail)), isNull);
    final long = _segment(0xE0, [
      0x4A, 0x46, 0x49, 0x46, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0, 9, 9, 9, //
    ]);
    expect(ProfileImage.check(_jpeg(header: long)), isNull);
    // A second picture after the first.
    expect(ProfileImage.check(_jpeg(afterScan: _frame())), isNull);
    // Fill bytes between the blocks.
    expect(ProfileImage.check(_jpeg(extra: const [0xFF])), isNull);
  });

  test('the size is 256 x 256 and at most 11 000 bytes', () {
    expect(ProfileImage.check(_jpeg(frame: _frame(width: 257))), isNull);
    expect(ProfileImage.check(_jpeg(frame: _frame(height: 255))), isNull);
    expect(
      ProfileImage.check(_jpeg(frame: _frame(width: 4000, height: 3000))),
      isNull,
    );
    final plain = _jpeg().length;
    final most = _jpeg(padding: ProfileImage.maxBytes - plain);
    expect(most, hasLength(ProfileImage.maxBytes));
    expect(ProfileImage.check(most), isNotNull);
    expect(
      ProfileImage.check(_jpeg(padding: ProfileImage.maxBytes - plain + 1)),
      isNull,
    );
  });

  test('what is not a whole JPEG is refused', () {
    expect(ProfileImage.check(Uint8List(0)), isNull);
    expect(
      ProfileImage.check(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9])),
      isNull,
    );
    expect(ProfileImage.check(_jpeg(end: const [])), isNull);
    expect(ProfileImage.check(_jpeg(end: const [0xFF])), isNull);
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, ..._jpeg()]);
    expect(ProfileImage.check(png), isNull);
    // No frame, two frames, and a block that says it is longer than the file.
    expect(ProfileImage.check(_jpeg(frame: const [])), isNull);
    expect(
      ProfileImage.check(_jpeg(frame: [..._frame(), ..._frame()])),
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
