#!/usr/bin/env python3
"""
GoreBoxUtils build helper.

    python tools/build.py            # build dist/GoreBoxUtils.zip
    python tools/build.py --verbose

Packages the mod exactly as it should be installed into
`AppData/LocalLow/F2Games/GoreBox/Mods/` and prints a checksum so releases can
be compared byte for byte.
"""

from __future__ import annotations

import hashlib
import os
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIST = os.path.join(ROOT, "dist")


SKIP_DIRS = {".git", "__pycache__", ".venv", "venv", "dist"}


def included(path: str) -> bool:
    rel = os.path.relpath(path, ROOT).replace("\\", "/")
    parts = rel.split("/")
    if parts[0] in SKIP_DIRS:
        return False
    return True


def main() -> int:
    os.makedirs(DIST, exist_ok=True)
    target = os.path.join(DIST, "GoreBoxUtils.zip")

    files: list[str] = []
    for base, _dirs, names in os.walk(ROOT):
        for name in names:
            full = os.path.join(base, name)
            if included(full):
                files.append(full)
    files.sort()

    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as archive:
        for full in files:
            rel = os.path.relpath(full, ROOT).replace("\\", "/")
            archive.write(full, arcname=rel)

    digest = hashlib.sha256(open(target, "rb").read()).hexdigest()
    print(f"packaged {len(files)} files -> {target}")
    print(f"sha256: {digest}")
    print()
    print("Install by extracting into:")
    print("  %USERPROFILE%\\AppData\\LocalLow\\F2Games\\GoreBox\\Mods\\")
    print("so that Mods\\GoreBoxUtils\\info.json exists.")
    return 0


if __name__ == "__main__":
    sys.exit(main())