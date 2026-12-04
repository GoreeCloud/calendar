import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/event_details.dart';

CalendarEvent fixture({String? etag = '"v1"'}) => CalendarEvent(
    Uri.parse('https://fixture.invalid/u/c/e.ics'),
    etag,
    CalendarEvent.build(
        uid: 'fixture',
        title: 'Family trip',
        start: DateTime(2026, 12, 1),
        end: DateTime(2026, 12, 4),
        allDay: true,
        location: 'Home',
        description: 'Private notes'));
void main() {
  testWidgets(
      'declared participants remain read-only and are never access grants',
      (tester) async {
    final original = fixture();
    final e = CalendarEvent(
        original.uri,
        original.etag,
        original.raw.replaceFirst('END:VEVENT',
            'ATTENDEE;CN="Family: person":mailto:family@example.test\r\nATTENDEE:mailto:family@example.test\r\nATTENDEE:https://fixture.invalid/private\r\nBEGIN:VALARM\r\nATTENDEE:mailto:alarm@example.test\r\nEND:VALARM\r\nEND:VEVENT'));
    expect(e.attendees, ['family@example.test']);
    expect(e.editable, false);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
        MaterialApp(home: EventDetails(event: e, calendarName: 'Family')));
    expect(tester.takeException(), isNull);
    expect(find.text('Listed attendees'), findsOneWidget);
    expect(find.text('family@example.test'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
  });

  testWidgets(
      'details are read-first with inclusive all-day end and explicit actions',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: EventDetails(event: fixture(), calendarName: 'Family'))));
    expect(tester.takeException(), isNull);
    expect(find.text('Family trip'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
    expect(find.byType(Divider), findsWidgets);
    expect(find.text('Family'), findsOneWidget);
    expect(find.text('Last day (inclusive)'), findsOneWidget);
    expect(find.text('Thursday, December 3, 2026'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Export ICS'), findsOneWidget);
  });
  testWidgets('unversioned event cannot edit or delete', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: EventDetails(
                event: fixture(etag: null), calendarName: 'Family'))));
    expect(find.text('Read only'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(find.text('Duplicate'), findsNothing);
  });
}
