import 'package:flutter/material.dart';
import 'caldav.dart';

class EventDetails extends StatelessWidget {
  final CalendarEvent event;
  final String calendarName;
  const EventDetails(
      {super.key, required this.event, required this.calendarName});
  @override
  Widget build(BuildContext context) {
    final m = MaterialLocalizations.of(context);
    String date(DateTime? value, String? raw) => value == null
        ? (raw ?? 'Unknown date')
        : m.formatFullDate(value) +
            (event.allDay
                ? ''
                : ' · ${m.formatTimeOfDay(TimeOfDay.fromDateTime(value))}');
    final end = event.end;
    final shownEnd = event.allDay && end != null
        ? DateTime(end.year, end.month, end.day - 1)
        : end;
    Widget line(IconData icon, String label, String value) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        subtitle: SelectableText(value));
    return AlertDialog(
        title: Text(event.title),
        content: SingleChildScrollView(
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              line(Icons.calendar_today, 'Calendar', calendarName),
              line(Icons.schedule, 'Starts',
                  date(event.start, event.field('DTSTART'))),
              line(
                  Icons.event_available,
                  event.allDay ? 'Last day (inclusive)' : 'Ends',
                  date(shownEnd, event.field('DTEND'))),
              if (event.location.isNotEmpty)
                line(Icons.place_outlined, 'Location', event.location),
              if (event.description.isNotEmpty)
                line(Icons.notes, 'Notes', event.description),
              if (!event.editable)
                const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.lock_outline),
                    title: Text('Read only'),
                    subtitle: Text(
                        'Advanced or unversioned resource; original data is preserved.')),
            ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
          TextButton(
              onPressed: () => Navigator.pop(context, 'export'),
              child: const Text('Export ICS')),
          if (event.editable)
            TextButton(
                onPressed: () => Navigator.pop(context, 'delete'),
                child: const Text('Delete')),
          if (event.editable)
            TextButton(
                onPressed: () => Navigator.pop(context, 'duplicate'),
                child: const Text('Duplicate')),
          if (event.editable)
            FilledButton(
                onPressed: () => Navigator.pop(context, 'edit'),
                child: const Text('Edit')),
        ]);
  }
}
