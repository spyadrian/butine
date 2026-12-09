const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// How long ago [when] was, as the reader says it: « 6h ago », « Yesterday ».
///
/// Under a day counts minutes or hours; past that, calendar days in local
/// time; past a week, the day itself, with its year when not this one.
String relativeDate(DateTime when, {required DateTime now}) {
  final local = when.toLocal();
  final today = now.toLocal();
  final elapsed = today.difference(local);
  if (elapsed < const Duration(minutes: 1)) return 'Just now';
  if (elapsed < const Duration(hours: 1)) return '${elapsed.inMinutes}m ago';
  if (elapsed < const Duration(days: 1)) return '${elapsed.inHours}h ago';
  // Midnight UTC of each local day: no daylight saving shift in between.
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(local.year, local.month, local.day)).inDays;
  if (days <= 1) return 'Yesterday';
  if (days < 7) return '$days days ago';
  final day = '${_months[local.month - 1]} ${local.day}';
  return local.year == today.year ? day : '$day, ${local.year}';
}
