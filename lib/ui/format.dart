/// How values are written on screen.
library;

String _two(int n) => n.toString().padLeft(2, '0');

/// `07:05`, or `1:07:05` from an hour on.
String formatDuration(Duration d) {
  final rest = '${_two(d.inMinutes % 60)}:${_two(d.inSeconds % 60)}';
  return d.inHours > 0 ? '${d.inHours}:$rest' : rest;
}

/// How long something took, in words: `45 sec`, `30 min`, `1 h 2 min`.
String formatLength(Duration d) => switch (d) {
  _ when d.inMinutes < 1 => '${d.inSeconds} sec',
  _ when d.inHours < 1 => '${d.inMinutes} min',
  _ when d.inMinutes % 60 == 0 => '${d.inHours} h',
  _ => '${d.inHours} h ${d.inMinutes % 60} min',
};

String formatKm(double meters) => (meters / 1000).toStringAsFixed(2);

/// Local date and time, such as `2026-12-12 19:55`.
String formatDate(DateTime time) {
  final t = time.toLocal();
  return '${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';
}

String fitFileName(DateTime start) =>
    'ride_${formatDate(start).replaceAll(' ', '_').replaceAll(':', '')}.fit';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Local time of day, such as `18:05`.
String formatTime(DateTime time) {
  final t = time.toLocal();
  return '${_two(t.hour)}:${_two(t.minute)}';
}

/// `Today`, `Yesterday` or `Wed 9 Dec`, with the year when it is not this one.
String formatDay(DateTime time, DateTime now) {
  final t = time.toLocal();
  final today = now.toLocal();
  // Compared as UTC dates, so a clock change cannot make a day 23 hours.
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  final day =
      '${_weekdays[t.weekday - 1]} ${t.day} '
      '${_months[t.month - 1].substring(0, 3)}';
  return t.year == today.year ? day : '$day ${t.year}';
}

const _longWeekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// Local date and time in words, such as `Wednesday 16 December, 10:19`.
String formatLongDate(DateTime time) {
  final t = time.toLocal();
  return '${_longWeekdays[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}, '
      '${formatTime(t)}';
}

/// `December`, with the year when it is not this one.
String formatMonth(DateTime time, DateTime now) {
  final t = time.toLocal();
  final month = _months[t.month - 1];
  return t.year == now.toLocal().year ? month : '$month ${t.year}';
}

/// A total such as `6 h 12 min`.
String formatTotal(Duration d) {
  final minutes = '${d.inMinutes % 60} min';
  return d.inHours > 0 ? '${d.inHours} h $minutes' : minutes;
}
