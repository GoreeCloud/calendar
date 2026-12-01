import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/calendar_views.dart';

CalendarEvent event(String name, DateTime s, DateTime e,
        {String location = ''}) =>
    CalendarEvent(
        Uri.parse('https://example.test/a.ics'),
        '"1"',
        CalendarEvent.build(
            uid: 'a',
            title: name,
            start: s,
            end: e,
            allDay: false,
            location: location));
void main() {
  test('three-day view crosses the year and excludes fourth day', () {
    final d = DateTime(2026, 12, 31),
        a = event('Second', DateTime(2027, 1, 1, 9), DateTime(2027, 1, 1, 10)),
        b = event('Third', DateTime(2027, 1, 2, 9), DateTime(2027, 1, 2, 10)),
        c = event('Fourth', DateTime(2027, 1, 3, 9), DateTime(2027, 1, 3, 10));
    expect(viewEvents([a, b, c], CalendarView.threeDays, d, ''), [a, b]);
    expect(stepDate(d, CalendarView.threeDays, 1), DateTime(2027, 1, 3));
    expect(stepDate(d, CalendarView.threeDays, -1), DateTime(2026, 12, 28));
  });

  test('week uses local civil dates and includes cross-midnight events', () {
    final d = DateTime(2026, 12, 1);
    final e =
        event('Night', DateTime(2026, 11, 28, 23), DateTime(2026, 11, 29, 1));
    expect(weekStart(d), DateTime(2026, 11, 29));
    expect(viewEvents([e], CalendarView.week, d, ''), [e]);
    expect(viewEvents([e], CalendarView.day, d, ''), isEmpty);
  });
  test('search spans fields and dates; schedule excludes ended events', () {
    final old = event(
        'Family dinner', DateTime(2026, 11, 1), DateTime(2026, 11, 2),
        location: 'Home');
    final next = event('Lunch', DateTime(2026, 12, 2), DateTime(2026, 12, 3));
    final now = DateTime(2026, 12, 1);
    expect(
        viewEvents([old, next], CalendarView.day, now, ' FAMILY home '), [old]);
    expect(viewEvents([old, next], CalendarView.schedule, now, '', now: now),
        [next]);
  });
  test('navigation crosses month and year boundaries', () {
    expect(stepDate(DateTime(2026, 12, 31), CalendarView.day, 1),
        DateTime(2027, 1, 1));
    expect(stepDate(DateTime(2026, 12, 31), CalendarView.week, 1),
        DateTime(2027, 1, 7));
    expect(stepDate(DateTime(2026, 12, 31), CalendarView.year, 1),
        DateTime(2027, 1, 1));
  });
  test(
      'invalid dates and duplicate or weakly versioned events are not editable',
      () {
    expect(CalendarEvent.date('20260230'), isNull);
    expect(CalendarEvent.date('20261201T250000Z'), isNull);
    final e = event('Test', DateTime(2026, 12, 1), DateTime(2026, 12, 2));
    expect(e.editable, isTrue);
    expect(CalendarEvent(e.uri, 'W/"1"', e.raw).editable, isFalse);
    expect(
        CalendarEvent(
                e.uri,
                e.etag,
                e.raw.replaceFirst(
                    'END:VEVENT', 'SUMMARY:duplicate\r\nEND:VEVENT'))
            .editable,
        isFalse);
  });
}
