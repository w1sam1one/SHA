import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'voice_clip.dart';

enum VoiceDraftStatus {
  idle,

  /// The microphone is on, while the button is held.
  recording,

  /// The app may not use the microphone.
  denied,

  /// The app was no longer in front: the recording was thrown away (0018
  /// (B1)).
  discarded,

  /// The phone could not record.
  failed,
}

/// A voice message being recorded, or recorded and not yet sent (0018):
/// [clip] is the recording, which the chat shows before the user sends it.
final class VoiceDraftState {
  const VoiceDraftState({
    this.status = VoiceDraftStatus.idle,
    this.bytes = 0,
    this.seconds = 0,
    this.full = false,
    this.clip,
  });

  final VoiceDraftStatus status;

  /// How large the recording is so far.
  final int bytes;

  /// How long the recording has gone on, by this phone's clock.
  final int seconds;

  /// The recording reached [VoiceClip.maxBytes] and stopped by itself.
  final bool full;

  final Uint8List? clip;

  /// How much of the room for a voice message is left, from 1 to 0. The
  /// limit is in bytes, so there is no fixed time.
  double get left =>
      full ? 0 : (1 - bytes / VoiceClip.maxBytes).clamp(0, 1).toDouble();
}

/// Records a voice message for the chat with one contact, while the
/// button is held. Nothing is sent from here: the chat shows what was
/// recorded, and the user sends it or changes their mind.
///
/// Not in the page's own state, as the picture (`ChatImageDraft`): what
/// was recorded is still here, in memory only, when the chat is opened
/// again. A recording that is going on when the app leaves the front is
/// thrown away by the phone.
class VoiceDraft extends Notifier<VoiceDraftState> {
  VoiceDraft(this.contactId);

  final String contactId;

  VoiceRecorderPlatform? _platform;
  StreamSubscription<VoiceRecorderEvent>? _events;
  Timer? _tick;
  bool _starting = false;
  bool _stopping = false;
  bool _held = false;

  /// Counts [build]: a contact removed while the phone is asked leaves
  /// nothing to go on with, also when the chat is built again.
  int _builds = 0;

  @override
  VoiceDraftState build() {
    _builds++;
    // The contact was removed, or the app closes: the microphone is let go.
    ref.onDispose(() {
      final recording = _events != null;
      _quiet();
      if (recording) _platform?.cancel().ignore();
    });
    return const VoiceDraftState();
  }

  /// The button is held. Starts recording if the app may use the
  /// microphone. False if it may not: the chat then explains, and asks
  /// with [ask]. Never shows Android's question.
  Future<bool> begin() async {
    if (_starting ||
        state.status == VoiceDraftStatus.recording ||
        state.clip != null) {
      return true;
    }
    _starting = true;
    _held = true;
    final built = _builds;
    // The type is given: read for a field that may be null, it would
    // else be taken to be one that may be null.
    final platform = _platform ??= ref.read<VoiceRecorderPlatform>(
      voiceRecorderPlatformProvider,
    );
    try {
      if (!await platform.hasPermission()) return false;
      // Let go already, or the contact was removed: nothing is recorded.
      if (!ref.mounted || built != _builds || !_held) return true;
      _events = platform.events.listen(_fromPhone);
      await platform.start();
      if (!ref.mounted || built != _builds) {
        _quiet();
        platform.cancel().ignore();
        return true;
      }
      // The phone has already said that it failed or was thrown away.
      if (_events == null) return true;
      if (!_held) {
        _quiet();
        platform.cancel().ignore();
        return true;
      }
      state = const VoiceDraftState(status: VoiceDraftStatus.recording);
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        final now = state;
        if (now.status != VoiceDraftStatus.recording || now.full) return;
        state = VoiceDraftState(
          status: VoiceDraftStatus.recording,
          bytes: now.bytes,
          seconds: now.seconds + 1,
        );
      });
    } on Object {
      // Nothing of the error is shown or kept.
      _quiet();
      if (ref.mounted) {
        state = const VoiceDraftState(status: VoiceDraftStatus.failed);
      }
    } finally {
      _starting = false;
    }
    return true;
  }

  /// Shows Android's question, after the chat has explained why (0018,
  /// "Så skulle det fungera" 1).
  Future<void> ask() async {
    final platform = _platform ??= ref.read<VoiceRecorderPlatform>(
      voiceRecorderPlatformProvider,
    );
    try {
      final may = await platform.requestPermission();
      if (!ref.mounted) return;
      state = VoiceDraftState(
        status: may ? VoiceDraftStatus.idle : VoiceDraftStatus.denied,
      );
    } on Object {
      if (ref.mounted) {
        state = const VoiceDraftState(status: VoiceDraftStatus.failed);
      }
    }
  }

  /// The button is let go: the recording ends and is kept here.
  Future<void> release() async {
    _held = false;
    if (!ref.mounted) return;
    if (state.status != VoiceDraftStatus.recording || _stopping) return;
    _stopping = true;
    _quiet();
    try {
      final clip = await _platform?.stop();
      if (!ref.mounted) return;
      // Thrown away meanwhile: the phone has said so.
      if (state.status != VoiceDraftStatus.recording) return;
      state = VoiceDraftState(clip: clip);
    } on Object {
      if (ref.mounted) {
        state = const VoiceDraftState(status: VoiceDraftStatus.failed);
      }
    } finally {
      _stopping = false;
    }
  }

  /// The chat is closed while the button is held: nothing is kept.
  void drop() {
    _held = false;
    if (!ref.mounted) return;
    if (state.status != VoiceDraftStatus.recording || _stopping) return;
    _quiet();
    _platform?.cancel().ignore();
    state = const VoiceDraftState();
  }

  void _fromPhone(VoiceRecorderEvent event) {
    final now = state;
    switch (event.signal) {
      case VoiceRecorderSignal.progress:
        if (now.status != VoiceDraftStatus.recording || now.full) return;
        state = VoiceDraftState(
          status: VoiceDraftStatus.recording,
          bytes: event.bytes,
          seconds: now.seconds,
        );
      case VoiceRecorderSignal.full:
        if (now.status != VoiceDraftStatus.recording) return;
        _tick?.cancel();
        state = VoiceDraftState(
          status: VoiceDraftStatus.recording,
          bytes: VoiceClip.maxBytes,
          seconds: now.seconds,
          full: true,
        );
      case VoiceRecorderSignal.discarded:
        _quiet();
        state = const VoiceDraftState(status: VoiceDraftStatus.discarded);
      case VoiceRecorderSignal.failed:
        _quiet();
        state = const VoiceDraftState(status: VoiceDraftStatus.failed);
    }
  }

  void _quiet() {
    _events?.cancel();
    _events = null;
    _tick?.cancel();
    _tick = null;
  }

  /// The recording, which is then no longer kept here: it is sent, or the
  /// user changed their mind.
  Uint8List? take() {
    final clip = state.clip;
    if (clip != null) state = const VoiceDraftState();
    return clip;
  }

  /// Forgets an old failure, when the chat is opened again.
  void forget() {
    if (state.status == VoiceDraftStatus.denied ||
        state.status == VoiceDraftStatus.discarded ||
        state.status == VoiceDraftStatus.failed) {
      state = const VoiceDraftState();
    }
  }
}

final voiceDraftProvider =
    NotifierProvider.family<VoiceDraft, VoiceDraftState, String>(
      VoiceDraft.new,
    );

/// Which voice message is being played, if any, and the last one the
/// phone could not play.
final class VoicePlayingState {
  const VoicePlayingState({this.playing, this.failed});

  /// `ChatMessage.id` of the voice message being played.
  final String? playing;

  /// `ChatMessage.id` of the last voice message that could not be played.
  final String? failed;
}

/// Plays the voice messages in the chats, one at a time, from memory
/// (0018, "Så skulle det fungera" 6).
///
/// The phone's signal that a voice message has ended does not say which
/// one. When one is started in place of another, the phone ends the old
/// one first and says so before it answers the call that started the new
/// one, so a signal that comes while a call to start is out belongs to
/// the old one.
class VoicePlaying extends Notifier<VoicePlayingState> {
  VoicePlayerPlatform? _platform;
  StreamSubscription<VoicePlayerSignal>? _signals;
  int _calls = 0;
  bool _starting = false;

  @override
  VoicePlayingState build() {
    ref.onDispose(() => _signals?.cancel());
    return const VoicePlayingState();
  }

  /// Plays [clip], the file of the message [messageId], in place of what
  /// is being played.
  Future<void> play(String messageId, Uint8List clip) async {
    final platform = _platform ??= ref.read<VoicePlayerPlatform>(
      voicePlayerPlatformProvider,
    );
    _signals ??= platform.playback.listen(_ended);
    final call = ++_calls;
    _starting = true;
    state = VoicePlayingState(playing: messageId);
    try {
      await platform.play(clip);
    } on Object {
      // Nothing of the error is shown or kept.
      if (ref.mounted && call == _calls) {
        state = VoicePlayingState(failed: messageId);
      }
    } finally {
      if (call == _calls) _starting = false;
    }
  }

  /// Stops what is being played, if anything.
  Future<void> stop() async {
    if (!ref.mounted || state.playing == null) return;
    state = VoicePlayingState(failed: state.failed);
    try {
      await _platform?.stopPlaying();
    } on Object {
      // Nothing to stop.
    }
  }

  void _ended(VoicePlayerSignal signal) {
    final was = state.playing;
    if (_starting || was == null) return;
    state = VoicePlayingState(
      failed: signal == VoicePlayerSignal.failed ? was : state.failed,
    );
  }
}

final voicePlayingProvider = NotifierProvider<VoicePlaying, VoicePlayingState>(
  VoicePlaying.new,
);
