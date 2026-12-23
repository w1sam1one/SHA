// F37 (0030): rules the check in the background must keep, read from the
// source.
//
// - The code that runs in the background reaches only the network code: no
//   crypto, no vault, no providers, no storage.
// - The background's markers never come back to the app: there is no call
//   that reads the saved state from the app's side.
// - The job is started only by Android's job scheduler.
// - Nothing is fetched many-at-once or held open in the background.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String read(String path) => File(path).readAsStringSync();

Iterable<String> importsOf(String path) => RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
).allMatches(read(path)).map((m) => m.group(1)!);

void main() {
  const dir = 'lib/features/background';

  test('the code that runs in the background imports only the network '
      'code', () {
    const allowed = {
      'background_check.dart': {
        'dart:async',
        'dart:math',
        'dart:typed_data',
        '../transport/relay_client.dart',
        'background_state.dart',
      },
      'background_state.dart': {
        'dart:convert',
        '../transport/relay_client.dart',
      },
      'background_entry.dart': {
        'dart:async',
        'package:flutter/services.dart',
        'package:flutter/widgets.dart',
        'background_check.dart',
        'background_state.dart',
      },
    };
    for (final MapEntry(key: file, value: may) in allowed.entries) {
      expect(
        importsOf('$dir/$file').toSet().difference(may),
        isEmpty,
        reason: file,
      );
    }
    // And it names nothing of the vault or the crypto.
    for (final file in allowed.keys) {
      final text = read('$dir/$file');
      for (final word in ['CryptoService', 'KeyVault', 'Provider', 'olm.']) {
        expect(text.contains(word), isFalse, reason: '$file: $word');
      }
    }
  });

  test('only the entry point talks to the job, and the app cannot read '
      'the saved state back', () {
    const job = 'se.sha.sha/background_job';
    final users = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File && f.path.endsWith('.dart') && read(f.path).contains(job))
          f.path,
    ];
    expect(users, ['$dir/background_entry.dart']);

    // The app's channel has no call that returns the state.
    final platform = read('$dir/background_platform.dart');
    final calls = RegExp(r"invoke\w*<[^>]*>\(\s*'(\w+)'")
        .allMatches(platform)
        .map((m) => m.group(1))
        .toSet();
    expect(calls, {
      'status',
      'enable',
      'saveState',
      'disable',
      'canNotify',
      'askPermission',
      'clearNotice',
    });
    final channel = read(
      'android/app/src/main/kotlin/se/sha/sha/background/BackgroundChannel.kt',
    );
    final handled = RegExp(
      r'^\s+"(\w+)" ->',
      multiLine: true,
    ).allMatches(channel).map((m) => m.group(1)).toSet();
    expect(handled, calls);
    // "status" gives on and minutes, nothing else.
    expect(
      channel.contains('mapOf("on" to store.on, "minutes" to store.minutes)'),
      isTrue,
    );
    expect(channel.contains('store.state'), isFalse);
    expect(channel.contains('.state)'), isFalse);
  });

  test('the app\'s own fetching takes nothing from the background', () {
    for (final file in [
      'transport.dart',
      'relay_client.dart',
      'fetch_plan.dart',
    ]) {
      expect(
        importsOf('lib/features/transport/$file')
            .where((i) => i.contains('background')),
        isEmpty,
        reason: file,
      );
    }
  });

  test('the check asks one mailbox at a time, never the fast mode', () {
    final check = read('$dir/background_check.dart');
    expect(check.contains('fetchMany'), isFalse);
    expect(check.contains('.fetchAfter('), isTrue);
    expect(check.contains('.drop('), isFalse);
  });

  test('the job is not exported, is guarded by BIND_JOB_SERVICE, runs no '
      'plugins and never while SHA is in front', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final service = RegExp(
      r'<service\s+android:name="se\.sha\.sha\.background\.BackgroundJob"[^>]*/>',
    ).firstMatch(manifest)!.group(0)!;
    expect(service.contains('android:exported="false"'), isTrue);
    expect(
      service.contains(
        'android:permission="android.permission.BIND_JOB_SERVICE"',
      ),
      isTrue,
    );
    // No receiver for the restart: Android keeps the job itself.
    expect(
      manifest.contains('BOOT_COMPLETED"/>\n            </intent-filter>'),
      isFalse,
    );
    expect(manifest.contains('android.intent.action.BOOT_COMPLETED'), isFalse);

    final job = read(
      'android/app/src/main/kotlin/se/sha/sha/background/BackgroundJob.kt',
    );
    expect(
      job.contains('FlutterEngine(applicationContext, null, false)'),
      isTrue,
    );
    expect(job.contains('NewMessageNotice.inFront) return false'), isTrue);
    expect(job.contains('KeystoreChannel'), isFalse);
    expect(job.contains('GeneratedPluginRegistrant'), isFalse);
  });

  test('the check is turned off before the identity is reset: the list '
      'outside the vault is the old identity\'s', () {
    final screen = read(
      'lib/features/onboarding/identity_recovery_screen.dart',
    );
    final off = screen.indexOf('read(backgroundServiceProvider).disable()');
    final reset = screen.indexOf('.resetIdentity()');
    expect(off, greaterThan(0));
    expect(off, lessThan(reset));
    // Turning off takes the saved state and the job away.
    final channel = read(
      'android/app/src/main/kotlin/se/sha/sha/background/BackgroundChannel.kt',
    );
    final disable = channel.substring(channel.indexOf('fun disable('));
    expect(disable.contains('cancel(BackgroundJob.JOB_ID)'), isTrue);
    expect(disable.contains('BackgroundStore(context).clear()'), isTrue);
  });

  test('the notice has only its fixed words and shows nothing on the lock '
      'screen', () {
    final notice = read(
      'android/app/src/main/kotlin/se/sha/sha/background/NewMessageNotice.kt',
    );
    expect(notice.contains('"Nytt meddelande"'), isTrue);
    expect(notice.contains('"Öppna SHA för att fortsätta få notiser"'), isTrue);
    expect(notice.contains('VISIBILITY_SECRET'), isTrue);
    expect(notice.contains('VISIBILITY_PUBLIC'), isFalse);
    expect(notice.contains('VISIBILITY_PRIVATE'), isFalse);
    expect(notice.contains('setContentText'), isFalse);
    expect(notice.contains('setSubText'), isFalse);
    expect(notice.contains('FLAG_IMMUTABLE'), isTrue);
  });
}
