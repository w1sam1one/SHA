// F24b in docs/ROADMAP.md, 0015 (A1) and (D1): on the emulator, Android
// makes a new picture from a chosen one
// (android/app/src/main/kotlin/se/sha/sha/profile/ProfileImageChannel.kt).
// The new file is 256 x 256, at most 11 000 bytes, turned the way the
// original said, and holds nothing of the original's Exif, XMP or IPTC.
// The chooser itself (`pick`) needs a person and is not run here.
//
//     flutter test integration_test/profile_image_test.dart -d <emulator>
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sha/features/profile/profile_image.dart';

import 'profile_image_fixtures.dart';

const _platform = MethodChannelProfileImage();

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('the fixtures hold what must not follow (the test can fail)', () {
    expect(_holds(jpegWithMetadata, 'HEMLIG-PLATS'), isTrue);
    expect(_holds(jpegWithMetadata, 'Exif'), isTrue);
    expect(_holds(jpegWithMetadata, 'http://ns.adobe.com/xap'), isTrue);
    expect(_holds(pngWithText, 'HEMLIG-PLATS'), isTrue);
    // Mutation: the original, not remade, is refused by the app's check.
    expect(ProfileImage.check(jpegWithMetadata), isNull);
  });

  test('what Android writes is a file the app accepts', () async {
    // Asked for without the app's own check, so that a refusal says which
    // blocks the phone wrote.
    final made = (await const MethodChannel(MethodChannelProfileImage.name)
        .invokeMethod<Uint8List>('remake', pngWithText))!;
    expect(ProfileImage.check(made), isNotNull, reason: _blocks(made));
  });

  test('a JPEG with Exif, GPS, XMP and IPTC gives a picture without them, '
      'turned as the original said', () async {
    final made = await _platform.remake(jpegWithMetadata);
    expect(made.length, lessThanOrEqualTo(ProfileImage.maxBytes));
    expect(ProfileImage.check(made), isNotNull);
    expect(_holds(made, 'HEMLIG-PLATS'), isFalse);
    expect(_holds(made, 'Exif'), isFalse);
    expect(_holds(made, 'http://ns.adobe.com/xap'), isFalse);
    expect(_holds(made, 'Photoshop'), isFalse);

    final image = await _decode(made);
    expect((image.width, image.height), (256, 256));
    // Stored as red and green over blue and yellow, to be shown turned a
    // quarter clockwise: blue and red over yellow and green.
    expect(await _pixel(image, 64, 64), _near(_blue));
    expect(await _pixel(image, 192, 64), _near(_red));
    expect(await _pixel(image, 64, 192), _near(_yellow));
    expect(await _pixel(image, 192, 192), _near(_green));
  });

  test('a PNG with a text chunk gives a JPEG without it, cut from the '
      'middle', () async {
    final made = await _platform.remake(pngWithText);
    expect(ProfileImage.check(made), isNotNull);
    expect(_holds(made, 'HEMLIG-PLATS'), isFalse);
    final image = await _decode(made);
    expect((image.width, image.height), (256, 256));
    expect(await _pixel(image, 64, 64), _near(_red));
    expect(await _pixel(image, 192, 64), _near(_green));
    expect(await _pixel(image, 64, 192), _near(_blue));
    expect(await _pixel(image, 192, 192), _near(_yellow));
  });

  test('a picture that is hard to make small still ends at 11 000 bytes or '
      'less', () async {
    // Noise is the worst case for JPEG.
    const side = 1024;
    final random = Random(24);
    final pixels = Uint8List(side * side * 4);
    for (var i = 0; i < pixels.length; i++) {
      pixels[i] = i % 4 == 3 ? 255 : random.nextInt(256);
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: side,
      height: side,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final frame = await (await descriptor.instantiateCodec()).getNextFrame();
    final png = (await frame.image.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
    expect(png.length, greaterThan(1000000));

    final made = await _platform.remake(png);
    expect(made.length, lessThanOrEqualTo(ProfileImage.maxBytes));
    expect(ProfileImage.check(made), isNotNull);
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
          throwsA(isA<ProfileImageException>()),
        );
      }
    },
  );
}
