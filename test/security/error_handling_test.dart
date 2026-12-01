import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sha/app/error_handling.dart';

/// helhetsgranskningen 2026-11, a-6: uncaught errors are dropped with their
/// text, by handlers installed before anything else runs.
void main() {
  final keyLike = 'key ${'A' * 43}';

  test('both handlers are installed, and drop an error with its text', () {
    final flutterBefore = FlutterError.onError;
    final platformBefore = PlatformDispatcher.instance.onError;
    final printBefore = debugPrint;
    final printed = <String?>[];
    debugPrint = (String? message, {int? wrapWidth}) => printed.add(message);
    addTearDown(() {
      FlutterError.onError = flutterBefore;
      PlatformDispatcher.instance.onError = platformBefore;
      debugPrint = printBefore;
    });
    dropUncaughtErrors();
    expect(FlutterError.onError, isNot(same(flutterBefore)));
    final platform = PlatformDispatcher.instance.onError;
    expect(platform, isNotNull);
    // Handled: nothing is passed on to the platform's log.
    expect(platform!(Exception(keyLike), StackTrace.current), isTrue);
    // The framework handler neither throws nor prints (presentError would).
    FlutterError.onError!(FlutterErrorDetails(exception: Exception(keyLike)));
    expect(printed, isEmpty);
  });

  // The text is in the app's language (0022 (B2)): here as the phone.
  for (final (phone, text) in const [
    (Locale('sv', 'SE'), 'Något gick fel i appen.'),
    (Locale('en', 'US'), 'Something went wrong in the app.'),
  ]) {
    testWidgets('a build that throws shows a fixed text, never the error '
        '($phone)', (tester) async {
      tester.platformDispatcher.localesTestValue = [phone];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final before = ErrorWidget.builder;
      final flutterBefore = FlutterError.onError;
      final platformBefore = PlatformDispatcher.instance.onError;
      dropUncaughtErrors();
      final builder = ErrorWidget.builder;
      // Only the widget is tried here: what the test engine had is put
      // back at once, so that a failure in this test is still reported.
      ErrorWidget.builder = before;
      FlutterError.onError = flutterBefore;
      PlatformDispatcher.instance.onError = platformBefore;
      final widget = builder(
        FlutterErrorDetails(exception: Exception(keyLike)),
      );
      expect(widget, isA<ErrorWidget>());
      final message = (widget as ErrorWidget).message;
      expect(message, text);
      expect(message, isNot(contains('AAAA')));
    });
  }

  test('main() installs them before anything else', () {
    final main = File('lib/main.dart').readAsStringSync();
    final install = main.indexOf('dropUncaughtErrors();');
    expect(install, greaterThan(0));
    expect(install, lessThan(main.indexOf('registerExtraLicenses();')));
    expect(install, lessThan(main.indexOf('runApp(')));
  });
}
