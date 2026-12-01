import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/month_board.dart';
import 'package:goreecloud_calendar/time_grid.dart';

CalendarEvent fixture(String uid, DateTime start, DateTime end,
        {bool allDay = false}) =>
    CalendarEvent(
        Uri.parse('https://fixture.invalid/u/c/$uid.ics'),
        '"v1"',
        CalendarEvent.build(
            uid: uid, title: uid, start: start, end: end, allDay: allDay));

void main() {
  testWidgets('calendar tones remain distinct in light and dark themes',
      (tester) async {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final values = <Color>[];
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Builder(builder: (context) {
            values.addAll(List.generate(4, (i) => calendarColor(context, i)));
            return const SizedBox();
          })));
      expect(values.toSet().length, 4);
    }
  });

  testWidgets('month board fits compact width and opens an event',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final e = fixture('Trip', DateTime(2026, 12, 1), DateTime(2026, 12, 4),
        allDay: true);
    CalendarEvent? opened;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: MonthBoard(
                    month: DateTime(2026, 12),
                    day: DateTime(2026, 12, 1),
                    events: [e],
                    busy: false,
                    onDay: (_) {},
                    onEvent: (e) => opened = e,
                    tone: (_) => 1)))));
    expect(tester.takeException(), isNull);
    expect(find.text('Trip'), findsOneWidget);
    await tester.tap(find.text('Trip'));
    await tester.pump();
    expect(opened?.uri, e.uri);
  });
  testWidgets('week grid renders on compact screen with horizontal scroll',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final e = fixture(
        'Family lunch', DateTime(2026, 12, 1, 12), DateTime(2026, 12, 1, 13));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: TimeGrid(
                    events: [e],
                    day: DateTime(2026, 12, 1),
                    week: true,
                    busy: false,
                    onEvent: (_) {},
                    tone: (_) => 2)))));
    expect(tester.takeException(), isNull);
    expect(find.text('All day'), findsOneWidget);
    expect(find.byType(Scrollbar), findsOneWidget);
    expect(find.text('Family lunch'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
