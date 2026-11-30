import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_texts.dart';

/// Drops every uncaught error without keeping or showing its text.
///
/// A library's error text can hold keys or addresses (0004 §10,
/// lib/crypto/README.md), and Flutter's default handlers print it to the
/// log, where other apps and a connected computer can read it. SHA logs
/// nothing (test/security/no_logging_test.dart), so it has no error log at
/// all: a failure the user needs to know about is shown by the code that
/// catches it, with a fixed text (describeError). Installed first in main()
/// (helhetsgranskningen 2026-11, a-6).
void dropUncaughtErrors() {
  // Errors in the framework and in build/layout/paint.
  FlutterError.onError = (FlutterErrorDetails details) {};
  // Errors in asynchronous code that nothing awaited. `true` means handled,
  // so the platform does not print it either.
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) =>
      true;
  // A build that throws is replaced by this widget; the default shows the
  // error's text on the screen in a debug build (review of #81).
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      ErrorWidget.withDetails(message: AppTexts.current.appError);
}
