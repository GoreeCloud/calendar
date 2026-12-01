import 'dart:convert';
import 'package:xml/xml.dart';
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
  test(
      'copy uses independent UID and conditional creation without updating source',
      () async {
    final requests = <http.Request>[];
    final c = CalDavClient(base, 'u', 'p', gateway: true,
        client: MockClient((r) async {
      requests.add(r);
      return http.Response('', 201);
    }));
    final col = CalendarCollection(base.resolve('u/cal/'), 'Family');
    final source = CalendarEvent(
        col.uri.resolve('old.ics'),
        '"old"',
        CalendarEvent.build(
            uid: 'old',
            title: 'Family trip',
            start: DateTime.utc(2026, 12, 1, 9),
            end: DateTime.utc(2026, 12, 1, 10),
            allDay: false,
            description: 'Notes'));
    await c.save(col,
        title: source.title,
        start: source.start!,
        end: source.end!,
        allDay: source.allDay,
        description: source.description);
    final req = requests.single;
    expect(req.method, 'PUT');
    expect(req.url, isNot(source.uri));
    expect(req.headers['if-none-match'], '*');
    expect(req.headers['if-match'], isNull);
    final copy = CalendarEvent(req.url, '"copy"', req.body);
    expect(copy.field('UID'), isNot(source.field('UID')));
    expect(copy.description, source.description);
    c.close();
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
  test(
      'import requires discovery, preserves original resource and refuses duplicate UID',
      () async {
    final requests = <http.Request>[];
    const prefix =
        '<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">';
    const suffix = '</d:multistatus>';
    String row(String href, String prop) =>
        '<d:response><d:href>$href</d:href><d:propstat><d:prop>$prop</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
    final raw = CalendarEvent.build(
        uid: 'fixture-import',
        title: 'Fixture',
        start: DateTime.utc(2026, 12, 1, 9),
        end: DateTime.utc(2026, 12, 1, 10),
        allDay: false);
    final event = CalendarEvent(base.resolve('import.ics'), '"import"', raw);
    var imported = false;
    final c = CalDavClient(base, 'u', 'p', gateway: true,
        client: MockClient((r) async {
      requests.add(r);
      if (r.method == 'PROPFIND') {
        if (r.url == base) {
          return http.Response(
              '$prefix${row("/", "<c:calendar-home-set><d:href>/u/</d:href></c:calendar-home-set>")}$suffix',
              207);
        }
        return http.Response(
            '$prefix${row("/u/cal/", "<d:resourcetype><c:calendar/></d:resourcetype><d:displayname>Test</d:displayname>")}$suffix',
            207);
      }
      if (r.method == 'REPORT') {
        final data = XmlText(raw).toXmlString();
        return http.Response(
            imported
                ? '$prefix${row("/u/cal/existing.ics", "<d:getetag>old</d:getetag><c:calendar-data>$data</c:calendar-data>")}$suffix'
                : '$prefix$suffix',
            207);
      }
      if (r.method == 'PUT') {
        imported = true;
        return http.Response('', 201);
      }
      return http.Response('', 400);
    }));
    final unknown = CalendarCollection(base.resolve('u/cal/'), 'Test');
    await expectLater(
        c.importSimple(unknown, event), throwsA(isA<DavFailure>()));
    expect(requests, isEmpty);
    final collection = (await c.discover()).single;
    await c.importSimple(collection, event);
    final put = requests.where((r) => r.method == 'PUT').single;
    expect(put.url.path, matches(RegExp(r'^/dav/u/cal/[a-f0-9]{32}\.ics$')));
    expect(put.headers['if-none-match'], '*');
    expect(put.body, raw);
    await expectLater(
        c.importSimple(collection, event), throwsA(isA<DavFailure>()));
    expect(requests.where((r) => r.method == 'PUT').length, 1);
    c.close();
  });
  test('conflict is not success', () async {
    final c = CalDavClient(base, 'u', 'p',
        client: MockClient((r) async => http.Response('', 412)));
    await expectLater(c.request('PUT', base), throwsA(isA<DavFailure>()));
    c.close();
  });
  test(
      'calendar creation and rename are scoped to discovered collection and escaped',
      () async {
    final requests = <http.Request>[];
    const prefix =
        '<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">';
    const suffix = '</d:multistatus>';
    String row(String href, String prop) =>
        '<d:response><d:href>$href</d:href><d:propstat><d:prop>$prop</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
    final c = CalDavClient(base, 'u', 'p', gateway: true,
        client: MockClient((r) async {
      requests.add(r);
      if (r.method == 'PROPFIND') {
        if (r.url == base) {
          return http.Response(
              '$prefix${row("/", "<c:calendar-home-set><d:href>/u/</d:href></c:calendar-home-set>")}$suffix',
              207);
        }
        return http.Response(
            '$prefix${row("/u/cal/", "<d:resourcetype><c:calendar/></d:resourcetype><d:displayname>Test</d:displayname>")}$suffix',
            207);
      }
      if (r.method == 'MKCALENDAR') return http.Response('', 201);
      if (r.method == 'PROPPATCH') {
        return http.Response(
            '$prefix${row("/u/cal/", "<d:displayname/>")}$suffix', 207);
      }
      return http.Response('', 400);
    }));
    await expectLater(
        c.createCalendar('No discovery'), throwsA(isA<DavFailure>()));
    final collections = await c.discover();
    expect(collections.single.name, 'Test');
    final target = await c.createCalendar('Family & Friends');
    expect(target.path, matches(RegExp(r'^/dav/u/gc-[a-f0-9]{32}/$')));
    expect(requests.last.headers['if-none-match'], '*');
    expect(requests.last.body, contains('Family &amp; Friends'));
    await c.renameCalendar(collections.single, 'New <name>');
    expect(requests.last.method, 'PROPPATCH');
    expect(
        XmlDocument.parse(requests.last.body)
            .findAllElements('displayname', namespace: 'DAV:')
            .single
            .innerText,
        'New <name>');
    await expectLater(
        c.renameCalendar(
            CalendarCollection(base.resolve('u/foreign/'), 'Foreign'), 'No'),
        throwsA(isA<DavFailure>()));
    c.close();
  });
}
