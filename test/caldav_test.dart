import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final base = Uri.parse('https://calendar.example/dav/');
  test('ICS encoding, folding and simple event roundtrip', () {
    final text = CalendarEvent.build(
        uid: 'synthetic',
        title: 'Family, picnic; 🏡\n${List.filled(60, 'é').join()}',
        start: DateTime(2026, 12, 1, 9),
        end: DateTime(2026, 12, 1, 10),
        allDay: false);
    expect(
        text.split('\r\n').every((l) => utf8.encode(l).length <= 75), isTrue);
    final event = CalendarEvent(base.resolve('a.ics'), '"v1"', text);
    expect(event.title, startsWith('Family, picnic; 🏡\n'));
    expect(event.editable, isTrue);
    expect(
        CalendarEvent(
                event.uri,
                event.etag,
                text.replaceFirst(
                    'END:VEVENT', 'RRULE:FREQ=WEEKLY\r\nEND:VEVENT'))
            .editable,
        isFalse);
  });
  test('foreign href rejected; gateway maps absolute DAV path', () {
    final c = CalDavClient(base, 'u', 'p', gateway: true);
    expect(() => c.href(base, 'https://evil.example/a'),
        throwsA(isA<DavFailure>()));
    expect(c.href(base, '/u/cal/'), base.resolve('u/cal/'));
    c.close();
  });
  test('create, conditional update and delete', () async {
    final requests = <http.Request>[];
    final c = CalDavClient(base, 'u', 'p', gateway: true,
        client: MockClient((r) async {
      requests.add(r);
      return http.Response('', 204);
    }));
    final col = CalendarCollection(base.resolve('u/cal/'), 'Test');
    final start = DateTime(2026, 12, 1, 9), end = DateTime(2026, 12, 1, 10);
    await c.save(col,
        title: 'Synthetic', start: start, end: end, allDay: false);
    final raw = requests.first.body;
    final event = CalendarEvent(requests.first.url, '"old"', raw);
    await c.save(col,
        title: 'Changed',
        start: start,
        end: end,
        allDay: false,
        existing: event);
    await c.remove(event);
    expect(requests[0].headers['if-none-match'], '*');
    expect(requests[1].headers['if-match'], '"old"');
    expect(requests[2].method, 'DELETE');
    expect(requests[2].headers['if-match'], '"old"');
    c.close();
  });
  test('conflict is not success', () async {
    final c = CalDavClient(base, 'u', 'p',
        client: MockClient((r) async => http.Response('', 412)));
    await expectLater(c.request('PUT', base), throwsA(isA<DavFailure>()));
    c.close();
  });
}
