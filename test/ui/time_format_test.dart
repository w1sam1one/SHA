import 'package:flutter_test/flutter_test.dart';
import 'package:sha/l10n/texts_en.dart';
import 'package:sha/l10n/texts_sv.dart';
import 'package:sha/ui/time_format.dart';

void main() {
  const sv = SvTexts();

  test('timeOrDay: the time alone the same day, the day too on another', () {
    final now = DateTime(2026, 11, 29, 14, 5);
    expect(sv.timeOrDay(DateTime(2026, 11, 29, 9, 4), now), '09:04');
    expect(sv.timeOrDay(DateTime(2026, 11, 28, 23, 59), now), '28 nov 23:59');
    // The history keeps messages for up to a year.
    expect(sv.timeOrDay(DateTime(2025, 12, 1, 14, 5), now), '1 dec 14:05');
    expect(
      const EnTexts().timeOrDay(DateTime(2026, 10, 12, 10, 4), now),
      '12 Oct 10:04',
    );
  });

  test('timeOrDay: midnight and the turn of the year', () {
    final now = DateTime(2027, 1, 1, 0, 0);
    expect(sv.timeOrDay(DateTime(2026, 12, 31, 23, 59), now), '31 dec 23:59');
    expect(sv.timeOrDay(DateTime(2027, 1, 1, 0, 0), now), '00:00');
  });

  test('formatTime and day, with every month named in both languages', () {
    expect(formatTime(DateTime(2026, 3, 1, 7, 30)), '07:30');
    expect(sv.day(DateTime(2026, 3, 1)), '1 mars');
    for (var m = 1; m <= 12; m++) {
      expect(sv.day(DateTime(2026, m, 5)), matches(RegExp(r'^5 \S+$')));
      expect(
        const EnTexts().day(DateTime(2026, m, 5)),
        matches(RegExp(r'^5 \S+$')),
      );
    }
  });
}
