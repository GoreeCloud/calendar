import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/main.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/month_board.dart';
import 'package:goreecloud_ui_expressive/goreecloud_ui_expressive.dart';

class FixtureClient extends CalDavClient {
  final bool Function() discovered;
  FixtureClient(super.uri, super.u, super.p, this.discovered);
  @override
  Future<List<CalendarCollection>> discover() async => discovered()
      ? [CalendarCollection(base.resolve('fixture/family/'), 'Family')]
      : [];
  @override
  Future<List<CalendarEvent>> events(CalendarCollection c) async => [];
}

void main() {
  for (final size in [const Size(360, 800), const Size(320, 640)]) {
    testWidgets('signed-in compact workspace at ${size.width}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var discovered = false;
      await tester.pumpWidget(MaterialApp(
          theme: GoreeCloudFlutterTheme.build(brightness: Brightness.light),
          home: CalendarHome(
              clientFactory: (uri, u, p) =>
                  FixtureClient(uri, u, p, () => discovered))));
      final server = find.widgetWithText(TextField, 'CalDAV server URL');
      expect(tester.widget<TextField>(server).controller!.text, isEmpty);
      await tester.enterText(server, 'https://caldav.example/');
      await tester.enterText(
          find.widgetWithText(TextField, 'Username'), 'fixture');
      await tester.enterText(
          find.widgetWithText(TextField, 'Password'), 'fixture');
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('No event calendars found'), findsOneWidget);
      expect(find.text('Create calendar'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(MonthBoard), findsNothing);
      expect(find.widgetWithText(TextField, 'Search events'), findsNothing);
      final rect = tester.getRect(find.byType(NavigationBar));
      expect(rect.bottom, lessThanOrEqualTo(size.height));
      discovered = true;
      await tester.tap(find.text('Refresh calendars'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Calendar discovery completed'), findsOneWidget);
      expect(find.text('Session activity'), findsOneWidget);
      await tester.tap(find.text('Calendar').last);
      await tester.pumpAndSettle();
      final chip =
          tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Family'));
      expect(chip.selected, true);
      expect(find.byType(MonthBoard), findsOneWidget);
      expect(find.byTooltip('New event'), findsOneWidget);
      await tester.tap(find.byTooltip('Search events'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Search events'), findsOneWidget);
      await tester.tap(find.text('Settings').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Synchronization and reminders'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('In-app reminders'), 100);
      expect(find.text('In-app reminders'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('empty month board is compact', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final month = DateTime(2026, 12);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: MonthBoard(
                    month: month,
                    day: month,
                    events: [],
                    onDay: (_) {},
                    onEvent: (_) {},
                    busy: false)))));
    expect(tester.getSize(find.byType(MonthBoard)).height, lessThan(420));
    expect(tester.takeException(), isNull);
  });
}
