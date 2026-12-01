import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/foreground_reminders.dart';

CalendarEvent e(String id, DateTime start, {bool allDay = false}) =>
    CalendarEvent(
        Uri.parse('https://fixture.invalid/u/c/$id.ics'),
        '"v1"',
        CalendarEvent.build(
            uid: id,
            title: id,
            start: start,
            end: allDay
                ? start.add(const Duration(days: 1))
                : start.add(const Duration(hours: 1)),
            allDay: allDay));
void main() {
  test('configurable lead time includes exact boundary and preserves dismissal',
      () {
    final now = DateTime(2026, 12, 1, 9);
    final a = e('a', now.add(const Duration(minutes: 15))),
        b = e('b', now.add(const Duration(minutes: 30))),
        c = e('c', now.add(const Duration(minutes: 31)));
    expect(dueReminders([a, b, c], now, {}, leadMinutes: 5), isEmpty);
    expect(
        dueReminders([a, b, c], now, {reminderKey(a)}, leadMinutes: 30)
            .map((e) => e.title),
        ['b']);
    expect(
        () => dueReminders([], now, {}, leadMinutes: 0), throwsArgumentError);
  });

  test(
      'only upcoming visible timed events within ten minutes; dismiss exact occurrence',
      () {
    final now = DateTime(2026, 12, 1, 9);
    final a = e('a', now.add(const Duration(minutes: 5))),
        b = e('b', now.add(const Duration(minutes: 10))),
        c = e('c', now.add(const Duration(minutes: 11))),
        past = e('past', now.subtract(const Duration(minutes: 1))),
        holiday = e('holiday', DateTime(2026, 12, 1), allDay: true);
    expect(dueReminders([b, c, past, a, holiday], now, {}).map((e) => e.title),
        ['a', 'b']);
    expect(dueReminders([a, b], now, {reminderKey(a)}).single.title, 'b');
  });
}
