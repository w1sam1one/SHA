import 'package:flutter_test/flutter_test.dart';

/// "Min QR" hides the code until the phone's lock is given and "Håll in för
/// att visa" is held (QrReveal). With [NoScreenLock] there is nothing to
/// ask with, so this taps "Lås upp för att visa" and holds the button. Let
/// go of the returned finger to hide the code again.
Future<TestGesture> holdMyQr(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Lås upp för att visa'));
  await tester.tap(find.text('Lås upp för att visa'));
  await tester.pumpAndSettle();
  final hold = find.text('Håll in för att visa');
  await tester.ensureVisible(hold);
  await tester.pumpAndSettle();
  final finger = await tester.startGesture(tester.getCenter(hold));
  await tester.pump();
  return finger;
}
