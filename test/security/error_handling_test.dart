import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/error_handling.dart';

/// helhetsgranskningen 2026-11, a-6: uncaught errors are dropped with their
/// text, by handlers installed before anything else runs.
void main() {
  final keyLike = 'key ${'A' * 43}';

  test('both handlers are installed, and drop an error with its text', () {
    final flutterBefore = FlutterError.onError;
    final platformBefore = PlatformDispatcher.instance.onError;
    addTearDown(() {
      FlutterError.onError = flutterBefore;
      PlatformDispatcher.instance.onError = platformBefore;
    });
    dropUncaughtErrors();
    expect(FlutterError.onError, isNot(same(flutterBefore)));
    final platform = PlatformDispatcher.instance.onError;
    expect(platform, isNotNull);
    // Handled: nothing is passed on to the platform's log.
    expect(platform!(Exception(keyLike), StackTrace.current), isTrue);
    // The framework handler neither throws nor passes the error on.
    FlutterError.onError!(FlutterErrorDetails(exception: Exception(keyLike)));
  });

  test('main() installs them before anything else', () {
    final main = File('lib/main.dart').readAsStringSync();
    final install = main.indexOf('dropUncaughtErrors();');
    expect(install, greaterThan(0));
    expect(install, lessThan(main.indexOf('registerExtraLicenses();')));
    expect(install, lessThan(main.indexOf('runApp(')));
  });
}
