# GoreeCloud Calendar

Development preview of a privacy-first self-hosted calendar. Flutter renders the native Android and Linux interfaces (not a WebView); React with Vite is the primary web application. The initial Flutter Web scaffold is retained only as a prototype, not deployed. Radicale remains the CalDAV authority.

## Supported in this preview
- Create VEVENT calendars and rename discovered calendars using Radicale metadata, with generated unique IDs and rediscovery confirmation. Calendar deletion is deliberately unavailable. Metadata rename is not an atomic compare-and-swap; concurrent renames may race. Browser rename is restricted to verified event collections.
- Explicit single-resource ICS export preserves original data (including private fields and entire recurring series). Android uses the system document picker; Linux uses the native save dialog; web uses a local browser download. No upload or automatic sharing.
- Existing Radicale username/password via HTTPS Basic authentication, in-memory session only.
- Calendar discovery and selection, day/week/month/year navigation, agenda and upcoming schedule, private in-memory search by title, location and notes, manual refresh and opt-in five-minute foreground refresh. Auto-refresh defaults off for every sign-in, pauses while hidden or editing, and displays last successful synchronization. Month view shows event titles, clipped multi-day bars, collision-aware lanes and per-day overflow. Multiple calendars can be explicitly enabled per session; new event destination is independent of visibility and edits retain their verified owning collection. Reads are limited to three concurrent collections; failed refreshes are surfaced. Day and week include a vertical local wall-clock time grid with all-day events, overlap lanes, overnight clipping and current-time marker. Week scrolls horizontally; year remains an overview selector. Web time blocks use 15-minute visual resolution (exact times remain in event details); web limits dense overlaps to eight lanes and directs users to the agenda. DST repeated hours are simplified. Agenda retains all supported events. Simple UTC or all-day DAILY/WEEKLY rules with INTERVAL, COUNT or UNTIL and matching UTC/DATE EXDATE are expanded read-only in date views and for 90 days in Schedule. Search/Agenda show series originals. Complex rules, recurrence overrides and timezone rules remain unexpanded.
- Read events; create, edit and delete simple UTC or all-day events with conditional ETags.
- Unknown date types, recurrence, attendees, alarms and other advanced fields are not rewritten. Advanced events are read-only; only the documented simple recurrence subset is expanded.
- Canonical GoreeCloud UI Flutter adapter, pinned to the source revision in vendor/.

## Build
Use Flutter 3.27.4 / Dart 3.6.2.
```sh
flutter pub get
flutter analyze
flutter test
(cd web-client && npm ci --ignore-scripts && npm test && npm run build)
flutter build apk --debug
flutter build linux --release
cd gateway && python3 -m unittest
```

For web, build React into web-client/dist with the above command and use Docker Compose behind an HTTPS reverse proxy. Set CALDAV_UPSTREAM and PUBLIC_ORIGIN in an owner-controlled .env. The gateway forwards only bounded DAV operations to the configured HTTPS upstream, never follows redirects, does not store credentials, and binds to loopback by default. Review reverse proxy access logs and restrict them to avoid calendar identifiers. Gateway limits simultaneous connections to 24, rejects ambiguous headers and cross-origin browser requests, and serves a restrictive CSP. Compose applies CPU, memory and PID limits. These limits are not a substitute for upstream rate limiting or reverse-proxy timeout controls. Do not publish an unencrypted endpoint. No live deployment or production acceptance is claimed.

Native clients use the configured HTTPS Radicale endpoint directly. Web uses its own origin at /dav/. Sign out clears the session; no persistent credentials or offline data are stored. Never commit credentials, user calendars or debug dumps.

## Remaining acceptance
Combined feature acceptance, hosted CI, physical Android and Linux accessibility testing, signed distribution, recurrence/timezone fidelity, alarms, offline encrypted sync, verified MIPS integration and production deployment. No migration or server replacement.

[MIT license](LICENSE). Vendor adapter retains its upstream MIT notice.

- Dedicated Calendar, Agenda, Upcoming and Settings navigation; calendar management and sync controls live in Settings.
- Event details are read-first; edit, export and delete require explicit actions, with source calendar and inclusive last day for all-day events.
- Opt-in session-only in-app reminders for visible timed events starting within ten minutes. Foreground only, no OS notifications, no background delivery, no VALARM writes, no external transmission.

- Session-only per-calendar palette customization using canonical Lagoon, Green, Amber and Neutral roles, with automatic reset. Colors apply to calendar chips, month bars and time grid without server metadata writes.
- Explicit single-event ICS import (UTF-8, maximum 256 KiB, simple iCalendar 2.0 VEVENT only). Preview and select destination before conditional creation; duplicate UID is rejected, no overwrites, no advanced import or bulk import. Android system picker, Linux file chooser, browser file input.

- Compact calendar-first native workspace: adaptive month rows, contextual search, direct empty-state create/refresh, reminder controls in Settings, event details as the explicit action surface.

- Native view polish: separate empty-account workspace; actual miniature year calendars; short, tappable date headings; vertically scrollable time grid initially near now or 8 AM on other dates; swipe month navigation with arrow alternatives; dedicated Agenda and Upcoming titles; grouped Settings. Refresh rediscovers collections, not only their events.

- Discovery diagnostics show event and non-event calendar counts and last successful discovery time. Duplicate collection URLs are deduplicated; missing and unsafe paths reject the response. Non-event collections are not modified.
- Configurable session-only foreground reminder lead times: 5, 10, 15, 30 or 60 minutes. Changing the lead time does not re-alert dismissed occurrences. No OS or background notification delivery.
- Duplicate a simple editable event into its original calendar using a prefilled draft and explicit save. The copy receives a new UID and conditional create; original resources are unchanged. Advanced events are not duplicated.

### Family calendar experience (0.2.0 preview)

- Edge-to-edge native month board with stronger all-day bars, tappable date heading, and swipe navigation.
- Calendar filters show local initial avatars; no profile-photo fetch or separate avatar storage.
- Three-day vertical schedule on native and web, continuous all-day bars, daytime-first scrolling and live time marker.
- Full-screen native event details and editor; responsive browser details/editor. Emoji decorations are saved in standard SUMMARY titles.
- Read-only declared mailto attendees are shown for single-event resources; these are not permissions, invitations or verified members. Advanced resources remain read only.
- Session Activity shows confirmed operations without event titles or personal identifiers; bounded to 100 and cleared at sign-out. It is not server activity or a shared audit log.
- Shared invitations, conversations, photo attachments, independent stickers and avatars require separate authorization-aware integration; no new access grants, uploads or production changes.

### Encrypted offline schedule (0.2.1 preview)

Export a read-only schedule from Settings after a successful sync. Select a separate long passphrase, then choose a file destination. Open the file from the sign-in screen without authenticating to Radicale. The portable GCALSNAP v1 format is shared by native and browser clients, with AES-256-GCM and PBKDF2-HMAC-SHA256 (600,000 iterations). Only visible calendar names, titles and supported original event dates are included; recurrence is not expanded, and notes, locations, attendees, resource URLs, identifiers, ETags and credentials are excluded. No automatic cache, plaintext file, background synchronization, password recovery or offline writes. Browser application must already be loaded. Snapshot capture time is shown; old snapshots may be stale. Lock/close discards the in-memory view, not the chosen encrypted file. System picker runtime acceptance remains pending.

### Recurring event creation and per-event reminders (0.2.2 preview)

Create new daily or weekly series with 1–12 day/week intervals and 2–365 total occurrences, including the first event. Timed series repeat at fixed UTC time, so local time may shift at daylight saving transitions; all-day series repeat on civil calendar dates. Timed events may include a single standard DISPLAY alarm (5, 10, 15, 30 or 60 minutes before start), which overrides the foreground reminder lead time when enabled. No OS/background notification delivery. Resources with RRULE or VALARM remain read-only after saving; export preserves original metadata. Existing events cannot be rewritten through these options.
