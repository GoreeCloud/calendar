# Calendar web content-first remediation — December 10, 2026

Scope: React web client only; existing native redesign PR #31 and deployment isolation PR #35 are separate. Baseline main d051067836ecc08a975facb956022f93371a523b; source audit GoreeCloud/gc-ui#237. No visual acceptance, production deployment or live calendar access.

## Baseline and corrections

The exact web client was retrieved by Git blob hash (33 web-client files and the shared encryption fixture). Isolated Node 24.19.0 build used the existing integrity-pinned dependency lock, npm ci with scripts disabled; an initial offline attempt lacked source-map-js. No global install or lockfile change. Baseline 34/34 web tests and Vite build passed. Chromium captured 20 synthetic scenarios: 390/1440 CSS px, light/dark, month, agenda, details, empty and week. Representative visual review confirmed rounded desktop calendar/agenda panels, repeated agenda tiles, oversized reminder checkbox, excess empty-week space and compact week page overflow (898 CSS px at a 390 CSS px viewport).

CSS-only remediation removes generic enclosing panels and agenda tiles from the calendar workspace, introduces logical dividers, keeps event blocks and functional dialogs, bounds timeline scrolling, aligns reminder controls, compacts empty month weeks, flattens unselected date cells, and restores the canonical wide workspace measure. No event behavior or authorization logic is modified.

## Reproducible diagnostic

After reviewing the exact source and locked dependencies, build the web client in an isolated directory. Run the following from the web-client directory using an existing reviewed Playwright installation; EVIDENCE must be an absolute, nonexistent directory with an existing parent. Use one new directory per engine. No browser downloads are performed.

```sh
npm ci --ignore-scripts --no-audit --no-fund
npm test
npm run build
PLAYWRIGHT_MODULE=/absolute/path/to/playwright/index.mjs \
 EVIDENCE=/absolute/private/new-evidence-directory \
 ENGINE=chromium node scripts/content-first-render.mjs
```

Repeat for firefox and webkit; ENGINE_BIN optionally identifies a reviewed installed executable. The harness serves exact built assets through intercepted HTTPS requests to a fictional .invalid origin, uses synthetic login values and five fictional events, fulfills only known read-only CalDAV requests, aborts unmatched requests, blocks service workers, and checks page errors and layout metrics. No live Radicale or real credentials. Evidence is local, never automatically uploaded. The harness is supplemental and does not claim a full operating-system network sandbox.

## Verification checkpoint

Behavioral CSS revision da62fff7a4b11156bbe9938f3694f4c9bfd30c7a; harness revision 12fd426f84e16c9e2e1b34baf4faabe297fc727d. Candidate 34/34 existing web tests and production-style build passed. Final committed harness passed 20 scenarios each in Chromium, Firefox and WebKit (60 total); no page errors or unmatched network requests, no page-level horizontal overflow, zero enclosing panel radii, agenda row minimum heights 74/68/66 CSS px respectively. Intentional 1px separators remain. Actual representative baseline/candidate Chromium renders reviewed. Previous 390px week width reduced from 898px to 390px (no overflow). Screenshot evidence retained privately on authorized laptop, not included in public repo.

Selected comparison SHA-256: baseline compact month 5bd97944c46dcd8365c2dd40126dda4b2499bce282ec79dffdc206127f87d9b1; candidate compact month 94db48d06a4df0c6e752f01f1be4eccfc30256596127f78d0158ea4a9fc70cf2; baseline desktop month ec3f48ca6d853858d589fe3ccb607377ffa6b13cdd6ab37ef0575abfd510af25; candidate desktop month 746449777e7e2c7b11518df8cb6b7a2a3d9e9787ac6509cb57334c8e76b309fa. These hashes refer to the final styling run before the equivalent portable harness was committed.

## Remaining review

Short time-grid events can still measure 16px and compact month event bars 24px; accessible agenda rows are an alternative, not proof of WCAG or device conformance. Sticky navigation can overlay content at some scroll positions; scroll padding was added but full occlusion/focus review is pending. Complete approved-reference comparison, VQ-11/VFS human review, screen readers, physical devices, RTL, real zoom, failure/offline states, actual deployment integration and hosted exact-head checks remain open. No visual signoff or release permission is asserted.


## Navigation and event access checkpoint — December 10, 2026

Continued on existing draft PR #36. Removed the sticky bottom navigation from the rendered markup and moved section controls ahead of content in normal document flow, with a selected underline and native buttons. Added a direct Jump to event list control, a named focusable agenda heading, and overflow-day navigation that moves focus into the selected day's full event list. Event details are named by their title and closing the event details/editor flow restores focus to the initiating control when still connected and enabled, or the agenda heading when available. Month, time-grid, reminder and agenda event actions explicitly supply their opener. No event geometry, backend or authorization logic changed. The intentional tradeoff is that section navigation is not always visible during long scrolls.

Behavioral and test revision eb44db7650a12bbaa7f332869792193b4542c313 was independently retrieved by Git blob identity into the previously isolated build. Node 24.19.0: 34/34 existing web tests and Vite build passed. Expanded portable harness passed 30 scenarios per engine in Chromium, Firefox and WebKit (90 total), with 320/390/1440 CSS px, light/dark, month, agenda, details, empty and week. Each of 18 viewport/appearance/engine combinations checks static section navigation, active section, jump focus, overflow-day focus and four selected-day events, named event details, button-close and Escape focus restoration, Tab into the event list and hit-testing the focused agenda action, and direct access to all five week events. No page errors/unmatched requests or page-level overflow; zero outer panel radii; agenda minima 74/68/66 CSS px respectively. 90 screenshots captured; representative Chromium 320 and 1440 light month images inspected. SHA-256 compact c61fffbb1041472e3d4637ad926c6c0a709b7c6e1308bdffdbbd441c7a5088f1, desktop 54b1954215676e82d5595615285794b2d40b09140f9e67aa5beb119a09346e2f.

This resolves sticky section-navigation overlay by removing its sticky positioning, and improves the alternative to small geometry-bound event blocks. Does not establish complete accessibility conformance: short time-grid and compact month bars retain their existing heights, keyboard/screen-reader/device/zoom/RTL and busy/edit/delete focus cases need broader review. No approved-reference VFS or VQ-11 acceptance, deployment, release or merge. No new dependency installation in this checkpoint; existing isolated locked build reused.


## Short timed event legibility checkpoint — December 10, 2026

Prior exact Calendar draft #36 head abec7ec67e719e533a97fbfbe4babb479a803cb9 passed both hosted verify jobs. Continued on the same draft. The previous source-bound desktop dark week screenshot exposed a vertically clipped 15-minute event label: the two-line flex treatment and padding competed for the existing 16px time slot. The TimeGrid now renders a single title line for a one-slot event, reduced block padding for two-slot events, and non-shrinking explicit line boxes. Timed buttons expose complete event title and start/end time in accessible name and tooltip. Focus outline is inset so neighboring events do not cover the indicator. Existing time rounding, lane allocation, row/column dimensions and agenda actions remain unchanged. Longer titles may still truncate horizontally; the agenda and detail dialog retain full content. A 16px timed block is not a 44px standalone touch target; the existing 44px agenda alternative is preserved. Dense overlaps and real zoom/AT still require separate qualification.

Exact behavioral/test head 3778c22f64fee599e8d0906e6256f215b5cae892. Independently matched all 34 web-client tracked files and the existing external encrypted-snapshot test fixture against the Git tree and Git blob identities in a fresh isolated workspace. Offline lockfile installation with lifecycle scripts disabled; no new dependency/version. All 34 existing Node unit tests passed; Vite build passed (39 modules). Portable browser harness passed 30 scenarios per engine in Chromium, Firefox and WebKit (90 total, 320/390/1440 widths and light/dark). Added assertions for exact 16px and 32px slot heights, complete accessible labels, one or two contained line boxes, and desktop activation of the brief event and focus return on Escape, across the existing matrix. Existing no-page-error/unmatched-request, document overflow, agenda hit/focus and target checks retained. Actual 1440px dark and 390px light week screenshots inspected; 15-minute label now legible on desktop, compact agenda still available. Compact week initially shows the beginning of the week rather than the selected event date, requiring further scroll/navigation qualification. Horizontal truncation and full screenshot-by-screenshot independent visual review remain open.

No real credentials, live CalDAV, external requests forwarded, deployment, merge, release, native change or backend change. Historical source-bound execution receipts in GC UI remain tied to their original revision; this new candidate uses exact-source staging and the updated harness, not a replacement execution receipt. Independent VQ-11/VFS acceptance and latest hosted checks remain required.
