// Shared formatting and date-key helpers for Pomodoro analysis components.

String formatDuration(int minutes) {
  if (minutes <= 0) return '0m';
  final d = minutes ~/ 1440;
  final h = (minutes % 1440) ~/ 60;
  final m = minutes % 60;
  final parts = <String>[
    if (d > 0) '${d}d',
    if (h > 0) '${h}h',
    if (m > 0) '${m}m',
  ];
  return parts.join(' ');
}

String toLocalDateStr(DateTime date) {
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

String monthName(int month) {
  const months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return month >= 1 && month <= 12 ? months[month] : '';
}
