import 'caldav.dart';

/// Only an immediate resource child of a discovered calendar can be edited.
bool ownsResource(Uri calendar, Uri resource) {
  if (calendar.scheme != resource.scheme ||
      calendar.host != resource.host ||
      calendar.port != resource.port ||
      resource.hasQuery ||
      resource.hasFragment ||
      resource.userInfo.isNotEmpty) {
    return false;
  }
  final base =
      calendar.path.endsWith('/') ? calendar.path : '${calendar.path}/';
  if (!resource.path.startsWith(base)) return false;
  final tail = resource.path.substring(base.length);
  if (resource.pathSegments.isEmpty ||
      resource.pathSegments.last.contains('/')) {
    return false;
  }
  return tail.isNotEmpty &&
      !tail.contains('/') &&
      !tail.contains('%') &&
      !tail.contains(r'\') &&
      tail != '.' &&
      tail != '..' &&
      tail.endsWith('.ics');
}

CalendarCollection? ownerOf(
    List<CalendarCollection> calendars, CalendarEvent event) {
  final matches =
      calendars.where((c) => ownsResource(c.uri, event.uri)).toList();
  return matches.length == 1 ? matches.single : null;
}

/// At most three concurrent reads; never silently present a partial refresh.
Future<List<CalendarEvent>> loadVisible(
    List<CalendarCollection> calendars,
    Set<Uri> visible,
    Future<List<CalendarEvent>> Function(CalendarCollection) load) async {
  final selected = calendars.where((c) => visible.contains(c.uri)).toList();
  final out = <CalendarEvent>[];
  final seen = <Uri>{};
  for (var i = 0; i < selected.length; i += 3) {
    final group = selected.skip(i).take(3).toList();
    final lists = await Future.wait(group.map(load));
    for (var j = 0; j < group.length; j++) {
      for (final e in lists[j]) {
        if (!ownsResource(group[j].uri, e.uri)) {
          throw DavFailure(
              'Unsafe calendar resource returned outside its collection.');
        }
        if (!seen.add(e.uri)) {
          throw DavFailure('Calendar server returned a duplicate resource.');
        }
        out.add(e);
      }
    }
  }
  out.sort((a, b) =>
      (a.start ?? DateTime(9999)).compareTo(b.start ?? DateTime(9999)));
  return out;
}

const calendarToneNames = ['Lagoon', 'Green', 'Amber', 'Neutral'];
int collectionTone(List<CalendarCollection> calendars, CalendarCollection c,
    Map<Uri, int> overrides) {
  final tone = overrides[c.uri];
  if (tone != null && tone >= 0 && tone < calendarToneNames.length) return tone;
  final index = calendars.indexOf(c);
  return index < 0 ? 0 : index % calendarToneNames.length;
}

int calendarTone(List<CalendarCollection> calendars, CalendarEvent event,
    [Map<Uri, int> overrides = const {}]) {
  final c = ownerOf(calendars, event);
  return c == null ? 0 : collectionTone(calendars, c, overrides);
}
