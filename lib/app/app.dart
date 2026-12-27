import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';
import '../crypto/crypto.dart';
import '../features/home/home_shell.dart';
import '../features/lock/app_lock.dart';
import '../features/onboarding/identity_controller.dart';
import '../features/onboarding/identity_recovery_screen.dart';
import '../features/onboarding/identity_screen.dart';
import '../features/transport/transport.dart';
import '../features/transport/transport_settings.dart';
import '../l10n/app_texts.dart';
import 'theme.dart';

class ShaApp extends ConsumerWidget {
  const ShaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The theme, the text size (F17) and the language (0022 (B2)). Until
    // the settings are read: as the phone, and the phone's own text size.
    final settings = ref.watch(transportSettingsProvider).value;
    final textSize = settings?.textSize ?? TextSize.normal;
    final language = settings?.language ?? AppLanguage.system;
    // For the few texts shown without a page (`AppTexts.current`).
    AppTexts.chosen = language;
    return MaterialApp(
      title: 'SHA',
      debugShowCheckedModeBanner: false,
      // The app's own texts come from `lib/l10n` (0022 (B2)) and Flutter's
      // own from `flutter_localizations` (0022 (A)): the license page, and
      // what TalkBack reads for the back button, copy and paste. Both in
      // the same language. English is first, so a phone in a third
      // language gets English (the owner's decision 2026-11-30).
      localizationsDelegates: const [
        AppTexts.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: const [Locale('en'), Locale('sv')],
      // The same rule as for what is shown without a page, also for a
      // list like Finnish, Swedish (Sweden), English, where Flutter's own
      // rule would take English (review of #116).
      localeListResolutionCallback: (phone, _) =>
          AppTexts.phoneLocale(phone ?? const []),
      // Null follows the phone.
      locale: switch (language) {
        AppLanguage.system => null,
        AppLanguage.sv => const Locale('sv'),
        AppLanguage.en => const Locale('en'),
      },
      theme: buildShaTheme(ShaColors.light),
      darkTheme: buildShaTheme(ShaColors.dark),
      themeMode: switch (settings?.theme ?? ThemeChoice.system) {
        ThemeChoice.system => ThemeMode.system,
        ThemeChoice.light => ThemeMode.light,
        ThemeChoice.dark => ThemeMode.dark,
      },
      // The lock is around the whole navigator, so that a chat or a dialog
      // opened on top is behind it too (review of #47).
      // Always a MediaQuery, so that changing the text size does not
      // rebuild what is under it (review of #91).
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            textScaler: textSize == TextSize.normal
                ? media.textScaler
                : ScaledText(media.textScaler, textSize.factor),
          ),
          child: _Locked(child: child!),
        );
      },
      home: const _Root(),
    );
  }
}

/// The phone's text size times [factor] (F17).
final class ScaledText extends TextScaler {
  const ScaledText(this.base, this.factor);

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use, overridden as TextScaler requires
  double get textScaleFactor => base.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is ScaledText && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}

/// Loads (or creates) the identity, then shows onboarding or the main app.
class _Root extends ConsumerWidget {
  const _Root();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(identityProvider)) {
      AsyncData(:final value) =>
        value.firstLaunch ? const IdentityScreen() : const HomeShell(),
      // Keyed by the error: the screen keeps its "busy" state while the
      // provider reloads (same error), and starts fresh if it fails again.
      AsyncError(:final error) when _needsRecovery(error) =>
        IdentityRecoveryScreen(key: ObjectKey(error)),
      AsyncError(:final error) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.gpp_bad_outlined, size: 48),
                const SizedBox(height: 16),
                Text(
                  // Android 12 to 14 cannot make a key that needs an
                  // unlocked phone when there is no screen lock (tried on
                  // emulators 2026-12-27): "lås upp telefonen" does not
                  // help then.
                  _maybeNoLock(error) &&
                          ref
                                  .watch(keyProtectionProvider)
                                  .value
                                  ?.deviceSecure ==
                              false
                      ? AppTexts.of(context).keyNeedsScreenLock
                      : AppTexts.of(context).describeError(error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref
                    ..invalidate(keyProtectionProvider)
                    ..invalidate(identityProvider),
                  child: Text(AppTexts.of(context).tryAgain),
                ),
              ],
            ),
          ),
        ),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }

  static bool _maybeNoLock(Object error) =>
      error is CryptoException &&
      (error.kind == CryptoErrorKind.deviceLocked ||
          error.kind == CryptoErrorKind.unavailable);

  /// The key protecting the identity is gone or unreadable, or what Olm
  /// saved cannot be opened: retrying alone can never succeed, so offer to
  /// start over.
  static bool _needsRecovery(Object error) =>
      error is CryptoException &&
      (error.kind == CryptoErrorKind.keyInvalidated ||
          error.kind == CryptoErrorKind.corrupt);
}

/// The app lock (F4, 0011 (B)) once there is an identity: the first screen
/// has nothing to hide yet. Once on, it stays on, also while the identity is
/// read again.
class _Locked extends ConsumerWidget {
  const _Locked({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final identity = ref.watch(identityProvider).value;
    if (identity == null || identity.firstLaunch) return child;
    return AppLockGate(child: child);
  }
}
