import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the phone's part of notifications stands (F35, 0024).
final class PushStatus {
  const PushStatus({
    required this.on,
    this.distributor,
    this.endpoint,
    this.failed,
    this.language = 'sv',
  });

  /// Notifications are on: SHA has a registration with the distributor.
  final bool on;

  /// The app that takes the registration (ntfy).
  final String? distributor;

  /// The push address the distributor gave; null until it has.
  final String? endpoint;

  /// Why the last registration failed (UnifiedPush AND_3), or null.
  final String? failed;

  /// The words of the notice: `sv` or `en`.
  final String language;

  static const off = PushStatus(on: false);
}

/// The phone's part of notifications when the app is closed (F35, 0024):
/// `android/app/src/main/kotlin/se/sha/sha/push/PushChannel.kt`. Swapped in
/// tests.
abstract interface class PushPlatform {
  /// The apps that take UnifiedPush registrations, such as ntfy.
  Future<List<String>> distributors();

  Future<PushStatus> status();

  /// Turns notifications on with [distributor], or registers again. The
  /// endpoint comes later: ask [status]. [language] is `sv` or `en`, for the
  /// words of the notice.
  Future<void> register(String distributor, String language);

  /// Turns notifications off, tells the distributor, and the notice goes.
  Future<void> unregister();

  /// Whether the phone lets SHA show notifications.
  Future<bool> canNotify();

  /// Asks for POST_NOTIFICATIONS on Android 13 and later. True if allowed.
  Future<bool> askPermission();

  /// The notice "Nytt meddelande" goes.
  Future<void> clearNotice();
}

final class MethodChannelPush implements PushPlatform {
  const MethodChannelPush();

  static const _channel = MethodChannel('se.sha.sha/push');

  @override
  Future<List<String>> distributors() async =>
      (await _channel.invokeListMethod<String>('distributors')) ?? const [];

  @override
  Future<PushStatus> status() async {
    final m = await _channel.invokeMapMethod<String, Object?>('status');
    if (m == null) return PushStatus.off;
    return PushStatus(
      on: m['on'] == true,
      distributor: m['distributor'] as String?,
      endpoint: m['endpoint'] as String?,
      failed: m['failed'] as String?,
      language: m['language'] == 'en' ? 'en' : 'sv',
    );
  }

  @override
  Future<void> register(String distributor, String language) =>
      _channel.invokeMethod<void>('register', {
        'distributor': distributor,
        'language': language,
      });

  @override
  Future<void> unregister() => _channel.invokeMethod<void>('unregister');

  @override
  Future<bool> canNotify() async =>
      (await _channel.invokeMethod<bool>('canNotify')) ?? false;

  @override
  Future<bool> askPermission() async =>
      (await _channel.invokeMethod<bool>('askPermission')) ?? false;

  @override
  Future<void> clearNotice() => _channel.invokeMethod<void>('clearNotice');
}

final pushPlatformProvider = Provider<PushPlatform>(
  (ref) => const MethodChannelPush(),
);
