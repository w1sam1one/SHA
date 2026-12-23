import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'background_check.dart';
import 'background_state.dart';

/// The check in the background as Android starts it (F37, 0030 (K1)): a
/// Flutter engine of its own with no window and no plugins
/// (`BackgroundJob.kt`). It gets the saved state from the phone, asks the
/// server, and hands back the state and what to show. It imports nothing
/// of the app's crypto, storage or providers
/// (`test/security/background_test.dart`).
Future<void> backgroundCheckEntry() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('se.sha.sha/background_job');
  var outcome = BackgroundOutcome.nothing;
  String? saved;
  try {
    final state = BackgroundState.decode(
      await channel.invokeMethod<String>('load'),
    );
    if (state != null) {
      final result = await runBackgroundCheck(state, now: DateTime.now);
      outcome = result.outcome;
      saved = result.state.encode();
    }
  } catch (_) {
    // Nothing is shown and nothing is kept: the next check tries again.
  }
  try {
    await channel.invokeMethod<void>('finish', {
      'outcome': outcome.name,
      'state': ?saved,
    });
  } catch (_) {}
}
