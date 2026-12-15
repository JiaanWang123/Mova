"""Install per-user bundles, retaining the old versions for rollback."""
from pathlib import Path
import argparse
import os
import plistlib
import pwd
import shutil
import subprocess
import sys
import tempfile
import time

from initialize import initialize, NATIVE

home = Path.home()
apps = home / "Applications"
support = home / "Library/Application Support"
base = support / "Mova"
register = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
identifiers = {"Mova": "local.mova.studio", "MovaProvider": "local.mova.app"}
extension = NATIVE["identifier"]


def run(*args, **opts):
    return subprocess.run(args, check=True, **opts)


def verify(bundle, name):
    info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
    if bundle.is_symlink() or info["CFBundleIdentifier"] != identifiers[name]:
        raise ValueError(f"Unexpected application at {bundle}")
    run("codesign", "--verify", "--deep", "--strict", bundle)


def existing(name, shared=Path("/Applications")):
    target = apps / (name + ".app")
    old = shared / target.name
    if target.is_symlink() and target.resolve() != old:
        raise ValueError(f"Unexpected link: {target}")
    if target.exists() and not target.is_symlink():
        if old.exists():
            raise ValueError(f"Both installations exist for {name}. Resolve the duplicate first.")
        verify(target, name)
        return target
    if old.exists():
        verify(old, name)
        if old.stat().st_uid != os.getuid() or not os.access(shared, os.W_OK):
            raise ValueError(f"Cannot migrate a shared installation owned by another user: {old}")
        return old
    return None


def selected():
    index = support / "com.apple.wallpaper/Store/Index.plist"
    if not index.exists():
        return False
    root = plistlib.loads(index.read_bytes())
    def owns(node):
        if not isinstance(node, dict):
            return False
        choices = node.get("Desktop", {}).get("Content", {}).get("Choices", [])
        return any(c.get("Provider") == extension for c in choices) or any(
            owns(v) for k, v in node.items() if k not in ("SystemDefault", "Idle"))
    return owns(root)


def activate(bundle):
    run(register, "-f", bundle)
    if bundle.name != "MovaProvider.app":
        return
    run("open", "-gj", bundle)
    time.sleep(3)
    run("pluginkit", "-e", "use", "-i", extension)
    entries = run("pluginkit", "-mAv", "-i", extension, capture_output=True, text=True).stdout
    print(entries, flush=True)
    matches = [line for line in entries.splitlines() if ".appex" in line]
    if len(matches) != 1 or str(bundle) + "/" not in matches[0]:
        raise RuntimeError("Unexpected wallpaper extension registration")
    if selected():
        run("killall", "-u", pwd.getpwuid(os.getuid()).pw_name, "WallpaperAgent")
        time.sleep(4)
        if bundle.parent == apps:
            data = plistlib.loads((support / "com.apple.wallpaper/Store/Index.plist").read_bytes())
            if not data.get("Displays") and not data.get("Spaces"):
                run(sys.executable, "tests/ownership.py")
            else:
                process = run("pgrep", "-x", "MovaWallpaper", capture_output=True, text=True)
                executable = run("ps", "-p", process.stdout.strip(), "-o", "comm=", capture_output=True, text=True)
                if not executable.stdout.strip().startswith(str(bundle) + "/"):
                    raise RuntimeError("Unexpected renderer path")


def main():
    parser = argparse.ArgumentParser()
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--provider-only", action="store_true")
    mode.add_argument("--studio-only", action="store_true")
    mode.add_argument("--uninstall", action="store_true")
    args = parser.parse_args()
    if os.getuid() == 0:
        sys.exit("Run as the signed-in user without sudo.")
    if not args.provider_only and subprocess.run(["pgrep", "-x", "Mova"], stdout=subprocess.DEVNULL).returncode == 0:
        sys.exit("Quit Mova before changing the installation.")
    if args.uninstall and selected():
        sys.exit("Select a different wallpaper on every display before uninstalling.")
    names = ["MovaProvider"] if args.provider_only else ["Mova"] if args.studio_only else list(identifiers)
    previous = {name: existing(name) for name in names}
    if args.uninstall and any(p and p.parent != apps for p in previous.values()):
        sys.exit("Uninstall only manages per-user applications.")
    if args.provider_only and (not (apps / "Mova.app").is_dir() or (apps / "Mova.app").is_symlink()):
        sys.exit("Run scripts/setup.sh first.")
    apps.mkdir(exist_ok=True)
    backups = base / "backups"
    backups.mkdir(parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="native.", dir=backups))
    print("Backup:", backup, flush=True)
    config = base / "backend.json"
    if config.exists():
        shutil.copy2(config, backup / config.name)
    if not args.uninstall:
        for name in names:
            staged = backup / (name + ".new")
            run("ditto", Path(".build") / (name + ".app"), staged)
            verify(staged, name)
        initialize(home)
    moved = []
    try:
        for name, old in previous.items():
            target = apps / (name + ".app")
            if old:
                run(register, "-u", old)
            if target.is_symlink():
                (backup / (name + ".link")).write_text(os.readlink(target))
                target.unlink()
            moved.append((name, old, target))
            if old:
                old.rename(backup / name)
            if not args.uninstall:
                (backup / (name + ".new")).rename(target)
                activate(target)
        if args.uninstall:
            run(sys.executable, "scripts/service.py", "disable")
    except BaseException:
        if (backup / config.name).exists():
            shutil.copy2(backup / config.name, config)
        for name, old, target in reversed(moved):
            if target.exists() and not target.is_symlink() and not (backup / (name + ".new")).exists() and not args.uninstall:
                subprocess.run([register, "-u", target])
                target.rename(backup / (name + ".failed"))
            if (backup / name).exists():
                (backup / name).rename(old)
            link = backup / (name + ".link")
            if link.exists():
                target.symlink_to(link.read_text())
        for _, old, _ in moved:
            if old:
                activate(old)
        raise


if __name__ == "__main__":
    main()
