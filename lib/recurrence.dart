import 'caldav.dart';
import 'dart:math';

/// Deliberately bounded, read-only subset of RFC 5545: simple DAILY/WEEKLY,
/// UTC or DATE, optional INTERVAL and COUNT. Complex series remain unexpanded.
class Recurrence {
  final int days;
  final int? count;
  const Recurrence(this.days, this.count);
  static Recurrence? parse(CalendarEvent e) {
    final rule = e.field('RRULE');
    if (e.allDay != RegExp(r'^\d{8}$').hasMatch(e.field('DTEND') ?? '')) {
      return null;
    }
    if (['DTSTART', 'DTEND'].any((name) =>
        e.eventLines
            .where((l) => l.startsWith('$name:') || l.startsWith('$name;'))
            .length !=
        1)) {
      return null;
    }
    if (rule == null ||
        e.start == null ||
        e.end == null ||
        !e.end!.isAfter(e.start!) ||
        e.lines.where((x) => x == 'BEGIN:VEVENT').length != 1 ||
        e.lines.any((x) => RegExp(
                r'^(EXDATE|EXRULE|RDATE|RECURRENCE-ID|TZID|BEGIN:VTIMEZONE)([:;]|$)',
                caseSensitive: false)
            .hasMatch(x))) {
      return null;
    }
    if (e.eventLines.where((x) => x.startsWith('RRULE:')).length != 1) {
      return null;
    }
    final parts = <String, String>{};
    for (final item in rule.split(';')) {
      final pair = item.split('=');
      if (pair.length != 2 ||
          parts.containsKey(pair[0]) ||
          !['FREQ', 'INTERVAL', 'COUNT'].contains(pair[0])) {
        return null;
      }
      parts[pair[0]] = pair[1];
    }
    final freq = parts['FREQ'];
    if (freq != 'DAILY' && freq != 'WEEKLY') return null;
    final interval = int.tryParse(parts['INTERVAL'] ?? '1');
    final count =
        parts.containsKey('COUNT') ? int.tryParse(parts['COUNT']!) : null;
    if (interval == null ||
        interval < 1 ||
        interval > 365 ||
        (parts.containsKey('COUNT') &&
            (count == null || count < 1 || count > 1000000))) {
      return null;
    }
    if (e.eventLines.any((x) =>
        x.startsWith('DTSTART;') &&
            x != 'DTSTART;VALUE=DATE:${e.field('DTSTART')!}' ||
        x.startsWith('DTEND;') &&
            x != 'DTEND;VALUE=DATE:${e.field('DTEND')!}')) {
      return null;
    }
    return Recurrence(interval * (freq == 'WEEKLY' ? 7 : 1), count);
  }
}

DateTime civil(DateTime d) => DateTime.utc(d.year, d.month, d.day);
List<CalendarEvent> occurrences(CalendarEvent e, DateTime from, DateTime to) {
  final rule = Recurrence.parse(e);
  if (rule == null) return [e];
  final start = e.start!, end = e.end!;
  final span = e.allDay
      ? civil(end).difference(civil(start)).inDays
      : end.difference(start).inMicroseconds;
  if (span <= 0 ||
      (e.allDay ? span > 31 : span > const Duration(days: 31).inMicroseconds)) {
    return [e];
  }
  DateTime shift(DateTime d, int i) => e.allDay
      ? DateTime(d.year, d.month, d.day + i * rule.days)
      : d.toUtc().add(Duration(days: i * rule.days)).toLocal();
  final offset = e.allDay
      ? civil(from).difference(civil(end)).inDays
      : from.difference(end).inDays;
  var i = max(0, offset ~/ rule.days - 1);
  final out = <CalendarEvent>[];
  // At most one year of daily occurrences, with bounded overlap handling.
  for (var steps = 0; steps < 400; steps++, i++) {
    if (rule.count != null && i >= rule.count!) break;
    final s = shift(start, i), t = shift(end, i);
    if (!s.isBefore(to)) break;
    if (t.isAfter(from)) {
      out.add(CalendarEvent(e.uri, e.etag, e.raw,
          occurrenceStart: s, occurrenceEnd: t));
    }
  }
  return out;
}

List<CalendarEvent> expandRange(
    List<CalendarEvent> events, DateTime from, DateTime to) {
  final result = events.expand((e) => occurrences(e, from, to)).toList();
  result.sort((a, b) =>
      (a.start ?? DateTime(9999)).compareTo(b.start ?? DateTime(9999)));
  return result;
}
