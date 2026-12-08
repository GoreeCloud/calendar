import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

const dav = 'DAV:';
const cal = 'urn:ietf:params:xml:ns:caldav';
Iterable<XmlElement> elements(XmlNode n, String name, String ns) =>
    n.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == name && e.name.namespaceUri == ns);
XmlElement? first(XmlNode n, String name, String ns) =>
    elements(n, name, ns).firstOrNull;

class DavFailure implements Exception {
  final String message;
  DavFailure(this.message);
  @override
  String toString() => message;
}

class CalendarCollection {
  final Uri uri;
  final String name;
  CalendarCollection(this.uri, this.name);
}

class CalendarEvent {
  final Uri uri;
  final String? etag;
  final String raw;
  final DateTime? occurrenceStart, occurrenceEnd;
  CalendarEvent(this.uri, this.etag, this.raw,
      {this.occurrenceStart, this.occurrenceEnd});
  List<String> get lines =>
      raw.replaceAll(RegExp(r'\r?\n[ \t]'), '').split(RegExp(r'\r?\n'));
  List<String> get eventLines {
    final all = lines;
    final i = all.indexOf('BEGIN:VEVENT');
    if (i < 0) return [];
    final j = all.indexOf('END:VEVENT', i);
    return j < 0 ? [] : all.sublist(i + 1, j);
  }

  String? field(String name) {
    var depth = 0;
    for (final l in eventLines) {
      if (l.startsWith('BEGIN:')) {
        depth++;
        continue;
      }
      if (l.startsWith('END:')) {
        depth--;
        continue;
      }
      if (depth != 0) continue;
      final i = l.indexOf(':');
      if (i > 0 && l.substring(0, i).split(';').first.toUpperCase() == name) {
        return l.substring(i + 1);
      }
    }
    return null;
  }

  /// Only one simple DISPLAY alarm, relative to event start.
  int? get reminderMinutes {
    final body = eventLines;
    if (lines.where((l) => l == 'BEGIN:VEVENT').length != 1 ||
        body.where((l) => l == 'BEGIN:VALARM').length != 1 ||
        body.where((l) => l == 'END:VALARM').length != 1) {
      return null;
    }
    final a = body.indexOf('BEGIN:VALARM'), b = body.indexOf('END:VALARM');
    if (b <= a) return null;
    final fields = body.sublist(a + 1, b);
    if (fields.length != 3 ||
        fields.where((l) => l == 'ACTION:DISPLAY').length != 1 ||
        fields.where((l) => l.startsWith('DESCRIPTION:')).length != 1) {
      return null;
    }
    final triggers = fields
        .where((l) => RegExp(r'^TRIGGER:-PT(5|10|15|30|60)M$').hasMatch(l))
        .toList();
    return triggers.length == 1
        ? int.parse(triggers.single.substring(11, triggers.single.length - 1))
        : null;
  }

  /// Display declared mailto participants only. No invitation or ACL changes.
  List<String> get attendees {
    if (lines.where((l) => l == 'BEGIN:VEVENT').length != 1) return [];
    final result = <String>{};
    var depth = 0;
    for (final line in eventLines) {
      if (line.startsWith('BEGIN:')) {
        depth++;
        continue;
      }
      if (line.startsWith('END:')) {
        depth--;
        continue;
      }
      if (depth != 0 ||
          !RegExp(r'^ATTENDEE[:;]', caseSensitive: false).hasMatch(line)) {
        continue;
      }
      var quoted = false, separator = -1;
      for (var i = 0; i < line.length; i++) {
        if (line[i] == '"') quoted = !quoted;
        if (line[i] == ':' && !quoted) {
          separator = i;
          break;
        }
      }
      if (separator < 0) continue;
      final value = line.substring(separator + 1);
      if (!value.toLowerCase().startsWith('mailto:')) continue;
      final address = value.substring(7);
      if (address.length <= 254 &&
          RegExp(r'^[^\s<>?&#%:@]+@[^\s<>?&#%:@]+$').hasMatch(address)) {
        result.add(address);
        if (result.length >= 32) break;
      }
    }
    return result.toList(growable: false);
  }

  static String unescape(String s) => s.replaceAllMapped(
      RegExp(r'\\([nN,;\\])'),
      (m) => m[1]!.toLowerCase() == 'n' ? '\n' : m[1]!);
  static String escape(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\n', r'\n')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,');
  String get title => unescape(field('SUMMARY') ?? '(Untitled event)');
  String get description => unescape(field('DESCRIPTION') ?? '');
  String get location => unescape(field('LOCATION') ?? '');
  bool get allDay => RegExp(r'^\d{8}$').hasMatch(field('DTSTART') ?? '');
  static DateTime? date(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})Z)?$')
        .firstMatch(s);
    if (m == null) return null;
    int part(int i) => int.parse(m[i] ?? '0');
    if (part(1) < 1 ||
        part(2) < 1 ||
        part(2) > 12 ||
        part(3) < 1 ||
        part(4) > 23 ||
        part(5) > 59 ||
        part(6) > 59) {
      return null;
    }
    final check =
        DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
    if (check.year != part(1) ||
        check.month != part(2) ||
        check.day != part(3)) {
      return null;
    }
    return m[4] == null ? DateTime(part(1), part(2), part(3)) : check.toLocal();
  }

  DateTime? get start => occurrenceStart ?? date(field('DTSTART'));
  DateTime? get end => occurrenceEnd ?? date(field('DTEND'));
  bool get editable {
    if (occurrenceStart != null) return false;
    const allowed = {
      'UID',
      'DTSTAMP',
      'DTSTART',
      'DTEND',
      'SUMMARY',
      'DESCRIPTION',
      'LOCATION',
      'SEQUENCE'
    };
    final l = lines.where((x) => x.isNotEmpty).toList();
    final firstEvent = l.indexOf('BEGIN:VEVENT'),
        lastEvent = l.indexOf('END:VEVENT');
    if (firstEvent < 0 || lastEvent <= firstEvent) return false;
    final outside = [...l.take(firstEvent), ...l.skip(lastEvent + 1)];
    final fields = eventLines
        .map((line) => line.split(':').first.split(';').first)
        .toList();
    final endAllDay = RegExp(r'^\d{8}$').hasMatch(field('DTEND') ?? '');
    if (fields.toSet().length != fields.length ||
        allDay != endAllDay ||
        end == null ||
        start == null ||
        !end!.isAfter(start!)) {
      return false;
    }
    if (etag == null ||
        etag!.startsWith('W/') ||
        !etag!.startsWith('"') ||
        !etag!.endsWith('"')) {
      return false;
    }

    return etag != null &&
        start != null &&
        end != null &&
        field('UID') != null &&
        l.where((x) => x == 'BEGIN:VEVENT').length == 1 &&
        outside.every((x) =>
            x == 'BEGIN:VCALENDAR' ||
            x == 'END:VCALENDAR' ||
            x == 'BEGIN:VEVENT' ||
            x == 'END:VEVENT' ||
            x.startsWith('VERSION:') ||
            x.startsWith('PRODID:') ||
            x == 'CALSCALE:GREGORIAN') &&
        eventLines.every((x) {
          final i = x.indexOf(':');
          if (i < 1) return false;
          final key = x.substring(0, i);
          return allowed.contains(key) ||
              (allDay &&
                  (key == 'DTSTART;VALUE=DATE' || key == 'DTEND;VALUE=DATE'));
        });
  }

  static String stamp(DateTime dt, {bool allDay = false}) {
    final t = allDay ? dt : dt.toUtc();
    String p(int v) => v.toString().padLeft(2, '0');
    final d = t.year.toString().padLeft(4, '0') + p(t.month) + p(t.day);
    return allDay ? d : '${d}T${p(t.hour)}${p(t.minute)}${p(t.second)}Z';
  }

  static String fold(String line) {
    final result = StringBuffer();
    var bytes = 0;
    for (final rune in line.runes) {
      final ch = String.fromCharCode(rune);
      final n = utf8.encode(ch).length;
      if (bytes + n > 75) {
        result.write('\r\n ');
        bytes = 1;
      }
      result.write(ch);
      bytes += n;
    }
    return result.toString();
  }

  /// Restricted authoring: fixed UTC time or civil all-day dates.
  /// New series only; existing advanced resources are never rewritten.
  static void validateNewOptions(
      String? repeat,
      int interval,
      int count,
      int? alarm,
      bool allDay,
      DateTime start,
      DateTime end,
      CalendarEvent? existing) {
    if (existing != null && (repeat != null || alarm != null)) {
      throw DavFailure(
          'Repeat and reminder options are available for new events only.');
    }
    if (repeat != null &&
        (!['DAILY', 'WEEKLY'].contains(repeat) ||
            interval < 1 ||
            interval > 12 ||
            count < 2 ||
            count > 365 ||
            end.difference(start) > const Duration(days: 31))) {
      throw DavFailure(
          'Choose a daily or weekly repeat, interval 1–12 and 2–365 occurrences, lasting no more than 31 days.');
    }
    if (alarm != null && (allDay || ![5, 10, 15, 30, 60].contains(alarm))) {
      throw DavFailure('Choose a supported reminder for a timed event.');
    }
  }

  static String build(
      {required String uid,
      required String title,
      required DateTime start,
      required DateTime end,
      required bool allDay,
      String description = '',
      String location = '',
      CalendarEvent? existing,
      String? repeat,
      int interval = 1,
      int count = 2,
      int? alarm}) {
    validateNewOptions(
        repeat, interval, count, alarm, allDay, start, end, existing);
    if (title.trim().isEmpty || !end.isAfter(start)) {
      throw DavFailure('Enter a title and an end after the start.');
    }
    if (existing != null && !existing.editable) {
      throw DavFailure('This event requires an advanced editor.');
    }
    final type = allDay ? ';VALUE=DATE' : '';
    final sequence = (int.tryParse(existing?.field('SEQUENCE') ?? '0') ?? 0) +
        (existing == null ? 0 : 1);
    return '${[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//GoreeCloud//Calendar//EN',
      'CALSCALE:GREGORIAN',
      'BEGIN:VEVENT',
      'UID:${escape(uid)}',
      'DTSTAMP:${stamp(DateTime.now())}',
      'DTSTART$type:${stamp(start, allDay: allDay)}',
      'DTEND$type:${stamp(end, allDay: allDay)}',
      'SUMMARY:${escape(title)}',
      'DESCRIPTION:${escape(description)}',
      'LOCATION:${escape(location)}',
      'SEQUENCE:$sequence',
      if (repeat != null) 'RRULE:FREQ=$repeat;INTERVAL=$interval;COUNT=$count',
      if (alarm != null) ...[
        'BEGIN:VALARM',
        'ACTION:DISPLAY',
        'TRIGGER:-PT${alarm}M',
        'DESCRIPTION:Calendar reminder',
        'END:VALARM'
      ],
      'END:VEVENT',
      'END:VCALENDAR'
    ].map(fold).join('\r\n')}\r\n';
  }
}

class CalDavClient {
  final Uri base;
  final String username;
  final String _password;
  final bool gateway;
  final http.Client _client;
  Uri? _calendarHome;
  Set<Uri> _knownCalendars = {};
  int nonEventCalendars = 0;
  DateTime? lastDiscovery;

  CalDavClient(this.base, this.username, this._password,
      {this.gateway = false, http.Client? client})
      : _client = client ?? http.Client() {
    if (base.scheme != 'https' ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        !base.path.endsWith('/')) {
      throw DavFailure('Use an HTTPS server URL ending in /.');
    }
    if (username.isEmpty || username.contains(':') || _password.isEmpty) {
      throw DavFailure('Enter a valid username and password.');
    }
  }
  void close() => _client.close();
  Uri href(Uri from, String value) {
    final u = from.resolve(value);
    if (u.origin != base.origin ||
        u.userInfo.isNotEmpty ||
        u.hasQuery ||
        u.hasFragment) {
      throw DavFailure('Server returned a URL outside the configured origin.');
    }
    if (gateway && !u.path.startsWith(base.path)) {
      if (!value.startsWith('/') || value.startsWith('//')) {
        throw DavFailure('Unexpected calendar path.');
      }
      return base.resolve(value.substring(1));
    }
    return u;
  }

  Future<http.Response> request(String method, Uri uri,
      {String? body, Map<String, String> headers = const {}}) async {
    if (uri.origin != base.origin ||
        uri.userInfo.isNotEmpty ||
        (gateway && !uri.path.startsWith(base.path))) {
      throw DavFailure('Unsafe calendar URL.');
    }
    final req = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll({
        'Authorization':
            'Basic ${base64Encode(utf8.encode('$username:$_password'))}',
        ...headers
      });
    if (body != null) req.bodyBytes = utf8.encode(body);
    final stream = await _client.send(req).timeout(const Duration(seconds: 25));
    final builder = BytesBuilder();
    await for (final chunk
        in stream.stream.timeout(const Duration(seconds: 25))) {
      builder.add(chunk);
      if (builder.length > 8 * 1024 * 1024) {
        throw DavFailure('Calendar response is too large.');
      }
    }
    final res = http.Response.bytes(builder.takeBytes(), stream.statusCode,
        headers: stream.headers);
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw DavFailure('Sign-in failed or access was denied.');
    }
    if (res.statusCode == 409 || res.statusCode == 412) {
      throw DavFailure(
          'Calendar changed on the server. Refresh before trying again.');
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw DavFailure('CalDAV request failed (${res.statusCode}).');
    }
    return res;
  }

  XmlDocument parse(http.Response r) {
    final body = utf8.decode(r.bodyBytes);
    if (body.contains(RegExp(r'<!DOCTYPE|<!ENTITY', caseSensitive: false))) {
      throw DavFailure('Unsafe XML response.');
    }
    return XmlDocument.parse(body);
  }

  Future<XmlDocument> prop(Uri u, String props, {String depth = '0'}) async =>
      parse(await request('PROPFIND', u,
          headers: {
            'Depth': depth,
            'Content-Type': 'application/xml; charset=utf-8'
          },
          body:
              '<d:propfind xmlns:d="DAV:" xmlns:c="$cal"><d:prop>$props</d:prop></d:propfind>'));
  Iterable<XmlElement> responses(XmlDocument doc) =>
      elements(doc, 'response', dav);
  Iterable<XmlElement> successfulProps(XmlElement response) =>
      elements(response, 'propstat', dav)
          .where((p) => RegExp(r'\s200(?:\s|$)')
              .hasMatch(first(p, 'status', dav)?.innerText ?? ''))
          .map((p) => first(p, 'prop', dav))
          .whereType<XmlElement>();
  String? value(XmlElement response, String name, String ns,
      {bool nestedHref = false}) {
    for (final p in successfulProps(response)) {
      final e = first(p, name, ns);
      if (e != null) {
        return nestedHref ? first(e, 'href', dav)?.innerText : e.innerText;
      }
    }
    return null;
  }

  Future<List<CalendarCollection>> discover() async {
    final initial = responses(await prop(
            base, '<d:current-user-principal/><c:calendar-home-set/>'))
        .firstOrNull;
    if (initial == null) {
      throw DavFailure('Calendar discovery returned no resources.');
    }
    final principal =
        value(initial, 'current-user-principal', dav, nestedHref: true);
    var home = value(initial, 'calendar-home-set', cal, nestedHref: true);
    var source = base;
    if (home == null && principal != null) {
      source = href(base, principal);
      final p =
          responses(await prop(source, '<c:calendar-home-set/>')).firstOrNull;
      if (p != null) {
        home = value(p, 'calendar-home-set', cal, nestedHref: true);
      }
    }
    if (home == null) {
      throw DavFailure('Server did not advertise a calendar home.');
    }
    final target = href(source, home);
    if (!target.path.endsWith("/")) {
      throw DavFailure("Unexpected calendar home path.");
    }
    final doc = await prop(target,
        '<d:resourcetype/><d:displayname/><c:supported-calendar-component-set/>',
        depth: '1');
    final result = <CalendarCollection>[];
    final seen = <Uri>{};
    var skipped = 0;
    for (final r in responses(doc)) {
      final p = successfulProps(r);
      if (!p.any((x) => first(x, 'calendar', cal) != null)) continue;
      final path = first(r, 'href', dav)?.innerText;
      if (path == null || path.isEmpty) {
        throw DavFailure('Calendar collection has no resource URL.');
      }
      final uri = href(target, path);
      if (!uri.path.endsWith('/') ||
          !uri.path.startsWith(target.path) ||
          uri.pathSegments.any((segment) => segment.contains('/'))) {
        throw DavFailure('Unexpected calendar collection path.');
      }
      if (!seen.add(uri)) continue;
      final components = p.expand((x) => elements(x, 'comp', cal)).toList();
      if (components.isNotEmpty &&
          !components
              .any((x) => x.getAttribute('name')?.toUpperCase() == 'VEVENT')) {
        skipped++;
        continue;
      }
      final name = value(r, 'displayname', dav)?.trim();
      result.add(CalendarCollection(
          uri, name == null || name.isEmpty ? 'Calendar' : name));
    }
    _calendarHome = target;
    _knownCalendars = result.map((c) => c.uri).toSet();
    nonEventCalendars = skipped;
    lastDiscovery = DateTime.now();
    return result;
  }

  String _calendarName(String value) {
    final name = value.trim();
    if (name.isEmpty ||
        name.runes.length > 120 ||
        name.runes.any((x) => x < 32)) {
      throw DavFailure('Enter a calendar name of 1–120 characters.');
    }
    return XmlText(name).toXmlString();
  }

  Future<Uri> createCalendar(String name) async {
    final home = _calendarHome;
    if (home == null) {
      throw DavFailure('Discover calendars before creating one.');
    }
    final id = List.generate(
            16,
            (_) =>
                Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final target = home.resolve('gc-$id/');
    final escaped = _calendarName(name);
    await request('MKCALENDAR', target,
        headers: {
          'Content-Type': 'application/xml; charset=utf-8',
          'If-None-Match': '*'
        },
        body:
            '<c:mkcalendar xmlns:c="$cal" xmlns:d="DAV:"><d:set><d:prop><d:displayname>$escaped</d:displayname><c:supported-calendar-component-set><c:comp name="VEVENT"/></c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>');
    return target;
  }

  Future<void> renameCalendar(
      CalendarCollection collection, String name) async {
    if (!_knownCalendars.contains(collection.uri)) {
      throw DavFailure('Select a discovered calendar.');
    }
    final escaped = _calendarName(name);
    final r = await request('PROPPATCH', collection.uri,
        headers: {'Content-Type': 'application/xml; charset=utf-8'},
        body:
            '<d:propertyupdate xmlns:d="DAV:"><d:set><d:prop><d:displayname>$escaped</d:displayname></d:prop></d:set></d:propertyupdate>');
    if (r.statusCode != 207 ||
        !responses(parse(r))
            .any((row) => value(row, 'displayname', dav) != null)) {
      throw DavFailure(
          'Calendar rename was not confirmed; refresh before retrying.');
    }
  }

  Future<List<CalendarEvent>> events(CalendarCollection c) async {
    final doc = parse(await request('REPORT', c.uri,
        headers: {
          'Depth': '1',
          'Content-Type': 'application/xml; charset=utf-8'
        },
        body:
            '<c:calendar-query xmlns:d="DAV:" xmlns:c="$cal"><d:prop><d:getetag/><c:calendar-data/></d:prop><c:filter><c:comp-filter name="VCALENDAR"><c:comp-filter name="VEVENT"/></c:comp-filter></c:filter></c:calendar-query>'));
    final out = <CalendarEvent>[];
    for (final r in responses(doc)) {
      final path = first(r, 'href', dav)?.innerText;
      final data = value(r, 'calendar-data', cal);
      if (path != null && data != null) {
        out.add(
            CalendarEvent(href(c.uri, path), value(r, 'getetag', dav), data));
      }
    }
    return out;
  }

  Future<void> importSimple(CalendarCollection c, CalendarEvent event) async {
    if (!_knownCalendars.contains(c.uri) || !event.editable) {
      throw DavFailure('Calendar import destination or event is invalid.');
    }
    final uid = CalendarEvent.unescape(event.field('UID')!);
    final existing = await events(c);
    if (existing
        .any((e) => CalendarEvent.unescape(e.field('UID') ?? '') == uid)) {
      throw DavFailure(
          'Calendar already contains this event UID. Nothing imported.');
    }
    final id = List.generate(
            16,
            (_) =>
                Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    await request('PUT', c.uri.resolve('$id.ics'), body: event.raw, headers: {
      'Content-Type': 'text/calendar; charset=utf-8',
      'If-None-Match': '*'
    });
  }

  Future<void> save(CalendarCollection c,
      {required String title,
      required DateTime start,
      required DateTime end,
      required bool allDay,
      String description = '',
      String location = '',
      CalendarEvent? existing,
      String? repeat,
      int interval = 1,
      int count = 2,
      int? alarm}) async {
    final uid = existing?.field('UID') ??
        List.generate(
            16,
            (_) => Random.secure()
                .nextInt(256)
                .toRadixString(16)
                .padLeft(2, '0')).join();
    final uri = existing?.uri ?? c.uri.resolve('$uid.ics');
    final data = CalendarEvent.build(
        uid: uid,
        title: title,
        start: start,
        end: end,
        allDay: allDay,
        description: description,
        location: location,
        existing: existing,
        repeat: repeat,
        interval: interval,
        count: count,
        alarm: alarm);
    await request('PUT', uri, body: data, headers: {
      'Content-Type': 'text/calendar; charset=utf-8',
      if (existing == null) 'If-None-Match': '*' else 'If-Match': existing.etag!
    });
  }

  Future<void> remove(CalendarEvent e) async {
    if (!e.editable) {
      throw DavFailure(
          'Advanced or unversioned events cannot be deleted in this preview.');
    }
    await request('DELETE', e.uri, headers: {'If-Match': e.etag!});
  }
}
