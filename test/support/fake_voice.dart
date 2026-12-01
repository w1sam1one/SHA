import 'dart:async';
import 'dart:typed_data';

import 'package:sha/features/chat/voice_clip.dart';

/// The phone's microphone and player, for the tests: says what it was
/// asked to do in [calls].
final class FakeVoice implements VoiceRecorderPlatform, VoicePlayerPlatform {
  bool permitted = true;

  /// What Android's question is answered.
  bool grants = false;
  Object? failStart;
  Object? failPlay;

  /// [start] waits for this, if set.
  Completer<void>? starting;
  Uint8List? recorded;
  final List<String> calls = [];
  final List<Uint8List> played = [];

  final StreamController<VoiceRecorderEvent> _events =
      StreamController.broadcast(sync: true);
  final StreamController<VoicePlayerSignal> _playback =
      StreamController.broadcast(sync: true);

  void say(VoiceRecorderSignal signal, [int bytes = 0]) =>
      _events.add(VoiceRecorderEvent(signal, bytes));

  void sayPlayer(VoicePlayerSignal signal) => _playback.add(signal);

  @override
  Stream<VoiceRecorderEvent> get events => _events.stream;

  @override
  Stream<VoicePlayerSignal> get playback => _playback.stream;

  @override
  Future<bool> hasPermission() async {
    calls.add('hasPermission');
    return permitted;
  }

  @override
  Future<bool> requestPermission() async {
    calls.add('requestPermission');
    return permitted = grants;
  }

  @override
  Future<void> start() async {
    calls.add('start');
    await starting?.future;
    final fail = failStart;
    if (fail != null) throw fail;
  }

  @override
  Future<Uint8List?> stop() async {
    calls.add('stop');
    return recorded;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Future<Uint8List> encode(Uint8List pcm, {int? maxBytes}) =>
      throw UnimplementedError();

  @override
  Future<void> play(Uint8List clip) async {
    calls.add('play');
    final fail = failPlay;
    if (fail != null) throw fail;
    played.add(clip);
  }

  @override
  Future<void> stopPlaying() async => calls.add('stopPlaying');
}
