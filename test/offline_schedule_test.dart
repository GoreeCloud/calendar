import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/offline_schedule.dart';
import 'package:goreecloud_calendar/encrypted_snapshot.dart';
import 'package:goreecloud_calendar/caldav.dart';

void main() {
  test(
      'projection excludes private resource metadata and retains civil all-day dates',
      () {
    final e = CalendarEvent(
        Uri.parse('https://fixture.invalid/private/e.ics'),
        '"tag"',
        CalendarEvent.build(
            uid: 'private-id',
            title: 'Birthday 🎂',
            start: DateTime(2026, 12, 31),
            end: DateTime(2027, 1, 2),
            allDay: true,
            description: 'SECRET NOTE',
            location: 'SECRET LOCATION'));
    final bytes =
        encodeOffline([offlineEntry(e, 'Family')!], DateTime.utc(2026, 12, 1));
    final text = utf8.decode(bytes);
    for (final secret in [
      'private-id',
      'fixture.invalid',
      'SECRET NOTE',
      'SECRET LOCATION',
      'etag'
    ]) {
      expect(text, isNot(contains(secret)));
    }
    final decoded = decodeOffline(bytes);
    expect(decoded.entries.single.title, 'Birthday 🎂');
    expect(decoded.entries.single.start, '20261231');
    expect(decoded.entries.single.end, '20270102');
  });
  test('malformed, extra fields and invalid dates are rejected', () {
    Uint8List data(Object value) =>
        Uint8List.fromList(utf8.encode(jsonEncode(value)));
    final valid = {
      'version': 1,
      'captured': '2026-12-01T00:00:00Z',
      'entries': [
        {
          'title': 'Event',
          'calendar': 'Family',
          'start': '20261201',
          'end': '20261202',
          'allDay': true
        }
      ]
    };
    expect(decodeOffline(data(valid)).entries.length, 1);
    expect(() => decodeOffline(data({...valid, 'password': 'secret'})),
        throwsA(isA<SnapshotFailure>()));
    expect(
        () => decodeOffline(data({
              ...valid,
              'entries': [
                {
                  'title': 'Event',
                  'calendar': 'Family',
                  'start': '20260230',
                  'end': '20261202',
                  'allDay': true
                }
              ]
            })),
        throwsA(isA<SnapshotFailure>()));
  });
}
