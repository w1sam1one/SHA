import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'profile_image.dart';

/// A picture a person has chosen for itself (0015), round. [bytes] have
/// passed [ProfileImage.check]; if they still cannot be shown, nothing is.
class ProfilePicture extends StatelessWidget {
  const ProfilePicture({
    super.key,
    required this.bytes,
    required this.label,
    this.size = 96,
  });

  final Uint8List bytes;

  /// Read out by a screen reader.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
    child: Image.memory(
      bytes,
      width: size,
      height: size,
      fit: BoxFit.cover,
      // Never decoded bigger than the app's own pictures are.
      cacheWidth: ProfileImage.side,
      cacheHeight: ProfileImage.side,
      gaplessPlayback: true,
      semanticLabel: label,
      errorBuilder: (_, _, _) => SizedBox.square(dimension: size),
    ),
  );
}
