import 'caldav.dart';
import 'recurrence.dart';

enum CalendarView { day, threeDays, week, month, year, agenda, schedule }

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);
DateTime weekStart(DateTime d) => addDays(d, -(d.weekday % 7));
bool overlaps(CalendarEvent e, DateTime start, DateTime stop) {
  final s = e.start;
  if (s == null) return false;
  final end = e.end ?? s.add(const Duration(minutes: 1));
  return s.isBefore(stop) && end.isAfter(start);
}

bool matchesEvent(CalendarEvent e, String search) {
  final terms = search
      .toLowerCase()
      .trim()
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty);
  final text = [e.title, e.location, e.description].join(' ').toLowerCase();
  return terms.every(text.contains);
}

List<CalendarEvent> viewEvents(
    List<CalendarEvent> events, CalendarView view, DateTime day, String search,
    {DateTime? now}) {
  final filtered = events.where((e) => matchesEvent(e, search));
  if (search.trim().isNotEmpty || view == CalendarView.agenda) {
    return filtered.toList();
  }
  final date = dateOnly(day);
  if (view == CalendarView.schedule) {
    final today = now ?? DateTime.now();
    return expandRange(filtered.toList(), today, addDays(today, 90))
        .where((e) =>
            e.start != null &&
            (e.end ?? e.start!.add(const Duration(minutes: 1))).isAfter(today))
        .toList();
  }
  final start = view == CalendarView.week ? weekStart(date) : date;
  final stop = addDays(
      start,
      view == CalendarView.week
          ? 7
          : view == CalendarView.threeDays
              ? 3
              : 1);
  return expandRange(filtered.toList(), start, stop)
      .where((e) => overlaps(e, start, stop))
      .toList();
}

DateTime stepDate(DateTime day, CalendarView view, int delta) {
  switch (view) {
    case CalendarView.day:
      return addDays(day, delta);
    case CalendarView.threeDays:
      return addDays(day, delta * 3);
    case CalendarView.week:
      return addDays(day, delta * 7);
    case CalendarView.year:
      return DateTime(day.year + delta, 1, 1);
    default:
      return DateTime(day.year, day.month + delta, 1);
  }
}
