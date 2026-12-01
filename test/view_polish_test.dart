import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/year_board.dart';
import 'package:goreecloud_calendar/time_grid.dart';

void main() {
  testWidgets(
      'year overview displays compact distinct months and selects month',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    DateTime? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: YearBoard(
                    year: 2026,
                    day: DateTime(2026, 12, 1),
                    events: const [],
                    onMonth: (d) => selected = d)))));
    expect(tester.takeException(), isNull);
    expect(find.text('January'), findsOneWidget);
    expect(find.text('September'), findsOneWidget);
    await tester.tap(find.text('January'));
    expect(selected, DateTime(2026, 1));
  });
  testWidgets(
      'timeline starts at eight on another day and can scroll to midnight',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TimeGrid(
                day: DateTime(2026, 1, 1),
                week: false,
                busy: false,
                events: const [],
                onEvent: (_) {}))));
    expect(tester.takeException(), isNull);
    final scroll = find.byWidgetPredicate((w) =>
        w is SingleChildScrollView && w.scrollDirection == Axis.vertical);
    final view = tester.widget<SingleChildScrollView>(scroll);
    expect(view.controller!.offset, 448);
    view.controller!.jumpTo(0);
    await tester.pump();
    expect(view.controller!.offset, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
