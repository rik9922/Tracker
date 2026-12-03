import 'package:intl/intl.dart';

String todayIso() => DateFormat('yyyy-MM-dd').format(DateTime.now());

String toIsoDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

DateTime? parseIsoDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    return DateTime.parse(raw.trim());
  } catch (_) {
    return null;
  }
}

String formatDisplayDate(String? raw, {String pattern = 'd MMM yyyy'}) {
  final dt = parseIsoDate(raw);
  if (dt == null) return '';
  return DateFormat(pattern).format(dt.toLocal());
}

String formatShortDate(String? raw) =>
    formatDisplayDate(raw, pattern: 'd MMM');

String formatDateTime(String? raw) =>
    formatDisplayDate(raw, pattern: 'd MMM yyyy, h:mm a');

String formatTime(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final trimmed = raw.trim();
  final hhmm = RegExp(r'^(\d{2}):(\d{2})(?::\d{2})?$').firstMatch(trimmed);
  if (hhmm != null) {
    final now = DateTime.now();
    final dt = DateTime(
      now.year,
      now.month,
      now.day,
      int.parse(hhmm.group(1)!),
      int.parse(hhmm.group(2)!),
    );
    return DateFormat('h:mm a').format(dt);
  }
  return formatDisplayDate(trimmed, pattern: 'h:mm a');
}

String formatDateRange(String? startRaw, String? endRaw) {
  final start = parseIsoDate(startRaw);
  final end = parseIsoDate(endRaw);
  if (start == null || end == null) return '';
  if (start.year == end.year && start.month == end.month) {
    return '${start.day}–${DateFormat('d MMM yyyy').format(end)}';
  }
  if (start.year == end.year) {
    return '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
  }
  return '${DateFormat('d MMM yyyy').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';
}

int daysInclusive(String? startRaw, String? endRaw) {
  final start = parseIsoDate(startRaw);
  final end = parseIsoDate(endRaw);
  if (start == null || end == null) return 0;
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);
  final diff = e.difference(s).inDays + 1;
  return diff < 1 ? 1 : diff;
}

String timeAgo(String? raw) {
  final dt = parseIsoDate(raw);
  if (dt == null) return '';
  final diff = DateTime.now().difference(dt.toLocal());
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatShortDate(raw);
}
