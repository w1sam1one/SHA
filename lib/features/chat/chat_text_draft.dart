import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What is written in the chat with one contact and not yet sent. Not in
/// the page's own state, for the same reason as `ChatImageDraft`: the page
/// is closed when the app locks, and a half-written message went with it
/// (granskningen 2026-12-27). In memory only, never saved: it goes when
/// the app is closed, the contact is removed or every chat is deleted.
class ChatTextDraft extends Notifier<String> {
  ChatTextDraft(this.contactId);

  final String contactId;

  @override
  String build() => '';

  void write(String text) => state = text;
}

final chatTextDraftProvider =
    NotifierProvider.family<ChatTextDraft, String, String>(ChatTextDraft.new);
