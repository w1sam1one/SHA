import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'chat_image.dart';

enum ChatImageDraftStatus {
  idle,

  /// The phone's chooser is open, or the picture is being remade.
  working,

  /// The chosen picture could not be used.
  unusable,

  /// Something else went wrong.
  failed,
}

/// A picture chosen for a chat and not yet sent (0017, "Avsändaren" 1 and
/// 2): [image] is the remade picture, which the chat shows before the user
/// sends it.
final class ChatImageDraftState {
  const ChatImageDraftState({
    this.status = ChatImageDraftStatus.idle,
    this.image,
  });

  final ChatImageDraftStatus status;
  final Uint8List? image;
}

/// Chooses a picture for the chat with one contact. Nothing is sent from
/// here: the chat shows the remade picture, and the user sends it or
/// changes their mind.
///
/// Not in the page's own state: the phone's chooser puts the app in the
/// background, and if the app locks meanwhile the page is closed
/// (`AppLockGate`). The chosen picture is then still here, in memory only,
/// when the chat is opened again.
class ChatImageDraft extends Notifier<ChatImageDraftState> {
  ChatImageDraft(this.contactId);

  final String contactId;

  @override
  ChatImageDraftState build() => const ChatImageDraftState();

  /// Opens the phone's chooser and keeps the picture the user chose,
  /// remade. Nothing changes if none was chosen.
  Future<void> choose() async {
    if (state.status == ChatImageDraftStatus.working) return;
    state = const ChatImageDraftState(status: ChatImageDraftStatus.working);
    try {
      final made = await ref.read(chatImagePlatformProvider).pick();
      // The contact was removed meanwhile: the picture is dropped.
      if (!ref.mounted) return;
      state = ChatImageDraftState(image: made);
    } on ChatImageException {
      if (ref.mounted) {
        state = const ChatImageDraftState(
          status: ChatImageDraftStatus.unusable,
        );
      }
    } on Object {
      // Nothing of the error is shown or kept: it may describe the file.
      if (ref.mounted) {
        state = const ChatImageDraftState(status: ChatImageDraftStatus.failed);
      }
    }
  }

  /// The chosen picture, which is then no longer kept here: it is sent, or
  /// the user changed their mind.
  Uint8List? take() {
    final image = state.image;
    if (image != null) state = const ChatImageDraftState();
    return image;
  }

  /// Forgets an old failure, when the chat is opened again.
  void forget() {
    if (state.status == ChatImageDraftStatus.unusable ||
        state.status == ChatImageDraftStatus.failed) {
      state = const ChatImageDraftState();
    }
  }
}

final chatImageDraftProvider =
    NotifierProvider.family<ChatImageDraft, ChatImageDraftState, String>(
      ChatImageDraft.new,
    );
