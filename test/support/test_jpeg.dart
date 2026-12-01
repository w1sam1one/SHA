// A JPEG as `ProfileImage.check` reads it (F24b): the blocks, some picture
// data and the end. Not a picture a decoder could show.
import 'dart:typed_data';

List<int> jpegSegment(int marker, List<int> payload) => [
  0xFF,
  marker,
  (payload.length + 2) >> 8,
  (payload.length + 2) & 0xFF,
  ...payload,
];

List<int> jpegFrame({int width = 256, int height = 256, int marker = 0xC0}) =>
    jpegSegment(marker, [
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

final List<int> jpegJfif = jpegSegment(0xE0, [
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
  ...jpegSegment(0xDB, List.filled(65, 1)),
  ...jpegSegment(0xC4, List.filled(20, 0)),
];
final List<int> jpegScan = [
  ...jpegSegment(0xDA, [3, 1, 0, 2, 0x11, 3, 0x11, 0, 63, 0]),
  1,
  2,
  3,
  0xFF,
  0x00,
  4,
];

/// The blocks, the picture data ([padding] more bytes of it), the end.
Uint8List testJpeg({
  List<int>? header,
  List<int> extra = const [],
  List<int>? frame,
  List<int> afterScan = const [],
  List<int> end = const [0xFF, 0xD9],
  int padding = 0,
}) => Uint8List.fromList([
  0xFF,
  0xD8,
  ...header ?? jpegJfif,
  ...extra,
  ..._tables,
  ...frame ?? jpegFrame(),
  ...jpegScan,
  ...List.filled(padding, 7),
  ...afterScan,
  ...end,
]);
