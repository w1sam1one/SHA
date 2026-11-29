import 'package:flutter_test/flutter_test.dart';
import 'package:sha/ui/time_format.dart';

void main() {
  test('formatWhen: the time alone the same day, the day too on another', () {
    final now = DateTime(2026, 11, 29, 14, 5);
    expect(formatWhen(DateTime(2026, 11, 29, 9, 4), now), '09:04');
    expect(formatWhen(DateTime(2026, 11, 28, 23, 59), now), '28 nov 23:59');
    // The history keeps messages for up to a year (0010).
    expect(formatWhen(DateTime(2025, 12, 1, 14, 5), now), '1 dec 14:05');
  });

  test('formatWhen: midnight and the turn of the year', () {
    final now = DateTime(2027, 1, 1, 0, 0);
    expect(formatWhen(DateTime(2026, 12, 31, 23, 59), now), '31 dec 23:59');
    expect(formatWhen(DateTime(2027, 1, 1, 0, 0), now), '00:00');
  });

  test('formatTime and formatDay', () {
    expect(formatTime(DateTime(2026, 3, 1, 7, 30)), '07:30');
    expect(formatDay(DateTime(2026, 3, 1)), '1 mars');
  });
}
