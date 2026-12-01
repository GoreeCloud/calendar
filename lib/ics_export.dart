import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_linux/file_selector_linux.dart';
import 'caldav.dart';

Uint8List exportBytes(CalendarEvent event) {
  final bytes = Uint8List.fromList(utf8.encode(event.raw));
  final lines = event.lines.where((l) => l.isNotEmpty).toList();
  if (bytes.length > 1024 * 1024 ||
      lines.isEmpty ||
      lines.first != 'BEGIN:VCALENDAR' ||
      lines.last != 'END:VCALENDAR' ||
      !lines.contains('BEGIN:VEVENT')) {
    throw DavFailure('This calendar resource cannot be exported safely.');
  }
  return bytes;
}

Future<bool> saveCalendarResource(CalendarEvent event) async {
  final bytes = exportBytes(event);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return await const MethodChannel('com.goreecloud.calendar/export')
            .invokeMethod<bool>('saveIcs', bytes) ??
        false;
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux) {
    final location = await FileSelectorLinux().getSaveLocation(
        options: const SaveDialogOptions(suggestedName: 'calendar-event.ics'),
        acceptedTypeGroups: [
          const XTypeGroup(label: 'iCalendar', extensions: ['ics'])
        ]);
    if (location == null) return false;
    await XFile.fromData(bytes,
            mimeType: 'text/calendar', name: 'calendar-event.ics')
        .saveTo(location.path);
    return true;
  }
  throw DavFailure('Use the React web application for browser exports.');
}
