import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_linux/file_selector_linux.dart';
import 'caldav.dart';
import 'encrypted_snapshot.dart';
import 'offline_schedule.dart';

const _channel = MethodChannel('com.goreecloud.calendar/export');
Future<Uint8List?> pickOffline() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return _channel.invokeMethod<Uint8List>('openSnapshot');
  }
  if (defaultTargetPlatform == TargetPlatform.linux) {
    final file = await FileSelectorLinux().openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'Encrypted schedule', extensions: ['gcalsnap'])
    ]);
    if (file == null) return null;
    if (await file.length() > maxOfflineFileBytes) {
      throw const SnapshotFailure('Encrypted file is too large.');
    }
    final data = <int>[];
    await for (final chunk in file.openRead(0, maxOfflineFileBytes + 1)) {
      data.addAll(chunk);
      if (data.length > maxOfflineFileBytes) {
        throw const SnapshotFailure('Encrypted file is too large.');
      }
    }
    return Uint8List.fromList(data);
  }
  throw const SnapshotFailure('Use the native Android or Linux client.');
}

Future<bool> saveOffline(Uint8List bytes) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return await _channel.invokeMethod<bool>('saveSnapshot', bytes) ?? false;
  }
  if (defaultTargetPlatform == TargetPlatform.linux) {
    final dest = await FileSelectorLinux().getSaveLocation(
        options: const SaveDialogOptions(
            suggestedName: 'calendar-schedule.gcalsnap'),
        acceptedTypeGroups: [
          const XTypeGroup(
              label: 'Encrypted schedule', extensions: ['gcalsnap'])
        ]);
    if (dest == null) return false;
    await XFile.fromData(bytes,
            name: 'calendar-schedule.gcalsnap',
            mimeType: 'application/octet-stream')
        .saveTo(dest.path);
    return true;
  }
  throw const SnapshotFailure('Use the native Android or Linux client.');
}

Future<Uint8List> _encrypt((Uint8List, String) args) =>
    encryptSnapshot(args.$1, args.$2);
Future<Uint8List> _decrypt((Uint8List, String) args) =>
    decryptSnapshot(args.$1, args.$2);

class OfflineScreen extends StatefulWidget {
  final Uint8List? exportData;
  const OfflineScreen({super.key, this.exportData});
  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen> {
  final password = TextEditingController(), confirm = TextEditingController();
  OfflineSchedule? opened;
  bool busy = false;
  DateTime? retryAfter;
  String? message;
  @override
  void dispose() {
    password.dispose();
    confirm.dispose();
    widget.exportData?.fillRange(0, widget.exportData!.length, 0);
    super.dispose();
  }

  Future<void> execute() async {
    if (busy) return;
    if (retryAfter?.isAfter(DateTime.now()) ?? false) {
      setState(() => message = 'Wait a few seconds before retrying.');
      return;
    }
    final pass = password.text;
    if (widget.exportData != null && pass != confirm.text) {
      setState(() => message = 'Passphrases do not match.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    password.clear();
    confirm.clear();
    Uint8List? clear;
    try {
      if (widget.exportData != null) {
        final envelope = await compute(_encrypt, (widget.exportData!, pass));
        if (!mounted) return;
        final saved = await saveOffline(envelope);
        if (mounted) {
          setState(() => message =
              saved ? 'Encrypted schedule saved.' : 'Save cancelled.');
        }
      } else {
        final envelope = await pickOffline();
        if (envelope == null || !mounted) return;
        clear = await compute(_decrypt, (envelope, pass));
        final decoded = decodeOffline(clear!);
        if (mounted) setState(() => opened = decoded);
      }
    } catch (e) {
      retryAfter = DateTime.now().add(const Duration(seconds: 3));
      if (mounted) {
        setState(() => message = e is SnapshotFailure
            ? e.message
            : 'Unable to open or save encrypted schedule.');
      }
    } finally {
      if (clear != null) clear.fillRange(0, clear.length, 0);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final export = widget.exportData != null,
        m = MaterialLocalizations.of(context),
        schedule = opened;
    String format(String raw, bool allDay) {
      final d = CalendarEvent.date(raw)!;
      return m.formatShortDate(d) +
          (allDay ? '' : ' · ${m.formatTimeOfDay(TimeOfDay.fromDateTime(d))}');
    }

    return Scaffold(
        appBar: AppBar(
            title:
                Text(export ? 'Encrypted schedule export' : 'Offline schedule'),
            actions: [
              if (schedule != null)
                TextButton(
                    onPressed: () => setState(() => opened = null),
                    child: const Text('Lock'))
            ]),
        body: SafeArea(
            child: schedule != null
                ? ListView(padding: const EdgeInsets.all(16), children: [
                    Text(
                        'Read-only snapshot · Captured ${m.formatShortDate(schedule.captured.toLocal())} ${m.formatTimeOfDay(TimeOfDay.fromDateTime(schedule.captured.toLocal()))}'),
                    const Text(
                        'This is not live data. No network requests or server changes.'),
                    for (final e in schedule.entries)
                      ListTile(
                          title: Text(e.title),
                          subtitle: Text(
                              '${e.calendar} · ${format(e.start, e.allDay)} – ${format(e.end, e.allDay)}${e.allDay ? " (exclusive end)" : ""}')),
                  ])
                : ListView(padding: const EdgeInsets.all(16), children: [
                    Text(export
                        ? 'Save visible events as a portable encrypted schedule. Includes titles, calendar names and dates; excludes notes, attendees, URLs and credentials. Only original events with supported dates are included; recurring series are not expanded.'
                        : 'Open a previously exported encrypted schedule without signing in.'),
                    const SizedBox(height: 12),
                    const Text(
                        'Use a separate long passphrase, not your Radicale password. There is no password recovery. Keep the file private.'),
                    TextField(
                        controller: password,
                        obscureText: true,
                        enableSuggestions: false,
                        autocorrect: false,
                        enabled: !busy,
                        decoration: const InputDecoration(
                            labelText: 'Snapshot passphrase')),
                    if (export)
                      TextField(
                          controller: confirm,
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          enabled: !busy,
                          decoration: const InputDecoration(
                              labelText: 'Confirm passphrase')),
                    const SizedBox(height: 16),
                    FilledButton(
                        onPressed: busy ? null : execute,
                        child: Text(busy
                            ? 'Working…'
                            : export
                                ? 'Encrypt and choose destination'
                                : 'Choose file and unlock')),
                    if (message != null) Text(message!),
                  ])));
  }
}
