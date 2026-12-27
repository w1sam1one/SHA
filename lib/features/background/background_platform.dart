import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the phone's part of the check in the background stands (F37,
/// 0030).
final class BackgroundStatus {
  const BackgroundStatus({required this.on, this.minutes = 15});

  /// The check is on: Android has a job that runs it.
  final bool on;

  /// How often the check is asked for, in minutes. Android may run it
  /// later than that.
  final int minutes;

  static const off = BackgroundStatus(on: false);
}

/// The phone's part of the check in the background (F37, 0030):
/// `android/app/src/main/kotlin/se/sha/sha/background/BackgroundChannel.kt`.
/// Swapped in tests.
///
/// There is no call that reads the saved state back: the background's
/// markers never reach the app's own fetching (0030, "Egna markörer").
abstract interface class BackgroundPlatform {
  Future<BackgroundStatus> status();

  /// Turns the check on, or changes how often: every [minutes] (15 or
  /// more), with [state] (`BackgroundState.encode`) and the words of the
  /// notice in [language] (`sv` or `en`).
  Future<void> enable(int minutes, String language, String state);

  /// Saves a new [state] while the check is on, and the words of the
  /// notice in [language]. Does nothing when it is off.
  Future<void> saveState(String state, String language);

  /// Turns the check off: the job, the saved state and the notice go.
  Future<void> disable();

  /// Whether the phone lets SHA show notifications.
  Future<bool> canNotify();

  /// Asks for POST_NOTIFICATIONS on Android 13 and later. True if allowed.
  Future<bool> askPermission();

  /// The notice "Nytt meddelande" goes.
  Future<void> clearNotice();
}

final class MethodChannelBackground implements BackgroundPlatform {
  const MethodChannelBackground();

  static const _channel = MethodChannel('se.sha.sha/background');

  @override
  Future<BackgroundStatus> status() async {
    final m = await _channel.invokeMapMethod<String, Object?>('status');
    if (m == null) return BackgroundStatus.off;
    final minutes = m['minutes'];
    return BackgroundStatus(
      on: m['on'] == true,
      minutes: minutes is int ? minutes : 15,
    );
  }

  @override
  Future<void> enable(int minutes, String language, String state) =>
      _channel.invokeMethod<void>('enable', {
        'minutes': minutes,
        'language': language,
        'state': state,
      });

  @override
  Future<void> saveState(String state, String language) => _channel
      .invokeMethod<void>('saveState', {'state': state, 'language': language});

  @override
  Future<void> disable() => _channel.invokeMethod<void>('disable');

  @override
  Future<bool> canNotify() async =>
      (await _channel.invokeMethod<bool>('canNotify')) ?? false;

  @override
  Future<bool> askPermission() async =>
      (await _channel.invokeMethod<bool>('askPermission')) ?? false;

  @override
  Future<void> clearNotice() => _channel.invokeMethod<void>('clearNotice');
}

final backgroundPlatformProvider = Provider<BackgroundPlatform>(
  (ref) => const MethodChannelBackground(),
);
