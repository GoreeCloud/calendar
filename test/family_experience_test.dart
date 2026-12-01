import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/main.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/month_board.dart';
import 'package:goreecloud_calendar/time_grid.dart';

void main() {
  final day = DateTime(2026, 12, 1);
  final event = CalendarEvent(
      Uri.parse('https://fixture.invalid/u/c/trip.ics'),
      '"v1"',
      CalendarEvent.build(
          uid: 'trip',
          title: 'Family trip',
          start: day,
          end: DateTime(2026, 12, 4),
          allDay: true));
  testWidgets('three-day schedule spans all-day event once at narrow width',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    CalendarEvent? opened;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TimeGrid(
                day: day,
                week: false,
                threeDays: true,
                busy: false,
                events: [event],
                onEvent: (e) => opened = e))));
    expect(tester.takeException(), isNull);
    expect(find.text('Family trip'), findsOneWidget);
    await tester.tap(find.text('Family trip'));
    expect(opened?.uri, event.uri);
    final bar = layoutWeek([event], day, days: 3).bars.single;
    expect([bar.first, bar.last], [0, 2]);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('full-screen event editor adds emoji to real saved draft',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    EventDraft? draft;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      draft = await Navigator.of(context).push<EventDraft>(
                          MaterialPageRoute(
                              builder: (_) => EventEditor(
                                  day: day, calendarName: 'Family')));
                    },
                    child: const Text('Open editor'))))));
    await tester.tap(find.text('Open editor'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Birthday');
    await tester.tap(find.byTooltip('Add 🎂 to title'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('🎂 Birthday'), findsOneWidget);
    await tester.tap(find.text('Save').first);
    await tester.pumpAndSettle();
    expect(draft?.title, '🎂 Birthday');
    expect(draft?.start, DateTime(2026, 12, 1, 9));
  });
}
