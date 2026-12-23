import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/error_handling.dart';
import 'app/licenses.dart';
import 'features/background/background_entry.dart';

void main() {
  dropUncaughtErrors();
  registerExtraLicenses();
  runApp(const ProviderScope(child: ShaApp()));
}

/// Started by Android for the check in the background (F37, 0030):
/// `BackgroundJob.kt` runs this in an engine of its own, with no window.
@pragma('vm:entry-point')
void backgroundCheckMain() {
  dropUncaughtErrors();
  backgroundCheckEntry();
}
