String two(int n) => n.toString().padLeft(2, '0');

String hhmm(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

String hhmmss(DateTime t) => '${hhmm(t)}:${two(t.second)}';

const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String dayLabel(DateTime t) =>
    '${_weekdays[t.weekday - 1]}, ${t.day} ${_months[t.month - 1]}';

/// "in 12s", "in 3m 05s", or "now".
String untilLabel(DateTime target, DateTime now) {
  final d = target.difference(now);
  if (d.inSeconds <= 0) return 'now';
  if (d.inMinutes == 0) return 'in ${d.inSeconds}s';
  return 'in ${d.inMinutes}m ${two(d.inSeconds % 60)}s';
}
