#!/usr/bin/env python3
# Nabız — © 2026 Mehmet Ata Kartal. Licensed under GPL-3.0-or-later; see LICENSE.
"""Checks that columns side by side line up: takes snapshots of Komuta's pages (and the reading page, light and dark)
and fails if the hairline over a sidebar column's foot isn't on the same row as the one over Komuta's own sidebar.

Usage: python3 scripts/check-columns.py [build/Nabiz.app]   (needs Pillow)
"""
import os
import subprocess
import sys
import tempfile

from PIL import Image

APP = sys.argv[1] if len(sys.argv) > 1 else "build/Nabiz.app"
BINARY = os.path.join(APP, "Contents/MacOS/Nabiz")
# The pages with a second column beside Komuta's sidebar (chats, notes, the reader's books), each with a foot.
PAGES = [("--komuta", "chat"), ("--komuta", "notes"), ("--reader", "today")]


def hairlines(image, x):
    """Rows near the bottom where a thin line crosses column x."""
    width, height = image.size
    rows = []
    for y in range(height - 160, height - 3):
        here, above, below = (sum(image.getpixel((x, y + d))) for d in (0, -2, 2))
        if abs(here - above) > 12 and abs(here - below) > 12:
            rows.append(y)
    return rows


def main():
    failures = 0
    with tempfile.TemporaryDirectory() as folder:
        for dark in (False, True):
            for flag, page in PAGES:
                out = os.path.join(folder, f"{page}{'-dark' if dark else ''}.png")
                # A snapshot now and then comes back empty while another copy of the app is starting; one more try.
                for _ in range(2):
                    subprocess.run([BINARY, "--snapshot", out, flag, page] + (["--dark"] if dark else []),
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
                    if os.path.exists(out):
                        break
                if not os.path.exists(out):
                    print(f"FAIL {page}{' (dark)' if dark else ''}: no snapshot")
                    failures += 1
                    continue
                image = Image.open(out).convert("RGB")
                sidebar = hairlines(image, int(image.size[0] * 0.08))
                second = hairlines(image, int(image.size[0] * 0.3))
                # The second column's foot must put its hairline on the sidebar's row.
                foot = sidebar[:2]
                ok = bool(foot) and any(y in second for y in foot)
                print(f"{'ok  ' if ok else 'FAIL'} {page}{' (dark)' if dark else ''}: sidebar {foot} column {second[:4]}")
                failures += not ok
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
