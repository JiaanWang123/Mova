"""Check the installed host and one active display after a manual video change."""
import json
import plistlib
from pathlib import Path
import subprocess
import sys

home = Path.home()
support = home / "Library/Application Support"
config = json.loads((support / "Mova/backend.json").read_text())
docs = home / "Library/Containers" / config["identifier"] / "Data/Documents"
library = support / config["library"]
def require(condition, message):
    if not condition:
        sys.exit(message)


def pid(name):
    return subprocess.check_output(["pgrep", "-x", name], text=True).strip()


host = Path(config["app"]).stem
renderer = pid(config["executable"])
require(renderer.isdigit(), "Expected a single renderer")
if config["identifier"] == "local.mova.app.wallpaper":
    expected = home / "Applications/MovaProvider.app/Contents/Extensions/MovaWallpaper.appex/Contents/MacOS" / config["executable"]
    process = subprocess.check_output(["ps", "-p", renderer, "-o", "comm="], text=True).strip()
    require(Path(process) == expected, "Unexpected renderer location: " + process)
    store = plistlib.loads((support/"com.apple.wallpaper/Store/Index.plist").read_bytes())
    choices = store["AllSpacesAndDisplays"]["Desktop"]["Content"]["Choices"]
    require(not store.get("Displays") and not store.get("Spaces"), "Split assignments require per-display verification")
    require(len(choices) == 1 and choices[0]["Provider"] == config["identifier"]
            and choices[0].get("Configuration",b"").startswith(b"mova-"), "Desktop is not assigned to Mova")
    selection = json.loads((docs/"selection.json").read_text())
    current, context, token, slot, rate = (docs/"active").read_text().split()
    require(current == renderer and token.lower() == selection["token"].lower(), "Stale renderer")
    require(slot == selection["slot"] and slot in ("a.mov", "b.mov"), "Unexpected slot")
    video = docs/slot
    source = Path(selection["file"])
    if source.exists() and source.stat().st_dev == video.stat().st_dev:
        require(source.samefile(video), "Staged media is a separate file")
    choice = selection["title"]
    require(subprocess.run(["pgrep","-x","MuroWallpaperExtension"],capture_output=True).returncode == 1,
            "Legacy renderer still running")
    print("Context", context, "rate", rate)
else:
    receipt = json.loads((docs/"acquire-receipt.json").read_text())
    counts = json.loads((docs/"surfaces.json").read_text())
    choice = receipt["id"]
    require(pid(host).isdigit(), "Expected one running host")
    require(receipt["ok"] and not receipt["preview"], "No successful wallpaper acquisition")
    require(counts["lockScreen"] == 1 and counts["screenSaver"] == 0, "Expected one shared surface")
    require(renderer == str(counts["pid"]), "Stale renderer receipt")
    if len(sys.argv) > 1:
        require(sys.argv[1] == choice, "Unexpected selection " + choice)
    video = docs / "videos" / choice / "wallpaper.mov"
    masters = list((library / "Masters").glob(choice + ".*"))
    if masters:
        require(any(video.samefile(path) for path in masters), "Staged media is a separate file")
files = subprocess.check_output(["lsof", "-n", "-p", renderer, "-Fn"], text=True)
opened = {line[1:] for line in files.splitlines() if line.endswith((".mov", ".mp4", ".m4v"))}
require(opened and all(video.samefile(path) for path in opened), "Unexpected renderer media")
root = Path(__file__).resolve().parents[1]
probe = root / ".build/surface"
probe.parent.mkdir(exist_ok=True)
subprocess.run(["swiftc", root / "tests/surface.swift", "-o", probe], check=True)
subprocess.run([probe, host], check=True)
print("Renderer", renderer, "active video", choice, "inode", video.stat().st_ino)
