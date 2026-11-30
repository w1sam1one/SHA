import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../l10n/app_texts.dart';
import '../../ui/hash_format.dart';
import '../../ui/identicon.dart';
import '../../ui/technical_info_sheet.dart';
import 'identity_controller.dart';

/// Shown once, right after the identity has been generated.
class IdentityScreen extends ConsumerWidget {
  const IdentityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(ownIdentityProvider);
    final t = AppTexts.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                children: [
                  const SizedBox(height: 12),
                  const _Brand(),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 160,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        _ring(176, context.sha.surface),
                        _ring(136, context.sha.surfaceHigh),
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: context.sha.primaryContainer,
                            borderRadius: BorderRadius.circular(30),
                          ),
                          alignment: Alignment.center,
                          child: Identicon(hash: identity.hash),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    t.welcomeTitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t.welcomeText,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 22 / 15,
                      color: context.sha.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  _HashCard(
                    lines: hashLines(identity.hash),
                    hex: identity.hash.hex,
                  ),
                  const SizedBox(height: 22),
                  _Point(
                    icon: Icons.memory_rounded,
                    text: switch (ref.watch(keyProtectionProvider)) {
                      AsyncData(:final value) => t.keyProtection(value),
                      _ => t.keyProtectionChecking,
                    },
                  ),
                  _Point(
                    icon: Icons.phonelink_erase_rounded,
                    text: t.welcomeNoNumber,
                  ),
                  _Point(
                    icon: Icons.people_alt_outlined,
                    text: t.welcomeContacts,
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => showTechnicalInfoSheet(context),
                      child: Text(t.technicalInfo),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Column(
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: () => ref
                        .read(identityProvider.notifier)
                        .completeOnboarding(),
                    child: Text(t.continueButton),
                  ),
                  TextButton(
                    onPressed: () => _explainHash(context),
                    child: Text(t.whatIsIdentity),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _ring(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color),
    ),
  );

  void _explainHash(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.sha.navBar,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Text(
          AppTexts.of(context).identityExplained,
          style: const TextStyle(fontSize: 15, height: 1.5),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user_outlined,
          color: context.sha.primary,
          size: 22,
        ),
        const SizedBox(width: 8),
        const Text(
          'SHA',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.7,
          ),
        ),
      ],
    );
  }
}

class _HashCard extends StatelessWidget {
  const _HashCard({required this.lines, required this.hex});

  final List<String> lines;
  final String hex;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 16),
      decoration: BoxDecoration(
        color: context.sha.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppTexts.of(context).identityHeading,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: context.sha.textSecondary,
                  ),
                ),
              ),
              if (kDebugMode)
                IconButton(
                  tooltip: 'Kopiera identitetshash',
                  color: context.sha.textSecondary,
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: hex));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Identitetshash kopierad')),
                    );
                  },
                ),
            ],
          ),
          for (final line in lines)
            Text(
              line,
              style: TextStyle(
                fontFamily: ShaFonts.mono,
                fontSize: 18,
                height: 28 / 18,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.9,
                color: context.sha.text,
              ),
            ),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: context.sha.surface,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: context.sha.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, color: context.sha.text),
            ),
          ),
        ],
      ),
    );
  }
}
