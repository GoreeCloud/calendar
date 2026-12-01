import 'package:flutter/material.dart';
import 'caldav.dart';
import 'calendar_views.dart';
import 'recurrence.dart';

class YearBoard extends StatelessWidget {
  final int year;
  final DateTime day;
  final List<CalendarEvent> events;
  final ValueChanged<DateTime> onMonth;
  const YearBoard(
      {super.key,
      required this.year,
      required this.day,
      required this.events,
      required this.onMonth});
  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context),
        theme = Theme.of(context),
        colors = theme.colorScheme;
    return LayoutBuilder(builder: (context, c) {
      final columns = c.maxWidth < 360 ? 2 : 3;
      final width = (c.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (var m = 1; m <= 12; m++)
          SizedBox(
              width: width,
              child: Builder(builder: (context) {
                final date = DateTime(year, m), stop = DateTime(year, m + 1);
                final count = expandRange(events, date, stop)
                    .where((e) => overlaps(e, date, stop))
                    .length;
                final selected = day.year == year && day.month == m;
                // Month name without redundant year; use localized month/year and remove the localized year token.
                final name = material
                    .formatMonthYear(date)
                    .replaceFirst(
                        RegExp(
                            r'\s*' + RegExp.escape(year.toString()) + r'\s*'),
                        ' ')
                    .trim();
                return Semantics(
                    button: true,
                    selected: selected,
                    label: '${material.formatMonthYear(date)}, $count events',
                    child: Material(
                        color:
                            selected ? colors.primaryContainer : colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => onMonth(date),
                            child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(children: [
                                  Text(name,
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.w700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 6),
                                  for (var week = 0; week < 6; week++)
                                    Row(children: [
                                      for (var i = 0; i < 7; i++)
                                        Expanded(child: Center(
                                            child: Builder(builder: (context) {
                                          final n = week * 7 +
                                              i -
                                              (date.weekday % 7) +
                                              1;
                                          if (n < 1 ||
                                              n >
                                                  DateUtils.getDaysInMonth(
                                                      year, m)) {
                                            return const Text(' ',
                                                style: TextStyle(fontSize: 9));
                                          }
                                          return Text('$n',
                                              style: TextStyle(
                                                  fontSize: 9,
                                                  color: colors.onSurface,
                                                  fontWeight:
                                                      day.year == year &&
                                                              day.month == m &&
                                                              day.day == n
                                                          ? FontWeight.w900
                                                          : FontWeight.normal));
                                        })))
                                    ]),
                                  const SizedBox(height: 4),
                                  Text('$count events',
                                      style: theme.textTheme.labelSmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ])))));
              }))
      ]);
    });
  }
}
