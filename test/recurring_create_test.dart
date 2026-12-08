import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/recurrence.dart';
import 'package:goreecloud_calendar/foreground_reminders.dart';

void main() {
  final start = DateTime.utc(2026, 12, 1, 10),
      end = DateTime.utc(2026, 12, 1, 11);
  String build(
          {String? repeat,
          int count = 3,
          int? alarm,
          bool allDay = false,
          CalendarEvent? existing}) =>
      CalendarEvent.build(
          uid: 'fixture',
          title: 'Family',
          start: start,
          end: end,
          allDay: allDay,
          repeat: repeat,
          count: count,
          alarm: alarm,
          existing: existing);
  CalendarEvent event(String raw) => CalendarEvent(
      Uri.parse('https://fixture.invalid/u/c/a.ics'), '"v1"', raw);
  test('weekly creation and simple display reminder remain safe read-only', () {
    final raw = build(repeat: 'WEEKLY', alarm: 30);
    final e = event(raw);
    expect(e.field('RRULE'), 'FREQ=WEEKLY;INTERVAL=1;COUNT=3');
    expect(e.reminderMinutes, 30);
    expect(e.editable, false);
    expect(
        occurrences(e, start.subtract(const Duration(days: 1)),
                start.add(const Duration(days: 30)))
            .length,
        3);
    expect(
        dueReminders([e], start.subtract(const Duration(minutes: 25)), {},
                leadMinutes: 5)
            .length,
        1);
    expect(
        dueReminders([e], start.subtract(const Duration(minutes: 31)), {},
            leadMinutes: 5),
        isEmpty);
  });
  test('reject injection, unbounded counts and unsupported alarms', () {
    expect(() => build(repeat: 'DAILY\r\nSUMMARY:bad'),
        throwsA(isA<DavFailure>()));
    expect(
        () => build(repeat: 'DAILY', count: 366), throwsA(isA<DavFailure>()));
    expect(() => build(alarm: 1), throwsA(isA<DavFailure>()));
    expect(() => build(alarm: 15, allDay: true), throwsA(isA<DavFailure>()));
    expect(() => build(repeat: 'DAILY', existing: event(build())),
        throwsA(isA<DavFailure>()));
  });
  test('nested alarm description is not event description', () {
    final e = event(build(alarm: 10).replaceFirst('DESCRIPTION:\r\n', ''));
    expect(e.description, '');
    expect(e.reminderMinutes, 10);
    expect(
        event(e.raw.replaceFirst('ACTION:DISPLAY', 'ACTION:EMAIL'))
            .reminderMinutes,
        isNull);
  });
}
