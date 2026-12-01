import 'package:flutter/material.dart';
import 'caldav.dart';

class EventDetails extends StatelessWidget {
  final CalendarEvent event;
  final String calendarName;
  const EventDetails(
      {super.key, required this.event, required this.calendarName});

  @override
  Widget build(BuildContext context) {
    final m = MaterialLocalizations.of(context), theme = Theme.of(context);
    final end = event.end;
    final shownEnd = event.allDay && end != null
        ? DateTime(end.year, end.month, end.day - 1)
        : end;
    Widget dateBlock(String label, DateTime? value, String? raw) => Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(value == null ? raw ?? 'Unknown date' : m.formatFullDate(value),
              style: theme.textTheme.bodyMedium),
          if (value != null && !event.allDay)
            Text(m.formatTimeOfDay(TimeOfDay.fromDateTime(value)),
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700)),
        ]));
    Widget line(IconData icon, String label, String value) => ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: SelectableText(value));
    return Scaffold(
        appBar: AppBar(title: const Text('Event details'), actions: [
          if (event.editable)
            TextButton(
                onPressed: () => Navigator.pop(context, 'edit'),
                child: const Text('Edit')),
        ]),
        body: SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(event.title,
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 8),
                              if (event.allDay) const Text('All day'),
                              const SizedBox(height: 16),
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            dateBlock('Starts', event.start,
                                                event.field('DTSTART')),
                                            const Padding(
                                                padding: EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 14),
                                                child: Icon(Icons.arrow_forward,
                                                    size: 18)),
                                            dateBlock(
                                                event.allDay
                                                    ? 'Last day (inclusive)'
                                                    : 'Ends',
                                                shownEnd,
                                                event.field('DTEND')),
                                          ]))),
                              const SizedBox(height: 12),
                              Card(
                                  child: Column(children: [
                                line(Icons.calendar_today, 'Calendar',
                                    calendarName),
                                if (event.reminderMinutes != null)
                                  line(
                                      Icons.notifications_outlined,
                                      'Event reminder',
                                      '${event.reminderMinutes} minutes before'),
                                if (event.field('RRULE') != null)
                                  line(Icons.repeat, 'Recurrence',
                                      event.field('RRULE')!),
                                if (event.location.isNotEmpty)
                                  line(Icons.place_outlined, 'Location',
                                      event.location),
                                if (event.attendees.isNotEmpty)
                                  line(Icons.group_outlined, 'Listed attendees',
                                      event.attendees.join('\n')),
                                if (event.attendees.isNotEmpty)
                                  const Padding(
                                      padding:
                                          EdgeInsets.fromLTRB(16, 0, 16, 8),
                                      child: Text(
                                          'Listed attendees are informational; they do not grant calendar access.')),
                                if (event.description.isNotEmpty)
                                  line(Icons.notes, 'Notes', event.description),
                                if (!event.editable)
                                  const ListTile(
                                      leading: Icon(Icons.lock_outline),
                                      title: Text('Read only'),
                                      subtitle: Text(
                                          'Advanced or unversioned resource; original data is preserved.')),
                              ])),
                              const SizedBox(height: 16),
                              Wrap(spacing: 8, runSpacing: 8, children: [
                                OutlinedButton.icon(
                                    onPressed: () =>
                                        Navigator.pop(context, 'export'),
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text('Export ICS')),
                                if (event.editable)
                                  OutlinedButton.icon(
                                      onPressed: () =>
                                          Navigator.pop(context, 'duplicate'),
                                      icon: const Icon(Icons.copy_outlined),
                                      label: const Text('Duplicate')),
                                if (event.editable)
                                  TextButton.icon(
                                      onPressed: () =>
                                          Navigator.pop(context, 'delete'),
                                      icon: const Icon(Icons.delete_outline),
                                      label: const Text('Delete')),
                              ]),
                            ]))))));
  }
}
