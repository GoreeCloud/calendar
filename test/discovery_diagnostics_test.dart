import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('discovery counts non-event calendars and deduplicates valid calendars',
      () async {
    final base = Uri.parse('https://fixture.invalid/');
    const prefix =
        '<d:multistatus xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">';
    const suffix = '</d:multistatus>';
    String row(String href, String prop) =>
        '<d:response><d:href>$href</d:href><d:propstat><d:prop>$prop</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>';
    String calendar(String component) =>
        '<d:resourcetype><c:calendar/></d:resourcetype><c:supported-calendar-component-set><c:comp name="$component"/></c:supported-calendar-component-set>';
    var invalid = false;
    final c =
        CalDavClient(base, 'fixture', 'fixture', client: MockClient((r) async {
      if (r.url == base) {
        return http.Response(
            prefix +
                row('/',
                    '<c:calendar-home-set><d:href>/fixture/</d:href></c:calendar-home-set>') +
                suffix,
            207);
      }
      if (invalid) {
        return http.Response(
            prefix + row('/other/cal/', calendar('VEVENT')) + suffix, 207);
      }
      return http.Response(
          prefix +
              row('/fixture/family/', calendar('VEVENT')) +
              row('/fixture/family/', calendar('VEVENT')) +
              row('/fixture/tasks/', calendar('VTODO')) +
              suffix,
          207);
    }));
    final found = await c.discover();
    expect(found.single.uri, base.resolve('fixture/family/'));
    expect(c.nonEventCalendars, 1);
    expect(c.lastDiscovery, isNotNull);
    final previous = c.lastDiscovery;
    invalid = true;
    await expectLater(c.discover(), throwsA(isA<DavFailure>()));
    expect(c.lastDiscovery, previous);
    c.close();
  });
  test('empty initial multistatus produces an explicit discovery failure',
      () async {
    final c = CalDavClient(
        Uri.parse('https://fixture.invalid/'), 'fixture', 'fixture',
        client: MockClient((r) async =>
            http.Response('<d:multistatus xmlns:d="DAV:"/>', 207)));
    await expectLater(c.discover(), throwsA(isA<DavFailure>()));
    expect(c.lastDiscovery, isNull);
    c.close();
  });
}
