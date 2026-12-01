// F26b part 3 in docs/ROADMAP.md, 0017 "Avsändaren" 1 and 2: the picture
// the user chose waits, remade, until the user sends it or drops it.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/features/chat/chat_image.dart';
import 'package:sha/features/chat/chat_image_draft.dart';

import '../support/test_jpeg.dart';

final class _Chooser implements ChatImagePlatform {
  Uint8List? next;
  Object? fail;
  Completer<void>? done;
  int opened = 0;

  @override
  Future<Uint8List?> pick() async {
    opened++;
    await done?.future;
    final fail = this.fail;
    if (fail != null) throw fail;
    return next;
  }

  @override
  Future<Uint8List> remake(Uint8List original) => throw UnimplementedError();
}

(ProviderContainer, _Chooser) _bench() {
  final chooser = _Chooser();
  final container = ProviderContainer(
    overrides: [chatImagePlatformProvider.overrideWithValue(chooser)],
  );
  addTearDown(container.dispose);
  return (container, chooser);
}

void main() {
  final picture = testJpeg();

  test('the chosen picture is kept for its own chat until it is taken, '
      'once', () async {
    final (container, chooser) = _bench();
    chooser.next = picture;
    final draft = container.read(chatImageDraftProvider('a').notifier);
    await draft.choose();
    expect(container.read(chatImageDraftProvider('a')).image, picture);
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.idle,
    );
    expect(container.read(chatImageDraftProvider('b')).image, isNull);

    expect(draft.take(), picture);
    expect(draft.take(), isNull, reason: 'never sent twice');
    expect(container.read(chatImageDraftProvider('a')).image, isNull);
  });

  test('nothing chosen changes nothing', () async {
    final (container, _) = _bench();
    await container.read(chatImageDraftProvider('a').notifier).choose();
    final state = container.read(chatImageDraftProvider('a'));
    expect(state.image, isNull);
    expect(state.status, ChatImageDraftStatus.idle);
  });

  test('working while the chooser is open, and it is opened once', () async {
    final (container, chooser) = _bench();
    chooser
      ..next = picture
      ..done = Completer();
    final draft = container.read(chatImageDraftProvider('a').notifier);
    final first = draft.choose();
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.working,
    );
    await draft.choose();
    expect(chooser.opened, 1);
    chooser.done!.complete();
    await first;
    expect(container.read(chatImageDraftProvider('a')).image, picture);
  });

  test('a picture that cannot be used, and another failure: said until '
      'the chat is opened again, and nothing of the error is kept', () async {
    final (container, chooser) = _bench();
    final draft = container.read(chatImageDraftProvider('a').notifier);
    chooser.fail = const ChatImageException();
    await draft.choose();
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.unusable,
    );
    draft.forget();
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.idle,
    );

    chooser.fail = StateError('/sdcard/hemlig.jpg');
    await draft.choose();
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.failed,
    );
    draft.forget();
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.idle,
    );
  });

  test('opening the chat again keeps a chosen picture', () async {
    final (container, chooser) = _bench();
    chooser.next = picture;
    final draft = container.read(chatImageDraftProvider('a').notifier);
    await draft.choose();
    draft.forget();
    expect(container.read(chatImageDraftProvider('a')).image, picture);
  });

  test('a picture chosen for a contact that is removed meanwhile is '
      'dropped', () async {
    final (container, chooser) = _bench();
    chooser
      ..next = picture
      ..done = Completer();
    final choosing = container
        .read(chatImageDraftProvider('a').notifier)
        .choose();
    container.invalidate(chatImageDraftProvider('a'));
    chooser.done!.complete();
    await choosing;
    expect(container.read(chatImageDraftProvider('a')).image, isNull);
    expect(
      container.read(chatImageDraftProvider('a')).status,
      ChatImageDraftStatus.idle,
    );
  });
}
