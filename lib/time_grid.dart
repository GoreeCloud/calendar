import 'package:flutter/material.dart';
import 'caldav.dart';
import 'calendar_views.dart';
import 'recurrence.dart';
import 'month_board.dart';
import 'dart:async';

class TimeBlock {
  final CalendarEvent event;
  final int start, end, lane, columns;
  const TimeBlock(this.event, this.start, this.end, this.lane, this.columns);
}

class TimeDay {
  final List<CalendarEvent> allDay;
  final List<TimeBlock> blocks;
  const TimeDay(this.allDay, this.blocks);
}

TimeDay layoutDay(List<CalendarEvent> events, DateTime day) {
  final start = dateOnly(day), stop = addDays(start, 1);
  final candidates = expandRange(events, start, stop)
      .where((e) => overlaps(e, start, stop))
      .toList();
  final allDay = candidates.where((e) => e.allDay).toList();
  int minute(DateTime d) => d.hour * 60 + d.minute;
  final timed = <({CalendarEvent event, int start, int end})>[];
  for (final e in candidates.where((e) => !e.allDay)) {
    final s = e.start!, end = e.end ?? s.add(const Duration(minutes: 1));
    final a = s.isBefore(start) ? 0 : minute(s.toLocal());
    final b = !end.isBefore(stop) ? 1440 : minute(end.toLocal());
    // DST fallback may produce a reversed wall-clock interval; show at least one minute.
    timed.add((event: e, start: a, end: b > a ? b : (a + 1).clamp(1, 1440)));
  }
  timed.sort((a, b) => a.start.compareTo(b.start) != 0
      ? a.start.compareTo(b.start)
      : b.end.compareTo(a.end));
  final blocks = <TimeBlock>[];
  var group = <({CalendarEvent event, int start, int end, int lane})>[];
  var laneEnds = <int>[];
  var groupEnd = -1;
  void flush() {
    for (final b in group) {
      blocks.add(TimeBlock(b.event, b.start, b.end, b.lane, laneEnds.length));
    }
    group = [];
    laneEnds = [];
    groupEnd = -1;
  }

  for (final b in timed) {
    if (b.start >= groupEnd && group.isNotEmpty) flush();
    var lane = laneEnds.indexWhere((end) => end <= b.start);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(b.end);
    } else {
      laneEnds[lane] = b.end;
    }
    group.add((event: b.event, start: b.start, end: b.end, lane: lane));
    if (b.end > groupEnd) groupEnd = b.end;
  }
  flush();
  return TimeDay(allDay, blocks);
}

class TimeGrid extends StatefulWidget {
  final List<CalendarEvent> events;
  final DateTime day;
  final bool week, busy;
  final ValueChanged<CalendarEvent> onEvent;
  final int Function(CalendarEvent)? tone;
  const TimeGrid(
      {super.key,
      required this.events,
      required this.day,
      required this.week,
      required this.busy,
      required this.onEvent,
      this.tone});
  @override
  State<TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<TimeGrid> {
  final horizontal = ScrollController();
  late final ScrollController vertical;
  static const hourHeight = 56.0;
  double get initialOffset =>
      ((DateUtils.isSameDay(widget.day, DateTime.now())
              ? DateTime.now().hour - 1
              : 8)
          .clamp(0, 23)) *
      hourHeight;

  Timer? clock;
  @override
  void initState() {
    super.initState();
    vertical = ScrollController(initialScrollOffset: initialOffset);
    clock = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant TimeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.day, widget.day) ||
        oldWidget.week != widget.week) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && vertical.hasClients) {
          vertical.jumpTo(
              initialOffset.clamp(0.0, vertical.position.maxScrollExtent));
        }
      });
    }
  }

  Color toneFill(CalendarEvent event, ColorScheme colors) => Color.alphaBlend(
      calendarColor(context, widget.tone?.call(event) ?? 0)
          .withValues(alpha: 0.20),
      colors.surface);

  @override
  void dispose() {
    clock?.cancel();
    horizontal.dispose();
    vertical.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme,
        material = MaterialLocalizations.of(context);
    final first = widget.week ? weekStart(widget.day) : dateOnly(widget.day),
        count = widget.week ? 7 : 1;
    final days = [for (var i = 0; i < count; i++) addDays(first, i)];
    final layouts = days.map((d) => layoutDay(widget.events, d)).toList();
    final now = DateTime.now();

    return LayoutBuilder(builder: (context, c) {
      final totalWidth = c.maxWidth < (widget.week ? 850 : 260)
          ? (widget.week ? 850.0 : 260.0)
          : c.maxWidth;
      final columnWidth = (totalWidth - 54) / count;
      return Scrollbar(
          controller: horizontal,
          thumbVisibility: widget.week,
          child: SingleChildScrollView(
              controller: horizontal,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                  width: totalWidth,
                  child: Column(children: [
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(width: 54, child: Text('All day')),
                          for (var i = 0; i < count; i++)
                            SizedBox(
                                width: columnWidth,
                                child: Column(children: [
                                  if (widget.week)
                                    Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: Text(
                                            material.formatShortDate(days[i]),
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelLarge)),
                                  for (final e in layouts[i].allDay.take(3))
                                    Padding(
                                        padding: const EdgeInsets.all(2),
                                        child: Material(
                                            color: toneFill(e, colors),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: InkWell(
                                                onTap: widget.busy
                                                    ? null
                                                    : () => widget.onEvent(e),
                                                child: Container(
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    height: 44,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 6),
                                                    child: Text(
                                                        e.title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                            color: colors
                                                                .onSurface)))))),
                                  if (layouts[i].allDay.length > 3)
                                    Text(
                                        '+ ${layouts[i].allDay.length - 3} in agenda')
                                ]))
                        ]),
                    SizedBox(
                        height: 440,
                        child: SingleChildScrollView(
                            controller: vertical,
                            child: SizedBox(
                                height: 24 * hourHeight,
                                child: Stack(children: [
                                  for (var h = 0; h < 24; h++)
                                    Positioned(
                                        top: h * hourHeight,
                                        left: 0,
                                        right: 0,
                                        child: Row(children: [
                                          SizedBox(
                                              width: 54,
                                              child: Text(
                                                  material.formatTimeOfDay(
                                                      TimeOfDay(
                                                          hour: h, minute: 0)),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall)),
                                          Expanded(
                                              child: Divider(
                                                  height: 1,
                                                  color: colors.outlineVariant))
                                        ])),
                                  for (var i = 0; i < count; i++)
                                    Positioned(
                                        top: 0,
                                        bottom: 0,
                                        left: 54 + i * columnWidth,
                                        child: VerticalDivider(
                                            width: 1,
                                            color: colors.outlineVariant)),
                                  for (var i = 0; i < count; i++)
                                    for (final b in layouts[i].blocks)
                                      Positioned(
                                          left: 54 +
                                              i * columnWidth +
                                              b.lane * columnWidth / b.columns +
                                              2,
                                          top: b.start * hourHeight / 60,
                                          width: (columnWidth / b.columns - 4)
                                              .clamp(1.0, totalWidth),
                                          height: (b.end - b.start) *
                                              hourHeight /
                                              60,
                                          child: Semantics(
                                              button: true,
                                              label: b.event.title,
                                              child: Material(
                                                  color:
                                                      toneFill(b.event, colors),
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                  child: InkWell(
                                                      onTap: widget.busy
                                                          ? null
                                                          : () => widget
                                                              .onEvent(b.event),
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets.all(3),
                                                          child: Text(b.event.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: colors.onSurface, fontSize: 12))))))),
                                  for (var i = 0; i < count; i++)
                                    if (DateUtils.isSameDay(days[i], now))
                                      Positioned(
                                          top: (now.hour * 60 + now.minute) *
                                              hourHeight /
                                              60,
                                          left: 54 + i * columnWidth,
                                          width: columnWidth,
                                          child: IgnorePointer(
                                              child: Container(
                                                  height: 2,
                                                  color: colors.primary)))
                                ]))))
                  ]))));
    });
  }
}
