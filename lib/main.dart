import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/error_handling.dart';
import 'app/licenses.dart';

void main() {
  dropUncaughtErrors();
  registerExtraLicenses();
  runApp(const ProviderScope(child: ShaApp()));
}
