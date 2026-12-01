import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone's languages, in the user's order, until the test ends. The
/// test engine's own language is American English, and the app follows the
/// phone unless a language is chosen under Utseende (0022 (B2)).
void phoneLanguages(WidgetTester tester, List<Locale> languages) {
  tester.platformDispatcher.localesTestValue = languages;
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

/// A phone set to Swedish: what the tests that look for Swedish texts in
/// the whole app need.
void swedishPhone(WidgetTester tester) =>
    phoneLanguages(tester, const [Locale('sv', 'SE')]);
