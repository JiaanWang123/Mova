"""Sample visible desktop wallpapers while moving the Dock between displays."""
import argparse
from pathlib import Path
import subprocess
import time

root = Path(__file__).resolve().parents[1]
docs = Path.home() / "Library/Containers/local.mova.app.wallpaper/Data/Documents"


def read_frames(text):
    frames = {}
    for line in text.splitlines():
        window, algorithm, label, digest, mean, level = line.split()
        if algorithm != "SHA256" or label != "digest:" or mean != "mean":
            raise ValueError(line)
        if int(level) == 0:
            raise RuntimeError(f"Window {window} sampled black")
        frames[window] = (digest, int(level))
    if not frames:
        raise RuntimeError("No desktop windows sampled")
    return frames


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--samples", type=int, default=10)
    args = parser.parse_args()
    subprocess.run(["python3", root/"tests/ownership.py"], check=True)
    receipt = (docs/"active").read_text().split()
    contexts = receipt[1].split(",")
    if len(set(contexts)) != len(contexts):
        raise RuntimeError("Displays share a remote context")
    screens = int(subprocess.check_output(["swift", "-e", "import AppKit; print(NSScreen.screens.count)"]))
    if len(contexts) < screens:
        raise RuntimeError("Missing display context")
    history = {}
    for _ in range(args.samples):
        sample = subprocess.run([root/".build/surface","Mova","sample"], text=True, stdout=subprocess.PIPE)
        if sample.returncode:
            raise SystemExit(sample.stdout.strip() or "Wallpaper capture failed")
        frames = read_frames(sample.stdout)
        if len(frames) != screens or (history and frames.keys() != history.keys()):
            raise RuntimeError("Visible wallpaper windows changed. Repeat on stable desktops.")
        for window, frame in frames.items():
            history.setdefault(window, []).append(frame)
        time.sleep(0.25)
    if (docs/"active").read_text().split() != receipt:
        raise RuntimeError("Renderer or playback policy changed")
    for window, results in history.items():
        digests, levels = zip(*results)
        print(window, "samples", len(results), "distinct", len(set(digests)),
              "mean brightness range", min(levels), max(levels))
        if float(receipt[-1]) == 0 and len(set(digests)) != 1:
            raise RuntimeError("Paused image changed")


if __name__ == "__main__":
    try:
        run()
    except RuntimeError as error:
        raise SystemExit(str(error))
