import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/clean_jpeg.dart';
import '../../l10n/app_texts.dart';
import '../contacts/contacts_store.dart';
import 'chat_files.dart';
import 'chat_image.dart';
import 'message_store.dart';

/// A picture in the chat (0017): read from the vault when it comes into
/// view ([ChatFiles.bytes], which checks a received picture again before
/// it is decoded), and shown larger when it is tapped. A picture cannot be
/// saved to the phone's gallery from here (0017, question 8).
///
/// OGRANSKAT (0017): the picture is decoded by Flutter's own decoder.
class ChatPicture extends ConsumerStatefulWidget {
  const ChatPicture({
    super.key,
    required this.contact,
    required this.message,
    required this.goneStyle,
  });

  final Contact contact;
  final ChatMessage message;

  /// The style of the text shown in place of a picture that is gone.
  final TextStyle goneStyle;

  /// The largest a picture is drawn in the chat.
  static const double maxWidth = 252;
  static const double maxHeight = 336;

  @override
  ConsumerState<ChatPicture> createState() => _ChatPictureState();
}

class _ChatPictureState extends ConsumerState<ChatPicture> {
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
    final gone = Text(texts.imageGone, style: widget.goneStyle);
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (context, read) {
        if (read.connectionState != ConnectionState.done) {
          return const SizedBox(
            width: ChatPicture.maxWidth,
            height: ChatPicture.maxWidth * 3 / 4,
          );
        }
        final bytes = read.data;
        final size = bytes == null
            ? null
            : CleanJpeg.sizeOf(bytes, maxBytes: ChatImage.maxBytes);
        if (bytes == null || size == null) return gone;
        final scale = math.min(
          1.0,
          math.min(
            ChatPicture.maxWidth / size.width,
            ChatPicture.maxHeight / size.height,
          ),
        );
        final width = size.width * scale;
        final height = size.height * scale;
        final pixels = (width * MediaQuery.devicePixelRatioOf(context)).round();
        return Semantics(
          button: true,
          label: texts.imageLabel,
          child: GestureDetector(
            onTap: () => _PictureScreen.open(context, bytes),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                bytes,
                width: width,
                height: height,
                fit: BoxFit.cover,
                // Decoded no larger than it is drawn.
                cacheWidth: math.max(1, pixels),
                gaplessPlayback: true,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => gone,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One picture on a page of its own, where it can be made larger.
class _PictureScreen extends StatelessWidget {
  const _PictureScreen(this.bytes);

  final Uint8List bytes;

  static Future<void> open(BuildContext context, Uint8List bytes) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => _PictureScreen(bytes)));

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.memory(
              bytes,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              semanticLabel: texts.imageLabel,
              errorBuilder: (_, _, _) => Text(texts.imageGone),
            ),
          ),
        ),
      ),
    );
  }
}

/// In place of the input while a picture is chosen and not yet sent
/// (0017): the remade picture, what the app has done with it, and the
/// buttons that send it or drop it.
class PictureDraftPanel extends StatelessWidget {
  const PictureDraftPanel({
    super.key,
    required this.image,
    required this.onSend,
    required this.onCancel,
  });

  final Uint8List image;

  /// Null while a message is being sent.
  final VoidCallback? onSend;
  final VoidCallback? onCancel;

  static const double _height = 96;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final pixels = (_height * MediaQuery.devicePixelRatioOf(context)).round();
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    image,
                    height: _height,
                    width: _height,
                    fit: BoxFit.cover,
                    cacheHeight: pixels,
                    gaplessPlayback: true,
                    semanticLabel: texts.imageLabel,
                    errorBuilder: (_, _, _) =>
                        const SizedBox.square(dimension: _height),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    texts.sendImageText,
                    style: TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: context.sha.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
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
