import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_signature.dart';

/// The installed version, as Android reports it, for "Om SHA" (F17): the
/// versionName and versionCode that Flutter sets from `version:` in
/// pubspec.yaml (`AppSignatureChannel.kt`, method `version`).
final class AppVersion {
  const AppVersion({required this.name, required this.code});

  /// The phone's answer, checked before anything is shown.
  factory AppVersion.parse(Map<Object?, Object?> answer) {
    final name = answer['name'];
    final code = answer['code'];
    if (name is! String || !pattern.hasMatch(name) || code is! int) {
      throw StateError('not a version');
    }
    return AppVersion(name: name, code: code);
  }

  /// "1.0.0", as in pubspec.yaml.
  static final RegExp pattern = RegExp(r'^\d+\.\d+\.\d+$');

  final String name;
  final int code;

  /// "1.0.0 (1)".
  String get label => '$name ($code)';
}

abstract interface class AppVersionPlatform {
  Future<AppVersion> read();
}

/// [AppVersionPlatform] on Android, on the same channel as the signature.
final class MethodChannelAppVersion implements AppVersionPlatform {
  const MethodChannelAppVersion();

  static const MethodChannel _channel = MethodChannel(
    MethodChannelAppSignature.name,
  );

  @override
  Future<AppVersion> read() async {
    final answer = await _channel.invokeMapMethod<Object?, Object?>('version');
    return AppVersion.parse(answer ?? const {});
  }
}

final appVersionPlatformProvider = Provider<AppVersionPlatform>(
  (ref) => const MethodChannelAppVersion(),
);

/// Asked once, like the signature.
final appVersionProvider = FutureProvider<AppVersion>(
  (ref) => ref.read(appVersionPlatformProvider).read(),
  retry: (count, error) => null,
);
