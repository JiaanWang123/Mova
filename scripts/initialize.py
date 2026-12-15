"""Initialize an empty native library without replacing any user data."""
import json
from pathlib import Path

NATIVE = dict(app="/Applications/Mova.app", identifier="local.mova.app.wallpaper",
              executable="MovaWallpaper", library="Mova/Library")


def ensure(path, value):
    if not path.exists():
        with path.open("x", encoding="utf-8") as output:
            json.dump(value, output)


def initialize(home):
    base = home / "Library/Application Support/Mova"
    config = base / "backend.json"
    if config.exists() and json.loads(config.read_text()) != NATIVE:
        raise ValueError("Different backend found. Back up and migrate it before installing Mova.")
    library = base / "Library"
    docs = home / "Library/Containers" / NATIVE["identifier"] / "Data/Documents"
    for folder in (library / "Masters", library / "Thumbnails", base / "bin", base / "sync",
                   base / "backups", docs):
        folder.mkdir(parents=True, exist_ok=True)
    ensure(config, NATIVE)
    ensure(library / "library.json", {"wallpapers": []})


if __name__ == "__main__":
    initialize(Path.home())
