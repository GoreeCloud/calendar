#!/usr/bin/env python3
"""Generate or check provisional Calendar preview assets using local librsvg/Cairo.

No network, credentials, installation or deployment. Not an official-icon gate.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path

import cairo
import gi

gi.require_version("Rsvg", "2.0")
from gi.repository import Rsvg

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/branding/calendar-date-window.svg"
SOURCE_BLOB = "2a6f5c265dc7bdbe5bb9c8b13c892289358d0d86"
PIN = "2feb71a79014f80b0dec9aaafd376534242d9b30"
SIZES = {
    "android/app/src/main/res/mipmap-mdpi/ic_launcher.png": 48,
    "android/app/src/main/res/mipmap-hdpi/ic_launcher.png": 72,
    "android/app/src/main/res/mipmap-xhdpi/ic_launcher.png": 96,
    "android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png": 144,
    "android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png": 192,
    "web/favicon.png": 16,
    "web/icons/Icon-192.png": 192,
    "web/icons/Icon-512.png": 512,
    "web/icons/Icon-maskable-192.png": 192,
    "web/icons/Icon-maskable-512.png": 512,
}

def sha256(data):
    return hashlib.sha256(data).hexdigest()

def render(data, size):
    image = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    ctx = cairo.Context(image)
    handle = Rsvg.Handle.new_from_data(data)
    viewport = Rsvg.Rectangle()
    viewport.width = viewport.height = size
    if not handle.render_document(ctx, viewport):
        raise RuntimeError("SVG rendering failed")
    out = io.BytesIO()
    image.write_to_png(out)
    return out.getvalue()

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Check committed bytes without writing")
    args = parser.parse_args()
    data = SOURCE.read_bytes()
    actual_blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
    if actual_blob != SOURCE_BLOB:
        raise SystemExit("Unexpected provisional SVG identity")
    rendered = {size: render(data, size) for size in set(SIZES.values())}
    outputs = {path: rendered[size] for path, size in SIZES.items()}
    outputs["web-client/public/calendar-preview.svg"] = data
    receipt = {
        "status": "provisional_pending_founder_approval",
        "source_repository": "https://github.com/GoreeCloud/brand-assets",
        "source_revision": PIN,
        "source_path": "products/calendar/candidates/date-window.svg",
        "source_git_blob": SOURCE_BLOB,
        "source_sha256": sha256(data),
        "renderer": {"librsvg": f"{Rsvg.MAJOR_VERSION}.{Rsvg.MINOR_VERSION}.{Rsvg.MICRO_VERSION}", "cairo": cairo.cairo_version_string()},
        "outputs": [{"path": p, "sha256": sha256(d), "size_px": SIZES.get(p)} for p, d in sorted(outputs.items())],
    }
    outputs["assets/branding/preview-artwork.json"] = (json.dumps(receipt, indent=2) + "\n").encode()
    for path, expected in outputs.items():
        target = ROOT / path
        if args.check:
            if not target.is_file() or target.read_bytes() != expected:
                raise SystemExit("Mismatched preview artwork: " + path)
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(expected)
    print(f"PASS {len(outputs)} preview artwork resources and receipt; no official approval implied")

if __name__ == "__main__":
    main()
