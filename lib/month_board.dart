import 'package:flutter/material.dart';
import 'package:goreecloud_ui_expressive/goreecloud_ui_expressive.dart';
import 'caldav.dart';
import 'calendar_views.dart';
import 'recurrence.dart';

class WeekBar {
  final CalendarEvent event;
  final int first, last, lane;
  const WeekBar(this.event, this.first, this.last, this.lane);
}

class WeekBoard {
  final List<WeekBar> bars;
  final List<int> counts, hidden;
  const WeekBoard(this.bars, this.counts, this.hidden);
}

WeekBoard layoutWeek(List<CalendarEvent> events, DateTime first,
    {int lanes = 3, int days = 7}) {
  assert(days >= 1 && days <= 7);
  final stop = addDays(first, days);
  final candidates = expandRange(events, first, stop)
      .where((e) => overlaps(e, first, stop))
      .toList();
  candidates.sort((a, b) {
    final k = (a.allDay ? 0 : 1).compareTo(b.allDay ? 0 : 1);
    if (k != 0) return k;
    final t = a.start!.compareTo(b.start!);
    return t != 0 ? t : a.uri.toString().compareTo(b.uri.toString());
  });
  final masks = List<int>.filled(lanes, 0),
      counts = List<int>.filled(days, 0),
      hidden = List<int>.filled(days, 0);
  final bars = <WeekBar>[];
  for (final e in candidates) {
    final cells = [
      for (var i = 0; i < days; i++)
        if (overlaps(e, addDays(first, i), addDays(first, i + 1))) i
    ];
    if (cells.isEmpty) continue;
    var mask = 0;
    for (final i in cells) {
      mask |= 1 << i;
      counts[i]++;
    }
    final lane = masks.indexWhere((used) => (used & mask) == 0);
    if (lane < 0) {
      for (final i in cells) {
        hidden[i]++;
      }
      continue;
    }
    masks[lane] |= mask;
    bars.add(WeekBar(e, cells.first, cells.last, lane));
  }
  return WeekBoard(bars, counts, hidden);
}

Color calendarColor(BuildContext context, int tone) {
  final c =
      GoreeCloudPalette.forAppearance(brightness: Theme.of(context).brightness);
  return [c.brand, c.role("positive"), c.role("warning"), c.outline][tone % 4];
}

class MonthBoard extends StatelessWidget {
  final int Function(CalendarEvent)? tone;
  final DateTime month, day;
  final List<CalendarEvent> events;
  final ValueChanged<DateTime> onDay;
  final ValueChanged<CalendarEvent> onEvent;
  final bool busy;
  final VoidCallback? onChooseDate;
  const MonthBoard(
      {super.key,
      required this.month,
      required this.day,
      required this.events,
      required this.onDay,
      required this.onEvent,
      required this.busy,
      this.tone,
      this.onChooseDate});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        colors = theme.colorScheme,
        material = MaterialLocalizations.of(context);
    final start = weekStart(month);
    final weekCount = ((month.weekday % 7 +
                DateUtils.getDaysInMonth(month.year, month.month)) /
            7)
        .ceil();
    return Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 0),
            child: Column(children: [
              Row(children: [
                IconButton(
                    tooltip: 'Previous month',
                    onPressed: () =>
                        onDay(DateTime(month.year, month.month - 1)),
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                    child: TextButton(
                        onPressed: onChooseDate,
                        child: Text(material.formatMonthYear(month),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700)))),
                IconButton(
                    tooltip: 'Next month',
                    onPressed: () =>
                        onDay(DateTime(month.year, month.month + 1)),
                    icon: const Icon(Icons.chevron_right)),
              ]),
              Row(
                  children: List.generate(
                      7,
                      (i) => Expanded(
                          child: Center(
                              child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  child: Text(material.narrowWeekdays[i],
                                      style: theme.textTheme.labelMedium)))))),
              for (var week = 0; week < weekCount; week++)
                Builder(builder: (context) {
                  final first = addDays(start, week * 7),
                      board = layoutWeek(events, first);
                  return LayoutBuilder(builder: (context, size) {
                    final width = size.maxWidth / 7;
                    final scale =
                        MediaQuery.textScalerOf(context).scale(12) / 12;
                    final laneHeight = (24.0 * scale).clamp(24.0, 42.0);
                    final used = board.bars.fold<int>(
                        0, (n, b) => b.lane + 1 > n ? b.lane + 1 : n);
                    final overflow = board.hidden.any((n) => n > 0);
                    final rowHeight =
                        44 + used * laneHeight + (overflow ? 24 : 8);

                    return SizedBox(
                        height: rowHeight,
                        child: Stack(children: [
                          Positioned.fill(
                              child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                for (var i = 0; i < 7; i++)
                                  Expanded(
                                      child: DecoratedBox(
                                          decoration: BoxDecoration(
                                              border: Border(
                                                  top: BorderSide(
                                                      color: colors
                                                          .outlineVariant
                                                          .withValues(
                                                              alpha: 0.65)),
                                                  right: BorderSide.none)),
                                          child: InkWell(
                                              onTap: () =>
                                                  onDay(addDays(first, i)),
                                              child: Column(children: [
                                                Semantics(
                                                    button: true,
                                                    selected:
                                                        DateUtils.isSameDay(day,
                                                            addDays(first, i)),
                                                    label:
                                                        '${material.formatFullDate(addDays(first, i))}, ${board.counts[i]} events',
                                                    child: Container(
                                                        height: 44,
                                                        alignment:
                                                            Alignment.center,
                                                        child: Container(
                                                            width: 30,
                                                            height: 30,
                                                            alignment: Alignment
                                                                .center,
                                                            decoration: BoxDecoration(
                                                                shape: BoxShape
                                                                    .circle,
                                                                color: DateUtils.isSameDay(
                                                                        day,
                                                                        addDays(
                                                                            first,
                                                                            i))
                                                                    ? colors
                                                                        .primary
                                                                    : null,
                                                                border: DateUtils.isSameDay(
                                                                        DateTime.now(),
                                                                        addDays(first, i))
                                                                    ? Border.all(color: colors.primary)
                                                                    : null),
                                                            child: Text(addDays(first, i).day.toString(),
                                                                style: TextStyle(
                                                                    fontWeight: FontWeight.w600,
                                                                    color: DateUtils.isSameDay(day, addDays(first, i))
                                                                        ? colors.onPrimary
                                                                        : addDays(first, i).month == month.month
                                                                            ? colors.onSurface
                                                                            : colors.onSurfaceVariant))))),
                                                const Spacer(),
                                                if (board.hidden[i] > 0)
                                                  Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              bottom: 6),
                                                      child: Text(
                                                          '+${board.hidden[i]}',
                                                          style: theme.textTheme
                                                              .labelSmall))
                                              ]))))
                              ])),
                          for (final bar in board.bars)
                            Positioned(
                                left: width * bar.first + 1,
                                top: 44 + bar.lane * laneHeight,
                                width: width * (bar.last - bar.first + 1) - 2,
                                height: laneHeight - 2,
                                child: Semantics(
                                    label: bar.event.title,
                                    button: true,
                                    child: Material(
                                        color: Color.alphaBlend(
                                            calendarColor(context, tone?.call(bar.event) ?? 0)
                                                .withValues(
                                                    alpha: bar.event.allDay
                                                        ? 0.32
                                                        : 0.16),
                                            colors.surface),
                                        borderRadius: BorderRadius.circular(5),
                                        child: InkWell(
                                            onTap: busy
                                                ? null
                                                : () => onEvent(bar.event),
                                            child: Padding(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 4),
                                                child: Align(
                                                    alignment: Alignment.centerLeft,
                                                    child: Text(bar.event.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w600))))))))
                        ]));
                  });
                })
            ])));
  }
}
