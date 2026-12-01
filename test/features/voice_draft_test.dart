// The recording of a voice message for a chat, and which one is being
// played (F27 part 3, 0018), with the phone's part played by the test.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/voice_clip.dart';
import 'package:sha/features/chat/voice_draft.dart';

import '../support/fake_voice.dart';
import '../support/test_clip.dart';

(ProviderContainer, FakeVoice) _bench() {
  final phone = FakeVoice();
  final container = ProviderContainer(
    overrides: [
      voiceRecorderPlatformProvider.overrideWithValue(phone),
      voicePlayerPlatformProvider.overrideWithValue(phone),
    ],
  );
  addTearDown(container.dispose);
  return (container, phone);
}

void main() {
  final draft = voiceDraftProvider('c');

  test('without the permission nothing is recorded and Android is not '
      'asked: the chat explains first (0018, 1)', () async {
    final (container, phone) = _bench();
    phone.permitted = false;
    expect(await container.read(draft.notifier).begin(), isFalse);
    expect(phone.calls, ['hasPermission']);
    expect(container.read(draft).status, VoiceDraftStatus.idle);

    // The answer to Android's question: no, then yes.
    await container.read(draft.notifier).ask();
    expect(container.read(draft).status, VoiceDraftStatus.denied);
    container.read(draft.notifier).forget();
    expect(container.read(draft).status, VoiceDraftStatus.idle);
    phone.grants = true;
    await container.read(draft.notifier).ask();
    expect(container.read(draft).status, VoiceDraftStatus.idle);
    // Asking does not start a recording.
    expect(phone.calls, isNot(contains('start')));
  });

  test('held: records, follows how much room is left, and keeps the '
      'recording when the button is let go', () async {
    final (container, phone) = _bench();
    final voice = container.read(draft.notifier);
    expect(await voice.begin(), isTrue);
    expect(container.read(draft).status, VoiceDraftStatus.recording);
    expect(container.read(draft).left, 1);
    // Held again changes nothing.
    await voice.begin();
    expect(phone.calls.where((c) => c == 'start'), hasLength(1));

    phone.say(VoiceRecorderSignal.progress, VoiceClip.maxBytes ~/ 4);
    expect(container.read(draft).left, 0.75);

    phone.recorded = testClip(20);
    await voice.release();
    final kept = container.read(draft);
    expect(kept.status, VoiceDraftStatus.idle);
    expect(kept.clip, phone.recorded);
    expect(phone.calls.last, 'stop');
    // What the phone says later is no longer listened to.
    phone.say(VoiceRecorderSignal.discarded);
    expect(container.read(draft).clip, phone.recorded);
    // Nothing new is recorded over one that is not sent.
    await voice.begin();
    expect(phone.calls.where((c) => c == 'start'), hasLength(1));

    // Taken once: sent, or the user changed their mind.
    expect(voice.take(), phone.recorded);
    expect(voice.take(), isNull);
    expect(container.read(draft).clip, isNull);
  });

  test('a full recording has no room left, and is given when the button '
      'is let go', () async {
    final (container, phone) = _bench();
    final voice = container.read(draft.notifier);
    await voice.begin();
    phone.say(VoiceRecorderSignal.full);
    expect(container.read(draft).full, isTrue);
    expect(container.read(draft).left, 0);
    expect(container.read(draft).status, VoiceDraftStatus.recording);
    phone.recorded = testClip(3000);
    await voice.release();
    expect(container.read(draft).clip, hasLength(VoiceClip.maxBytes));
  });

  test('thrown away by the phone, or failed: the chat is told, nothing is '
      'kept, and the phone is not asked for the recording', () async {
    for (final (signal, status) in [
      (VoiceRecorderSignal.discarded, VoiceDraftStatus.discarded),
      (VoiceRecorderSignal.failed, VoiceDraftStatus.failed),
    ]) {
      final (container, phone) = _bench();
      final voice = container.read(draft.notifier);
      await voice.begin();
      phone.say(signal);
      expect(container.read(draft).status, status);
      phone.recorded = testClip(5);
      await voice.release();
      expect(container.read(draft).clip, isNull);
      expect(container.read(draft).status, status);
      expect(phone.calls, isNot(contains('stop')));
      voice.forget();
      expect(container.read(draft).status, VoiceDraftStatus.idle);
    }
  });

  test('a microphone that cannot start says so', () async {
    final (container, phone) = _bench();
    phone.failStart = const VoiceException();
    expect(await container.read(draft.notifier).begin(), isTrue);
    expect(container.read(draft).status, VoiceDraftStatus.failed);
  });

  test(
    'let go before the microphone has started: nothing is recorded',
    () async {
      final (container, phone) = _bench();
      final voice = container.read(draft.notifier);
      phone.starting = Completer<void>();
      final begun = voice.begin();
      await pumpEventQueue();
      expect(phone.calls.last, 'start');
      await voice.release();
      phone.starting!.complete();
      await begun;
      expect(phone.calls.last, 'cancel');
      expect(container.read(draft).status, VoiceDraftStatus.idle);
    },
  );

  test('the chat is closed, or the contact removed, while the button is '
      'held: the microphone is let go and nothing is kept', () async {
    final (container, phone) = _bench();
    final voice = container.read(draft.notifier);
    await voice.begin();
    voice.drop();
    expect(phone.calls.last, 'cancel');
    expect(container.read(draft).status, VoiceDraftStatus.idle);

    await voice.begin();
    expect(container.read(draft).status, VoiceDraftStatus.recording);
    final before = phone.calls.length;
    container.invalidate(draft);
    expect(container.read(draft).status, VoiceDraftStatus.idle);
    expect(phone.calls.sublist(before), ['cancel']);
  });

  group('playing', () {
    test('one at a time: the signal that the old one ended does not end '
        'the new one', () async {
      final (container, phone) = _bench();
      final playing = container.read(voicePlayingProvider.notifier);
      final a = testClip(4);
      await playing.play('a', a);
      expect(container.read(voicePlayingProvider).playing, 'a');
      expect(phone.played.single, a);

      // The phone ends the old one before it answers the new call.
      final second = playing.play('b', testClip(5));
      phone.sayPlayer(VoicePlayerSignal.played);
      await second;
      expect(container.read(voicePlayingProvider).playing, 'b');

      phone.sayPlayer(VoicePlayerSignal.played);
      expect(container.read(voicePlayingProvider).playing, isNull);
      expect(container.read(voicePlayingProvider).failed, isNull);
      // A signal with nothing playing changes nothing.
      phone.sayPlayer(VoicePlayerSignal.failed);
      expect(container.read(voicePlayingProvider).failed, isNull);
    });

    test('one the phone cannot play is remembered as that', () async {
      final (container, phone) = _bench();
      final playing = container.read(voicePlayingProvider.notifier);
      await playing.play('a', testClip(4));
      phone.sayPlayer(VoicePlayerSignal.failed);
      final after = container.read(voicePlayingProvider);
      expect((after.playing, after.failed), (null, 'a'));

      phone.failPlay = const VoiceException();
      await playing.play('b', testClip(4));
      final then = container.read(voicePlayingProvider);
      expect((then.playing, then.failed), (null, 'b'));
    });

    test(
      'stop: the phone is told, once, and only if something plays',
      () async {
        final (container, phone) = _bench();
        final playing = container.read(voicePlayingProvider.notifier);
        await playing.stop();
        expect(phone.calls, isEmpty);
        await playing.play('a', testClip(4));
        await playing.stop();
        expect(container.read(voicePlayingProvider).playing, isNull);
        expect(phone.calls, ['play', 'stopPlaying']);
        // The phone's own signal for the stop changes nothing.
        phone.sayPlayer(VoicePlayerSignal.played);
        await playing.stop();
        expect(phone.calls, ['play', 'stopPlaying']);
      },
    );
  });
}
