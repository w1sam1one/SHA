// F27 in docs/ROADMAP.md, 0018 (R1), (K1), (L1): on the emulator, Android's
// own encoder makes AAC LC in ADTS of sound given as samples
// (android/app/src/main/kotlin/se/sha/sha/voice/VoiceChannel.kt), in
// memory. The file is what the app's own check accepts, about 4 100 bytes
// a second, and never over the limit, which is in bytes.
//
// A voice message is also played from memory (F27 part 2). The emulator
// in CI has no sound, so that it is heard is not checked.
//
// The microphone itself (`start`, `stop`) and Android's question need a
// person and a phone, and are not run here.
//
//     flutter test integration_test/voice_encode_test.dart -d <emulator>
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sha/features/chat/pieces.dart';
import 'package:sha/features/chat/voice_clip.dart';

/// [seconds] of a tone with some noise, 16-bit samples at 16 kHz.
Uint8List sound(int seconds, {int seed = 1}) {
  final random = Random(seed);
  final samples = Int16List(seconds * 16000);
  for (var i = 0; i < samples.length; i++) {
    final tone = sin(2 * pi * 440 * i / 16000) * 9000;
    samples[i] = (tone + random.nextInt(6000) - 3000).round();
  }
  return samples.buffer.asUint8List();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final recorder = MethodChannelVoiceRecorder();

  testWidgets('5 seconds of sound are about 20 500 bytes of AAC in ADTS '
      'that the app\'s own check accepts', (tester) async {
    final made = await recorder.encode(sound(5));
    printOnFailure('${made.length} bytes');
    expect(made.length, inInclusiveRange(14000, 27000));
    final length = VoiceClip.check(made)!;
    // The encoder adds a frame or a few at the ends.
    expect(length.inMilliseconds, inInclusiveRange(4900, 5400));
  });

  testWidgets('the limit is in bytes: the file is never over it, and what '
      'is there is whole frames', (tester) async {
    final all = await recorder.encode(sound(10));
    final cut = await recorder.encode(sound(10), maxBytes: 12000);
    printOnFailure('${all.length} and ${cut.length} bytes');
    expect(all.length, greaterThan(30000));
    expect(cut.length, lessThanOrEqualTo(12000));
    expect(cut.length, greaterThan(12000 - 1024), reason: 'filled to a frame');
    expect(VoiceClip.check(cut), isNotNull);
    // The same sound from the start.
    expect(all.sublist(0, cut.length), cut);
  });

  testWidgets('four and a half minutes stop at 960 000 bytes, which is at '
      'most 20 pieces and under four minutes', (tester) async {
    // The limit can be lowered, never raised.
    final made = await recorder.encode(sound(270, seed: 2), maxBytes: 5000000);
    printOnFailure('${made.length} bytes');
    expect(made.length, lessThanOrEqualTo(VoiceClip.maxBytes));
    expect(made.length, greaterThan(VoiceClip.maxBytes - 2048));
    final length = VoiceClip.check(made)!;
    expect(length, lessThan(const Duration(seconds: 270)));
    expect((made.length / Pieces.pieceBytes).ceil(), lessThanOrEqualTo(20));
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('the app may not use the microphone before the user has '
      'said yes, and starts no recording then', (tester) async {
    expect(await recorder.hasPermission(), isFalse);
    await expectLater(recorder.start(), throwsA(isA<VoiceException>()));
    expect(await recorder.stop(), isNull);
    await recorder.cancel();
  });

  testWidgets('a voice message is played from memory to its end, and '
      'only a file the app\'s own check accepts is given to the phone', (
    tester,
  ) async {
    final clip = await recorder.encode(sound(1));
    final signals = <VoicePlayerSignal>[];
    final sub = recorder.playback.listen(signals.add);
    await recorder.play(clip);
    for (var i = 0; i < 150 && signals.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(signals, [VoicePlayerSignal.played]);

    // Stopped from the app: told once, and nothing more comes.
    signals.clear();
    await recorder.play(await recorder.encode(sound(5)));
    await recorder.stopPlaying();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(signals, [VoicePlayerSignal.played]);
    await recorder.stopPlaying();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(signals, hasLength(1));

    // Not a voice message: never reaches the phone.
    signals.clear();
    await expectLater(
      recorder.play(Uint8List.fromList([...clip, 0])),
      throwsA(isA<VoiceException>()),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(signals, isEmpty);
    await sub.cancel();
  });

  testWidgets('nothing is written to the app\'s own folder', (tester) async {
    // The process is named after the app, and its folder after that.
    final name = String.fromCharCodes(
      File('/proc/self/cmdline').readAsBytesSync().takeWhile((b) => b != 0),
    );
    final home = Directory('/data/data/$name');
    expect(home.existsSync(), isTrue, reason: home.path);
    // Three seconds are about 12 000 bytes encoded and 96 000 as
    // samples: a new or changed file that large would be the sound.
    Set<String> files() => {
      for (final f in home.listSync(recursive: true).whereType<File>())
        if (f.lengthSync() >= 8000) '${f.path} ${f.lengthSync()}',
    };
    final before = files();
    await recorder.encode(sound(3));
    final added = files().difference(before);
    printOnFailure(added.join('\n'));
    expect(added.where((f) => !f.contains('/code_cache/')), isEmpty);
  });
}
