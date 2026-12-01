import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:goreecloud_ui_expressive/goreecloud_ui_expressive.dart';
import 'caldav.dart';
import 'calendar_views.dart';
import 'month_board.dart';
import 'year_board.dart';
import 'calendar_overlay.dart';
import 'time_grid.dart';
import 'ics_export.dart';
import 'ics_import.dart';
import 'event_details.dart';
import 'foreground_reminders.dart';
import 'offline_screen.dart';
import 'offline_schedule.dart';

void main() => runApp(const CalendarApp());

class CalendarApp extends StatelessWidget {
  const CalendarApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'GoreeCloud Calendar',
      debugShowCheckedModeBanner: false,
      theme: GoreeCloudFlutterTheme.build(brightness: Brightness.light),
      darkTheme: GoreeCloudFlutterTheme.build(brightness: Brightness.dark),
      home: const CalendarHome());
}

class CalendarHome extends StatefulWidget {
  final CalDavClient Function(Uri, String, String)? clientFactory;
  const CalendarHome({super.key, this.clientFactory});
  @override
  State<CalendarHome> createState() => _CalendarHomeState();
}

class _CalendarHomeState extends State<CalendarHome>
    with WidgetsBindingObserver {
  Timer? _syncTimer;
  bool autoSync = false;
  bool foreground = true;
  DateTime? lastSync;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    foreground = WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
  }

  void setAutoSync(bool enabled) {
    _syncTimer?.cancel();
    setState(() => autoSync = enabled);
    if (enabled) {
      _syncTimer = Timer.periodic(const Duration(minutes: 5), (_) {
        if (mounted &&
            foreground &&
            client != null &&
            selected != null &&
            !busy &&
            ModalRoute.of(context)?.isCurrent == true) {
          run(reload);
        }
      });
    }
  }

  final server = TextEditingController(
      text: kIsWeb
          ? Uri.base.resolve('/dav/').toString()
          : 'https://radicale.goreecloud.com/');
  final user = TextEditingController(), password = TextEditingController();
  CalDavClient? client;
  List<CalendarCollection> collections = [];
  List<CalendarEvent> events = [];
  Set<Uri> visible = {};
  Map<Uri, int> colorOverrides = {};
  CalendarCollection? selected;
  bool busy = false;
  CalendarView view = CalendarView.month;
  CalendarView lastCalendarView = CalendarView.month;
  bool settingsOpen = false, activityOpen = false;
  final activity = <({String action, DateTime at})>[];
  void recordActivity(String action) {
    if (!mounted || client == null) return;
    setState(() {
      activity.insert(0, (action: action, at: DateTime.now()));
      if (activity.length > 100) activity.removeLast();
    });
  }

  bool searchOpen = false, remindersEnabled = false;
  int reminderLead = 10;
  int get destinationIndex => settingsOpen
      ? 4
      : activityOpen
          ? 3
          : view == CalendarView.agenda
              ? 1
              : view == CalendarView.schedule
                  ? 2
                  : 0;
  void navigate(int index) {
    setState(() {
      settingsOpen = index == 4;
      activityOpen = index == 3;
      query = "";
      searchOpen = false;
      search.clear();
      if (index == 0) {
        view = lastCalendarView;
      } else if (index == 1) {
        view = CalendarView.agenda;
      } else if (index == 2) {
        view = CalendarView.schedule;
      }
    });
  }

  final search = TextEditingController();
  String query = "";
  bool get showPicker =>
      query.trim().isEmpty &&
      ![CalendarView.agenda, CalendarView.schedule].contains(view);
  String? error;
  DateTime day = DateUtils.dateOnly(DateTime.now());
  DateTime get month => DateTime(day.year, day.month);
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    client?.close();
    server.dispose();
    user.dispose();
    password.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await task();
    } on DavFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => error =
            'Connection or calendar format error. Check the server and try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> login() => run(() async {
        final uri = Uri.parse(server.text.trim());
        final c = widget.clientFactory
                ?.call(uri, user.text.trim(), password.text) ??
            CalDavClient(uri, user.text.trim(), password.text, gateway: kIsWeb);
        try {
          final calendars = await c.discover();
          if (!mounted) {
            c.close();
            return;
          }
          setState(() {
            client = c;
            collections = calendars;
            selected = calendars.firstOrNull;
            visible = {if (selected != null) selected!.uri};
            events = [];
            password.clear();
          });
          recordActivity("Connected and discovered calendars");
          if (selected != null) await reload();
        } catch (e) {
          if (client != c) c.close();
          rethrow;
        }
      });
  Future<void> reload() async {
    if (client == null || selected == null) return;
    final list = await loadVisible(collections, visible, client!.events);
    list.sort((a, b) =>
        (a.start ?? DateTime(9999)).compareTo(b.start ?? DateTime(9999)));
    if (mounted) {
      setState(() {
        events = list;
        lastSync = DateTime.now();
      });
    }
  }

  bool occurs(CalendarEvent e, DateTime date) {
    final s = e.start;
    if (s == null) return false;
    final stop = e.end ?? s.add(const Duration(minutes: 1));
    final next = DateTime(date.year, date.month, date.day + 1);
    return s.isBefore(next) && stop.isAfter(date);
  }

  void logout() {
    _syncTimer?.cancel();
    client?.close();
    setState(() {
      client = null;
      collections = [];
      visible = {};
      colorOverrides = {};
      events = [];
      selected = null;
      error = null;
      password.clear();
      search.clear();
      query = "";
      autoSync = false;
      settingsOpen = false;
      activityOpen = false;
      activity.clear();
      searchOpen = false;
      remindersEnabled = false;
      reminderLead = 10;
      view = CalendarView.month;
      lastCalendarView = CalendarView.month;
      lastSync = null;
    });
  }

  Future<void> refreshCalendars() => run(() async {
        final previous = selected?.uri;
        final updated = await client!.discover();
        if (!mounted) return;
        final target = updated.where((c) => c.uri == previous).firstOrNull ??
            updated.firstOrNull;
        setState(() {
          collections = updated;
          colorOverrides
              .removeWhere((uri, _) => !updated.any((c) => c.uri == uri));
          selected = target;
          visible = visible.intersection(updated.map((c) => c.uri).toSet());
          if (previous == null && target != null) visible.add(target.uri);
          events = [];
          lastSync = null;
        });
        recordActivity("Calendar discovery completed");
        await reload();
      });

  Future<void> manageCalendar({bool rename = false}) async {
    if (busy || client == null || (rename && selected == null)) return;
    final existing = selected;
    final name = await showDialog<String>(
        context: context,
        builder: (_) => CalendarNameDialog(
            initial: rename ? existing!.name : '', rename: rename));
    if (name == null || !mounted) return;
    await run(() async {
      try {
        Uri target;
        if (rename) {
          await client!.renameCalendar(existing!, name);
          target = existing.uri;
        } else {
          target = await client!.createCalendar(name);
        }
        final updated = await client!.discover();
        if (!mounted) return;
        final found =
            updated.where((c) => c.uri == target && c.name == name).firstOrNull;
        if (found == null) {
          throw DavFailure(
              'Calendar change was not confirmed; refresh and sign in again before retrying.');
        }
        setState(() {
          collections = updated;
          colorOverrides
              .removeWhere((uri, _) => !updated.any((c) => c.uri == uri));
          selected = found;
          visible = visible.intersection(updated.map((c) => c.uri).toSet())
            ..add(found.uri);
          events = [];
          lastSync = null;
        });
        recordActivity(rename ? "Calendar renamed" : "Calendar created");
        await reload();
      } catch (_) {
        throw DavFailure(
            "Calendar change was not fully confirmed. Refresh calendars before another attempt.");
      }
    });
  }

  Future<void> importEvent() async {
    final target = selected;
    if (target == null || busy) return;
    await run(() async {
      final bytes = await pickImport();
      if (bytes == null || !mounted) return;
      final event = parseImport(bytes);
      final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Import calendar event?'),
                  content: Text(
                      'Import "${event.title}" into ${target.name}? The original event will be sent only to your Radicale server. Existing events are not overwritten.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Import'))
                  ]));
      if (accepted != true || !mounted) return;
      await client!.importSimple(target, event);
      recordActivity("Event imported");
      if (!mounted) return;
      setState(() => visible.add(target.uri));
      try {
        await reload();
      } catch (_) {
        throw DavFailure(
            "Calendar import accepted by server, but refresh failed. Refresh before retrying.");
      }
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Event imported.')));
      }
    });
  }

  Future<void> exportEvent(CalendarEvent event) async {
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Export calendar resource?'),
                content: const Text(
                    'The ICS file includes the original event, private notes, attendees and any recurring-series information. Save it only somewhere you trust.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Choose destination'))
                ]));
    if (accepted != true || !mounted) return;
    await run(() async {
      if (await saveCalendarResource(event) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Calendar resource saved.')));
      }
    });
  }

  Future<void> showEvent(CalendarEvent e) async {
    final owner = ownerOf(collections, e);
    if (owner == null || busy) return;
    final choice = await Navigator.of(context).push<String>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EventDetails(event: e, calendarName: owner.name)));
    if (!mounted) return;
    if (choice == 'edit' && e.editable) await edit(e);
    if (choice == 'duplicate' && e.editable) await edit(e, true);
    if (choice == 'export') await exportEvent(e);
    if (choice == 'delete' && e.editable) await delete(e);
  }

  Future<void> edit([CalendarEvent? e, bool duplicate = false]) async {
    if (selected == null || busy) return;
    final destination = e == null ? selected : ownerOf(collections, e);
    if (destination == null) {
      setState(() => error = "Calendar owner could not be verified.");
      return;
    }
    if (e != null && !e.editable) {
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(e.title),
                  content: SingleChildScrollView(
                      child: Text(
                          'Read-only advanced event\n${e.start?.toLocal().toString() ?? e.field('DTSTART') ?? 'Unknown date'}\n${e.location}\n${e.description}')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close'))
                  ]));
      return;
    }
    final draft = await Navigator.of(context).push<EventDraft>(
        MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => EventEditor(
                day: day,
                event: e,
                calendarName: destination.name,
                duplicate: duplicate)));
    if (draft == null || !mounted) return;
    await run(() async {
      await client!.save(destination,
          title: draft.title,
          start: draft.start,
          end: draft.end,
          allDay: draft.allDay,
          location: draft.location,
          description: draft.description,
          existing: duplicate ? null : e,
          repeat: draft.repeat,
          interval: draft.interval,
          count: draft.count,
          alarm: draft.alarm);
      recordActivity(duplicate
          ? "Event duplicated"
          : e == null
              ? "Event created"
              : "Event updated");
      try {
        await reload();
      } catch (_) {
        throw DavFailure(
            "Event saved on server, but refresh failed. Refresh before retrying.");
      }
    });
  }

  Future<void> delete(CalendarEvent e) async {
    final owner = ownerOf(collections, e);
    if (owner == null) {
      setState(() => error = "Calendar owner could not be verified.");
      return;
    }
    final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Delete event?'),
                content: Text(
                    'This removes ${e.title} from ${owner.name} on the server.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Delete'))
                ]));
    if (yes == true) {
      await run(() async {
        await client!.remove(e);
        recordActivity("Event deleted");
        await reload();
      });
    }
  }

  Widget loginView() => Center(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Icon(Icons.calendar_month_outlined,
                                size: 56,
                                color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: 16),
                            Text('Your time. Your cloud.',
                                style:
                                    Theme.of(context).textTheme.headlineMedium),
                            const SizedBox(height: 8),
                            const Text(
                                'Sign in with your existing Radicale account. Your calendars stay on your server.'),
                            const SizedBox(height: 24),
                            if (!kIsWeb)
                              TextField(
                                  controller: server,
                                  keyboardType: TextInputType.url,
                                  decoration: const InputDecoration(
                                      labelText: 'CalDAV server URL')),
                            const SizedBox(height: 12),
                            TextField(
                                controller: user,
                                autocorrect: false,
                                decoration: const InputDecoration(
                                    labelText: 'Username')),
                            const SizedBox(height: 12),
                            TextField(
                                controller: password,
                                obscureText: true,
                                autocorrect: false,
                                enableSuggestions: false,
                                onSubmitted: (_) => login(),
                                decoration: const InputDecoration(
                                    labelText: 'Password')),
                            const SizedBox(height: 20),
                            if (error != null)
                              Text(error!,
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error)),
                            FilledButton(
                                onPressed: busy ? null : login,
                                child: Text(busy ? 'Connecting…' : 'Sign in')),
                            if (!kIsWeb)
                              TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const OfflineScreen())),
                                  child: const Text('Open offline schedule')),
                            const SizedBox(height: 12),
                            const Text(
                                'Credentials are kept in memory for this session only.',
                                textAlign: TextAlign.center)
                          ]))))));
  Widget calendarGrid() => GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity.abs() > 250) {
          setState(() =>
              day = stepDate(day, CalendarView.month, velocity < 0 ? 1 : -1));
        }
      },
      child: MonthBoard(
          month: month,
          day: day,
          events: events,
          onDay: (d) => setState(() => day = d),
          onEvent: showEvent,
          onChooseDate: chooseDate,
          tone: (e) => calendarTone(collections, e, colorOverrides),
          busy: busy));

  Future<void> chooseDate() async {
    final chosen = await showDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200));
    if (mounted && chosen != null) setState(() => day = chosen);
  }

  Widget datePicker() {
    if (view == CalendarView.month) return calendarGrid();
    final material = MaterialLocalizations.of(context);
    final first = weekStart(day);
    final heading = switch (view) {
      CalendarView.year => day.year.toString(),
      CalendarView.threeDays =>
        "${material.formatShortDate(day)} – ${material.formatShortDate(addDays(day, 2))}",
      CalendarView.week =>
        '${material.formatShortDate(first)} – ${material.formatShortDate(addDays(first, 6))}',
      _ => material.formatMediumDate(day),
    };
    return Column(children: [
      Row(children: [
        IconButton(
            tooltip: 'Previous ${view.name}',
            onPressed: () => setState(() => day = stepDate(day, view, -1)),
            icon: const Icon(Icons.chevron_left)),
        Expanded(
            child: TextButton(
                onPressed: chooseDate,
                child: Text(heading,
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)))),
        IconButton(
            tooltip: 'Next ${view.name}',
            onPressed: () => setState(() => day = stepDate(day, view, 1)),
            icon: const Icon(Icons.chevron_right)),
      ]),
      if (view == CalendarView.day ||
          view == CalendarView.week ||
          view == CalendarView.threeDays)
        TimeGrid(
            events: events,
            day: day,
            week: view == CalendarView.week,
            threeDays: view == CalendarView.threeDays,
            busy: busy,
            tone: (e) => calendarTone(collections, e, colorOverrides),
            onEvent: showEvent),
      if (view == CalendarView.year)
        YearBoard(
            year: day.year,
            day: day,
            events: events,
            onMonth: (d) => setState(() {
                  day = d;
                  view = CalendarView.month;
                  lastCalendarView = view;
                })),
    ]);
  }

  Widget emptyWorkspace() => Center(
      child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.calendar_month_outlined,
                size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text('No event calendars found',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
                client!.nonEventCalendars > 0
                    ? 'Connected successfully. Found ${client!.nonEventCalendars} non-event calendar(s), such as task lists. Create an event calendar or refresh.'
                    : 'No event calendars were advertised by the server. Refresh or create a calendar.',
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
                onPressed: busy ? null : () => manageCalendar(),
                icon: const Icon(Icons.add),
                label: const Text('Create calendar')),
            TextButton(
                onPressed: busy ? null : refreshCalendars,
                child: const Text('Refresh calendars')),
          ])));

  Widget eventList() {
    final l = viewEvents(events, view, day, query);
    final advanced = events.where((e) => e.start == null).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
              query.trim().isNotEmpty
                  ? 'Search results (${l.length})'
                  : switch (view) {
                      CalendarView.agenda => 'All events',
                      CalendarView.schedule => 'Upcoming events',
                      CalendarView.week => 'This week',
                      CalendarView.threeDays => 'Next three days',
                      _ =>
                        MaterialLocalizations.of(context).formatFullDate(day),
                    },
              style: Theme.of(context).textTheme.titleLarge)),
      if (view != CalendarView.agenda && advanced > 0)
        Text('$advanced event(s) use unsupported date formats; see Agenda.'),
      if (events.any((e) =>
          e.field('RRULE') != null ||
          e.field('RDATE') != null ||
          e.field('RECURRENCE-ID') != null))
        const Text(
            'Simple daily/weekly series are shown read only; complex rules and timezone exceptions are not expanded. Schedule expands supported series 90 days ahead.'),
      if (l.isEmpty)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
            child: Text(
                collections.isEmpty
                    ? 'Create a calendar to add events.'
                    : visible.isEmpty
                        ? 'Select a calendar to show its events.'
                        : 'No events scheduled.',
                style: Theme.of(context).textTheme.bodyMedium)),
      for (final e in l)
        Card(
            child: ListTile(
          leading: Icon(
              e.allDay ? Icons.event_outlined : Icons.schedule_outlined,
              color: calendarColor(
                  context, calendarTone(collections, e, colorOverrides))),
          title: Text(e.title),
          subtitle: Text(
              '${e.start == null ? 'Advanced date: ${e.field('DTSTART') ?? 'Unknown'}' : MaterialLocalizations.of(context).formatShortDate(e.start!) + (e.allDay ? ' · All day' : ' · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(e.start!))}')} · ${ownerOf(collections, e)?.name ?? 'Unknown calendar'}${e.editable ? '' : ' · Read only'}${e.location.isEmpty ? '' : '\n${e.location}'}'),
          onTap: busy ? null : () => showEvent(e),
          trailing: Icon(e.editable ? Icons.chevron_right : Icons.lock_outline),
        )),
    ]);
  }

  Widget activityView() =>
      ListView(padding: const EdgeInsets.all(16), children: [
        Text('Session activity', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text(
            'Confirmed actions in this session only. No event titles, personal identifiers or server-wide activity are stored. Cleared when you sign out.'),
        if (activity.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No actions yet.')),
        for (final item in activity)
          ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: Text(item.action),
              subtitle: Text(
                  '${MaterialLocalizations.of(context).formatShortDate(item.at)} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(item.at))}')),
      ]);
  Widget settingsSection(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700))),
        Card(margin: EdgeInsets.zero, child: Column(children: children))
      ]));
  Widget settingsView() => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        settingsSection('Calendars', [
          if (client!.lastDiscovery != null)
            ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: const Text('Calendar discovery'),
                subtitle: Text(
                    '${collections.length} event calendars · ${client!.nonEventCalendars} other calendars · Last checked ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(client!.lastDiscovery!))}')),
          if (collections.isEmpty)
            const ListTile(
                leading: Icon(Icons.calendar_today_outlined),
                title: Text('No calendars found'),
                subtitle: Text('Refresh or create a calendar.')),
          if (selected != null)
            ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: const Text('New event calendar'),
                subtitle: DropdownButton<CalendarCollection>(
                    isExpanded: true,
                    value: selected,
                    items: collections
                        .map((c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged:
                        busy ? null : (c) => setState(() => selected = c))),
          ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Create calendar'),
              onTap: busy ? null : () => manageCalendar()),
          ListTile(
              leading: const Icon(Icons.sync),
              title: const Text('Refresh calendars'),
              onTap: busy ? null : refreshCalendars),
          if (selected != null)
            ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Rename calendar'),
                onTap: busy ? null : () => manageCalendar(rename: true)),
          if (selected != null)
            ListTile(
                leading: const Icon(Icons.upload_file),
                title: const Text('Import ICS'),
                onTap: busy ? null : importEvent),
        ]),
        settingsSection('Synchronization and reminders', [
          SwitchListTile(
              secondary: const Icon(Icons.sync),
              title: const Text('Auto-refresh'),
              subtitle: Text(lastSync == null
                  ? 'Every 5 minutes · Not yet synchronized'
                  : 'Every 5 minutes · Last sync: ${MaterialLocalizations.of(context).formatShortDate(lastSync!)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(lastSync!))}'),
              value: autoSync,
              onChanged: busy ? null : setAutoSync),
          SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: const Text('In-app reminders'),
              subtitle: Text('$reminderLead minutes before · while open'),
              value: remindersEnabled,
              onChanged: (v) => setState(() => remindersEnabled = v)),
          if (remindersEnabled)
            ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: const Text('Reminder lead time'),
                subtitle: DropdownButton<int>(
                    isExpanded: true,
                    value: reminderLead,
                    items: reminderLeadOptions
                        .map((n) => DropdownMenuItem(
                            value: n, child: Text('$n minutes before')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => reminderLead = v);
                    })),
        ]),
        if (collections.isNotEmpty)
          settingsSection('Calendar colors', [
            for (final c in collections)
              ListTile(
                  leading: Icon(Icons.circle,
                      color: calendarColor(context,
                          collectionTone(collections, c, colorOverrides))),
                  title: Text(c.name,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: DropdownButton<int>(
                      isExpanded: true,
                      value: colorOverrides[c.uri] ?? -1,
                      items: [
                        const DropdownMenuItem(
                            value: -1, child: Text('Automatic')),
                        for (var i = 0; i < calendarToneNames.length; i++)
                          DropdownMenuItem(
                              value: i, child: Text(calendarToneNames[i]))
                      ],
                      onChanged: busy
                          ? null
                          : (v) {
                              if (v == null) return;
                              setState(() {
                                if (v < 0) {
                                  colorOverrides.remove(c.uri);
                                } else {
                                  colorOverrides[c.uri] = v;
                                }
                              });
                            })),
          ]),
        if (!kIsWeb)
          settingsSection('Offline access', [
            ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Export encrypted schedule'),
                subtitle: const Text(
                    'Visible calendars only · separate passphrase · read only'),
                onTap: busy || lastSync == null
                    ? null
                    : () async {
                        try {
                          final entries = <OfflineEntry>[];
                          for (final e in events) {
                            final owner = ownerOf(collections, e);
                            if (owner == null || !visible.contains(owner.uri)) {
                              continue;
                            }
                            final entry = offlineEntry(e, owner.name);
                            if (entry != null) entries.add(entry);
                          }
                          final data = encodeOffline(entries, lastSync!);
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => OfflineScreen(exportData: data)));
                        } catch (_) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Unable to prepare bounded offline schedule.')));
                          }
                        }
                      }),
          ]),
        settingsSection('Account and privacy', [
          const ListTile(
              leading: Icon(Icons.lock_outline),
              title: Text('Session-only data'),
              subtitle: Text('Credentials and preferences are not saved.')),
          ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              onTap: busy ? null : logout),
        ])
      ]));
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(
              client == null
                  ? 'GoreeCloud Calendar'
                  : settingsOpen
                      ? 'Settings'
                      : activityOpen
                          ? 'Activity'
                          : destinationIndex == 1
                              ? 'Agenda'
                              : destinationIndex == 2
                                  ? 'Upcoming'
                                  : 'Calendar',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          actions: client == null
              ? []
              : [
                  if (!settingsOpen && destinationIndex == 0)
                    IconButton(
                        tooltip: 'Today',
                        onPressed: () => setState(
                            () => day = DateUtils.dateOnly(DateTime.now())),
                        icon: const Icon(Icons.today)),
                  IconButton(
                      tooltip: 'Refresh',
                      onPressed: busy ? null : refreshCalendars,
                      icon: const Icon(Icons.refresh)),
                  if (!settingsOpen && !activityOpen)
                    IconButton(
                        tooltip: searchOpen ? 'Close search' : 'Search events',
                        onPressed: () => setState(() {
                              searchOpen = !searchOpen;
                              if (!searchOpen) {
                                query = '';
                                search.clear();
                              }
                            }),
                        icon: Icon(searchOpen ? Icons.close : Icons.search))
                ]),
      bottomNavigationBar: client == null
          ? null
          : GoreeCloudFloatingNavigation(
              selectedIndex: destinationIndex,
              onDestinationSelected: navigate,
              destinations: const [
                  NavigationDestination(
                      icon: Icon(Icons.calendar_month_outlined),
                      label: 'Calendar'),
                  NavigationDestination(
                      icon: Icon(Icons.view_list_outlined), label: 'Agenda'),
                  NavigationDestination(
                      icon: Icon(Icons.upcoming_outlined), label: 'Upcoming'),
                  NavigationDestination(
                      icon: Icon(Icons.history_outlined), label: 'Activity'),
                  NavigationDestination(
                      icon: Icon(Icons.settings_outlined), label: 'Settings'),
                ]),
      floatingActionButton:
          client != null && selected != null && !settingsOpen && !activityOpen
              ? FloatingActionButton(
                  tooltip: 'New event',
                  onPressed: busy ? null : () => edit(),
                  child: const Icon(Icons.add))
              : null,
      body: client == null
          ? loginView()
          : SafeArea(
              child: Column(children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))),
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: ForegroundReminders(
                      events: events,
                      onEvent: showEvent,
                      enabled: remindersEnabled,
                      leadMinutes: reminderLead)),
              if (settingsOpen)
                Expanded(child: settingsView())
              else if (activityOpen)
                Expanded(child: activityView())
              else if (collections.isEmpty)
                Expanded(
                    child: busy
                        ? const Center(child: CircularProgressIndicator())
                        : emptyWorkspace())
              else ...[
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
                      if (destinationIndex == 0)
                        PopupMenuButton<CalendarView>(
                            tooltip: 'Change calendar view',
                            initialValue: view,
                            onSelected: (v) => setState(() {
                                  view = v;
                                  if (![
                                    CalendarView.agenda,
                                    CalendarView.schedule
                                  ].contains(v)) {
                                    lastCalendarView = v;
                                  }
                                }),
                            itemBuilder: (_) => CalendarView.values
                                .where((v) =>
                                    v != CalendarView.agenda &&
                                    v != CalendarView.schedule)
                                .map((v) => PopupMenuItem(
                                    value: v,
                                    child: Text(v == CalendarView.threeDays
                                        ? '3 days'
                                        : v.name[0].toUpperCase() +
                                            v.name.substring(1))))
                                .toList(),
                            child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Row(children: [
                                  Text(
                                      view == CalendarView.threeDays
                                          ? '3 days'
                                          : view.name[0].toUpperCase() +
                                              view.name.substring(1),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium),
                                  const Icon(Icons.expand_more, size: 20)
                                ]))),
                      const Spacer(),
                      if (selected != null)
                        Flexible(
                            child: PopupMenuButton<CalendarCollection>(
                                tooltip: 'Choose new event calendar',
                                initialValue: selected,
                                onSelected: (c) => setState(() => selected = c),
                                itemBuilder: (_) => collections
                                    .map((c) => PopupMenuItem(
                                        value: c, child: Text(c.name)))
                                    .toList(),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_circle_outline,
                                          size: 18,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary),
                                      const SizedBox(width: 4),
                                      Flexible(
                                          child: Text(selected!.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis)),
                                      const Icon(Icons.expand_more, size: 18)
                                    ])))
                    ])),
                if (searchOpen)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                          autofocus: true,
                          controller: search,
                          onChanged: (v) => setState(() => query = v),
                          decoration: const InputDecoration(
                              labelText: 'Search events',
                              prefixIcon: Icon(Icons.search),
                              isDense: true))),
                if (collections.isNotEmpty)
                  SizedBox(
                      height: 54,
                      child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final c in collections)
                              Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: FilterChip(
                                      label: Text(c.name),
                                      selected: visible.contains(c.uri),
                                      avatar: CircleAvatar(
                                          backgroundColor: calendarColor(
                                                  context,
                                                  collectionTone(collections, c,
                                                      colorOverrides))
                                              .withValues(alpha: 0.18),
                                          child: Text(
                                              c.name.trim().isEmpty
                                                  ? '?'
                                                  : c.name
                                                      .trim()
                                                      .characters
                                                      .first
                                                      .toUpperCase(),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall)),
                                      onSelected: busy
                                          ? null
                                          : (checked) {
                                              setState(() {
                                                if (checked) {
                                                  visible.add(c.uri);
                                                } else {
                                                  visible.remove(c.uri);
                                                }
                                                events = [];
                                                lastSync = null;
                                              });
                                              run(reload);
                                            }))
                          ])),
                Expanded(
                    child: LayoutBuilder(
                        builder: (context, c) => SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(0, 0, 0, 80),
                            child: showPicker && c.maxWidth >= 800
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                        Expanded(flex: 5, child: datePicker()),
                                        const SizedBox(width: 16),
                                        Expanded(flex: 4, child: eventList())
                                      ])
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                        if (showPicker) datePicker(),
                                        if (view != CalendarView.year ||
                                            !showPicker)
                                          eventList()
                                      ]))))
              ]
            ])));
}

class EventDraft {
  final String title, description, location;
  final DateTime start, end;
  final bool allDay;
  final String? repeat;
  final int interval, count;
  final int? alarm;
  EventDraft(this.title, this.description, this.location, this.start, this.end,
      this.allDay,
      {this.repeat, this.interval = 1, this.count = 2, this.alarm});
}

class EventEditor extends StatefulWidget {
  final String? calendarName;
  final DateTime day;
  final CalendarEvent? event;
  final bool duplicate;
  const EventEditor(
      {super.key,
      required this.day,
      this.event,
      this.calendarName,
      this.duplicate = false});
  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  late DateTime start, end;
  late bool allDay;
  late TextEditingController title, description, location;
  String? error, repeat;
  int interval = 1;
  int? alarm;
  final countController = TextEditingController(text: '5');
  bool get newEvent => widget.event == null || widget.duplicate;
  @override
  void initState() {
    super.initState();
    final e = widget.event;
    start = e?.start ??
        DateTime(widget.day.year, widget.day.month, widget.day.day, 9);
    end = e?.end ?? start.add(const Duration(hours: 1));
    allDay = e?.allDay ?? false;
    title = TextEditingController(text: e?.title);
    description = TextEditingController(text: e?.description);
    location = TextEditingController(text: e?.location);
  }

  @override
  void dispose() {
    countController.dispose();
    title.dispose();
    description.dispose();
    location.dispose();
    super.dispose();
  }

  Future<void> pick(bool isStart) async {
    final old = isStart ? start : end;
    final d = await showDatePicker(
        context: context,
        initialDate: old,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200));
    if (d == null || !mounted) return;
    final t = allDay
        ? const TimeOfDay(hour: 0, minute: 0)
        : await showTimePicker(
            context: context, initialTime: TimeOfDay.fromDateTime(old));
    if (t == null || !mounted) return;
    final n = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    setState(() {
      if (isStart) {
        start = n;
        if (!end.isAfter(start)) {
          end = start.add(Duration(hours: allDay ? 24 : 1));
        }
      } else {
        end = n;
      }
    });
  }

  String format(DateTime dt) =>
      MaterialLocalizations.of(context).formatShortDate(dt) +
      (allDay
          ? ''
          : ' · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(dt))}');
  void saveDraft() {
    if (title.text.trim().isEmpty || !end.isAfter(start)) {
      setState(() => error = 'Enter a title and a valid end date.');
      return;
    }
    final n = int.tryParse(countController.text) ?? 0;
    try {
      CalendarEvent.validateNewOptions(repeat, interval, n, alarm, allDay,
          start, end, widget.duplicate ? null : widget.event);
    } on DavFailure catch (e) {
      setState(() => error = e.toString());
      return;
    }
    Navigator.pop(
        context,
        EventDraft(title.text.trim(), description.text, location.text, start,
            end, allDay,
            repeat: repeat, interval: interval, count: n, alarm: alarm));
  }

  void decorate(String emoji) {
    final current = title.text.trimLeft();
    if (current.startsWith('$emoji ')) return;
    title.text = '$emoji $current';
    title.selection = TextSelection.collapsed(offset: title.text.length);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(widget.duplicate
              ? 'Duplicate event'
              : widget.event == null
                  ? 'New event'
                  : 'Edit event'),
          actions: [
            TextButton(onPressed: saveDraft, child: const Text('Save'))
          ]),
      body: SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(widget.calendarName ?? 'Calendar',
                                style: Theme.of(context).textTheme.titleMedium),
                            if (widget.duplicate)
                              const Text(
                                  'The original event remains unchanged.'),
                            const SizedBox(height: 16),
                            TextField(
                                controller: title,
                                decoration:
                                    const InputDecoration(labelText: 'Title')),
                            const SizedBox(height: 12),
                            Text('Decorate event',
                                style: Theme.of(context).textTheme.labelLarge),
                            Wrap(spacing: 4, children: [
                              for (final emoji in [
                                '🎂',
                                '🎉',
                                '🏆',
                                '❤️',
                                '🏡',
                                '✈️',
                                '📚',
                                '🍕',
                                '🎵',
                                '⭐'
                              ])
                                IconButton(
                                    tooltip: 'Add $emoji to title',
                                    onPressed: () => decorate(emoji),
                                    icon: Text(emoji,
                                        style: const TextStyle(fontSize: 23)))
                            ]),
                            const Text(
                                'Decorations are saved as part of the event title, so other calendar apps can display them.'),
                            const SizedBox(height: 12),
                            Card(
                                child: Column(children: [
                              SwitchListTile(
                                  title: const Text('All day'),
                                  value: allDay,
                                  onChanged: (v) => setState(() {
                                        allDay = v;
                                        if (v) {
                                          alarm = null;
                                          start = DateUtils.dateOnly(start);
                                          end = DateTime(start.year,
                                              start.month, start.day + 1);
                                        }
                                      })),
                              ListTile(
                                  leading: const Icon(Icons.schedule),
                                  title: const Text('Starts'),
                                  subtitle: Text(format(start)),
                                  onTap: () => pick(true),
                                  trailing: const Icon(Icons.chevron_right)),
                              ListTile(
                                  leading: const Icon(Icons.event_available),
                                  title: Text(allDay
                                      ? 'Ends (exclusive date)'
                                      : 'Ends'),
                                  subtitle: Text(format(end)),
                                  onTap: () => pick(false),
                                  trailing: const Icon(Icons.chevron_right)),
                            ])),
                            const SizedBox(height: 12),
                            if (newEvent)
                              Card(
                                  child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Text('Repeat and reminder',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            DropdownButtonFormField<String>(
                                                isExpanded: true,
                                                decoration:
                                                    const InputDecoration(
                                                        labelText: 'Repeat'),
                                                value: repeat ?? 'NONE',
                                                items: const [
                                                  DropdownMenuItem(
                                                      value: 'NONE',
                                                      child: Text(
                                                          'Does not repeat')),
                                                  DropdownMenuItem(
                                                      value: 'DAILY',
                                                      child: Text('Daily')),
                                                  DropdownMenuItem(
                                                      value: 'WEEKLY',
                                                      child: Text('Weekly'))
                                                ],
                                                onChanged: (v) => setState(() =>
                                                    repeat = v == 'NONE'
                                                        ? null
                                                        : v)),
                                            if (repeat != null) ...[
                                              DropdownButtonFormField<int>(
                                                  isExpanded: true,
                                                  decoration:
                                                      const InputDecoration(
                                                          labelText:
                                                              'Repeat interval'),
                                                  value: interval,
                                                  items: [
                                                    for (var i = 1;
                                                        i <= 12;
                                                        i++)
                                                      DropdownMenuItem(
                                                          value: i,
                                                          child: Text('$i'))
                                                  ],
                                                  onChanged: (v) {
                                                    if (v != null) {
                                                      setState(
                                                          () => interval = v);
                                                    }
                                                  }),
                                              TextField(
                                                  controller: countController,
                                                  keyboardType:
                                                      TextInputType.number,
                                                  decoration: const InputDecoration(
                                                      labelText:
                                                          'Occurrences (2–365)',
                                                      helperText:
                                                          'Includes first event')),
                                              Text(allDay
                                                  ? 'Repeats on calendar dates.'
                                                  : 'Repeats at fixed UTC time; local time may change during daylight saving.'),
                                            ],
                                            if (!allDay)
                                              DropdownButtonFormField<int>(
                                                  isExpanded: true,
                                                  decoration:
                                                      const InputDecoration(
                                                          labelText:
                                                              'Event reminder'),
                                                  value: alarm ?? 0,
                                                  items: [
                                                    const DropdownMenuItem(
                                                        value: 0,
                                                        child: Text('None')),
                                                    for (final n in [
                                                      5,
                                                      10,
                                                      15,
                                                      30,
                                                      60
                                                    ])
                                                      DropdownMenuItem(
                                                          value: n,
                                                          child: Text(
                                                              '$n minutes before'))
                                                  ],
                                                  onChanged: (v) => setState(
                                                      () => alarm =
                                                          v == 0 ? null : v)),
                                            const Text(
                                                'Events with repeat or reminder metadata remain read-only after saving in this preview. Reminders are stored for compatible calendar clients; OS notifications are not scheduled.'),
                                          ]))),
                            TextField(
                                controller: location,
                                decoration: const InputDecoration(
                                    labelText: 'Location',
                                    prefixIcon: Icon(Icons.place_outlined))),
                            const SizedBox(height: 12),
                            TextField(
                                controller: description,
                                maxLines: 4,
                                decoration: const InputDecoration(
                                    labelText: 'Notes',
                                    alignLabelWithHint: true)),
                            if (error != null)
                              Text(error!,
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.error)),
                            const SizedBox(height: 16),
                            FilledButton(
                                onPressed: saveDraft,
                                child: const Text('Save event')),
                          ]))))));
}

class CalendarNameDialog extends StatefulWidget {
  final String initial;
  final bool rename;
  const CalendarNameDialog(
      {super.key, required this.initial, required this.rename});
  @override
  State<CalendarNameDialog> createState() => _CalendarNameDialogState();
}

class _CalendarNameDialogState extends State<CalendarNameDialog> {
  late final controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(widget.rename ? 'Rename calendar' : 'Create calendar'),
          content: TextField(
              controller: controller,
              autofocus: true,
              maxLength: 120,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Calendar name')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: controller.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, controller.text.trim()),
                child: Text(widget.rename ? 'Rename' : 'Create'))
          ]);
}
