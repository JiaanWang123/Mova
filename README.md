<p align="center"><img src="docs/icon.png" alt="Mova" width="112"></p>
<h1 align="center">Mova</h1>
<p align="center">Play your favorite videos on your Mac desktop and Lock Screen.</p>
<p align="center">SwiftUI · AVFoundation · Apple Silicon · MIT</p>
<p align="center"><a href="README.zh-CN.md">简体中文</a> · <a href="#install">Install</a> · <a href="#use-mova">Use Mova</a> · <a href="PROGRESS.md">Test notes (中文)</a></p>

Mova is a lightweight video wallpaper app for macOS. Drop in a video, adjust the framing, and apply it. The wallpaper extension keeps playing after you close the editor.

The editor, extension host, and two background services total **2.47 MiB** in our [tested build](PROGRESS.md), excluding videos, developer tools, and build caches.

## Install

Mova targets Apple Silicon Macs running macOS 26 or later. The app interface is in Simplified Chinese. Builds are signed locally and have not been notarized by Apple.

You'll need Git, Python 3, Swift, and the macOS 26 SDK or newer. If you don't have Apple's Command Line Tools, run `xcode-select --install` and wait for installation to finish.

```sh
git clone https://github.com/JiaanWang123/Mova.git
cd Mova
./scripts/setup.sh
```

The first build fetches a [pinned revision of Phosphene](NOTICE.md) from GitHub. The installer places Mova and MovaProvider in `~/Applications`, registers the wallpaper extension, sets up two per-user services for power management and aerial imports, and opens the editor. Run as the signed-in user without `sudo`. The installer can migrate an existing user-owned pair from `/Applications` and replace a shortcut pointing there. It stops on conflicting bundles or unrelated links.

To update, quit the editor, run `git pull --ff-only` in the repository, then run `./scripts/setup.sh` again.

> Mova uses private macOS wallpaper APIs that may change after a system update. When you switch from another provider using the editor, Mova backs up your desktop settings, updates the wallpaper selection, and reloads WallpaperAgent. Your desktop may briefly refresh.

## Use Mova

1. Drag in a local video or click **+** in the library to choose a file or enter a path. Mova also imports Apple aerials already downloaded on your Mac.
2. Preview the video and adjust playback speed, zoom, and how the image fits the screen. Click **应用到桌面与锁屏** (Apply to Desktop and Lock Screen) to save the settings for that video.
3. Go to **System Settings → Wallpaper → Mova 动态墙纸**. Choose **Show All** to expand the gallery or **Show Less** to collapse it. If you switch to an Apple wallpaper, Mova respects that choice.

| Playback mode | Plugged in | On battery |
| --- | --- | --- |
| Smart energy saving (default) | Play | Hold the current frame |
| Continuous | Play | Play |
| Manual pause | Pause | Pause |

While your Mac is locked, the power service asks macOS to keep the display awake for as long as the Mac is plugged in, or for up to ten minutes on battery. This service remains active even when you select another wallpaper.

## How it works

- The [editor](src/App/Mova.swift) and [gallery](src/App/Gallery.swift) keep the original file paths. Mova uses hard links on the same volume when possible. Otherwise, applying a video prepares a copy. Removing the original file only frees disk space once all hard links are gone.
- The [wallpaper extension](src/Wallpaper/Engine.swift) uses one AVQueuePlayer timeline with separate outputs for each display. It waits for the next video to be ready before switching. Restarting the extension starts playback from the beginning.
- The [desktop integration](src/App/WallpaperStore.swift) switches providers only when all displays and Spaces share a wallpaper. It preserves separate screen saver settings. For individual assignments, use System Settings. All Mova displays currently share one video.
- App data and backups live in `~/Library/Application Support/Mova`. The most recent desktop backup is `backups/last-desktop.plist` inside that directory. Extension data lives in `~/Library/Containers/local.mova.app.wallpaper/Data/Documents`. Your videos and settings stay on your Mac.
- Build dependencies and temporary adapters use `~/Library/Caches/Mova`. The sandbox uses its own `Library/Caches/Mova` for disposable previews. The bounded extension log at `~/Library/Logs/Mova/extension.log` is a hard link to the sandbox log. macOS manages app preferences.
- The two LaunchAgents in `~/Library/LaunchAgents` run helpers from `~/Library/Application Support/Mova/bin`. MovaProvider is a registration host. Keep it next to Mova. An update may reload WallpaperAgent and restart playback if Mova is active.

## Development

Build and run smoke tests without installing the app or changing your wallpaper.

```sh
./scripts/app.sh
./scripts/build.sh
./tests/smoke.sh
```

After installation, run `python3 scripts/service.py status` to check the background services.

## Uninstall

Choose an Apple wallpaper for all displays and Spaces, quit Mova, then run `./scripts/uninstall.sh` in the repository. It unregisters the per-user apps, disables both LaunchAgents and moves the bundles into a separate installation backup under `~/Library/Application Support/Mova/backups`. It preserves media, preferences, logs, caches and desktop backups.

[MIT license](LICENSE) · [Third-party notices](NOTICE.md) · [Maintenance guide](AGENTS.md)
