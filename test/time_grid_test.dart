import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/time_grid.dart';

CalendarEvent e(String uid, DateTime start, DateTime end,
        {bool allDay = false}) =>
    CalendarEvent(
        Uri.parse('https://example.test/$uid.ics'),
        '"v1"',
        CalendarEvent.build(
            uid: uid, title: uid, start: start, end: end, allDay: allDay));
void main() {
  final day = DateTime(2026, 12, 1);
  test('overlaps allocate separate columns; adjacent event reuses lane', () {
    final b = layoutDay([
      e('a', DateTime(2026, 12, 1, 9), DateTime(2026, 12, 1, 11)),
      e('b', DateTime(2026, 12, 1, 10), DateTime(2026, 12, 1, 12)),
      e('c', DateTime(2026, 12, 1, 12), DateTime(2026, 12, 1, 13))
    ], day)
        .blocks;
    expect(b.map((x) => x.columns), [2, 2, 1]);
    expect(b.map((x) => x.lane), [0, 1, 0]);
    expect(b.first.start, 540);
  });
  test('overnight intervals clip to day; all-day remains separate', () {
    final x = layoutDay([
      e('night', DateTime(2026, 11, 30, 23), DateTime(2026, 12, 1, 2)),
      e('late', DateTime(2026, 12, 1, 23), DateTime(2026, 12, 2, 3)),
      e('holiday', day, DateTime(2026, 12, 2), allDay: true)
    ], day);
    expect(x.allDay.length, 1);
    expect(x.blocks.first.start, 0);
    expect(x.blocks.first.end, 120);
    expect(x.blocks.last.end, 1440);
  });
}
