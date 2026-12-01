import 'dart:async';
import 'package:flutter/material.dart';
import 'caldav.dart';
import 'recurrence.dart';

String reminderKey(CalendarEvent e) =>
    '${e.uri}|${e.start?.toUtc().toIso8601String() ?? ''}';
List<CalendarEvent> dueReminders(
    List<CalendarEvent> events, DateTime now, Set<String> dismissed) {
  final stop = now.add(const Duration(minutes: 10));
  return expandRange(events, now, stop.add(const Duration(seconds: 1)))
      .where((e) =>
          !e.allDay &&
          e.start != null &&
          !e.start!.isBefore(now) &&
          !e.start!.isAfter(stop) &&
          !dismissed.contains(reminderKey(e)))
      .toList()
    ..sort((a, b) => a.start!.compareTo(b.start!));
}

class ForegroundReminders extends StatefulWidget {
  final List<CalendarEvent> events;
  final ValueChanged<CalendarEvent> onEvent;
  final bool enabled;
  const ForegroundReminders(
      {super.key,
      required this.events,
      required this.onEvent,
      this.enabled = false});
  @override
  State<ForegroundReminders> createState() => _ForegroundRemindersState();
}

class _ForegroundRemindersState extends State<ForegroundReminders>
    with WidgetsBindingObserver {
  Timer? timer;
  bool enabled = false, foreground = true;
  final dismissed = <String>{};
  DateTime now = DateTime.now();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.enabled) toggle(true);
    foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) {
      setState(() {
        foreground = state == AppLifecycleState.resumed;
        now = DateTime.now();
      });
    }
  }

  @override
  void didUpdateWidget(covariant ForegroundReminders oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) toggle(widget.enabled);
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void toggle(bool value) {
    timer?.cancel();
    setState(() {
      enabled = value;
      now = DateTime.now();
      dismissed.clear();
    });
    if (value) {
      timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted && foreground) setState(() => now = DateTime.now());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final due = enabled && foreground
        ? dueReminders(widget.events, now, dismissed)
        : <CalendarEvent>[];
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (due.isNotEmpty)
        Card(
            child: ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text(due.first.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(MaterialLocalizations.of(context)
                    .formatTimeOfDay(TimeOfDay.fromDateTime(due.first.start!))),
                onTap: () => widget.onEvent(due.first),
                trailing: IconButton(
                    tooltip: 'Dismiss reminder',
                    onPressed: () =>
                        setState(() => dismissed.add(reminderKey(due.first))),
                    icon: const Icon(Icons.close)))),
    ]);
  }
}
