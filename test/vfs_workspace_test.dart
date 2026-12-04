import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goreecloud_calendar/caldav.dart';
import 'package:goreecloud_calendar/main.dart';
import 'package:goreecloud_calendar/event_details.dart';
import 'package:goreecloud_ui_expressive/goreecloud_ui_expressive.dart';

class _SyntheticClient extends CalDavClient {
  _SyntheticClient()
      : super(Uri.parse('https://fixture.invalid/'), 'fixture', 'fixture');

  @override
  Future<List<CalendarCollection>> discover() async => [
        CalendarCollection(base.resolve('fixture/calendar/'), 'Sample calendar')
      ];

  @override
  Future<List<CalendarEvent>> events(CalendarCollection c) async => [
        for (var i = 0; i < 2; i++)
          CalendarEvent(
            c.uri.resolve('sample-$i.ics'),
            '"fixture-v1"',
            CalendarEvent.build(
              uid: 'sample-$i',
              title: i == 0 ? 'Library visit' : 'Garden project',
              start: DateTime(2026, 12, 4, 10 + i),
              end: DateTime(2026, 12, 4, 11 + i),
              allDay: false,
              location: 'Sample location',
              description: 'Synthetic test note',
            ),
          )
      ];
}

// Optional private widget-render evidence, never production or approved reference.
Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final dir = Platform.environment['GC_CALENDAR_VFS_CAPTURE_DIR'];
  if (dir == null || dir.isEmpty) return;
  final target = Directory(dir);
  if (!target.isAbsolute ||
      !target.existsSync() ||
      (target.statSync().mode & 0x3f) != 0) {
    throw StateError('Use an existing absolute private capture directory');
  }
  final file = File('$dir/$name.png');
  file.createSync(exclusive: true);
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await file.writeAsBytes(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
          flush: true);
    } finally {
      image.dispose();
    }
  });
}

void main() {
  for (final size in [const Size(360, 800), const Size(1100, 800)]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets(
          'populated content-first workspace ${size.width} ${brightness.name}',
          (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: GoreeCloudFlutterTheme.build(brightness: brightness),
            home:
                CalendarHome(clientFactory: (_, __, ___) => _SyntheticClient()),
          ),
        ));
        await tester.enterText(
            find.widgetWithText(TextField, 'Username'), 'fixture');
        await tester.enterText(
            find.widgetWithText(TextField, 'Password'), 'fixture');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        final destination = find.text('Agenda').last;
        await tester.tap(destination);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Library visit'), findsOneWidget);
        expect(find.text('Garden project'), findsOneWidget);
        expect(find.byType(Card), findsNothing);
        expect(find.byType(Divider), findsWidgets);
        final suffix =
            '${size.width.toInt()}-${size.height.toInt()}-${brightness.name}';
        await _capture(tester, key, 'agenda-$suffix');
        await tester.tap(find.text('Library visit'));
        await tester.pumpAndSettle();
        expect(find.byType(EventDetails), findsOneWidget);
        expect(find.byType(Card), findsNothing);
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('Sample calendar'), findsWidgets);
        expect(tester.takeException(), isNull);
        await _capture(tester, key, 'details-$suffix');
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
}
