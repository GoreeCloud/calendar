import 'dart:convert';
import 'dart:typed_data';
import 'caldav.dart';
import 'encrypted_snapshot.dart';

const maxOfflineEvents = 5000;
const maxOfflineFileBytes = maxSnapshotBytes + 53;

class OfflineEntry {
  final String title, calendar;
  final String start, end;
  final bool allDay;
  const OfflineEntry(
      this.title, this.calendar, this.start, this.end, this.allDay);
  Map<String, Object> toJson() => {
        'title': title,
        'calendar': calendar,
        'start': start,
        'end': end,
        'allDay': allDay
      };
}

class OfflineSchedule {
  final DateTime captured;
  final List<OfflineEntry> entries;
  const OfflineSchedule(this.captured, this.entries);
}

String _date(DateTime d, bool allDay) =>
    allDay ? CalendarEvent.stamp(d, allDay: true) : CalendarEvent.stamp(d);
Uint8List encodeOffline(List<OfflineEntry> entries, DateTime captured) {
  final data = Uint8List.fromList(utf8.encode(jsonEncode({
    'version': 1,
    'captured': captured.toUtc().toIso8601String(),
    'entries': entries.map((e) => e.toJson()).toList()
  })));
  if (data.length > maxSnapshotBytes) {
    throw const SnapshotFailure('Offline schedule is too large.');
  }
  decodeOffline(data);
  return data;
}

OfflineSchedule decodeOffline(Uint8List bytes) {
  try {
    if (bytes.isEmpty || bytes.length > maxSnapshotBytes) {
      throw const FormatException();
    }
    final root = jsonDecode(utf8.decode(bytes));
    if (root is! Map<String, dynamic> ||
        root.keys
            .toSet()
            .difference({'version', 'captured', 'entries'}).isNotEmpty ||
        root['version'] != 1 ||
        root['captured'] is! String ||
        root['entries'] is! List) {
      throw const FormatException();
    }
    final captured = DateTime.parse(root['captured'] as String);
    if (!captured.isUtc) throw const FormatException();
    final list = root['entries'] as List;
    if (list.length > maxOfflineEvents) throw const FormatException();
    final entries = <OfflineEntry>[];
    for (final e in list) {
      if (e is! Map<String, dynamic> ||
          e.length != 5 ||
          e['title'] is! String ||
          e['calendar'] is! String ||
          e['start'] is! String ||
          e['end'] is! String ||
          e['allDay'] is! bool) {
        throw const FormatException();
      }
      final title = e['title'] as String,
          calendar = e['calendar'] as String,
          start = e['start'] as String,
          end = e['end'] as String,
          allDay = e['allDay'] as bool;
      final a = CalendarEvent.date(start), b = CalendarEvent.date(end);
      if (title.length > 2048 ||
          calendar.length > 512 ||
          a == null ||
          b == null ||
          !b.isAfter(a) ||
          allDay != (start.length == 8) ||
          allDay != (end.length == 8)) {
        throw const FormatException();
      }
      entries.add(OfflineEntry(title, calendar, start, end, allDay));
    }
    entries.sort((a, b) =>
        CalendarEvent.date(a.start)!.compareTo(CalendarEvent.date(b.start)!));
    return OfflineSchedule(captured, List.unmodifiable(entries));
  } catch (_) {
    throw const SnapshotFailure('Invalid offline schedule format.');
  }
}

OfflineEntry? offlineEntry(CalendarEvent e, String calendar) {
  final start = e.start, end = e.end;
  if (start == null || end == null || !end.isAfter(start)) return null;
  return OfflineEntry(e.title, calendar, _date(start, e.allDay),
      _date(end, e.allDay), e.allDay);
}
