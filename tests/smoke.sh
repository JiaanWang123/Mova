#!/bin/zsh
# Works without installing the app or changing the signed-in user's wallpaper.
set -euo pipefail
cd "${0:A:h:h}"
python3 -B tests/initialize.py
python3 -B tests/locations.py
mkdir -p .build
swiftc -parse-as-library src/Settings.swift src/App/{Library,Gallery,WallpaperStore}.swift tests/Desktop.swift -o .build/desktop-test
.build/desktop-test
for bundle in .build/Mova{,Provider}.app; do
    codesign --verify --deep --strict "$bundle"
done
python3 - <<'PY'
from pathlib import Path
root = Path(".build")
paths = [root / name for name in ("Mova.app","MovaProvider.app","MovaPower","MovaAerialSync")]
size = sum(f.stat().st_size for p in paths for f in (p.rglob("*") if p.is_dir() else [p]) if f.is_file())
print(f"Application and services: {size:,} bytes ({size/1048576:.2f} MiB)")
PY
