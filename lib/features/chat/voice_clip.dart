import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clean_adts.dart';
import 'pieces.dart';

/// A voice message as it is sent and kept (F27, 0018): AAC LC in ADTS,
/// one channel at 16 kHz, at most 960 000 bytes, so that it fits in 20
/// pieces (`Pieces`). About 3 minutes and 54 seconds; the limit is in
/// bytes, not in time.
///
/// OGRANSKAT (0017), as the pictures.
abstract final class VoiceClip {
  static const int maxBytes = Pieces.maxBytes;

  /// How long [bytes] is if it is a voice message this app may send or
  /// play, else null ([CleanAdts]).
  static Duration? check(Uint8List bytes) =>
      CleanAdts.durationOf(bytes, maxBytes: maxBytes);
}

/// Thrown when the phone could not record, or made a file that
/// [VoiceClip.check] refuses. Says nothing about the sound.
final class VoiceException implements Exception {
  const VoiceException();
}

enum VoiceRecorderSignal {
  /// Still recording: [VoiceRecorderEvent.bytes] so far.
  progress,

  /// The file reached [VoiceClip.maxBytes] and the recording stopped by
  /// itself. `stop` gives it.
  full,

  /// The app was no longer in front: the recording is thrown away (0018
  /// (B1)).
  discarded,

  /// The microphone or the encoder failed. Nothing is kept.
  failed,
}

final class VoiceRecorderEvent {
  const VoiceRecorderEvent(this.signal, [this.bytes = 0]);

  final VoiceRecorderSignal signal;
  final int bytes;
}

abstract interface class VoiceRecorderPlatform {
  /// Whether the app may use the microphone. Never asks.
  Future<bool> hasPermission();

  /// Shows Android's question, if it still may be shown, and says whether
  /// the app now may use the microphone.
  Future<bool> requestPermission();

  /// Starts recording, in memory. Throws [VoiceException] if it cannot.
  Future<void> start();

  /// Ends the recording and gives it, checked; null if nothing was being
  /// recorded.
  Future<Uint8List?> stop();

  /// Throws the recording away.
  Future<void> cancel();

  /// What the phone says while it records.
  Stream<VoiceRecorderEvent> get events;

  /// Sound given as 16-bit samples (little endian, one channel, 16 kHz)
  /// through the same encoder. For the tests.
  Future<Uint8List> encode(Uint8List pcm, {int? maxBytes});
}

enum VoicePlayerSignal {
  /// The voice message was played to its end, or stopped.
  played,

  /// The phone could not play it.
  failed,
}

abstract interface class VoicePlayerPlatform {
  /// Plays [clip] from memory, in place of the one being played, if any.
  /// Throws [VoiceException] for a file that [VoiceClip.check] refuses,
  /// before the phone's decoder is given it, or if the phone cannot start.
  Future<void> play(Uint8List clip);

  /// Stops what is being played.
  Future<void> stopPlaying();

  /// Told once for every [play] that started.
  Stream<VoicePlayerSignal> get playback;
}

/// [VoiceRecorderPlatform] and [VoicePlayerPlatform] on Android
/// (`VoiceChannel.kt`).
final class MethodChannelVoiceRecorder
    implements VoiceRecorderPlatform, VoicePlayerPlatform {
  MethodChannelVoiceRecorder() {
    _channel.setMethodCallHandler(_fromPhone);
  }

  static const String name = 'se.sha.sha/voice';
  static const MethodChannel _channel = MethodChannel(name);

  final StreamController<VoiceRecorderEvent> _events =
      StreamController.broadcast();

  final StreamController<VoicePlayerSignal> _playback =
      StreamController.broadcast();

  @override
  Stream<VoicePlayerSignal> get playback => _playback.stream;

  @override
  Future<void> play(Uint8List clip) async {
    if (VoiceClip.check(clip) == null) throw const VoiceException();
    await _call<void>('play', clip);
  }

  @override
  Future<void> stopPlaying() => _call<void>('stopPlaying');

  Future<void> _fromPhone(MethodCall call) async {
    if (call.method == 'played') _playback.add(VoicePlayerSignal.played);
    if (call.method == 'playFailed') _playback.add(VoicePlayerSignal.failed);
    final signal = switch (call.method) {
      'progress' => VoiceRecorderSignal.progress,
      'full' => VoiceRecorderSignal.full,
      'discarded' => VoiceRecorderSignal.discarded,
      'failed' => VoiceRecorderSignal.failed,
      _ => null,
    };
    if (signal == null) return;
    final bytes = call.arguments;
    _events.add(VoiceRecorderEvent(signal, bytes is int ? bytes : 0));
  }

  @override
  Stream<VoiceRecorderEvent> get events => _events.stream;

  @override
  Future<bool> hasPermission() async =>
      await _call<bool>('hasPermission') ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _call<bool>('requestPermission') ?? false;

  @override
  Future<void> start() => _call<void>('start');

  @override
  Future<Uint8List?> stop() async {
    final made = await _call<Uint8List>('stop');
    return made == null ? null : _checked(made);
  }

  @override
  Future<void> cancel() => _call<void>('cancel');

  @override
  Future<Uint8List> encode(Uint8List pcm, {int? maxBytes}) async {
    final made = await _call<Uint8List>(
      'encode',
      maxBytes == null ? pcm : {'pcm': pcm, 'maxBytes': maxBytes},
    );
    if (made == null) throw const VoiceException();
    return _checked(made);
  }

  /// The phone's error codes say nothing the app shows.
  static Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      throw const VoiceException();
    }
  }

  static Uint8List _checked(Uint8List made) =>
      VoiceClip.check(made) == null ? throw const VoiceException() : made;

  void dispose() {
    _channel.setMethodCallHandler(null);
    _events.close();
    _playback.close();
  }
}

/// One object answers the phone for both recording and playing.
final _voiceChannelProvider = Provider<MethodChannelVoiceRecorder>((ref) {
  final voice = MethodChannelVoiceRecorder();
  ref.onDispose(voice.dispose);
  return voice;
});

final voiceRecorderPlatformProvider = Provider<VoiceRecorderPlatform>(
  (ref) => ref.watch(_voiceChannelProvider),
);

final voicePlayerPlatformProvider = Provider<VoicePlayerPlatform>(
  (ref) => ref.watch(_voiceChannelProvider),
);
