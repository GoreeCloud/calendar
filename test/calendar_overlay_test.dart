import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/calendar_overlay.dart';

final a = CalendarCollection(
        Uri.parse('https://example.test/u/family/'), 'Family'),
    b = CalendarCollection(Uri.parse('https://example.test/u/work/'), 'Work');
CalendarEvent event(CalendarCollection c) =>
    CalendarEvent(c.uri.resolve('same.ics'), '"v1"', '');
void main() {
  test(
      'collection palette override uses exact owner, rejects invalid values and resets to automatic',
      () {
    expect(calendarTone([a, b], event(b)), 1);
    expect(calendarTone([a, b], event(b), {b.uri: 3}), 3);
    expect(calendarTone([b, a], event(b), {b.uri: 3}), 3);
    expect(calendarTone([a, b], event(b), {a.uri: 3, b.uri: 9}), 1);
  });

  test('owner is exact collection, never sibling or nested path', () {
    expect(ownerOf([a, b], event(b)), b);
    for (final path in [
      'https://example.test/u/family-extra/x.ics',
      'https://example.test/u/family/sub/x.ics',
      'https://else.test/u/family/x.ics',
      'https://example.test/u/family/x.ics?q=1',
      'https://example.test/u/family/sub%2Fx.ics'
    ]) {
      expect(ownsResource(a.uri, Uri.parse(path)), false);
    }
  });
  test(
      'only enabled collections read; same filename in separate calendars retained',
      () async {
    final reads = <Uri>[];
    Future<List<CalendarEvent>> load(CalendarCollection c) async {
      reads.add(c.uri);
      return [event(c)];
    }

    expect((await loadVisible([a, b], {a.uri, b.uri}, load)).length, 2);
    reads.clear();
    expect((await loadVisible([a, b], {b.uri}, load)).single.uri, event(b).uri);
    expect(reads, [b.uri]);
  });
  test('wrong collection, duplicate and failed reads reject entire refresh',
      () async {
    await expectLater(loadVisible([a, b], {a.uri}, (c) async => [event(b)]),
        throwsA(isA<DavFailure>()));
    await expectLater(
        loadVisible([a, b], {a.uri}, (c) async => [event(a), event(a)]),
        throwsA(isA<DavFailure>()));
    await expectLater(
        loadVisible([a, b], {a.uri, b.uri}, (c) async {
          if (c == b) throw DavFailure('Fixture failure');
          return [event(c)];
        }),
        throwsA(isA<DavFailure>()));
  });
}
