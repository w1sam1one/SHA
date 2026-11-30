String _two(int n) => n.toString().padLeft(2, '0');

/// `10:04`. The day and the month are said by the language: `day` and
/// `timeOrDay` in `lib/l10n`.
String formatTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
