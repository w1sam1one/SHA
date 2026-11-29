const _months = [
  'jan',
  'feb',
  'mars',
  'apr',
  'maj',
  'juni',
  'juli',
  'aug',
  'sep',
  'okt',
  'nov',
  'dec',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// `10:04`
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// `12 okt`
String formatDay(DateTime t) => '${t.day} ${_months[t.month - 1]}';

/// `10:04` today, otherwise `12 okt 10:04`: the history keeps messages
/// for up to a year, so a time alone is not enough (helhetsgranskningen
/// 2026-11, d-små).
String formatWhen(DateTime t, DateTime now) =>
    t.year == now.year && t.month == now.month && t.day == now.day
    ? formatTime(t)
    : '${formatDay(t)} ${formatTime(t)}';
