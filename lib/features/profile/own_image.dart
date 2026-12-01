import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transport/transport.dart';
import 'profile_image.dart';

enum OwnImageState {
  idle,

  /// The phone's chooser is open, or the picture is being saved.
  working,

  /// The chosen picture could not be used.
  unusable,

  /// The change could not be saved.
  notSaved,
}

/// Chooses and removes the user's own picture (0015 item 1, F24b).
///
/// Not in the page's own state: the phone's chooser puts the app in the
/// background, and if the app locks meanwhile the page is closed
/// (`AppLockGate`). The chosen picture is saved all the same, and is there
/// when the user has unlocked the app.
class OwnImage extends Notifier<OwnImageState> {
  @override
  OwnImageState build() => OwnImageState.idle;

  /// Opens the phone's chooser and saves the picture the user chose,
  /// remade. Nothing changes if none was chosen.
  Future<void> choose() => _work(() async {
    final made = await ref.read(profileImagePlatformProvider).pick();
    if (made != null) await _save(made);
  });

  /// Removes the picture, which is sent to the contacts too.
  Future<void> remove() => _work(() => _save(null));

  Future<void> _work(Future<void> Function() work) async {
    if (state == OwnImageState.working) return;
    state = OwnImageState.working;
    try {
      await work();
      if (ref.mounted) state = OwnImageState.idle;
    } on ProfileImageException {
      if (ref.mounted) state = OwnImageState.unusable;
    } on Object {
      // Nothing of the error is shown or kept: it may describe the file.
      if (ref.mounted) state = OwnImageState.notSaved;
    }
  }

  /// Forgets an old failure, when the page is opened again.
  void forget() {
    if (state != OwnImageState.working) state = OwnImageState.idle;
  }

  Future<void> _save(Uint8List? image) {
    final now = ref.read(transportClockProvider)();
    return ref
        .read(transportSettingsProvider.notifier)
        .change((settings) => settings.withProfileImage(image, now));
  }
}

final ownImageProvider = NotifierProvider<OwnImage, OwnImageState>(
  OwnImage.new,
);
