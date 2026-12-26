<p align="center">
  <img src="./apps/desktop/assets/app_icons/3.png" alt="Sonara" width="112" height="112" />
</p>
<h1 align="center">Sonora-MacOS</h1>

这是 Sonara 的 macOS 开发分支。打开「设置 → 歌词与悬浮窗 → 显示悬浮歌词」即可使用桌面歌词。拖动右下角或用触控板双指捏合可调整整体大小，双击右下角恢复 100%。开启点击穿透后，可右键单击 Dock 栏中的 Sonara 图标，选择「悬浮窗大小」或「解锁拖动」。

This branch tracks macOS development for Sonara. To enable desktop lyrics, open **Settings → Lyrics & Overlay → Show Desktop Lyrics**. Drag the lower-right corner or pinch on the trackpad to resize the overlay. Double-click the corner to return to 100%. When click-through is on, right-click Sonara in the Dock and choose **Overlay size** or **Unlock Dragging**.

> **上游原仓库 / Upstream Repositories**：基于 [qier222/YesPlayMusic](https://github.com/qier222/YesPlayMusic)（`v3.1.1`，最后一个 Flutter 稳定版）与 [zhuzhengjundev/JMusic](https://github.com/zhuzhengjundev/JMusic)（`v3.1.2`）构建，原项目版权归原作者所有。  
> Built on [qier222/YesPlayMusic](https://github.com/qier222/YesPlayMusic) (`v3.1.1`, last Flutter release) and [zhuzhengjundev/JMusic](https://github.com/zhuzhengjundev/JMusic) (`v3.1.2`). All credit for the base players belongs to the original authors.

跨设备 **Connect 无感接力** + **`.ypmtheme` 外观主题引擎** + **Plugin API v3.2 兼容** 的跨平台音乐播放器（Flutter 同构 Monorepo，GPL-3.0）。  
A cross-device **Connect**, **`.ypmtheme` Theme Engine**, and **Plugin API v3.2-compatible** music player monorepo built on Flutter (GPL-3.0).
>上游插件链接/Plugin Link [yesplaymusic-plugin](https://github.com/topics/yesplaymusic-plugin)

<p align="center">
  <a href="#简体中文">简体中文</a> · <a href="#english">English</a> · <a href="https://github.com/Sw1m813/Sonara/releases/latest">Releases</a> · <a href="./skills/sonara-theme-and-plugin/SKILL.md">Theme & Plugin Skill</a> · <a href="./CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/Sw1m813/Sonara" />
  <img alt="Theme Schema: v3" src="https://img.shields.io/badge/theme--schema-v3-ff7a59.svg" />
  <img alt="Plugin API: 3.2.0" src="https://img.shields.io/badge/plugin--api-3.2.0-8A2BE2.svg" />
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" />
  <img alt="Flutter 3.50.1" src="https://img.shields.io/badge/Flutter-3.50.1-02569B.svg?logo=flutter&logoColor=white" />
  <img alt="Dart 3.14.0" src="https://img.shields.io/badge/Dart-3.14.0-0175C2.svg?logo=dart&logoColor=white" />
</p>

---

## 简体中文

> **[v1.7.3 更新日志](./CHANGELOG.md)**：Windows 液态玻璃更流畅，Android 新增液态玻璃与悬浮底栏。<br>
> **AI 开发指南 / 统一主题与插件 Skill**：[`skills/sonara-theme-and-plugin/SKILL.md`](./skills/sonara-theme-and-plugin/SKILL.md)

### 液态玻璃 · Windows

滚动歌单时，浮动播放器和侧栏会折射背后的封面与色彩，边缘带有细微的色散和高光。专辑卡片、歌单详情、搜索建议、菜单和设置开关也会随背景变化，封面和歌词保持清晰。

在主题设置中找到 **液态玻璃**，默认关闭。选择 **标准** 可减轻多张卡片同时滚动时的渲染负担；选择 **超高** 可看见更多背景细节和柔和的雾化效果。如果开启了低功耗模糊模式，该设置会优先生效。[查看效果范围与实现说明](./apps/desktop/docs/liquid-glass.md)

### 下载与安装

前往 [GitHub Releases](https://github.com/Sw1m813/Sonara/releases/latest) 下载最新正式版：

- **Windows (x64)**：`Sonara-<版本号>-windows-x64-setup.exe`
  - 自动检测旧版安装并原地升级，保留设置、已配对 Connect 设备与主题。
  - 自动配置并卸载清理 Windows 防火墙入站规则（`profile=any`：TCP `37421`、UDP `37422`、UDP `5353`）。
- **Android (arm64-v8a)**：`Sonara-<版本号>-android-arm64.apk`
  - 应用标识为 `com.sw1m813.sonara`，可与原版 JMusic 并存安装。
- **Windows ARM64** 使用 `Sonara-<版本号>-windows-arm64-portable.zip`。首次运行前请把整个压缩包解压到可写目录。
- **macOS** 使用 `Sonara-<版本号>-macos-arm64.dmg` 或 `Sonara-<版本号>-macos-x64.dmg`。首次使用请先把 Sonara 拖进“应用程序”。
- 各平台以发布页附件为准。手动下载时可对照同名 `.sha256` 文件校验。

### 在线更新

首次安装带更新器的构建后，在**设置 → 关于**检查更新。默认启动约 30 秒后检查一次，之后每天检查。发现匹配当前系统和架构的正式版时，设置入口会显示圆点。可以关闭自动检查、跳过当前版本或取消下载。手动检查可重新查看跳过的版本。

确认更新后，Sonara 从本仓库的 GitHub Releases 下载安装包，校验长度和 SHA-256。Mac 直接覆盖当前应用并重新启动，Windows 便携版与 Linux 更新当前目录，Windows 安装版与 Android 交给系统安装器确认。详见[发布包命名与签名](./apps/desktop/docs/releasing.zh-CN.md#在线更新)。

### 核心特性

- **跨设备 Connect 无感接力**
  - 零配置局域网自动发现（UDP `37422` 多网卡广播 + `5353` mDNS 兜底，过滤代理/虚拟网卡）。
  - 6 位 PIN 码一次性配对，双向记住设备并自动刷新 DHCP IP。
  - 自签 RSA-2048 TLS（`wss://` + `https://`）+ SHA-256 指纹钉扎 + Bearer Token 鉴权。
  - L1 同音源直调 / L2 跨源匹配 / L3 本地无损 HTTP `Range 206` 串流，支持 Android 物理音量键遥控对端音量。
- **`.ypmtheme` 双槽全域外观与主题引擎（Schema v3）**
  - **界面主题槽（`scope: "ui"`）与歌词界面主题槽（`scope: "lyrics"`）彻底分离**：导入总主题（`scope: "full"`）时同时填入两个槽位，随后可单独替换、重置或导出任一槽位（总主题 / 仅界面主题 / 仅歌词主题）。
  - **独立歌词视觉域**：歌词主题独立拥有专属背景（纯色、图片、渐变、模糊、压暗与颗粒）、歌词文字/次要文字/强调色、布局（经典/居中/黑胶/沉浸）、封面圆角、进度条、歌词高亮与频谱着色，不影响主界面配色与深浅模式。
  - **中英文全字符集字体替换**：界面与歌词均提供主字体 + 独立中文/CJK 回落字体槽位，支持 `.ttf`/`.otf`/`.ttc` 字体文件导入与 10+ 常见中文预设（微软雅黑/等线/黑体/宋体/楷体/仿宋/思源黑体/思源宋体/更纱黑体/苹方），译文与歌词测量统一应用回落链。
  - 内置 6 套示范 v3 主题：4 套总主题（**Minimal Glass**、**Warm Paper**、**Vinyl Noir**、**Editorial Sharp**）+ 2 套独立歌词主题（**Vinyl Stage**、**Neon Immersive**）。
- **专业音频与信号链（Pro Audio & Signal Path）**
  - 桌面端支持输出设备枚举与切换、WASAPI/CoreAudio 独占模式（失败自动回退共享模式）、可选 **Bit-Perfect 纯直通** 与最大音量保护上限。
  - 双端支持 **参数均衡器（PEQ）** 与 **AutoEQ / EqualizerAPO 文本导入**，按输出设备独立保存配置，并展示实时 `音源 → 解码 → 音效处理 → 重采样 → 输出` 信号链卡片。
- **桌面端效率三件套**
  - Windows 原生独立透明置顶 **桌面悬浮歌词窗**（支持拖动、锁定点击穿透、双语译文与托盘常驻）。
  - 紧凑置顶 **Mini 播控窗** 与全局 **`Ctrl/Cmd+K` 命令面板**。
- **QuickJS 插件生态 & API `3.2.0` 兼容**
  - 应用版本与插件 API 级别（`pluginApiVersion = '3.2.0'`）彻底解耦，正常兼容声明 `minAppVersion: "3.2.0"` 的上游插件。
  - 已实现 `playEnded`、`lookupLyrics`、`host.player.play()` / `host.player.pause()`、`AudioStream.expiresAt` 自动续期、`contentRating`（显式 `E` 标记）与双端 **`ImageSet`** 按渲染像素宽度动态选图。
  - 内置静态权限风险审计（`PluginPermissionAudit`）、单插件运行时权限开关、`ui`/`theme` 权限增量拦截与一键「插件安全模式」。
- **移动端与桌面端体验**
  - Android 手机端沉浸式歌词（支持靠左/居中/右对齐、字号/行距调节与非当前行渐进模糊，预览行同步对齐与双语显示）。
  - 本地顶层文件夹听歌、Windows 单实例托盘唤醒、开机自启动与静默托盘启动、低功耗后台暂停模糊与采集。

### 主题与插件开发

请直接阅读本仓库内置的 Agent / 开发者 Skill 文档：

- **[Sonara 统一主题与插件开发 Skill (`skills/sonara-theme-and-plugin/SKILL.md`)](./skills/sonara-theme-and-plugin/SKILL.md)**  
  同目录包含：
  - [`references/theme-v3-schema.md`](./skills/sonara-theme-and-plugin/references/theme-v3-schema.md)（Schema v3 全量字段表、60+ 图标名清单与安全限制）
  - [`references/plugin-api-3.2.md`](./skills/sonara-theme-and-plugin/references/plugin-api-3.2.md)（Plugin API `3.2.0` 与权限/扩展接口完整说明）
  - [`templates/`](./skills/sonara-theme-and-plugin/templates/)（`theme-v3` 与 `plugin-3.2` 最小起手模板）
- 上游插件完整参考：[apps/desktop/docs/plugins.md](./apps/desktop/docs/plugins.md)

### 仓库结构

```text
├── skills/sonara-theme-and-plugin/ # 主题与插件开发 Skill（SKILL.md）
├── packages/ypm_extensions_core/   # 共享纯 Dart 核心（Connect / TLS / Theme Engine）
├── apps/desktop/                   # 桌面端（Windows / macOS 工程目录）
├── apps/android/                   # Android 端
├── docs/                           # 验收清单与排查规划文档
├── CHANGELOG.md                    # 版本变更记录
└── PATCHES.md                      # 相对 upstream-ref 修改的上游文件清单
```

### 本地构建与测试

环境要求：**Flutter `3.50.1`**、**Dart `3.14.0`**、Android 需 **JDK 17** 与 **Android SDK 36**，Windows 安装包需 **VS 2022 C++ Build Tools** 与 **Inno Setup 6**。

```bash
# 1. 共享核心包
cd packages/ypm_extensions_core
dart pub get && dart analyze && dart test

# 2. Windows 桌面端
cd apps/desktop
flutter pub get && flutter analyze
flutter build windows --release

# 3. Android 端
cd apps/android
flutter pub get && flutter analyze
flutter build apk --release --target-platform android-arm64
```

### macOS 构建

macOS 12+ 可运行；macOS 26+ 使用系统 `NSGlassEffectView` 液态玻璃，旧版使用 AppKit 毛玻璃。窗口左上角保留系统红绿灯。构建需要 Flutter 3.50.1+、Xcode（macOS SDK 26+）和 CocoaPods。

在 `apps/desktop` 中运行 `bash scripts/build-macos.sh arm64`，生成 `build/macos/packages/arm64/Sonara.app` 和带 SHA-256 校验文件的 ZIP。Intel 构建使用 `x64`。详见 [macOS 构建与验证](./apps/desktop/docs/macos.md)。

### 已知差异与说明

- 尚未对齐的上游 v3.2 特性：`library` 彻底移除 `artists` 的行为切换（`contentRating` 与桌面端 `ImageSet` 动态选图已于 `v1.3.0` 对齐）。
- 本仓库保留 Flutter 跨端同构架构（不跟进上游 `v3.2.0` 仅桌面端的 Go/MyGo 重写），详见 [yesplaymusic_jmusic_fork.md](./yesplaymusic_jmusic_fork.md)。

---

## English

> **[What's new in v1.7.3](./CHANGELOG.md)**: Smoother Liquid Glass on Windows, plus Liquid Glass and floating navigation on Android.<br>
> **Theme & Plugin Development Skill**: [`skills/sonara-theme-and-plugin/SKILL.md`](./skills/sonara-theme-and-plugin/SKILL.md)

### Liquid Glass for Windows

As you scroll through playlists, the floating player and sidebar refract the artwork behind them, with subtle color fringes and highlights along their edges. Album cards, playlist details, search suggestions, menus and settings switches also respond to the backdrop. Artwork and lyrics stay sharp.

Find **Liquid Glass** in theme settings. It’s off by default. Choose **Standard** for smoother scrolling through dense grids or **Ultra** for more background detail with a soft haze. Reduced blur takes priority over both modes. [See supported surfaces and implementation details](./apps/desktop/docs/liquid-glass.md).

### Download & Install

Download the latest stable build from [GitHub Releases](https://github.com/Sw1m813/Sonara/releases/latest):

- **Windows (x64)**: `Sonara-<version>-windows-x64-setup.exe` (smart in-place upgrade, automatic `profile=any` firewall rules)
- **Android (arm64-v8a)**: `Sonara-<version>-android-arm64.apk` (`com.sw1m813.sonara`, installs alongside upstream JMusic)
- **Windows ARM64** uses `Sonara-<version>-windows-arm64-portable.zip`. Extract the entire archive into a writable folder.
- **macOS** uses `Sonara-<version>-macos-arm64.dmg` or `Sonara-<version>-macos-x64.dmg`. Drag Sonara to Applications before first launch.
- Availability depends on each release. For manual downloads, verify against the matching `.sha256` file.

### In-app updates

Install a build with the updater once, then use **Settings → About**. By default Sonara checks about 30 seconds after launch and daily thereafter. A dot on Settings indicates a stable release for your platform and architecture. You can turn off automatic checks, skip a release or cancel a download. Checking manually shows skipped versions again.

After confirmation, Sonara downloads the matching package from this repository and verifies its size and SHA-256. macOS replaces and reopens the current app. Windows portable and Linux builds update the current installation directory. The Windows setup and Android builds open the system installer for confirmation. See the [package and signing requirements](./apps/desktop/docs/releasing.md#in-app-updates).

### Highlights

- **Cross-Device Connect**: Zero-config LAN discovery (UDP `37422` + mDNS `5353`), 6-digit PIN pairing, pinned RSA-2048 TLS (`wss://` + `https://`), L1/L2/L3 handoff & lossless HTTP `Range 206` streaming, and Android hardware volume-key control.
- **`.ypmtheme` Dual-Slot Theme Engine v3**: Separate **UI (`scope: "ui"`)** and **Lyrics (`scope: "lyrics"`)** theme slots (`scope: "full"` fills both on import), independent Lyrics backdrop/colors/layout/scrubber/fonts, full-charset Latin + Chinese/CJK font replacement (`.ttf`/`.otf`/`.ttc` + `cjkFamily`/`cjkWeights`/`fallback` + 10+ CJK system presets), scoped export (`full`/`ui`/`lyrics`), and 6 built-in themes: **Minimal Glass**, **Warm Paper**, **Vinyl Noir**, **Editorial Sharp**, plus standalone Lyrics themes **Vinyl Stage** and **Neon Immersive**.
- **QuickJS Plugins & API `3.2.0` Compatibility**:
  - `appVersion` is decoupled from `pluginApiVersion` (`3.2.0`), so plugins declaring `minAppVersion: "3.2.0"` load cleanly on both desktop and Android.
  - Supports `playEnded`, `lookupLyrics` (`text` / `lrc` / `elrc` / `ttml` / `yrc` / `qrc` and legacy `{lrc}`/`{lines}`), `host.player.play()` / `host.player.pause()`, `AudioStream.expiresAt`, and desktop `images` fallback.
  - Includes static risk auditing (`PluginPermissionAudit`), per-plugin runtime permission toggles, and one-click Plugin Safe Mode.
- **Refined Playback UX**: Immersive phone lyrics (customizable alignment, size, line height, progressive inactive-line blur, and synced translation preview), local top-level folder playback, Windows single-instance tray wake, and auto-start.

### Theme & Plugin Development

Jump straight into the bundled developer/agent skill guide:

- **[Sonara Theme & Plugin Development Skill (`skills/sonara-theme-and-plugin/SKILL.md`)](./skills/sonara-theme-and-plugin/SKILL.md)**  
  Unified directory containing [`references/theme-v3-schema.md`](./skills/sonara-theme-and-plugin/references/theme-v3-schema.md), [`references/plugin-api-3.2.md`](./skills/sonara-theme-and-plugin/references/plugin-api-3.2.md), and [`templates/`](./skills/sonara-theme-and-plugin/templates/).
- Upstream plugin guide: [apps/desktop/docs/plugins.md](./apps/desktop/docs/plugins.md)

### Build Locally

Requirements: **Flutter `3.50.1`**, **Dart `3.14.0`**, **JDK 17** & **Android SDK 36** (Android), **VS 2022 C++ Build Tools** & **Inno Setup 6** (Windows installer).

```bash
cd packages/ypm_extensions_core && dart pub get && dart analyze && dart test
cd ../../apps/desktop && flutter pub get && flutter analyze && flutter build windows --release
cd ../android && flutter pub get && flutter analyze && flutter build apk --release --target-platform android-arm64
```

### macOS Builds

Runs on macOS 12+. macOS 26+ uses the system `NSGlassEffectView` Liquid Glass material; earlier releases use AppKit vibrancy. The window uses native traffic lights at the top left. Building requires Flutter 3.50.1+, Xcode with macOS SDK 26+, and CocoaPods.

From `apps/desktop`, run `bash scripts/build-macos.sh arm64` to create `build/macos/packages/arm64/Sonara.app`, a ZIP, and its SHA-256 checksum. Use `x64` for Intel. See [macOS build and verification](./apps/desktop/docs/macos.md).

### Known Gaps

- Not yet aligned with upstream v3.2: removal of `library({ kind: "artists" })` (`contentRating` explicit badges and desktop `ImageSet` tier selection landed in `v1.3.0`).

---

## 开源协议 / License

本项目遵循 [GPL-3.0](./LICENSE) 开源协议。所有新增模块版权归本项目作者所有，第三方组件许可证详见各应用目录下的 `THIRD_PARTY_NOTICES.md`。  
Licensed under [GPL-3.0](./LICENSE). See `THIRD_PARTY_NOTICES.md` under each app directory for third-party licenses.
