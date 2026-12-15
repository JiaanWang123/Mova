<p align="center"><img src="docs/icon.png" alt="Mova" width="112"></p>
<h1 align="center">Mova</h1>
<p align="center">把喜欢的视频，放到 Mac 桌面和锁屏上。</p>
<p align="center">SwiftUI · AVFoundation · Apple Silicon · MIT</p>
<p align="center"><a href="#安装">安装</a> · <a href="#使用">使用</a> · <a href="README.md">English</a> · <a href="PROGRESS.md">实测记录</a></p>

Mova 是一款轻量的 macOS 动态壁纸应用。拖入视频，调整画面，点一次应用。关闭编辑器后，系统墙纸扩展继续播放。

本机实测编辑器、扩展宿主和两项后台服务合计约 **2.47 MiB**，不含视频、开发工具和构建缓存。

## 安装

适用于 Apple Silicon Mac，目标系统 macOS 26 及以上。界面为简体中文。当前提供源码安装，使用本机签名，未经过 Apple 公证。需要 Git、Python 3、Swift 和 macOS 26 或更新的 SDK。未安装开发工具时，先运行 `xcode-select --install` 并等待安装完成。

```sh
git clone https://github.com/JiaanWang123/Mova.git
cd Mova
./scripts/setup.sh
```

首次构建会从 GitHub 获取 [Phosphene 的固定提交](NOTICE.md)。安装脚本将 Mova 和 MovaProvider 放入 `~/Applications`，注册墙纸扩展，配置用户级电源与航拍同步服务，然后打开编辑器。请以当前登录用户运行，无需 sudo。安装器可将当前用户拥有的旧版从 `/Applications` 迁入个人应用目录，并替换指向旧版的软链接。遇到重复安装或其他链接会停止。更新时退出编辑器，执行 `git pull --ff-only` 后重新运行安装脚本。

> Mova 使用 macOS 私有墙纸接口，系统升级可能影响兼容性。首次从其他墙纸切到 Mova 时，会备份并更新桌面选择，重新加载当前用户的 WallpaperAgent，桌面可能短暂刷新。安装前建议先阅读[工作原理](#工作原理)。

## 使用

1. 拖入本地视频，或点媒体库的 **+** 选择文件、输入路径。也可以使用本机已下载且同步完成的 Apple 航拍。
2. 预览视频，调整速度、缩放以及填充或适应方式。点 **应用到桌面与锁屏** 保存该视频的设置。
3. 在 **系统设置 → 墙纸 → Mova 动态墙纸** 中点「全部显示」展开图库，点「更少内容」收起。随时可以改回 Apple 墙纸，Mova 不会自动切回。

| 播放模式 | 接电 | 电池供电 |
| --- | --- | --- |
| 智能节能（默认） | 播放 | 冻结当前画面 |
| 持续播放 | 播放 | 播放 |
| 手动暂停 | 暂停 | 暂停 |

电源服务还会在锁屏时请求保持亮屏。接电期间持续请求，使用电池时最多十分钟。即使切换到其他墙纸，服务仍会运行。

## 工作原理

- [编辑器](src/App/Mova.swift) 和 [图库](src/App/Gallery.swift) 保存原始路径。同卷优先硬链接，无法建立链接时需先应用一次以准备副本。移除原片后，只要硬链接存在，磁盘空间仍会被占用。
- [墙纸扩展](src/Wallpaper/Engine.swift) 以 AVQueuePlayer 共享播放时间线，按显示器分配输出。换片时等待新画面就绪再替换。重启扩展后从头播放。
- [桌面选择](src/App/WallpaperStore.swift) 仅在统一分配下切换提供方，保留独立的屏保设置。如果各屏幕或空间单独设置，请在系统设置中选择。当前播放引擎只支持各屏共用一个视频。
- 应用数据和备份位于 `~/Library/Application Support/Mova`，扩展数据位于 `~/Library/Containers/local.mova.app.wallpaper/Data/Documents`。切换提供方前的桌面备份为 `backups/last-desktop.plist`。视频和配置均留在本机。
- 构建依赖和临时适配文件放在 `~/Library/Caches/Mova`。扩展临时预览图使用沙盒内的 `Library/Caches/Mova`。限长日志 `~/Library/Logs/Mova/extension.log` 与沙盒日志为同一文件的硬链接。偏好设置由 macOS 管理。
- `~/Library/LaunchAgents` 中两个用户服务从 `~/Library/Application Support/Mova/bin` 运行。MovaProvider 用于注册扩展，请与 Mova 一同保留。更新正在使用的扩展可能重载 WallpaperAgent 并重新开始播放。

## 开发与卸载

只编译和测试，不安装、不切换当前墙纸：

```sh
./scripts/app.sh
./scripts/build.sh
./tests/smoke.sh
```

安装后可运行 `python3 scripts/service.py status` 查看服务状态。卸载时先在所有屏幕和空间选回 Apple 墙纸，退出 Mova，在源码目录运行 `./scripts/uninstall.sh`。脚本注销用户级应用和扩展，停用两个启动项，并将应用移到 `~/Library/Application Support/Mova/backups` 下的独立备份目录。媒体库、偏好设置、日志、缓存和桌面备份均保留。

[MIT 许可](LICENSE) · [第三方声明](NOTICE.md) · [维护约定](AGENTS.md)
