import 'package:flutter/painting.dart';

/// Empties Flutter's own memory of pictures it has drawn. It keeps up to
/// 100 MB of them, also after their chat is closed or removed, so pictures
/// from a chat stayed readable in the app's memory (granskningen
/// 2026-12-27). One that is still on the screen is drawn again.
void forgetDecodedPictures() => PaintingBinding.instance.imageCache
  ..clear()
  ..clearLiveImages();
