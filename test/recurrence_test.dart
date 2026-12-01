import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/recurrence.dart';

CalendarEvent series(String rule, {bool allDay = false, String extra = ''}) {
  final raw = CalendarEvent.build(
      uid: 'synthetic',
      title: 'Repeat',
      start: allDay ? DateTime(2026, 11, 29) : DateTime.utc(2026, 11, 29, 10),
      end: allDay ? DateTime(2026, 11, 30) : DateTime.utc(2026, 11, 29, 11),
      allDay: allDay);
  return CalendarEvent(Uri.parse('https://example.test/a.ics'), '"1"',
      raw.replaceFirst('END:VEVENT', 'RRULE:$rule\r\n${extra}END:VEVENT'));
}

void main() {
  test(
      'UNTIL inclusive, EXDATE excludes original occurrence without extending COUNT',
      () {
    final e = series('FREQ=DAILY;UNTIL=20261203T100000Z',
        extra: 'EXDATE:20261201T100000Z,20261202T100000Z\r\n');
    expect(
        occurrences(e, DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 8))
            .map((x) => x.start!.toUtc().day),
        [3]);
    final counted =
        series('FREQ=DAILY;COUNT=4', extra: 'EXDATE:20261201T100000Z\r\n');
    expect(
        occurrences(
                counted, DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 8))
            .map((x) => x.start!.toUtc().day),
        [2]);
    final all = series('FREQ=DAILY;UNTIL=20261203',
        allDay: true, extra: 'EXDATE;VALUE=DATE:20261202\r\n');
    expect(
        occurrences(all, DateTime(2026, 12, 1), DateTime(2026, 12, 8))
            .map((x) => x.start!.day),
        [1, 3]);
    expect(
        Recurrence.parse(series('FREQ=DAILY;COUNT=4;UNTIL=20261203T100000Z')),
        isNull);
    expect(
        Recurrence.parse(series('FREQ=DAILY;UNTIL=20260230T100000Z')), isNull);
    expect(Recurrence.parse(series('FREQ=DAILY', extra: 'EXDATE:20261201\r\n')),
        isNull);
  });

  test('daily COUNT and weekly INTERVAL, UTC time stays fixed', () {
    final e = series('FREQ=DAILY;COUNT=4');
    final out =
        occurrences(e, DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 8));
    expect(out.map((e) => e.start!.toUtc().day), [1, 2]);
    expect(
        out.every((e) => !e.editable && e.start!.toUtc().hour == 10), isTrue);
    final w = series('FREQ=WEEKLY;INTERVAL=2');
    expect(
        occurrences(w, DateTime.utc(2026, 12, 1), DateTime.utc(2026, 12, 31))
            .map((e) => e.start!.toUtc().day),
        [13, 27]);
  });
  test('all-day recurrence uses civil days; complex rules stay untouched', () {
    final e = series('FREQ=DAILY;COUNT=4', allDay: true);
    final out = occurrences(e, DateTime(2026, 12, 1), DateTime(2026, 12, 3));
    expect(out.map((x) => x.start),
        [DateTime(2026, 12, 1), DateTime(2026, 12, 2)]);
    expect(Recurrence.parse(series('FREQ=WEEKLY;BYDAY=MO,WE')), isNull);
    expect(
        Recurrence.parse(series('FREQ=DAILY',
            extra: 'EXDATE;TZID=America/Chicago:20261201T100000\r\n')),
        isNull);
  });
  test(
      'old series jumps to requested interval rather than scanning from origin',
      () {
    final e = series('FREQ=DAILY');
    expect(
        occurrences(e, DateTime.utc(2040, 1, 1), DateTime.utc(2040, 1, 3))
            .length,
        2);
  });
}
