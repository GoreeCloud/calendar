import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:goreecloud_ui_expressive/goreecloud_ui_expressive.dart';
import 'caldav.dart';
import 'calendar_views.dart';
import 'recurrence.dart';
import 'month_board.dart';
import 'calendar_overlay.dart';
import 'time_grid.dart';
import 'ics_export.dart';
import 'ics_import.dart';
import 'event_details.dart';
import 'foreground_reminders.dart';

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
  bool settingsOpen = false;
  bool searchOpen = false, remindersEnabled = false;
  int get destinationIndex => settingsOpen
      ? 3
      : view == CalendarView.agenda
          ? 1
          : view == CalendarView.schedule
              ? 2
              : 0;
  void navigate(int index) {
    setState(() {
      settingsOpen = index == 3;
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
      searchOpen = false;
      remindersEnabled = false;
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
    final choice = await showDialog<String>(
        context: context,
        builder: (_) => EventDetails(event: e, calendarName: owner.name));
    if (!mounted) return;
    if (choice == 'edit' && e.editable) await edit(e);
    if (choice == 'export') await exportEvent(e);
    if (choice == 'delete' && e.editable) await delete(e);
  }

  Future<void> edit([CalendarEvent? e]) async {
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
    final draft = await showDialog<EventDraft>(
        context: context,
        builder: (_) =>
            EventEditor(day: day, event: e, calendarName: destination.name));
    if (draft == null || !mounted) return;
    await run(() async {
      await client!.save(destination,
          title: draft.title,
          start: draft.start,
          end: draft.end,
          allDay: draft.allDay,
          location: draft.location,
          description: draft.description,
          existing: e);
      await reload();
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
                            const SizedBox(height: 12),
                            const Text(
                                'Credentials are kept in memory for this session only.',
                                textAlign: TextAlign.center)
                          ]))))));
  Widget calendarGrid() => MonthBoard(
      month: month,
      day: day,
      events: events,
      onDay: (d) => setState(() => day = d),
      onEvent: showEvent,
      tone: (e) => calendarTone(collections, e, colorOverrides),
      busy: busy);

  Widget datePicker() {
    if (view == CalendarView.month) return calendarGrid();
    final material = MaterialLocalizations.of(context);
    final first = weekStart(day);
    final heading = switch (view) {
      CalendarView.year => day.year.toString(),
      CalendarView.week =>
        '${material.formatShortDate(first)} – ${material.formatShortDate(addDays(first, 6))}',
      _ => material.formatFullDate(day),
    };
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Row(children: [
                IconButton(
                    tooltip: 'Previous ${view.name}',
                    onPressed: () =>
                        setState(() => day = stepDate(day, view, -1)),
                    icon: const Icon(Icons.chevron_left)),
                Expanded(
                    child: Text(heading,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge)),
                IconButton(
                    tooltip: 'Next ${view.name}',
                    onPressed: () =>
                        setState(() => day = stepDate(day, view, 1)),
                    icon: const Icon(Icons.chevron_right)),
              ]),
              if (view == CalendarView.day)
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: OutlinedButton.icon(
                        icon: const Icon(Icons.event),
                        label: const Text('Choose date'),
                        onPressed: () async {
                          final selected = await showDatePicker(
                              context: context,
                              initialDate: day,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(2200));
                          if (mounted && selected != null) {
                            setState(() => day = selected);
                          }
                        })),
              if (view == CalendarView.week || view == CalendarView.day)
                TimeGrid(
                    events: events,
                    day: day,
                    week: view == CalendarView.week,
                    tone: (e) => calendarTone(collections, e, colorOverrides),
                    busy: busy,
                    onEvent: showEvent),
              if (view == CalendarView.year)
                for (var row = 0; row < 4; row++)
                  Row(children: [
                    for (var col = 0; col < 3; col++)
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Builder(builder: (context) {
                                final d = DateTime(day.year, row * 3 + col + 1);
                                final count = expandRange(events, d,
                                        DateTime(d.year, d.month + 1))
                                    .where((e) => overlaps(
                                        e, d, DateTime(d.year, d.month + 1)))
                                    .length;
                                return OutlinedButton(
                                    onPressed: () => setState(() {
                                          day = d;
                                          view = CalendarView.month;
                                        }),
                                    child: Column(children: [
                                      Text(material.formatMonthYear(d),
                                          textAlign: TextAlign.center),
                                      Text('$count')
                                    ]));
                              })))
                  ])
            ])));
  }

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

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(
              client == null
                  ? 'GoreeCloud Calendar'
                  : settingsOpen
                      ? 'Settings'
                      : 'Calendar',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)),
          actions: client == null
              ? []
              : [
                  IconButton(
                      tooltip: 'Today',
                      onPressed: () => setState(
                          () => day = DateUtils.dateOnly(DateTime.now())),
                      icon: const Icon(Icons.today)),
                  IconButton(
                      tooltip: 'Refresh',
                      onPressed: busy ? null : () => run(reload),
                      icon: const Icon(Icons.refresh)),
                  if (!settingsOpen)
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
                      icon: Icon(Icons.settings_outlined), label: 'Settings'),
                ]),
      floatingActionButton: client != null && selected != null && !settingsOpen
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
                      enabled: remindersEnabled)),
              if (settingsOpen)
                Expanded(
                    child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('In-app reminders'),
                                  subtitle: const Text(
                                      '10 minutes before · while open'),
                                  value: remindersEnabled,
                                  onChanged: (v) =>
                                      setState(() => remindersEnabled = v)),
                              Text('Calendar settings',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall),
                              SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Auto-refresh'),
                                  subtitle: Text(lastSync == null
                                      ? 'Every 5 minutes · Not yet synchronized'
                                      : 'Every 5 minutes · Last sync: ${MaterialLocalizations.of(context).formatShortDate(lastSync!)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(lastSync!))}'),
                                  value: autoSync,
                                  onChanged: busy ? null : setAutoSync),
                              Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Wrap(
                                      spacing: 12,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (collections.isEmpty)
                                          const Text(
                                              'No event calendars found. Create a calendar to get started.'),
                                        if (collections.isNotEmpty)
                                          const Text("New event destination"),
                                        if (collections.isNotEmpty)
                                          DropdownButton<CalendarCollection>(
                                              isExpanded: true,
                                              hint: const Text(
                                                  "New event destination"),
                                              value: selected,
                                              items: collections
                                                  .map((c) => DropdownMenuItem(
                                                      value: c,
                                                      child: Text(c.name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis)))
                                                  .toList(),
                                              onChanged: busy
                                                  ? null
                                                  : (c) {
                                                      setState(() {
                                                        selected = c;
                                                      });
                                                    }),
                                        IconButton(
                                            tooltip: 'Refresh calendars',
                                            onPressed:
                                                busy ? null : refreshCalendars,
                                            icon: const Icon(Icons.sync)),
                                        IconButton(
                                            tooltip: 'Create calendar',
                                            onPressed: busy
                                                ? null
                                                : () => manageCalendar(),
                                            icon: const Icon(Icons
                                                .create_new_folder_outlined)),
                                        if (selected != null)
                                          OutlinedButton.icon(
                                              onPressed:
                                                  busy ? null : importEvent,
                                              icon:
                                                  const Icon(Icons.upload_file),
                                              label: const Text('Import ICS')),
                                        if (selected != null)
                                          IconButton(
                                              tooltip: 'Rename calendar',
                                              onPressed: busy
                                                  ? null
                                                  : () => manageCalendar(
                                                      rename: true),
                                              icon: const Icon(Icons
                                                  .drive_file_rename_outline)),
                                      ])),
                              Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('Calendar colors',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium),
                                        const Text(
                                            'Choose a palette color for each calendar. Changes stay in this session; Radicale is not modified.'),
                                        for (final c in collections)
                                          ListTile(
                                            contentPadding: EdgeInsets.zero,
                                            leading: Icon(Icons.circle,
                                                color: calendarColor(
                                                    context,
                                                    collectionTone(collections,
                                                        c, colorOverrides))),
                                            title: Text(c.name,
                                                maxLines: 2,
                                                overflow:
                                                    TextOverflow.ellipsis),
                                            subtitle: DropdownButton<int>(
                                                isExpanded: true,
                                                value:
                                                    colorOverrides[c.uri] ?? -1,
                                                items: [
                                                  const DropdownMenuItem(
                                                      value: -1,
                                                      child: Text('Automatic')),
                                                  for (var i = 0;
                                                      i <
                                                          calendarToneNames
                                                              .length;
                                                      i++)
                                                    DropdownMenuItem(
                                                        value: i,
                                                        child: Row(children: [
                                                          Icon(Icons.circle,
                                                              size: 16,
                                                              color:
                                                                  calendarColor(
                                                                      context,
                                                                      i)),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text(
                                                              calendarToneNames[
                                                                  i])
                                                        ]))
                                                ],
                                                onChanged: busy
                                                    ? null
                                                    : (v) {
                                                        if (v == null) return;
                                                        setState(() {
                                                          if (v < 0) {
                                                            colorOverrides
                                                                .remove(c.uri);
                                                          } else {
                                                            colorOverrides[
                                                                c.uri] = v;
                                                          }
                                                        });
                                                      }),
                                          )
                                      ])),
                              const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text(
                                      'Credentials, calendar visibility and synchronization preferences remain in this session only.')),
                              OutlinedButton.icon(
                                  onPressed: busy ? null : logout,
                                  icon: const Icon(Icons.logout),
                                  label: const Text('Sign out')),
                            ])))
              else ...[
                if (collections.isEmpty && !busy)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('No event calendars found',
                                style: Theme.of(context).textTheme.titleMedium),
                            const Text(
                                'Create a calendar or refresh your existing CalDAV calendars.'),
                            Wrap(spacing: 8, children: [
                              FilledButton.icon(
                                  onPressed: () => manageCalendar(),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Create calendar')),
                              TextButton(
                                  onPressed: refreshCalendars,
                                  child: const Text('Refresh calendars'))
                            ])
                          ])),
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(children: [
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
                              .map((v) => PopupMenuItem(
                                  value: v,
                                  child: Text(v.name[0].toUpperCase() +
                                      v.name.substring(1))))
                              .toList(),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Row(children: [
                                Text(
                                    view.name[0].toUpperCase() +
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
                                      avatar: Icon(Icons.circle,
                                          size: 14,
                                          color: calendarColor(
                                              context,
                                              collectionTone(collections, c,
                                                  colorOverrides))),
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
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                            child: showPicker && c.maxWidth >= 800
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                        Expanded(flex: 5, child: datePicker()),
                                        const SizedBox(width: 16),
                                        Expanded(flex: 4, child: eventList())
                                      ])
                                : Column(children: [
                                    if (showPicker) datePicker(),
                                    eventList()
                                  ]))))
              ]
            ])));
}

class EventDraft {
  final String title, description, location;
  final DateTime start, end;
  final bool allDay;
  EventDraft(this.title, this.description, this.location, this.start, this.end,
      this.allDay);
}

class EventEditor extends StatefulWidget {
  final String? calendarName;
  final DateTime day;
  final CalendarEvent? event;
  const EventEditor(
      {super.key, required this.day, this.event, this.calendarName});
  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  late DateTime start, end;
  late bool allDay;
  late TextEditingController title, description, location;
  String? error;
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
  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text(
              '${widget.event == null ? 'New event' : 'Edit event'} · ${widget.calendarName ?? 'Calendar'}'),
          content: SingleChildScrollView(
              child: SizedBox(
                  width: 440,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(
                        controller: title,
                        autofocus: true,
                        decoration: const InputDecoration(labelText: 'Title')),
                    const SizedBox(height: 12),
                    SwitchListTile(
                        title: const Text('All day'),
                        value: allDay,
                        onChanged: (v) => setState(() {
                              allDay = v;
                              if (v) {
                                start = DateUtils.dateOnly(start);
                                end = DateTime(
                                    start.year, start.month, start.day + 1);
                              }
                            })),
                    ListTile(
                        title: const Text('Starts'),
                        subtitle: Text(format(start)),
                        onTap: () => pick(true),
                        trailing: const Icon(Icons.edit_calendar)),
                    ListTile(
                        title: Text(allDay ? 'Ends (exclusive date)' : 'Ends'),
                        subtitle: Text(format(end)),
                        onTap: () => pick(false),
                        trailing: const Icon(Icons.edit_calendar)),
                    TextField(
                        controller: location,
                        decoration:
                            const InputDecoration(labelText: 'Location')),
                    const SizedBox(height: 12),
                    TextField(
                        controller: description,
                        maxLines: 3,
                        decoration: const InputDecoration(labelText: 'Notes')),
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () {
                  if (title.text.trim().isEmpty || !end.isAfter(start)) {
                    setState(
                        () => error = 'Enter a title and a valid end date.');
                    return;
                  }
                  Navigator.pop(
                      context,
                      EventDraft(title.text.trim(), description.text,
                          location.text, start, end, allDay));
                },
                child: const Text('Save'))
          ]);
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
