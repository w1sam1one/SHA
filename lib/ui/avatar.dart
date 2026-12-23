import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../crypto/crypto.dart';
import 'trust_display.dart';

/// Initials avatar with a colour picked from the contact's identity hash and
/// the "verified in person" badge (every contact is verified in person).
class ContactAvatar extends StatelessWidget {
  const ContactAvatar({
    super.key,
    required this.name,
    required this.hash,
    this.size = 44,
  });

  final String name;
  final IdentityHash hash;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = avatarColors[hash.bytes[0] % avatarColors.length];
    final badge = size * 0.44;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          CircleAvatar(
            radius: size / 2,
            backgroundColor: bg,
            child: Text(
              initials(name),
              style: TextStyle(
                color: fg,
                fontSize: size * 0.34,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Positioned(right: -3, bottom: -3, child: VerifiedBadge(size: badge)),
        ],
      ),
    );
  }

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final letters = parts.take(2).map((p) => p.characters.first.toUpperCase());
    return letters.join();
  }
}
