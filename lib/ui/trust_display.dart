import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../l10n/app_texts.dart';

// The only place that decides how "verified in person" looks and reads.
// Every contact exists only because two people met and scanned each other's
// codes, so a contact is verified by definition: there is no unverified or
// changed-key state to show. Green and this icon mean exactly that, nothing
// else (enforced by test/security/trust_display_test.dart). The words are
// in `lib/l10n`, and only this file reads them.

/// The colour of "verified in person" in the current theme.
Color _verifiedColor(BuildContext context) => context.sha.success;
const IconData _verifiedIcon = Icons.verified_rounded;

/// Section header above the contact list.
String verifiedHeading(BuildContext context, int count) =>
    AppTexts.of(context).verifiedSectionTitle(count);

/// The icon, the words and the day they met, on one line.
class VerifiedInPerson extends StatelessWidget {
  const VerifiedInPerson({
    super.key,
    required this.verifiedAt,
    this.fontSize = 13,
  });

  final DateTime verifiedAt;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final t = AppTexts.of(context);
    return Semantics(
      label: t.verifiedSpoken(verifiedAt),
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(
            _verifiedIcon,
            size: fontSize + 2,
            color: _verifiedColor(context),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: t.verifiedInPerson,
                    style: TextStyle(
                      color: _verifiedColor(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(text: ' · ${t.metOn(verifiedAt)}'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                color: context.sha.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small badge drawn on every contact's avatar.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppTexts.of(context).verifiedInPerson,
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.sha.background,
          shape: BoxShape.circle,
        ),
        child: Icon(
          _verifiedIcon,
          size: size * 0.85,
          color: _verifiedColor(context),
        ),
      ),
    );
  }
}
