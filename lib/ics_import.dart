import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_linux/file_selector_linux.dart';
import 'caldav.dart';

const maxImportBytes = 256 * 1024;
CalendarEvent parseImport(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > maxImportBytes) {
    throw DavFailure('Choose an ICS file of at most 256 KiB.');
  }
  final String raw;
  try {
    raw = utf8.decode(bytes);
  } catch (_) {
    throw DavFailure('Invalid UTF-8 calendar file.');
  }
  final normalized = raw.replaceAll('\r\n', '\n');
  if (normalized.contains('\r') || normalized.contains('\u0000')) {
    throw DavFailure('Invalid calendar file.');
  }
  final event = CalendarEvent(
      Uri.parse('https://fixture.invalid/import.ics'), '"import"', raw);
  final lines = event.lines.where((l) => l.isNotEmpty).toList();
  final uid = event.field('UID') ?? '';
  if (lines.isEmpty ||
      lines.first != 'BEGIN:VCALENDAR' ||
      lines.last != 'END:VCALENDAR' ||
      lines.where((l) => l == 'BEGIN:VCALENDAR').length != 1 ||
      lines.where((l) => l == 'END:VCALENDAR').length != 1 ||
      lines.where((l) => l == 'END:VEVENT').length != 1 ||
      lines.where((l) => l == 'VERSION:2.0').length != 1 ||
      !event.editable ||
      uid.isEmpty ||
      uid.length > 255 ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(uid) ||
      event.title.trim().isEmpty) {
    throw DavFailure(
        'Import supports one simple, valid iCalendar 2.0 event. Advanced resources remain unchanged.');
  }
  return event;
}

Future<Uint8List?> pickImport() async {
  if (defaultTargetPlatform == TargetPlatform.android && !kIsWeb) {
    return const MethodChannel('com.goreecloud.calendar/export')
        .invokeMethod<Uint8List>('openIcs');
  }
  if (defaultTargetPlatform == TargetPlatform.linux && !kIsWeb) {
    final file = await FileSelectorLinux().openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'iCalendar', extensions: ['ics'])
    ]);
    if (file == null) return null;
    if (await file.length() > maxImportBytes) {
      throw DavFailure('Choose an ICS file of at most 256 KiB.');
    }
    final bytes = <int>[];
    await for (final chunk in file.openRead(0, maxImportBytes + 1)) {
      bytes.addAll(chunk);
      if (bytes.length > maxImportBytes) {
        throw DavFailure('Calendar file is too large.');
      }
    }
    return Uint8List.fromList(bytes);
  }
  throw DavFailure('Use the web client for browser import.');
}
