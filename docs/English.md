# Mova

A native SwiftUI video wallpaper editor and macOS wallpaper extension for Apple Silicon. The interface is in Simplified Chinese. The editor, provider and two background tools total about 2.47 MiB in the [tested build](../PROGRESS.md), excluding media and build caches.

## Build and install

Target macOS 26 or later with Git, Python 3, Swift and a macOS 26 or newer SDK. Install Apple's Command Line Tools with `xcode-select --install` first if needed. Use a signed-in account with write access to /Applications. Do not use sudo.

```sh
git clone https://github.com/JiaanWang123/Mova.git
cd Mova
./scripts/setup.sh
```

The installer fetches a [pinned MIT dependency](../NOTICE.md), builds two locally signed apps, registers the extension and installs two per-user LaunchAgents. The apps are not notarized. Private wallpaper APIs may change after a macOS update. Switching providers from Mova backs up the desktop index and reloads WallpaperAgent. Use System Settings for separate display or Space assignments.

Drag in a video and press **应用到桌面与锁屏** to apply. The default mode plays on AC and holds the current frame on battery. Continuous playback and manual pause are also available. Select individual videos under **System Settings → Wallpaper → Mova 动态墙纸**. The editor can be closed while playing.

Videos are hard-linked when possible. Applying a video from another volume may create a copy. The aerial sync service imports downloaded Apple aerials locally. The power service requests that the locked display stay awake on AC and for up to ten minutes on battery, including while another wallpaper is active.

To uninstall, select an Apple wallpaper, quit Mova, run `python3 scripts/service.py disable`, then move both Mova and MovaProvider to Trash. This preserves library data and backups under `~/Library/Application Support/Mova` and extension data in `~/Library/Containers/local.mova.app.wallpaper`.

[MIT license](../LICENSE) · [Source overview](../README.md)
