"""Prepare native per-user data. Only migrate the known legacy application path."""
import json
import os
from pathlib import Path
import shutil
import tempfile

NATIVE = dict(identifier="local.mova.app.wallpaper", executable="MovaWallpaper", library="Mova/Library")


def ensure(path, value):
    if not path.exists():
        with path.open("x", encoding="utf-8") as output:
            json.dump(value, output)


def initialize(home):
    base = home / "Library/Application Support/Mova"
    config = base / "backend.json"
    app = str(home / "Applications/Mova.app")
    settings = json.loads(config.read_text()) if config.exists() else dict(NATIVE, app=app)
    if (any(settings.get(k) != v for k, v in NATIVE.items())
            or settings.get("app") not in (app, "/Applications/Mova.app")):
        raise ValueError("Different backend found. Back up and migrate it before installing Mova.")
    library = base / "Library"
    sandbox = home / "Library/Containers" / NATIVE["identifier"] / "Data"
    docs = sandbox / "Documents"
    logs = home / "Library/Logs/Mova"
    cache = home / "Library/Caches/Mova"
    ext_logs = sandbox / "Library/Logs/Mova"
    ext_cache = sandbox / "Library/Caches/Mova"
    for folder in (library / "Masters", library / "Thumbnails", base / "bin", base / "sync",
                   base / "backups", docs, logs, cache, ext_logs, ext_cache):
        folder.mkdir(parents=True, exist_ok=True)

    # The sandbox writes only inside its container. Expose the same bounded log
    # in the user's Logs directory without extra entitlements or a log daemon.
    log = logs / "extension.log"
    internal = ext_logs / log.name
    legacy = docs / log.name
    if not internal.exists():
        if legacy.is_file():
            legacy.rename(internal)
        elif log.is_file():
            os.link(log, internal)
        else:
            internal.touch(mode=0o600)
    if not log.exists():
        os.link(internal, log)
    elif not log.samefile(internal):
        raise ValueError("Conflicting Mova logs. Preserve both files before merging.")
    if (docs / "Picker").is_dir() and not (ext_cache / "Picker").exists():
        (docs / "Picker").rename(ext_cache / "Picker")

    ensure(library / "library.json", {"wallpapers": []})
    if settings["app"] != app:
        backup = Path(tempfile.mkdtemp(prefix="config.", dir=base / "backups"))
        shutil.copy2(config, backup / config.name)
        settings["app"] = app
        with tempfile.NamedTemporaryFile("w", dir=base, delete=False) as output:
            json.dump(settings, output)
        os.replace(output.name, config)
    else:
        ensure(config, settings)


if __name__ == "__main__":
    initialize(Path.home())
