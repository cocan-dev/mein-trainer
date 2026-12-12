/// How values are written on screen.
library;

String _two(int n) => n.toString().padLeft(2, '0');

/// `07:05`, or `1:07:05` from an hour on.
String formatDuration(Duration d) {
  final rest = '${_two(d.inMinutes % 60)}:${_two(d.inSeconds % 60)}';
  return d.inHours > 0 ? '${d.inHours}:$rest' : rest;
}

String formatKm(double meters) => (meters / 1000).toStringAsFixed(2);

/// Local date and time, such as `2026-12-12 19:55`.
String formatDate(DateTime time) {
  final t = time.toLocal();
  return '${t.year}-${_two(t.month)}-${_two(t.day)} '
      '${_two(t.hour)}:${_two(t.minute)}';
}

String fitFileName(DateTime start) =>
    'ride_${formatDate(start).replaceAll(' ', '_').replaceAll(':', '')}.fit';
