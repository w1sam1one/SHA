import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../contacts/meeting_row.dart';
import '../../app/theme.dart';
import '../../l10n/app_texts.dart';
import '../../ui/receipt_rings.dart';
import '../../ui/avatar.dart';
import '../../ui/technical_info_sheet.dart';
import '../../ui/trust_display.dart';
import '../contacts/contact_screen.dart';
import '../contacts/contacts_store.dart';
import '../lock/app_lock.dart';
import '../transport/transport.dart';
import '../transport/transport_settings.dart';
import 'chat_controller.dart';
import 'chat_image.dart';
import 'chat_image_draft.dart';
import 'chat_picture.dart';
import 'chat_text_draft.dart';
import 'chat_voice.dart';
import 'delivery.dart';
import 'message_store.dart';
import 'messaging_service.dart';
import 'pieces.dart';
import 'voice_clip.dart';
import 'voice_draft.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.contactId});

  final String contactId;

  /// The page of each chat that is open, by contact ID.
  static final Map<String, ModalRoute<Object?>> _open = {};

  /// Opens the chat. If it is already open under other pages, that page is
  /// taken away first, so that the same chat is never open twice.
  static Future<void> open(BuildContext context, String contactId) {
    final navigator = Navigator.of(context);
    final before = _open[contactId];
    if (before != null && before.isActive && before.navigator == navigator) {
      // A dialog or a sheet on top is closed: it would be left behind,
      // without its page, when the chat under it is moved. One that has
      // another page over it is not found.
      if (!before.isCurrent) navigator.popUntil((r) => r is! PopupRoute);
      if (before.isCurrent) return Future.value();
      navigator.removeRoute(before);
    }
    return navigator.push(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(contactId: contactId)),
    );
  }

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

/// The text in the input, kept in [chatTextDraftProvider]. By the
/// container, since the page may be gone when a failed message comes back.
final class _TextDraft {
  _TextDraft(this._container, this._contactId);

  final ProviderContainer _container;
  final String _contactId;

  String read() => _container.read(chatTextDraftProvider(_contactId));

  void write(String text) {
    if (text == read()) return;
    _container.read(chatTextDraftProvider(_contactId).notifier).write(text);
  }

  /// Puts back [text] before what was written since, unless the contact has
  /// been removed: then nothing about it is kept.
  void giveBack(String text) {
    final contacts = _container.read(contactsProvider.notifier);
    if (contacts.byId(_contactId) == null) return;
    final since = read();
    write(since.isEmpty ? text : '$text\n$since');
  }
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  late final TextEditingController _input = TextEditingController(
    text: _draft.read(),
  )..addListener(() => _draft.write(_input.text));
  late final _TextDraft _draft;
  bool _sending = false;

  late final AppLifecycleListener _lifecycle;
  ModalRoute<Object?>? _route;
  bool? _inFront;

  @override
  void initState() {
    super.initState();
    // A failure to choose a picture from an earlier visit is not shown
    // again. A chosen picture is kept.
    final draft = ref.read(chatImageDraftProvider(widget.contactId).notifier);
    Future.microtask(draft.forget);
    // The same for a recording. One that was made is kept.
    _voice = ref.read(voiceDraftProvider(widget.contactId).notifier);
    _playing = ref.read(voicePlayingProvider.notifier);
    Future.microtask(_voice.forget);
    _draft = _TextDraft(
      ProviderScope.containerOf(context, listen: false),
      widget.contactId,
    );
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _tellInFront());
    if (ref.exists(appLockProvider)) {
      ref.listenManual(appLockProvider, (_, _) => _tellInFront());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && !identical(route, _route)) {
      _route = route;
      ChatScreen._open[widget.contactId] = route;
    }
    _tellInFront();
  }

  /// Read from the lock itself, not from what is drawn: nothing is drawn
  /// while the app is away, so when it comes back the page would still
  /// look uncovered, before the lock has decided anything (granskningen av
  /// #179). True where there is no lock at all (tests of this page alone).
  bool get _unlocked =>
      !ref.exists(appLockProvider) ||
      ref.read(appLockProvider) == AppLockState.open;

  /// Tells the chat whether the user can see it ([ChatController.inFront]).
  /// Called when a page is opened or closed over it, when the lock covers
  /// it, and when the app leaves the screen or comes back.
  void _tellInFront() {
    if (!mounted) return;
    final app = WidgetsBinding.instance.lifecycleState;
    final now =
        (_route?.isCurrent ?? true) &&
        _unlocked &&
        (app == null || app == AppLifecycleState.resumed);
    if (now == _inFront) return;
    _inFront = now;
    ref.read(chatProvider(widget.contactId).notifier).setInFront(now);
  }

  late final VoiceDraft _voice;
  late final VoicePlaying _playing;

  /// A short press on the microphone button: how it is used is said above
  /// the input, not over the button, until it is held.
  bool _voiceHint = false;

  @override
  void dispose() {
    _lifecycle.dispose();
    if (identical(ChatScreen._open[widget.contactId], _route)) {
      ChatScreen._open.remove(widget.contactId);
    }
    _input.dispose();
    // The chat is closed, as when the app locks: nothing is recorded or
    // played any more. After this frame, when the providers may change.
    final (voice, playing) = (_voice, _playing);
    Future.microtask(() {
      try {
        voice.drop();
        playing.stop().ignore();
      } on StateError {
        // The app is closing: there is nothing left to stop.
      }
    });
    super.dispose();
  }

  /// The button is held (0018, "Så skulle det fungera" 1): the first time,
  /// the app explains before Android asks.
  Future<void> _holdVoice() async {
    if (_voiceHint) setState(() => _voiceHint = false);
    if (await _voice.begin() || !mounted) return;
    final texts = AppTexts.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(texts.voiceExplain),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.continueButton),
          ),
        ],
      ),
    );
    if (yes == true) await _voice.ask();
  }

  /// Sends the voice message that was recorded (0018). It is taken from
  /// the draft first, so it is never sent twice.
  Future<void> _sendVoice() async {
    if (_sending) return;
    final clip = _voice.take();
    if (clip == null) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatProvider(widget.contactId).notifier).sendVoice(clip);
    } catch (e) {
      if (mounted) {
        final texts = AppTexts.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is VoiceException ? texts.voiceFailed : texts.describeError(e),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    final text = _input.text;
    if (text.trim().isEmpty || _sending) return;
    setState(() => _sending = true);
    // Emptied at once: what is written while this is saved belongs to the
    // next message (kodgranskningen 2026-12-07, finding 7).
    _input.clear();
    try {
      await ref.read(chatProvider(widget.contactId).notifier).send(text);
    } catch (e) {
      if (!mounted) {
        // The page was closed meanwhile: the text is there next time.
        _draft.giveBack(text);
      } else {
        // Nothing was saved: the text comes back, before what was written
        // meanwhile.
        final since = _input.text;
        final back = since.isEmpty ? text : '$text\n$since';
        _input.value = TextEditingValue(
          text: back,
          selection: TextSelection.collapsed(offset: back.length),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is MessageTooLongException
                  ? AppTexts.of(context).messageTooLong
                  : AppTexts.of(context).describeError(e),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Sends the picture the user chose (0017). It is taken from the draft
  /// first, so it is never sent twice.
  Future<void> _sendImage() async {
    if (_sending) return;
    final image = ref
        .read(chatImageDraftProvider(widget.contactId).notifier)
        .take();
    if (image == null) return;
    setState(() => _sending = true);
    try {
      await ref.read(chatProvider(widget.contactId).notifier).sendImage(image);
    } catch (e) {
      if (mounted) {
        final texts = AppTexts.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is ChatImageException
                  ? texts.ownImageFailed
                  : texts.describeError(e),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// "Ta bort" on a message that the server refused.
  Future<void> _removeRefused(ChatMessage message) async {
    final texts = AppTexts.of(context);
    final transport = ref.read(transportProvider);
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(texts.notTakenRemoveTitle),
        content: Text(texts.notTakenRemoveText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.notTakenRemove),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await transport.removeRefused(widget.contactId, message);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppTexts.of(context).describeError(e))),
      );
    }
  }

  /// The chat's theme (F18): "Svartvitt" wraps the page in the black and
  /// white palette; the rest of the app keeps its theme.
  @override
  Widget build(BuildContext context) {
    // Everything the page shows is watched here, in the screen's own build,
    // and handed to the page, which is built under the chat's theme (review
    // of F18).
    final contact = ref.watch(
      contactsProvider.select(
        (all) => all.where((c) => c.id == widget.contactId).firstOrNull,
      ),
    );
    final view = ref.watch(chatProvider(widget.contactId));
    final status = ref.watch(serverStatusProvider);
    final settings = ref.watch(transportSettingsProvider).value;
    final incognito = ref.watch(incognitoKeyboardProvider);
    final draft = ref.watch(chatImageDraftProvider(widget.contactId));
    final receiving = ref.watch(
      incomingFilesProvider.select((all) => all[widget.contactId] ?? 0),
    );
    final receivingVoice = ref.watch(
      incomingVoiceProvider.select((all) => all[widget.contactId] ?? 0),
    );
    final voice = ref.watch(voiceDraftProvider(widget.contactId));
    // Emptied from outside: "Radera alla chattar" while the chat is open
    // under the settings.
    ref.listen(chatTextDraftProvider(widget.contactId), (_, text) {
      if (text.isEmpty && _input.text.isNotEmpty) _input.clear();
    });
    final mono = settings?.chatTheme(widget.contactId) == ChatTheme.monochrome;
    // Always a Theme, so the page is not rebuilt from scratch when the
    // choice changes.
    return Theme(
      data: mono ? buildShaTheme(ShaColors.monochrome) : Theme.of(context),
      child: Builder(
        builder: (context) => _page(
          context,
          contact,
          view,
          status,
          settings,
          incognito,
          draft,
          receiving,
          receivingVoice,
          voice,
        ),
      ),
    );
  }

  Future<void> _setTheme(TransportSettings? settings, ChatTheme theme) async {
    if (settings == null) return;
    try {
      await ref
          .read(transportSettingsProvider.notifier)
          .change((s) => s.withChatTheme(widget.contactId, theme));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppTexts.of(context).describeError(e))),
        );
      }
    }
  }

  Widget _page(
    BuildContext context,
    Contact? contact,
    ChatView view,
    ServerStatus status,
    TransportSettings? settings,
    bool incognito,
    ChatImageDraftState draft,
    int receiving,
    int receivingVoice,
    VoiceDraftState voice,
  ) {
    final texts = AppTexts.of(context);
    final chosen = draft.image;
    final recorded = voice.clip;
    final recording = voice.status == VoiceDraftStatus.recording;
    final voiceText = switch (voice.status) {
      VoiceDraftStatus.denied => texts.voiceDenied,
      VoiceDraftStatus.discarded => texts.voiceDiscarded,
      VoiceDraftStatus.failed => texts.voiceFailed,
      VoiceDraftStatus.idle || VoiceDraftStatus.recording => null,
    };
    if (contact == null) {
      return Scaffold(body: Center(child: Text(texts.contactMissing)));
    }
    final statusText = _statusText(
      texts,
      noServer: settings != null && settings.server == null,
      status: status,
      waiting: view.messages.any((m) => m.pending),
      // 0029: what the meeting's key waits for, when nothing about the
      // server is more urgent.
      // A blocked contact gets no confirmation: nothing is waited for.
      meeting: (settings?.isBlocked(widget.contactId) ?? false)
          ? null
          : meetingRowText(texts, contact),
    );
    final lost = maybeLost(view.messages, ref.read(transportClockProvider)());
    // Said once, after the last of them, and not when the contact has
    // written since.
    final lastLost = view.messages.lastIndexWhere((m) => lost.contains(m.id));
    final explains =
        lastLost >= 0 && !view.messages.skip(lastLost).any((m) => !m.outgoing)
        ? view.messages[lastLost].id
        : null;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        shape: Border(bottom: BorderSide(color: context.sha.divider)),
        actions: [
          PopupMenuButton<ChatTheme>(
            tooltip: texts.chatThemeTooltip,
            icon: const Icon(Icons.palette_outlined),
            onSelected: (t) => _setTheme(settings, t),
            itemBuilder: (_) => [
              for (final t in ChatTheme.values)
                CheckedPopupMenuItem<ChatTheme>(
                  value: t,
                  checked: settings?.chatTheme(widget.contactId) == t,
                  child: Text(texts.chatTheme(t)),
                ),
            ],
          ),
        ],
        // The picture and the name open the contact view (0015 item 7).
        title: Semantics(
          button: true,
          hint: texts.contactViewOpen,
          child: InkWell(
            onTap: () => ContactScreen.open(context, widget.contactId),
            child: SizedBox(
              height: kToolbarHeight,
              child: Row(
                children: [
                  ContactAvatar(
                    name: contact.name,
                    hash: contact.identity.hash,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          contact.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        VerifiedInPerson(
                          verifiedAt: contact.verifiedAt,
                          fontSize: 12.5,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              children: [
                // Pieces of a picture or a voice message have come, not
                // all (0017, 0018).
                if (receivingVoice > 0)
                  _ChatNotice(text: texts.voiceReceiving(receivingVoice)),
                if (receiving > receivingVoice)
                  _ChatNotice(
                    text: texts.imageReceiving(receiving - receivingVoice),
                  ),
                for (final m in view.messages.reversed) ...[
                  if (m.id == explains)
                    _ChatNotice(text: texts.maybeNotReceivedText(contact.name)),
                  switch (m.file?.problem) {
                    ChatFileProblem.incomplete => _ChatNotice(
                      text: m.file?.kind == PieceKind.voice
                          ? texts.voiceIncomplete(contact.name)
                          : texts.imageIncomplete(contact.name),
                    ),
                    ChatFileProblem.unreadable => _ChatNotice(
                      text: m.file?.kind == PieceKind.voice
                          ? texts.voiceUnreadable(contact.name)
                          : texts.imageUnreadable(contact.name),
                    ),
                    // Keyed: a picture is read once, for its own message.
                    null => _Bubble(
                      key: ValueKey(m.id),
                      contact: contact,
                      message: m,
                      maybeLost: lost.contains(m.id),
                      onRemove: m.pending && m.refused
                          ? () => _removeRefused(m)
                          : null,
                    ),
                  },
                ],
                for (final n
                    in texts
                        .failureNotices(contact.name, view.failures)
                        .reversed)
                  _ChatNotice(text: n),
                const SizedBox(height: 8),
                _E2eNotice(name: contact.name),
              ],
            ),
          ),
          if (statusText != null) _StatusNotice(text: statusText),
          if (settings?.isBlocked(widget.contactId) ?? false)
            _BlockedNotice(name: contact.name)
          else if (chosen != null)
            PictureDraftPanel(
              image: chosen,
              onSend: _sending ? null : _sendImage,
              onCancel: _sending
                  ? null
                  : ref
                        .read(chatImageDraftProvider(widget.contactId).notifier)
                        .take,
            )
          else if (recorded != null)
            VoiceDraftPanel(
              clip: recorded,
              onSend: _sending ? null : _sendVoice,
              onCancel: _sending ? null : _voice.take,
            )
          else ...[
            if (voiceText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    voiceText,
                    style: TextStyle(color: context.sha.danger),
                  ),
                ),
              )
            else if (_voiceHint && !recording)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    texts.recordVoiceHint,
                    style: TextStyle(color: context.sha.textSecondary),
                  ),
                ),
              ),
            if (draft.status == ChatImageDraftStatus.unusable ||
                draft.status == ChatImageDraftStatus.failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    draft.status == ChatImageDraftStatus.unusable
                        ? texts.ownImageFailed
                        : texts.errorGeneric,
                    style: TextStyle(color: context.sha.danger),
                  ),
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 12),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: texts.sendImage,
                      onPressed: draft.status == ChatImageDraftStatus.working
                          ? null
                          : ref
                                .read(
                                  chatImageDraftProvider(widget.contactId)
                                      .notifier,
                                )
                                .choose,
                      // The chooser may wait for a picture kept in the
                      // cloud.
                      icon: draft.status == ChatImageDraftStatus.working
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.image_outlined),
                    ),
                    // Kept in its place while it is held, so that the
                    // finger is still followed.
                    VoiceButton(
                      key: const ValueKey('voice-button'),
                      recording: recording,
                      onHold: _sending ? null : _holdVoice,
                      onRelease: _voice.release,
                      onTap: recording
                          ? null
                          : () => setState(() => _voiceHint = true),
                    ),
                    if (recording)
                      Expanded(child: VoiceRecordingBar(recording: voice))
                    else
                      Expanded(
                        child: TextField(
                          controller: _input,
                          minLines: 1,
                          maxLines: 5,
                          inputFormatters: const [
                            MaxTextLength(MessagingService.maxTextLength),
                          ],
                          // Ask the keyboard not to learn from what is typed,
                          // unless the user has turned it off (F17).
                          enableIMEPersonalizedLearning: !incognito,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: texts.messageHint,
                            filled: true,
                            fillColor: context.sha.surfaceHigh,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: texts.send,
                      iconSize: 22,
                      style: IconButton.styleFrom(
                        fixedSize: const Size(52, 52),
                      ),
                      onPressed: _sending ? null : _send,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// In place of the input while the contact is blocked (F17).
class _BlockedNotice extends StatelessWidget {
  const _BlockedNotice({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      width: double.infinity,
      color: context.sha.surfaceHigh,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Icon(Icons.block_rounded, color: context.sha.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppTexts.of(context).blockedNotice(name),
              style: TextStyle(color: context.sha.textSecondary),
            ),
          ),
        ],
      ),
    ),
  );
}

/// What the chat says about the server (0004 §10). "No server" comes from
/// the settings. "Full" is shown only in a chat with a message waiting.
/// Nothing when all is well or when there is no answer: messages then wait
/// in the outbox, and each one says it is not sent yet.
String? _statusText(
  AppTexts texts, {
  required bool noServer,
  required ServerStatus status,
  required bool waiting,
  String? meeting,
}) {
  if (noServer) {
    return texts.chatNoServer;
  }
  return switch (status) {
    ServerStatus.busy => texts.serverBusy,
    ServerStatus.noTor => texts.torNoOrbot,
    ServerStatus.full when waiting => texts.serverFull,
    _ => meeting,
  };
}

/// Stops the text at [max] UTF-16 units, counted as
/// [MessagingService.send] counts them. `TextField.maxLength` counts what
/// is seen as one character, so a text with many emojis fitted in the field
/// and was then refused as too long.
class MaxTextLength extends TextInputFormatter {
  const MaxTextLength(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    // A text that is too long already may always be made shorter.
    if (text.length <= max || text.length < oldValue.text.length) {
      return newValue;
    }
    if (oldValue.text.length >= max) return oldValue;
    // Cut between two characters, never inside an emoji.
    final cut = StringBuffer();
    for (final c in text.characters) {
      if (cut.length + c.length > max) break;
      cut.write(c);
    }
    return TextEditingValue(
      text: cut.toString(),
      // The cursor stays after what was pasted, if that is left.
      selection: TextSelection.collapsed(
        offset: newValue.selection.extentOffset.clamp(0, cut.length),
      ),
    );
  }
}

/// The server's state, above the text field. Neutral (not a warning): the
/// app keeps the message and tries again by itself.
class _StatusNotice extends StatelessWidget {
  const _StatusNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: context.sha.surface,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 18,
              color: context.sha.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 18 / 13,
                color: context.sha.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A collected line about messages that could not be read (0004 §10).
class _ChatNotice extends StatelessWidget {
  const _ChatNotice({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: context.sha.navBar,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 18 / 12.5,
            color: context.sha.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _E2eNotice extends StatelessWidget {
  const _E2eNotice({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: context.sha.navBar,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: context.sha.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppTexts.of(context).chatEncrypted(name),
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 18 / 12.5,
                      color: context.sha.textSecondary,
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () => showTechnicalInfoSheet(context),
                    child: Text(AppTexts.of(context).technicalInfo),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.contact,
    required this.message,
    required this.maybeLost,
    required this.onRemove,
  });

  final Contact contact;
  final ChatMessage message;

  /// The server has deleted it, and the app does not know that it came.
  final bool maybeLost;

  /// Set for a message that the server refused.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final out = message.outgoing;
    final file = message.file;
    final failed = message.text == null;
    final texts = AppTexts.of(context);
    final sent = texts.timeOrDay(message.sentAt, DateTime.now());
    final waits = out && !message.pending && sentMessagesWait(contact);
    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: out ? context.sha.primaryContainer : context.sha.surfaceHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(out ? 20 : 6),
            bottomRight: Radius.circular(out ? 6 : 20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (file != null && file.kind == PieceKind.voice)
              ChatVoice(
                contact: contact,
                message: message,
                style: TextStyle(
                  fontSize: 15,
                  height: 21 / 15,
                  color: out
                      ? context.sha.bubbleOutgoingText
                      : context.sha.text,
                ),
                goneStyle: TextStyle(
                  fontSize: 15,
                  height: 21 / 15,
                  fontStyle: FontStyle.italic,
                  color: out
                      ? context.sha.bubbleOutgoingText
                      : context.sha.text,
                ),
              )
            else if (file != null)
              ChatPicture(
                contact: contact,
                message: message,
                goneStyle: TextStyle(
                  fontSize: 15,
                  height: 21 / 15,
                  fontStyle: FontStyle.italic,
                  color: out
                      ? context.sha.bubbleOutgoingText
                      : context.sha.text,
                ),
              )
            else
              Text(
                failed ? texts.messageUnreadable : message.text ?? '',
                style: TextStyle(
                  fontSize: 15,
                  height: 21 / 15,
                  fontStyle: failed ? FontStyle.italic : null,
                  color: out
                      ? context.sha.bubbleOutgoingText
                      : context.sha.text,
                ),
              ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    message.pending
                        ? onRemove != null
                              ? texts.notTaken(sent)
                              : texts.notSentYet(sent)
                        : maybeLost
                        ? texts.maybeNotReceived(sent)
                        // 0029: the server has it, but it is not read before
                        // the meeting is confirmed. Never shown as sent
                        // until then.
                        : waits
                        ? texts.waitsForMeeting(sent)
                        : sent,
                    style: TextStyle(
                      fontSize: 11,
                      color: out
                          ? context.sha.bubbleOutgoingMeta
                          : context.sha.bubbleIncomingMeta,
                    ),
                  ),
                ),
                // 0031: one ring when the server has it, two that link when
                // the contact has said it was shown. None before that.
                if (out && !message.pending && !waits) ...[
                  const SizedBox(width: 5),
                  ReceiptRings(
                    read: message.read,
                    label: message.read ? texts.receiptRead : texts.receiptSent,
                    sentColor: context.sha.bubbleOutgoingMeta,
                    readColor: context.sha.bubbleOutgoingText,
                  ),
                ],
              ],
            ),
            if (onRemove != null)
              TextButton(
                onPressed: onRemove,
                style: TextButton.styleFrom(
                  foregroundColor: context.sha.bubbleOutgoingText,
                ),
                child: Text(texts.notTakenRemove),
              ),
          ],
        ),
      ),
    );
  }
}
