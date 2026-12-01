import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/ics_import.dart';

final raw = CalendarEvent.build(
    uid: 'fixture',
    title: 'Family appointment',
    start: DateTime.utc(2026, 12, 1, 9),
    end: DateTime.utc(2026, 12, 1, 10),
    allDay: false,
    description: 'Private 🏡');
Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));
void main() {
  test('valid event retains exact resource and UID', () {
    final e = parseImport(bytes(raw));
    expect(e.raw, raw);
    expect(e.field('UID'), 'fixture');
    expect(e.description, 'Private 🏡');
  });
  test('reject invalid or oversized inputs and advanced resources', () {
    for (final s in [
      'garbage',
      raw.replaceFirst('VERSION:2.0', 'VERSION:1.0'),
      raw.replaceFirst('UID:fixture', 'UID:'),
      raw.replaceFirst('END:VEVENT', 'RRULE:FREQ=DAILY\r\nEND:VEVENT'),
      raw.replaceFirst(
          'END:VEVENT', 'ATTENDEE:mailto:fixture@example.test\r\nEND:VEVENT'),
      raw.replaceFirst(
          'END:VEVENT', 'BEGIN:VALARM\r\nEND:VALARM\r\nEND:VEVENT'),
      raw + raw,
      raw.replaceFirst('END:VEVENT', 'END:VEVENT\r\nEND:VEVENT')
    ]) {
      expect(() => parseImport(bytes(s)), throwsA(isA<DavFailure>()));
    }
    expect(() => parseImport(Uint8List(maxImportBytes + 1)),
        throwsA(isA<DavFailure>()));
    expect(() => parseImport(Uint8List.fromList([255, 254])),
        throwsA(isA<DavFailure>()));
  });
}
