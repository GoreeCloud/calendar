# Calendar preview branding

Status: provisional source-only artwork, pending founder approval.

The Date Window vector is a byte-identical copy of the original central [candidate](https://github.com/GoreeCloud/brand-assets/blob/2feb71a79014f80b0dec9aaafd376534242d9b30/products/calendar/candidates/date-window.svg) in [brand-assets PR #56](https://github.com/GoreeCloud/brand-assets/pull/56). This replaces framework template branding in preview source; it is not an official application icon and confers no external graphic or trademark license. Installation, deployment and release require approved product identity and separate platform qualification.

The five Android density resources, Flutter web favicon and four web application icons are generated from the pinned vector. The React client receives the identical SVG favicon. The opaque background and inset symbol preserve maskable safe-area margins. No framework attribution or license notice is removed.

Use the existing local Python GObject, librsvg and Cairo bindings: `python3 tools/preview_branding.py` regenerates provisional resources; `python3 tools/preview_branding.py --check` checks exact bytes and recorded hashes with the qualified renderer versions. Do not substitute different source artwork or a different renderer silently. Review the receipt at `assets/branding/preview-artwork.json`. No new dependency is required by the application runtime.

Tracked by [Calendar issue #32](https://github.com/GoreeCloud/calendar/issues/32). Linux desktop icon packaging, visual approval, rendered physical-device and deployed browser validation remain open. Do not install or distribute these preview artifacts as an approved release.
