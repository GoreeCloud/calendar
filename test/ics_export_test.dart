import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/ics_export.dart';

void main() {
  test('original event resource exported without dropping unknown properties',
      () {
    final raw =
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\nUID:fixture\r\nSUMMARY:Family 🏡\r\nX-PRIVATE:preserve\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n';
    final e = CalendarEvent(Uri.parse('https://example.test/a.ics'), null, raw);
    expect(utf8.decode(exportBytes(e)), raw);
  });
  test('malformed and oversized resources rejected', () {
    final uri = Uri.parse('https://example.test/a.ics');
    expect(() => exportBytes(CalendarEvent(uri, null, 'garbage')),
        throwsA(isA<DavFailure>()));
    expect(
        () => exportBytes(
            CalendarEvent(uri, null, List.filled(1024 * 1024 + 1, 'x').join())),
        throwsA(isA<DavFailure>()));
  });
}
