import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
import 'chat_files.dart';
import 'message_store.dart';
import 'voice_clip.dart';
import 'voice_draft.dart';

/// How long a voice message is, as the chat writes it: "0:12".
String voiceTime(Duration length) {
  final seconds = length.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// A voice message in the chat (0018): read from the vault when it comes
/// into view ([ChatFiles.bytes], which checks a received one again), and
/// played from memory when the button is pressed. It cannot be saved to
/// the phone from here.
///
/// OGRANSKAT (0017, 0018): the sound is decoded by the phone's decoder.
class ChatVoice extends ConsumerStatefulWidget {
  const ChatVoice({
    super.key,
    required this.contact,
    required this.message,
    required this.style,
    required this.goneStyle,
  });

  final Contact contact;
  final ChatMessage message;

  /// The style of the length, and the colour of the button.
  final TextStyle style;

  /// The style of the text shown in place of a voice message that is gone.
  final TextStyle goneStyle;

  @override
  ConsumerState<ChatVoice> createState() => _ChatVoiceState();
}

class _ChatVoiceState extends ConsumerState<ChatVoice> {
  late final Future<Uint8List?> _bytes = _read();

  Future<Uint8List?> _read() async {
    try {
      return await ref
          .read(chatFilesProvider)
          .bytes(widget.contact, widget.message);
    } catch (_) {
      // A vault that cannot be read: nothing of the error is shown.
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _bytes.ignore();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final id = widget.message.id;
    final playing = ref.watch(
      voicePlayingProvider.select((now) => now.playing == id),
    );
    final failed = ref.watch(
      voicePlayingProvider.select((now) => now.failed == id),
    );
    final gone = Text(texts.voiceGone, style: widget.goneStyle);
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, read) {
        if (read.connectionState != ConnectionState.done) {
          return const SizedBox(width: 120, height: 48);
        }
        final bytes = read.data;
        // Checked here too: the length is what the file holds.
        final length = bytes == null ? null : VoiceClip.check(bytes);
        if (bytes == null || length == null || failed) return gone;
        final player = ref.read(voicePlayingProvider.notifier);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: playing ? texts.voiceStop : texts.voicePlay,
              color: widget.style.color,
              onPressed: playing ? player.stop : () => player.play(id, bytes),
              icon: Icon(
                playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
              ),
            ),
            Semantics(
              label: texts.voiceLabel,
              child: Text(voiceTime(length), style: widget.style),
            ),
            const SizedBox(width: 8),
          ],
        );
      },
    );
  }
}

/// In place of the text field while the button is held (0018, "Texter i
/// appen"): how long the recording has gone on, and a bar for how much
/// room is left. No fixed end time, since the limit is in bytes.
class VoiceRecordingBar extends StatelessWidget {
  const VoiceRecordingBar({super.key, required this.recording});

  final VoiceDraftState recording;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final time = voiceTime(Duration(seconds: recording.seconds));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            recording.full ? texts.voiceFull : texts.voiceRecording(time),
            style: TextStyle(color: context.sha.text),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: recording.left,
            minHeight: 4,
            semanticsLabel: texts.voiceLeft,
            semanticsValue: '${(recording.left * 100).round()} %',
          ),
        ],
      ),
    );
  }
}

/// In place of the input while a voice message is recorded and not yet
/// sent: how long it is, and the buttons that send it or drop it.
class VoiceDraftPanel extends StatelessWidget {
  const VoiceDraftPanel({
    super.key,
    required this.clip,
    required this.onSend,
    required this.onCancel,
  });

  final Uint8List clip;

  /// Null while a message is being sent.
  final VoidCallback? onSend;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final length = VoiceClip.check(clip) ?? Duration.zero;
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        color: context.sha.surface,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Row(
              children: [
                Icon(Icons.mic_rounded, color: context.sha.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${texts.voiceLabel} ${voiceTime(length)}',
                    style: TextStyle(color: context.sha.text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            // A Wrap, as for the picture: the buttons of the theme are as
            // wide as they are let to be.
            Wrap(
              spacing: 8,
              children: [
                TextButton(onPressed: onCancel, child: Text(texts.cancel)),
                FilledButton(onPressed: onSend, child: Text(texts.send)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The button that records while it is held. A short press says how it
/// is used.
class VoiceButton extends StatelessWidget {
  const VoiceButton({
    super.key,
    required this.recording,
    required this.onHold,
    required this.onRelease,
    required this.onTap,
  });

  final bool recording;

  /// Null while the button cannot be used.
  final VoidCallback? onHold;
  final VoidCallback onRelease;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final hold = onHold;
    return Semantics(
      button: true,
      enabled: hold != null,
      label: texts.recordVoice,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPressStart: hold == null ? null : (_) => hold(),
        // Also when the button can no longer be used: what is being
        // recorded must end when the finger is lifted.
        onLongPressEnd: (_) => onRelease(),
        onLongPressCancel: onRelease,
        child: SizedBox.square(
          dimension: 48,
          child: Icon(
            recording ? Icons.mic_rounded : Icons.mic_none_rounded,
            color: recording
                ? context.sha.danger
                : hold == null
                ? context.sha.textSecondary
                : context.sha.text,
          ),
        ),
      ),
    );
  }
}
