// F26b in docs/ROADMAP.md, 0017 ("Avsändaren" 2): on the emulator, Android
// makes a new picture for a chat from a chosen one
// (android/app/src/main/kotlin/se/sha/sha/profile/ProfileImageChannel.kt).
// The new file is the whole picture, turned the way the original said,
// with the long side at most 1 600 and at most 960 000 bytes, and holds
// nothing of the original's Exif, XMP or IPTC. The chooser itself
// (`pick`) needs a person and is not run here.
//
//     flutter test integration_test/chat_image_test.dart -d <emulator>
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sha/core/clean_jpeg.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/profile/profile_image.dart';

import 'profile_image_fixtures.dart';

const _platform = MethodChannelChatImage();

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

/// The colour at ([x], [y]) as (red, green, blue).
Future<(int, int, int)> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * image.width + x) * 4;
  return (data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
}

Matcher _near((int, int, int) colour) => predicate<(int, int, int)>(
  (p) =>
      (p.$1 - colour.$1).abs() < 40 &&
      (p.$2 - colour.$2).abs() < 40 &&
      (p.$3 - colour.$3).abs() < 40,
  'near $colour',
);

const _red = (220, 30, 30);
const _green = (30, 180, 30);
const _blue = (30, 30, 220);
const _yellow = (230, 220, 40);

/// The blocks of [jpeg] before the picture data, as "mark:length", to
/// show what the phone wrote when the app's check refuses it.
String _blocks(Uint8List jpeg) {
  final out = <String>['${jpeg.length} bytes'];
  var i = 2;
  while (i + 4 <= jpeg.length && jpeg[i] == 0xFF && jpeg[i + 1] != 0xDA) {
    final length = (jpeg[i + 2] << 8) | jpeg[i + 3];
    out.add('${jpeg[i + 1].toRadixString(16)}:$length');
    i += 2 + length;
  }
  return out.join(' ');
}

bool _holds(Uint8List bytes, String text) =>
    latin1.decode(bytes).contains(text);

/// A PNG of [width] x [height] where [colour] gives each pixel.
Future<Uint8List> _png(
  int width,
  int height,
  (int, int, int) Function(int x, int y) colour,
) async {
  final pixels = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final (r, g, b) = colour(x, y);
      final i = (y * width + x) * 4;
      pixels[i] = r;
      pixels[i + 1] = g;
      pixels[i + 2] = b;
      pixels[i + 3] = 255;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final frame = await (await descriptor.instantiateCodec()).getNextFrame();
  return (await frame.image.toByteData(format: ui.ImageByteFormat.png))!.buffer
      .asUint8List();
}

({int width, int height}) _size(Uint8List jpeg) =>
    CleanJpeg.sizeOf(jpeg, maxBytes: ChatImage.maxBytes)!;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('what Android writes for a large picture is a file the app '
      'accepts', () async {
    // Asked for without the app's own check, so that a refusal says which
    // blocks the phone wrote.
    final made = (await const MethodChannel(MethodChannelProfileImage.name)
        .invokeMethod<Uint8List>('remakeLarge', pngWithText))!;
    expect(ChatImage.checkMade(made), isNotNull, reason: _blocks(made));
  });

  test('a JPEG with Exif, GPS, XMP and IPTC gives the whole picture '
      'without them, turned as the original said and not enlarged', () async {
    // Mutation: the original, not remade, is refused by the app's check.
    expect(ChatImage.checkMade(jpegWithMetadata), isNull);

    final made = await _platform.remake(jpegWithMetadata);
    expect(_holds(made, 'HEMLIG-PLATS'), isFalse);
    expect(_holds(made, 'Exif'), isFalse);
    expect(_holds(made, 'http://ns.adobe.com/xap'), isFalse);
    expect(_holds(made, 'Photoshop'), isFalse);

    // Stored as 96 x 64, shown turned a quarter: 64 x 96, with blue and
    // red over yellow and green.
    expect(_size(made), (width: 64, height: 96));
    final image = await _decode(made);
    expect((image.width, image.height), (64, 96));
    expect(await _pixel(image, 16, 24), _near(_blue));
    expect(await _pixel(image, 48, 24), _near(_red));
    expect(await _pixel(image, 16, 72), _near(_yellow));
    expect(await _pixel(image, 48, 72), _near(_green));
  });

  test('a PNG with a text chunk gives a JPEG without it, not cut', () async {
    final made = await _platform.remake(pngWithText);
    expect(_holds(made, 'HEMLIG-PLATS'), isFalse);
    expect(_size(made), (width: 96, height: 64));
    final image = await _decode(made);
    expect(await _pixel(image, 24, 16), _near(_red));
    expect(await _pixel(image, 72, 16), _near(_green));
    expect(await _pixel(image, 24, 48), _near(_blue));
    expect(await _pixel(image, 72, 48), _near(_yellow));
  });

  test('a wide picture is made smaller to 1 600 on its long side, and a '
      'tall one too, with nothing cut away', () async {
    (int, int, int) quarters(int x, int y, int width, int height) =>
        y < height ~/ 2
        ? (x < width ~/ 2 ? _red : _green)
        : (x < width ~/ 2 ? _blue : _yellow);

    final wide = await _platform.remake(
      await _png(3200, 1200, (x, y) => quarters(x, y, 3200, 1200)),
    );
    expect(_size(wide), (width: 1600, height: 600));
    var image = await _decode(wide);
    // Near the corners: a picture cut to a square would lose them.
    expect(await _pixel(image, 20, 20), _near(_red));
    expect(await _pixel(image, 1580, 20), _near(_green));
    expect(await _pixel(image, 20, 580), _near(_blue));
    expect(await _pixel(image, 1580, 580), _near(_yellow));

    final tall = await _platform.remake(
      await _png(500, 2000, (x, y) => quarters(x, y, 500, 2000)),
    );
    expect(_size(tall), (width: 400, height: 1600));
    image = await _decode(tall);
    expect(await _pixel(image, 20, 20), _near(_red));
    expect(await _pixel(image, 380, 20), _near(_green));
    expect(await _pixel(image, 20, 1580), _near(_blue));
    expect(await _pixel(image, 380, 1580), _near(_yellow));
  });

  test('a picture that is hard to make small still ends at 960 000 bytes '
      'or less', () async {
    // Noise is the worst case for JPEG.
    final random = Random(26);
    final png = await _png(
      1600,
      1600,
      (x, y) => (random.nextInt(256), random.nextInt(256), random.nextInt(256)),
    );
    expect(png.length, greaterThan(ChatImage.maxBytes));

    final made = await _platform.remake(png);
    expect(made.length, lessThanOrEqualTo(ChatImage.maxBytes));
    final size = _size(made);
    expect(size.width, size.height);
    expect(size.width, lessThanOrEqualTo(ChatImage.maxSide));

    // With a lower limit, which only the tests give, the lowest quality
    // is not enough: the picture itself is made smaller, still whole.
    const lower = 100000;
    final smaller = (await const MethodChannel(MethodChannelProfileImage.name)
        .invokeMethod<Uint8List>('remakeLarge', {
          'bytes': png,
          'maxBytes': lower,
        }))!;
    expect(smaller.length, lessThanOrEqualTo(lower));
    expect(ChatImage.checkMade(smaller), isNotNull, reason: _blocks(smaller));
    final less = _size(smaller);
    expect(less.width, less.height);
    expect(less.width, lessThan(size.width));
    // Three quarters of the side for each round.
    expect(less.width, isIn([1200, 900, 675, 506, 379, 284, 213, 159, 119]));

    // The limit can only be lowered.
    final same = (await const MethodChannel(MethodChannelProfileImage.name)
        .invokeMethod<Uint8List>('remakeLarge', {
          'bytes': pngWithText,
          'maxBytes': 2000000,
        }))!;
    expect(ChatImage.checkMade(same), isNotNull);
  });

  test(
    'what is not a picture, or is cut off, is refused with no details',
    () async {
      for (final bad in [
        Uint8List(0),
        Uint8List.fromList(utf8.encode('inte en bild')),
        Uint8List.sublistView(
          jpegWithMetadata,
          0,
          jpegWithMetadata.length ~/ 2,
        ),
      ]) {
        await expectLater(
          _platform.remake(bad),
          throwsA(isA<ChatImageException>()),
        );
      }
    },
  );
}
