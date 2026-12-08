# Calendar — Visual Fidelity Standard adoption

Status: implementation candidate; **not adequately audited**. Baseline source:
2038663dc6e2b53a714bb6dab3cf2f9f94f995e6. Governing requirements:
OpenCloud GoreeCloud Directive §11 and the existing craftsmanship standard.
Shared gate: [GoreeCloud UI PR #196](https://github.com/GoreeCloud/gc-ui/pull/196).

## First corrective scope

- Native Flutter agenda rows, event details and settings: replace repetitive
  decorative cards with continuous reading order and restrained dividers.
- Preserve source calendar, read-only decisions, dates, actions and existing
  privacy warnings; no CalDAV, credential, package or network changes.
- Remaining native editor/reminder surfaces and React workspace panels require
  matched reference-to-render inspection. Functional time-grid blocks, modal
  boundaries and month cells must be assessed by purpose, not banned by class
  or widget name alone.
- Existing feature branches remain separate. This change is not a release.

## Required visual review inventory (not approval)

Prepare founder-approved references and predeclared VFS checklists for sign-in,
month/day/three-day/week/year views, populated and empty agenda, event details
and editor, settings, activity, offline schedule, synchronization and errors.
Cover compact and wide native views and actual web breakpoints, both appearances,
text scale and input modes. Use synthetic fixtures; never capture family data.
Record exact reference revision, conditions, approval, actual source SHA,
geometry/typography checks and deviations. The shared VFS gate requires at least
20 predeclared applicable layout and typography checks per matched comparison,
95% pass in each category, 100% token checks, no major deviations or generic
card-layout violations. Independent accessibility and real-device review are
required. An unavailable reference or runtime blocks qualification, not a pass.

## Local structural fixture

Run with the existing Flutter 3.27.4 toolchain and cached dependencies:

```sh
flutter test --no-pub test/vfs_workspace_test.dart
# optional, private fixture PNGs; choose a NEW directory
umask 077
capture="$(mktemp -d)"
GC_CALENDAR_VFS_CAPTURE_DIR="$capture" flutter test --no-pub test/vfs_workspace_test.dart
```

Four populated fixture scenarios exercise actual Flutter widget composition,
sign-in with an injected synthetic client, agenda selection and event details
at 360x800 and 1100x800 in light/dark. No network or live credentials. Optional
PNG capture is off by default; use an existing private absolute directory,
never overwrite an existing capture, and keep the files out of Git and public
CI. Flutter widget-test fonts and glyphs are placeholders (Ahem); these images
are layout diagnostics, not native device screenshots, goldens, visual
references or approval evidence. No physical device qualification is claimed.
