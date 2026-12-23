// F27 in docs/ROADMAP.md, 0018: the microphone is used for voice messages
// and for nothing else. A check of the source, not of a running app.
//
// - The QR scanner records no sound, also now that the app may use the
//   microphone (0018, "Så skulle det fungera" 8).
// - The manifest asks for RECORD_AUDIO itself and still removes what the
//   libraries add.
// - Only `VoiceChannel.kt` touches the microphone, it writes no file, and
//   a recording is thrown away when the app is no longer in front (B1).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const manifest = 'android/app/src/main/AndroidManifest.xml';
const kotlin = 'android/app/src/main/kotlin';
const voiceChannel = '$kotlin/se/sha/sha/voice/VoiceChannel.kt';
const mainActivity = '$kotlin/se/sha/sha/MainActivity.kt';

/// What would put sound, or anything else, on the phone's storage.
const writers = [
  'File(',
  'FileOutputStream',
  'FileWriter',
  'RandomAccessFile',
  'cacheDir',
  'filesDir',
  'getExternal',
  'createTempFile',
  'setOutputFile',
  'MediaMuxer',
  'MediaStore',
  'ContentValues',
];

List<String> scannerProblems(String source) => [
  if (!RegExp(r'enableAudio:\s*false').hasMatch(source))
    'the scanner does not say enableAudio: false',
  if (RegExp(r'enableAudio:\s*(?![\s]|false\b)').hasMatch(source))
    'enableAudio is something else than false',
];

List<String> manifestProblems(String xml) {
  final asked = RegExp(
    r'<uses-permission\s+android:name="android\.permission\.RECORD_AUDIO"\s*/>',
  ).allMatches(xml).length;
  return [
    if (asked != 1) 'RECORD_AUDIO is asked for $asked times',
    for (final name in [
      'WRITE_EXTERNAL_STORAGE',
      'READ_EXTERNAL_STORAGE',
      // ACCESS_NETWORK_STATE was removed too until F37: the check in the
      // background asks for it itself (0030, the owner's answer 6).
    ])
      if (!xml.contains(
        '<uses-permission android:name="android.permission.$name" '
        'tools:node="remove"/>',
      ))
        '$name is no longer removed',
    if (!xml.contains(
      '<uses-feature android:name="android.hardware.microphone" '
      'android:required="false"/>',
    ))
      'a microphone is required',
  ];
}

List<String> writerProblems(String source) => [
  for (final word in writers)
    if (source.contains(word)) 'VoiceChannel.kt: $word',
];

/// The body of `onPause` in [source], without comments and blank lines.
List<String> onPause(String source) {
  final match = RegExp(
    r'override fun onPause\(\) \{\n(.*?)\n    \}',
    dotAll: true,
  ).firstMatch(source);
  return [
    for (final line in (match?.group(1) ?? '').split('\n'))
      if (line.trim().isNotEmpty && !line.trim().startsWith('//')) line.trim(),
  ];
}

void main() {
  test('the QR scanner records no sound', () {
    final scanner = File('lib/features/qr/qr_camera.dart').readAsStringSync();
    expect(scannerProblems(scanner), isEmpty);
    // Mutations: the checks find a scanner that records.
    expect(
      scannerProblems(scanner.replaceFirst('enableAudio: false,', '')),
      isNotEmpty,
    );
    expect(
      scannerProblems(
        scanner.replaceFirst('enableAudio: false,', 'enableAudio: true,'),
      ),
      isNotEmpty,
    );
    // Nothing else in the app opens a camera with sound.
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      expect(
        RegExp(r'enableAudio:\s*(?![\s]|false\b)').hasMatch(source),
        isFalse,
        reason: file.path,
      );
    }
  });

  test('the manifest asks for the microphone once, requires none, and '
      'still removes what the libraries add', () {
    final xml = File(manifest).readAsStringSync();
    expect(manifestProblems(xml), isEmpty);
    // Mutations.
    expect(
      manifestProblems(
        xml.replaceFirst(
          '<uses-permission android:name="android.permission.'
              'WRITE_EXTERNAL_STORAGE" tools:node="remove"/>',
          '',
        ),
      ),
      ['WRITE_EXTERNAL_STORAGE is no longer removed'],
    );
    expect(
      manifestProblems(
        xml.replaceFirst(
          'android.hardware.microphone" android:required="false"',
          'android.hardware.microphone" android:required="true"',
        ),
      ),
      ['a microphone is required'],
    );
  });

  test('only VoiceChannel.kt touches the microphone, and it writes no '
      'file', () {
    final sources = {
      for (final file in Directory(
        kotlin,
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.kt'))
          file.path.replaceAll(r'\', '/'): file.readAsStringSync(),
    };
    expect(sources.keys, contains(voiceChannel));
    for (final MapEntry(key: path, value: source) in sources.entries) {
      if (path == voiceChannel) continue;
      for (final word in ['AudioRecord', 'MediaRecorder', 'RECORD_AUDIO']) {
        expect(source.contains(word), isFalse, reason: '$path: $word');
      }
    }
    final voice = sources[voiceChannel]!;
    expect(voice, contains('AudioRecord('));
    expect(writerProblems(voice), isEmpty);
    // `MediaRecorder` only names the microphone as the source.
    expect(
      RegExp(r'MediaRecorder(?!\.AudioSource\.MIC\b)')
          .allMatches(
            voice.replaceAll('import android.media.MediaRecorder\n', ''),
          )
          .toList(),
      isEmpty,
    );
    // Mutation: a recorder that writes a file is found.
    expect(writerProblems('$voice\nval f = File(context.cacheDir, "a.aac")'), [
      'VoiceChannel.kt: File(',
      'VoiceChannel.kt: cacheDir',
    ]);
  });

  test('a recording is thrown away when the app is no longer in front '
      '(0018 (B1))', () {
    final activity = File(mainActivity).readAsStringSync();
    // NFC at the meeting is turned off there too (0026).
    expect(onPause(activity), [
      'voice?.discard()',
      'nfc?.onPause()',
      'super.onPause()',
    ]);
    // And none is started while the app is not in front.
    expect(activity, contains('voice?.inFront = true'));
    // Mutation: without the call the check fails.
    expect(
      onPause(activity.replaceFirst('voice?.discard()\n', '\n')),
      isNot(contains('voice?.discard()')),
    );
    final voice = File(voiceChannel).readAsStringSync();
    expect(voice, contains('current.discarded = true'));
    expect(voice, contains('if (!discarded) {'));
    expect(
      RegExp(
        r'fun discard\(\) \{\n\s+inFront = false\n\s+drop\(tell = true\)\n',
      ).hasMatch(voice),
      isTrue,
    );
    expect(voice, contains('if (!hasPermission() || !inFront) {'));
  });

  test('nothing is played when the app is no longer in front (F27)', () {
    final voice = File(voiceChannel).readAsStringSync();
    // Leaving the front stops what is playing.
    bool stops(String source) => RegExp(
      r'fun discard\(\) \{\n\s+inFront = false\n\s+drop\(tell = true\)\n'
      r'\s+stopPlaying\(\)\n\s+\}',
    ).hasMatch(source);
    expect(stops(voice), isTrue);
    // Mutation: without the call the check fails.
    expect(
      stops(voice.replaceFirst('        stopPlaying()\n    }', '    }')),
      isFalse,
    );
    // And nothing is started while the app is not in front.
    bool refuses(String source) => RegExp(
      r'private fun play\([^)]*\) \{\n[^\n]*\n\s+if \([^{]*\|\| !inFront\) \{\n'
      r'\s+result\.error\(FAILED, null, null\)\n\s+return\n',
    ).hasMatch(source);
    expect(refuses(voice), isTrue);
    // Mutation: a player that starts in the background is found.
    expect(
      refuses(
        voice.replaceFirst(
          'bytes.size > MAX_BYTES || !inFront',
          'bytes.size > MAX_BYTES',
        ),
      ),
      isFalse,
    );
  });
}
