// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

/// Centralized bilingual (`zh` / `en`) localized copy for all extension modules.
/// Eliminates hardcoded Chinese strings across Connect, Theme Engine, Folder Library,
/// Desktop Auto-Start, and Plugin Safety UI.
class ExtStrings {
  const ExtStrings._({required this.isZh});

  final bool isZh;

  static const ExtStrings zh = ExtStrings._(isZh: true);
  static const ExtStrings en = ExtStrings._(isZh: false);

  static ExtStrings of(String languageCode) =>
      languageCode.toLowerCase().startsWith('zh') ? zh : en;

  String _t(String z, String e) => isZh ? z : e;

  // ───── Common Actions & Shell ─────
  String get showSidebarTooltip =>
      _t('显示侧边栏 / 外观设置', 'Show sidebar / Appearance');
  String get actionPickFile => _t('选择文件', 'Choose file');
  String get actionClear => _t('清除', 'Clear');
  String get actionReset => _t('重置', 'Reset');
  String get actionEnabled => _t('已开启', 'Enabled');
  String get actionDisabled => _t('已关闭', 'Disabled');
  String get actionRefresh => _t('刷新', 'Refresh');
  String get actionCopy => _t('复制', 'Copy');
  String get actionDelete => _t('删除', 'Delete');
  String get actionPair => _t('配对', 'Pair');
  String get actionCancel => _t('取消', 'Cancel');
  String get actionClose => _t('关闭', 'Close');
  String get actionConfirm => _t('确认', 'Confirm');
  String get actionSave => _t('保存', 'Save');
  String get actionNotSet => _t('未设置', 'Not set');

  // ───── Windows Launch at Login ─────
  String get autoStartTitle => _t('开机自启动', 'Launch at Login');
  String get autoStartHint => _t(
    '登录 Windows 后自动启动 Sonara（无需管理员权限）',
    'Automatically start Sonara when signing into Windows',
  );
  String get autoStartMinimizedTitle =>
      _t('启动时静默到托盘', 'Start Minimized to Tray');
  String get autoStartMinimizedHint => _t(
    '开机自启动时不弹出主窗口，仅常驻系统托盘',
    'Keep the window hidden in the system tray when launched at login',
  );
  String get autoStartFailed =>
      _t('无法更新开机自启动设置', 'Failed to update launch at login');

  // ───── Appearance — Tier 1 (Quick & Easy) ─────
  String get appearanceTitle => _t('外观与个性化', 'Appearance & Personalization');
  String get appearanceSubtitle => _t(
    '可直接自定义背景图、字体与主题色；需要深度定制播放器时，再使用下方的进阶主题包导入或导出。',
    'Customize background image, fonts, and accent color directly. Use advanced theme packages below for full styling.',
  );
  String get appearanceQuickHeader => _t('基础外观', 'Quick Appearance');
  String get appearanceAdvancedHeader =>
      _t('进阶主题包（.ypmtheme）', 'Advanced Theme Packages (.ypmtheme)');

  String get cardBackgroundTitle => _t('背景与质感', 'Background & Surface');
  String get backgroundImageLabel => _t('主页与界面背景图', 'App Background Image');
  String get backgroundImageHint => _t(
    '支持本地 PNG / JPG / WebP 图片，自动适配窗口与手机屏幕',
    'Supports local PNG / JPG / WebP images across desktop and mobile',
  );
  String get pickBackgroundImage => _t('选择图片', 'Choose Image');
  String get clearBackgroundImage => _t('移除背景图', 'Clear');
  String get backgroundBlurLabel => _t('背景模糊度', 'Background Blur');
  String get backgroundDimLabel => _t('背景压暗遮罩', 'Background Dim');
  String get glassBlurLabel => _t('毛玻璃模糊强度', 'Glass Blur');
  String get glassOpacityLabel => _t('卡片不透明度', 'Surface Opacity');
  String get radiusMdLabel => _t('控件圆角', 'Corner Radius');
  String get coverRadiusLabel => _t('专辑封面圆角', 'Cover Radius');

  String get cardAccentTitle => _t('主题色与明暗', 'Accent Color & Mode');
  String get accentSwatchesLabel => _t('基础主题色', 'Base Swatches');
  String get accentCustomLabel => _t('更多精选色', 'Curated Accents');
  String get accentOverrideHint => _t(
    '点击任意色块即可立即覆盖当前主题色',
    'Select any color to immediately override the active theme accent',
  );
  String get followThemeAccent => _t('跟随主题默认色', 'Follow Theme Default');
  String get dynamicPaletteLabel => _t('封面动态取色', 'Dynamic Cover Palette');
  String get dynamicPaletteHint => _t(
    '播放时自动提取专辑封面主色调作为界面点缀色',
    'Extract dominant accent color from the playing track cover',
  );
  String get reducedBlurLabel => _t('低功耗模糊模式', 'Reduced Blur Mode');
  String get reducedBlurHint => _t(
    '关闭实时高斯模糊以降低 GPU 占用并延长续航',
    'Disable real-time Gaussian blur to lower GPU usage',
  );

  String get cardFontsTitle => _t('字体设置（支持中英文全替换）', 'Fonts (Full Latin & CJK)');
  String get uiFontLabel => _t('界面主字体', 'UI Primary Font');
  String get uiCjkFontLabel => _t('界面中文字体（CJK 回落）', 'UI Chinese / CJK Font');
  String get lyricsFontLabel => _t('歌词主字体', 'Lyrics Primary Font');
  String get lyricsCjkFontLabel =>
      _t('歌词中文字体（CJK 回落）', 'Lyrics Chinese / CJK Font');
  String get pickFontFile => _t('导入 .ttf/.otf/.ttc', 'Load .ttf/.otf/.ttc');
  String get resetFont => _t('恢复默认', 'Reset');
  String get fontLoadFailed => _t(
    '字体加载失败，请确认文件为有效的 .ttf / .otf / .ttc',
    'Failed to load font (.ttf/.otf/.ttc)',
  );
  String get lyricsBackgroundLabel =>
      _t('歌词界面专属背景图', 'Lyrics Screen Background');
  String get lyricsBackgroundHint => _t(
    '仅应用于正在播放页与歌词页，不影响主界面',
    'Applies only to Now Playing & Lyrics without affecting the main UI',
  );
  String get themeFullPresetsLabel =>
      _t('总主题预设（同时应用到界面与歌词）', 'Full Themes (Apply to UI & Lyrics)');
  String get themeUiSlotLabel => _t('界面主题槽（仅覆盖主界面与控件）', 'UI Theme Slot');
  String get themeUiSlotHint => _t(
    '只修改按钮、卡片、导航栏、配色与界面字体，不影响歌词页',
    'Only changes buttons, cards, navigation, palette, and UI fonts',
  );
  String get themeLyricsSlotLabel =>
      _t('歌词界面主题槽（仅覆盖播放页与歌词）', 'Lyrics Theme Slot');
  String get themeLyricsSlotHint => _t(
    '独立控制播放页背景、配色、黑胶/沉浸布局、进度条与歌词字体',
    'Independently controls Now Playing backdrop, colors, layout, scrubber, and lyrics fonts',
  );
  String get resetUiTheme => _t('重置界面主题', 'Reset UI');
  String get resetLyricsTheme => _t('重置歌词主题', 'Reset Lyrics');
  String get exportUiTheme => _t('仅导出界面主题', 'Export UI Only');
  String get exportLyricsTheme => _t('仅导出歌词主题', 'Export Lyrics Only');
  String get exportFullTheme => _t('导出总主题（全部）', 'Export Full Theme');
  String fontLoadedToast(String name) =>
      _t('已加载字体：$name', 'Loaded font: $name');
  String get fontPresetCustom => _t('自定义字体', 'Custom Font');

  String get cardLyricsTitle => _t('歌词与排版', 'Lyrics & Layout');
  String get lyricsAlignLabel => _t('歌词对齐', 'Lyrics Alignment');
  String get lyricsAlignLeft => _t('左对齐', 'Left');
  String get lyricsAlignCenter => _t('居中', 'Center');
  String get lyricsAlignRight => _t('右对齐', 'Right');
  String get lyricsFontSizeLabel => _t('歌词字号', 'Lyrics Font Size');
  String get lyricsLineHeightLabel => _t('歌词行高', 'Lyrics Line Height');
  String get inactiveLyricsBlurLabel => _t('非当前行模糊', 'Inactive Lyrics Blur');
  String get compactTrackListLabel => _t('紧凑歌单行距', 'Compact Track List');
  String get showSidebarLabel => _t('显示左侧导航栏', 'Show Sidebar');
  String get cardShapeLayoutTitle => _t('形状与布局', 'Shape & Layout');
  String get shapeStyleLabel => _t('圆角轮廓风格', 'Corner Shape Style');
  String get shapeSquircle => _t('超椭圆', 'Squircle');
  String get shapeRounded => _t('标准圆角', 'Rounded');
  String get shapeSharp => _t('锐利直角', 'Sharp');
  String get shapePill => _t('胶囊圆润', 'Pill');
  String get radiusScaleLabel => _t('全局圆角缩放', 'Radius Scale');
  String get surfaceOpacityLabel => _t('全局表面不透明度', 'Global Surface Opacity');
  String get borderWidthLabel => _t('全局边框宽度', 'Border Width');
  String get sidebarStyleLabel => _t('侧边栏样式', 'Sidebar Style');
  String get sidebarRail => _t('标准边栏', 'Rail');
  String get sidebarFloating => _t('悬浮胶囊', 'Floating');
  String get sidebarCompact => _t('紧凑窄栏', 'Compact');
  String get sidebarHidden => _t('隐藏', 'Hidden');
  String get miniPlayerStyleLabel => _t('迷你播放条样式', 'Mini Player Style');
  String get miniPlayerFloating => _t('悬浮', 'Floating');
  String get miniPlayerDocked => _t('贴底通栏', 'Docked');
  String get miniPlayerCompact => _t('紧凑', 'Compact');
  String get mobileNavStyleLabel => _t('手机底栏样式', 'Mobile Nav Style');
  String get mobileNavDocked => _t('贴底', 'Docked');
  String get mobileNavFloating => _t('悬浮胶囊', 'Floating');
  String get nowPlayingLayoutLabel => _t('播放页布局', 'Now Playing Layout');
  String get npLayoutClassic => _t('经典', 'Classic');
  String get npLayoutCentered => _t('居中', 'Centered');
  String get npLayoutVinyl => _t('黑胶', 'Vinyl');
  String get npLayoutImmersive => _t('沉浸', 'Immersive');
  String get scrubberStyleLabel => _t('进度条样式', 'Scrubber Style');
  String get scrubberBar => _t('经典条', 'Bar');
  String get scrubberPill => _t('发光胶囊', 'Pill');
  String get scrubberThin => _t('极细线', 'Thin');
  String get lyricHighlightLabel => _t('当前歌词高亮', 'Lyric Highlight');
  String get lyricHighlightStandard => _t('标准', 'Standard');
  String get lyricHighlightGlow => _t('柔光', 'Glow');
  String get lyricHighlightAccent => _t('主题色', 'Accent');
  String get fontScaleLabel => _t('全局字号缩放', 'Global Font Scale');
  String get motionSpeedLabel => _t('动画速度', 'Motion Speed');
  String get cardTypographyMotionTitle => _t('排版与动效', 'Typography & Motion');
  String get themeSchemaV3Badge => _t('v3 全域主题', 'v3 Full Theme');

  // ───── Appearance — Tier 2 (Advanced Theme Packages) ─────
  String get safeModeBanner => _t(
    '安全模式已激活：已回退至默认主题，确认安全后可重新选择主题。',
    'Safe mode active: reverted to the default theme until you choose another.',
  );
  String contrastWarningPrefix(String detail) =>
      _t('对比度警告：$detail', 'Contrast warning: $detail');
  String get builtinPresetsLabel => _t('内置主题预设', 'Built-in Presets');
  String get importThemePackage => _t('导入 .ypmtheme 主题包', 'Import .ypmtheme');
  String get exportCurrentTheme =>
      _t('导出当前外观为 .ypmtheme', 'Export as .ypmtheme');
  String get resetAllAppearance => _t('恢复全部默认外观', 'Reset All Defaults');
  String get themePackageActive => _t('当前使用', 'Active');
  String themeImportSuccess(String name) =>
      _t('已导入主题：$name', 'Imported theme: $name');
  String themeImportFailed(String err) =>
      _t('主题导入失败：$err', 'Theme import failed: $err');
  String themeExportSuccess(String path) =>
      _t('已导出主题包：$path', 'Exported theme to: $path');
  String themeExportFailed(String err) =>
      _t('主题导出失败：$err', 'Theme export failed: $err');
  String get exportThemeDialogTitle => _t('导出主题包', 'Export Theme Package');
  String get exportThemeDefaultName => _t('我的自定义外观', 'My Custom Look');

  // ───── Connect Settings ─────
  String get connectTitle => _t('跨设备 Connect', 'Cross-Device Connect');
  String get connectSubtitle => _t(
    '局域网自动发现与 Spotify Connect 式接力播放。首次配对输入一次 6 位 PIN 码后自动记住设备。',
    'LAN auto-discovery and Spotify Connect-style handoff. Pair once with a 6-digit PIN to remember devices.',
  );
  String get connectStatusCardTitle => _t('服务与本机信息', 'Service & This Device');
  String get connectEnableLabel =>
      _t('启用 Connect 接力服务', 'Enable Connect Service');
  String get connectEnableHint => _t(
    '允许同局域网已配对设备控制与接力播放',
    'Allow paired devices on the same LAN to control and hand off playback',
  );
  String get connectDeviceNameLabel => _t('本机设备名', 'Device Name');
  String get connectPortLabel => _t('监听端口', 'Listen Port');
  String get connectAutoDiscoverLabel => _t('局域网自动发现', 'LAN Auto-Discovery');
  String get connectStatusRunning => _t('运行中', 'Running');
  String get connectStatusStopped => _t('已停止', 'Stopped');
  String get connectThisAddress => _t('本机地址', 'Local Address');
  String get connectFingerprint => _t('证书指纹', 'Cert Fingerprint');
  String get connectPairedCardTitle => _t('已记住的设备', 'Remembered Devices');
  String get connectNearbyCardTitle => _t('局域网发现的设备', 'Nearby Devices');
  String get connectEmptyPaired => _t('尚未配对任何设备', 'No paired devices yet');
  String get connectEmptyNearby => _t(
    '暂未发现其他在线设备，请确认两端处于同一局域网并已开启 Connect。',
    'No nearby devices found yet. Ensure both devices are on the same LAN with Connect enabled.',
  );
  String get connectManualCardTitle => _t('手动添加设备', 'Manual Pair');
  String get connectManualHint => _t(
    '当路由器隔离 mDNS/UDP 广播时，可输入对方的 IP 地址与端口直接配对。',
    'If your router blocks LAN broadcast, enter the peer IP and port directly.',
  );
  String get connectManualHostPlaceholder =>
      _t('IP 或主机名，例如 192.168.1.20', 'IP or host, e.g. 192.168.1.20');
  String get connectManualPortPlaceholder => _t('端口', 'Port');
  String get connectManualConnectBtn => _t('发起配对', 'Pair Device');
  String get connectPinTitle => _t('Connect 配对确认', 'Connect Pairing Request');
  String connectPinBody(String peerName) => _t(
    '设备「$peerName」请求配对，请在对方设备上输入此 6 位 PIN 码：',
    'Device "$peerName" wants to pair. Enter this 6-digit PIN on the other device:',
  );
  String get connectInputPinPlaceholder =>
      _t('输入 6 位数字 PIN', 'Enter 6-digit PIN');
  String connectConnectingTo(String name) =>
      _t('连接到「$name」', 'Connect to "$name"');
  String get connectSwitchOutput => _t('切换至此设备播放', 'Transfer playback here');
  String get connectStopRemote => _t('切回本机播放', 'Play on this device');
  String connectActiveOn(String name) => _t('正在 $name 播放', 'Playing on $name');
  String get connectForgetDevice => _t('移除设备', 'Forget');
  String get connectCopyLogs => _t('复制诊断日志', 'Copy Diagnostics');
  String get connectLogsCardTitle => _t('诊断与日志', 'Diagnostics & Logs');
  String get connectCopiedToast => _t('已复制到剪贴板', 'Copied to clipboard');
  String get connectSelfLoopbackBtn => _t('本机健康检查', 'Loopback Health Check');
  String get connectModalTitle => _t('Connect 设备', 'Connect Devices');
  String get connectRemoteFallback => _t('远端设备', 'Remote device');
  String get connectThisDeviceShort => _t('本机', 'This device');
  String connectConnectedTo(String name) =>
      _t('已连接至「$name」', 'Connected to "$name"');
  String get connectSwitchBackShort => _t('切回本机', 'Switch back');
  String get connectSwitchOutputTooltip => _t('切换输出设备', 'Switch output device');
  String get connectButtonTooltip =>
      _t('Connect 设备接力与遥控', 'Connect device handoff & remote');
  String get connectSyncingQueue => _t('正在同步远端队列…', 'Syncing remote queue…');
  String get connectPinRefresh => _t('刷新 PIN', 'Refresh PIN');
  String get connectPinReject => _t('拒绝', 'Reject');
  String get connectPinSending =>
      _t('正在向对方屏幕发送配对请求…', 'Sending pairing request…');
  String get connectPinGuide => _t(
    '请在对方屏幕上查看弹出的 6 位 PIN 码并输入（只需配对一次，以后自动记住）：',
    'Enter the 6-digit PIN shown on the other device (pair once, remembered forever):',
  );
  String connectPinTriggerFailed(String err) =>
      _t('无法触发对方弹窗：$err', 'Failed to prompt peer: $err');
  String get connectPinInvalid =>
      _t('PIN 码无效或已过期，请核对后重试', 'Invalid or expired PIN. Check and retry.');
  String get connectPairingProgress => _t('配对中…', 'Pairing…');
  String get connectResendPrompt => _t('重新发送弹窗', 'Resend prompt');
  String get connectBackToList => _t('返回设备列表', 'Back to devices');
  String connectThisDeviceRow(String name) =>
      _t('本机 · $name', 'This device · $name');
  String get connectTapToSwitchBack =>
      _t('点击将播放切回本机', 'Tap to play on this device');
  String get connectCurrentPlayingHere =>
      _t('当前输出 · 正在本机播放', 'Active output · Playing here');
  String get connectCurrentReady => _t('当前输出 · 就绪', 'Active output · Ready');
  String get connectEnableBtn => _t('开启', 'Enable');
  String get connectL3Notice => _t(
    '正在播放 L3 远端本地无损串流：源设备休眠或退出将中断音频流。',
    'Playing L3 local lossless stream: sleeping or closing the source device interrupts playback.',
  );
  String get connectVolumeLabel => _t('音量', 'Volume');
  String get connectPrevLabel => _t('上一首', 'Previous');
  String get connectNextLabel => _t('下一首', 'Next');
  String get connectPlayLabel => _t('播放', 'Play');
  String get connectPauseLabel => _t('暂停', 'Pause');
  String get connectCurrentOutputDevice => _t('当前输出设备', 'Active output device');
  String get connectConnectedTapSwitch =>
      _t('已连接 · 点击切换到此设备播放', 'Connected · Tap to transfer playback');
  String get connectOnlineTapSwitch =>
      _t('局域网在线 · 点击一键切换', 'Online on LAN · Tap to switch');
  String get connectOffline => _t('离线', 'Offline');
  String get connectDisconnect => _t('断开', 'Disconnect');
  String get connectForgetShort => _t('忘记', 'Forget');
  String get connectDiscoveryOffHint => _t(
    '局域网发现未开启，点击上方「开启」后会自动搜索同一 Wi-Fi 下的设备。',
    'LAN discovery is off. Tap "Enable" above to find devices on the same Wi-Fi.',
  );
  String get connectSearchingLan => _t(
    '正在局域网搜索设备… 请确保电脑和手机在同一 Wi-Fi 并已打开本应用。',
    'Searching LAN… Make sure both devices are on the same Wi-Fi with the app open.',
  );
  String get connectFirstPairPinHint => _t(
    '首次连接需在对方查看 6 位 PIN 码',
    'First pairing requires the 6-digit PIN from the peer',
  );
  String get connectMoreSettingsHint => _t(
    '跨网 / Tailscale / 二维码与网络诊断请前往「设置 → Connect」',
    'For remote IP / Tailscale / QR / diagnostics, open Settings → Connect',
  );
  String connectRememberedToast(String name) =>
      _t('已记住设备 $name', 'Remembered device $name');
  String get defaultThemeLabel => _t('默认主题', 'Default');
  String get folderActionPlay => _t('播放', 'Play');
  String get folderActionShuffle => _t('随机', 'Shuffle');
  String get connectQrHint =>
      _t('对准桌面端 Connect 二维码', 'Align with desktop Connect QR code');

  // ───── Folder Library ─────
  String get folderLibraryTitle => _t('本地文件夹音乐', 'Local Folder Music');
  String get folderLibraryAdd => _t('添加文件夹', 'Add Folder');
  String get folderLibraryRescan => _t('重新扫描', 'Rescan');
  String get folderLibraryEmpty => _t(
    '尚未添加任何本地音乐文件夹。点击「添加文件夹」开始扫描 FLAC / MP3 / M4A / OGG / WAV。',
    'No local folders added yet. Click "Add Folder" to scan FLAC / MP3 / M4A / OGG / WAV.',
  );
  String folderLibraryTrackCount(int n) => _t('共 $n 首曲目', '$n tracks');
  String get folderLibraryPlayAll => _t('播放全部', 'Play All');
  String get folderLibrarySearchHint =>
      _t('筛选本地曲目...', 'Filter local tracks...');
  String get folderLibraryNoMatch => _t('没有匹配的曲目', 'No matching tracks');

  // ───── Plugin Safety & Extended Permissions ─────
  String get pluginSafeModeTitle => _t('插件安全模式', 'Plugin Safe Mode');
  String get pluginSafeModeHint => _t(
    '一键停用所有第三方插件与自定义插槽（不会删除插件或配置），用于排查异常或保障安全。',
    'Temporarily disable all third-party plugins and custom slots without deleting data.',
  );
  String get pluginSafeModeActiveBadge => _t('安全模式已开启', 'Safe Mode ON');
  String get pluginRiskLow => _t('低风险', 'Low Risk');
  String get pluginRiskMedium => _t('中风险', 'Medium Risk');
  String get pluginRiskHigh => _t('高风险', 'High Risk');
  String get pluginRiskBannerWildcard => _t(
    '高风险警告：该插件申请了通配符 (*) 网络权限，可访问任意外部域名，请仅在信任来源时安装。',
    'High risk: this plugin requests wildcard (*) network access to any domain. Only install from trusted authors.',
  );
  String get pluginRiskBannerProcess => _t(
    '高风险警告：该插件申请了本地进程执行权限，请务必保持谨慎并可在安装后随时关闭。',
    'High risk: this plugin requests local process execution. Keep it disabled unless required and trusted.',
  );
  String get pluginPermRuntimeTitle => _t('运行时权限开关', 'Runtime Permissions');
  String get pluginPermNetworkToggle => _t('允许网络请求', 'Allow Network');
  String get pluginPermPlayerControl => _t('播放控制', 'Playback Control');
  String get pluginPermPlayerControlDetail => _t(
    '允许插件触发播放、暂停、切歌、跳转进度与音量调整',
    'Allow plugin to trigger play, pause, skip, seek, and volume changes',
  );
  String get pluginPermPlayerQueue => _t('读取播放队列', 'Read Playback Queue');
  String get pluginPermPlayerQueueDetail => _t(
    '允许插件读取当前播放列表中的歌曲摘要信息',
    'Allow plugin to inspect summary metadata of the current queue',
  );
  String get pluginPermUiSlots => _t('声明式界面插槽', 'Declarative UI Slots');
  String get pluginPermUiSlotsDetail => _t(
    '允许插件在首页卡片、播放页信息条或右键菜单中注入安全 JSON 项',
    'Allow plugin to register safe JSON cards, banner text, or menu actions',
  );
  String get pluginPermThemeRead => _t('读取主题令牌', 'Read Theme Tokens');
  String get pluginPermThemeReadDetail => _t(
    '允许插件读取当前深浅模式、主色调与基础字号设置',
    'Allow plugin to read current theme mode, accent color, and base sizing',
  );
  String get pluginPermThemeOverride => _t('主题样式微调', 'Theme Token Overrides');
  String get pluginPermThemeOverrideDetail => _t(
    '允许插件提交受边界限制的主题色/圆角/毛玻璃微调参数',
    'Allow plugin to submit clamped accent, radius, or blur overrides',
  );
  String get pluginHomeCardsTitle => _t('插件扩展卡片', 'Plugin Widgets');

  // ───── Pro Audio, PEQ & Signal Path (v1.3.0) ─────
  String get proAudioSectionTitle => _t('专业音频与输出', 'Pro Audio & Output');
  String get audioOutputDeviceLabel => _t('输出设备', 'Output Device');
  String get audioSystemDefaultDevice => _t('系统默认设备', 'System Default');
  String get audioRefreshDevices => _t('刷新设备', 'Refresh Devices');
  String get audioExclusiveModeLabel =>
      _t('独占模式 (WASAPI / CoreAudio)', 'Exclusive Mode (WASAPI / CoreAudio)');
  String get audioExclusiveModeHint => _t(
    '绕过系统混音器以降低重采样与延迟；默认保留 EQ 与音量保护',
    'Bypass the OS mixer to avoid resampling; keeps EQ & volume protection by default',
  );
  String get audioExclusiveFallbackNotice => _t(
    '独占模式开启失败，已自动回退到共享模式',
    'Exclusive mode failed to engage; safely fell back to shared mode',
  );
  String get audioBitPerfectLabel =>
      _t('纯直通 Bit-Perfect 模式', 'Bit-Perfect Mode');
  String get audioBitPerfectHint => _t(
    '开启后绕过 EQ、PEQ 与 ReplayGain，仅在独占模式下实现真正比特直通',
    'Bypasses EQ, PEQ, and ReplayGain; achieves true bit-perfect output with exclusive mode',
  );
  String get audioVolumeCeilingLabel =>
      _t('最大音量保护上限', 'Volume Protection Ceiling');
  String get audioDeviceProfileHint => _t(
    '已按当前输出设备独立记忆 EQ、独占模式、直通与音量上限',
    'EQ, exclusive mode, bit-perfect, and volume ceiling are saved per output device',
  );
  String get peqModeLabel => _t('均衡器模式', 'Equalizer Mode');
  String get peqModeGraphic => _t('十段图形 EQ', '10-Band Graphic');
  String get peqModeParametric => _t('参数 EQ (PEQ)', 'Parametric EQ');
  String get peqEnabledLabel => _t('启用参数均衡器', 'Enable Parametric EQ');
  String get peqAddBand => _t('添加频段', 'Add Band');
  String get peqImportAutoEq => _t('导入 AutoEQ', 'Import AutoEQ');
  String get peqAutoEqTitle =>
      _t('导入 AutoEQ / EqualizerAPO 配置', 'Import AutoEQ / EqualizerAPO');
  String get peqAutoEqHint => _t(
    '粘贴标准 ParametricEQ.txt 文本（支持 Preamp 与 Filter PK/LSC/HSC/LP/HP）',
    'Paste ParametricEQ.txt text (supports Preamp and PK/LSC/HSC/LP/HP filters)',
  );
  String peqAutoEqImported(int count) =>
      _t('已导入 $count 个参数频段', 'Imported $count parametric bands');
  String get peqAutoPreampLabel => _t('自动前置衰减防削波', 'Auto Preamp & Clip Guard');
  String get peqClipProtectionLabel => _t('削波保护', 'Clip Protection');
  String get peqFilterTypePeaking => _t('峰值 PK', 'Peaking');
  String get peqFilterTypeLowShelf => _t('低架 LS', 'Low Shelf');
  String get peqFilterTypeHighShelf => _t('高架 HS', 'High Shelf');
  String get peqFilterTypeLowPass => _t('低通 LP', 'Low Pass');
  String get peqFilterTypeHighPass => _t('高通 HP', 'High Pass');
  String get peqPreampLabel => _t('前置增益', 'Preamp');
  String get peqFreqLabel => _t('频率 Hz', 'Freq Hz');
  String get peqGainLabel => _t('增益 dB', 'Gain dB');
  String get peqQLabel => _t('Q 值', 'Q');
  String get peqBandLimitReached => _t('最多支持 32 个频段', 'Maximum 32 bands');
  String get signalPathTitle => _t('信号链 (Signal Path)', 'Signal Path');
  String get signalPathStageSource => _t('音源', 'Source');
  String get signalPathStageDecode => _t('解码', 'Decode');
  String get signalPathStageDsp => _t('音效处理', 'DSP');
  String get signalPathStageResample => _t('重采样', 'Resample');
  String get signalPathStageOutput => _t('输出', 'Output');
  String get signalPathBitPerfectBadge => _t('比特直通', 'Bit-Perfect');
  String get signalPathLosslessBadge => _t('无损', 'Lossless');
  String get signalPathEnhancedBadge => _t('DSP 增强', 'Enhanced');
  String get signalPathStandardBadge => _t('标准输出', 'Standard');
  String get signalPathActiveDevice => _t('当前设备', 'Device');
  String get signalPathVolume => _t('输出音量', 'Volume');

  // ───── Desktop Lyrics, Mini-Player & Command Palette (v1.3.0) ─────
  String get desktopLyricsTitle => _t('桌面悬浮歌词', 'Desktop Lyrics');
  String get desktopLyricsShow => _t('显示悬浮歌词', 'Show Desktop Lyrics');
  String get desktopLyricsHide => _t('隐藏悬浮歌词', 'Hide Desktop Lyrics');
  String get desktopLyricsLock => _t('锁定点击穿透', 'Lock Click-Through');
  String get desktopLyricsUnlock => _t('解锁拖动', 'Unlock Dragging');
  String get desktopLyricsLockedBadge => _t('已锁定', 'Locked');
  String get desktopLyricsFontSizeLabel => _t('悬浮歌词字号', 'Lyrics Font Size');
  String get desktopLyricsTranslationLabel => _t('显示双语译文', 'Show Translation');
  String get desktopLyricsSupportedPlatforms => _t(
    '独立透明置顶悬浮歌词目前支持 Windows 和 macOS',
    'Standalone floating lyrics are available on Windows and macOS',
  );
  String get miniPlayerTitle => _t('迷你播控窗', 'Mini-Player');
  String get miniPlayerEnter => _t('切换到迷你窗', 'Switch to Mini-Player');
  String get miniPlayerExit => _t('恢复主窗口', 'Restore Full Window');
  String get miniPlayerPin => _t('窗口置顶', 'Always on Top');
  String get commandPaletteTitle => _t('命令面板', 'Command Palette');
  String get commandPalettePlaceholder => _t(
    '搜索播放控制、输出设备、EQ、悬浮歌词、页面…',
    'Search playback, audio devices, EQ, lyrics, pages…',
  );
  String get commandPaletteEmpty => _t('没有匹配的命令', 'No matching commands');
  String get commandPaletteCatPlayback => _t('播放控制', 'Playback');
  String get commandPaletteCatAudio => _t('专业音频', 'Pro Audio');
  String get commandPaletteCatWindow => _t('窗口与歌词', 'Window & Lyrics');
  String get commandPaletteCatNav => _t('页面导航', 'Navigation');
  String get commandTogglePlay => _t('播放 / 暂停', 'Play / Pause');
  String get commandNextTrack => _t('下一首', 'Next Track');
  String get commandPrevTrack => _t('上一首', 'Previous Track');
  String get commandToggleShuffle => _t('切换随机播放', 'Toggle Shuffle');
  String get commandCycleRepeat => _t('切换循环模式', 'Cycle Repeat Mode');
  String get commandToggleLike => _t('喜欢 / 取消喜欢', 'Toggle Like');
  String get commandToggleEq => _t('开关均衡器', 'Toggle Equalizer');
  String get commandToggleExclusive => _t('开关独占模式', 'Toggle Exclusive Mode');
  String get commandToggleBitPerfect => _t('开关纯直通模式', 'Toggle Bit-Perfect');
  String get commandOpenSignalPath => _t('查看信号链', 'Open Signal Path');
  String get commandSwitchDevicePrefix => _t('切换输出设备：', 'Switch Output: ');
  String get commandNavNowPlaying => _t('打开正在播放', 'Open Now Playing');
  String get commandNavHome => _t('前往首页', 'Go to Home');
  String get commandNavLibrary => _t('前往音乐库', 'Go to Library');
  String get commandNavSettings => _t('打开设置', 'Open Settings');
  String get commandNavAppearance => _t('外观与主题', 'Appearance & Themes');
  String get commandNavConnect => _t('Connect 设备接力', 'Connect Devices');
  String get commandNavPlugins => _t('插件管理', 'Plugins');
  String get explicitBadgeTooltip => _t('含敏感内容 (Explicit)', 'Explicit Content');

  // Command palette localized search keywords (keeps extension UI free of hardcoded CJK).
  String get kwPlayPause => _t('play pause toggle 播放 暂停', 'play pause toggle');
  String get kwNext => _t('next skip 下一首', 'next skip');
  String get kwPrev => _t('prev previous back 上一首', 'prev previous back');
  String get kwShuffle => _t('shuffle random 随机', 'shuffle random');
  String get kwRepeat => _t('repeat loop 循环', 'repeat loop');
  String get kwLike => _t('like heart fav 喜欢 收藏', 'like heart fav');
  String get kwEq => _t('eq equalizer 均衡器', 'eq equalizer');
  String get kwExclusive =>
      _t('exclusive wasapi coreaudio 独占', 'exclusive wasapi coreaudio');
  String get kwBitPerfect =>
      _t('bit perfect bitperfect 直通', 'bit perfect bitperfect');
  String get kwSignalPath => _t(
    'signal path lossless sample rate 信号链 采样率',
    'signal path lossless sample rate',
  );
  String get kwOutputDevice => _t(
    'output device audio dac speaker 输出 设备',
    'output device audio dac speaker',
  );
  String get kwDesktopLyrics =>
      _t('lyrics overlay desktop 歌词 悬浮', 'lyrics overlay desktop');
  String get kwDesktopLyricsLock =>
      _t('lyrics lock click through 锁定 穿透', 'lyrics lock click through');
  String get kwMiniPlayer =>
      _t('mini compact window 迷你 小窗', 'mini compact window');
  String get kwNavNowPlaying =>
      _t('now playing lyrics 正在播放', 'now playing lyrics');
  String get kwNavHome => _t('home discover 首页', 'home discover');
  String get kwNavLibrary =>
      _t('library playlist album 音乐库 歌单', 'library playlist album');
  String get kwNavSettings =>
      _t('settings preferences 设置', 'settings preferences');
  String get kwNavAppearance =>
      _t('theme appearance font 外观 主题 字体', 'theme appearance font');
  String get kwNavConnect =>
      _t('connect handoff device 设备 接力', 'connect handoff device');
  String get kwNavPlugins => _t('plugin extension 插件', 'plugin extension');

  // Lyrics management (v1.4.0)
  String get lyricsManagement => _t('歌词管理', 'Lyrics Management');
  String get lyricsOffset => _t('歌词时间偏移', 'Lyrics Timing Offset');
  String get lyricsOffsetReset => _t('重置偏移', 'Reset Offset');
  String lyricsOffsetValue(int ms) {
    if (ms == 0) return '0.0s';
    final sec = (ms / 1000).toStringAsFixed(1);
    return ms > 0 ? '+${sec}s' : '${sec}s';
  }

  String lyricsOffsetMinus(String label) => _t('提前 $label', 'Earlier $label');
  String lyricsOffsetPlus(String label) => _t('延后 $label', 'Later $label');
  String get lyricsDisplayMode => _t('译文显示', 'Translation Display');
  String get lyricsModeOriginal => _t('仅原文', 'Original Only');
  String get lyricsModeBoth => _t('双语显示', 'Bilingual');
  String get lyricsModeTrans => _t('仅译文', 'Translation Only');
  String get lyricsSource => _t('歌词来源', 'Lyrics Source');
  String get lyricsSourceAuto => _t('自动（跟随音源）', 'Auto (Track Source)');
  String get lyricsReload => _t('重新加载歌词', 'Reload Lyrics');
  String get lyricsReloaded => _t('正在重新加载歌词…', 'Reloading lyrics…');
  String get lyricsCopy => _t('复制完整歌词', 'Copy Lyrics');
  String get lyricsCopied => _t('歌词已复制', 'Lyrics copied');
  String get lyricsEmptyCopy => _t('当前没有可复制的歌词', 'No lyrics to copy');
  String get lyricsAppearance => _t('歌词调节面板…', 'Lyrics Controls…');
  String get lyricsAppearanceTitle => _t('歌词管理与外观', 'Lyrics & Appearance');
  String get lyricsFontSize => _t('歌词字号', 'Font Size');
  String get lyricsAlignment => _t('对齐方式', 'Alignment');
  String get lyricsBlur => _t('非当前行模糊', 'Inactive Line Blur');
  String get lyricsResetAppearance => _t('恢复默认外观', 'Reset Style');
  String get desktopLyricsToggle => _t('桌面悬浮歌词', 'Desktop Lyrics Overlay');
  String get addCurrentToPlaylist => _t('加入歌单', 'Add to Playlist');
  String get signalPathLabel => _t('信号链', 'Signal Path');

  // Playlist & queue management (v1.4.0)
  String get newPlaylist => _t('新建歌单', 'New Playlist');
  String get newPlaylistTitle => _t('新建歌单', 'New Playlist');
  String get newPlaylistPlaceholder => _t('歌单名称', 'Playlist name');
  String get batchSelect => _t('多选', 'Select');
  String batchSelectedCount(int n) => _t('已选 $n 首', '$n selected');
  String get batchSelectAll => _t('全选', 'All');
  String get batchClearSelection => _t('取消', 'Clear');
  String get batchPlayNext => _t('下一首播放', 'Play Next');
  String get batchAddToQueue => _t('加入队列', 'Add to Queue');
  String get batchAddToPlaylist => _t('加入歌单', 'Add to Playlist');
  String get batchRemoveFromPlaylist => _t('移除', 'Remove');
  String get batchDone => _t('完成', 'Done');
  String batchAddedToQueue(int n) =>
      _t('已将 $n 首歌曲加入队列', 'Added $n tracks to queue');
  String batchAddedToPlaylist(int n, String name) =>
      _t('已添加 $n 首歌曲到「$name」', 'Added $n tracks to "$name"');
  String batchRemovedFromPlaylist(int n) =>
      _t('已从歌单移除 $n 首歌曲', 'Removed $n tracks from playlist');
  String get batchNoEditablePlaylist =>
      _t('当前音源没有可添加的自建歌单', 'No editable playlists on this source');
  String get saveQueueAsPlaylist => _t('存为歌单', 'Save as Playlist');
  String get saveQueueAsPlaylistTitle =>
      _t('将当前队列存为歌单', 'Save Queue as Playlist');
  String queueSavedAsPlaylist(String name) =>
      _t('已存为歌单「$name」', 'Saved queue as "$name"');
  String get queueLocateCurrent => _t('定位当前', 'Locate Current');
  String get queueClear => _t('清空队列', 'Clear Queue');
  String get queueCleared => _t('队列已清空', 'Queue cleared');
  String get queueEmptyCannotSave => _t('队列为空，无法保存', 'Queue is empty');
  String get removeFromQueue => _t('从队列移除', 'Remove from queue');
  String get localPlaylistNoEditableSource =>
      _t('当前音源不支持创建歌单', 'This source does not support playlists');
  String get playlistCreatedLocal => _t('本地歌单', 'Local Playlist');
  String get playlistUpdatedToast => _t('歌单已更新', 'Playlist updated');
  String get playlistReorderHint => _t('拖拽手柄可调整顺序', 'Drag handle to reorder');

  // Updater diagnostics (v1.4.0)
  String get updateCheckRateLimited =>
      _t('请求受限（GitHub API 限流），请稍后重试', 'Rate limited by GitHub API');
  String updateCheckFailedDetail(String reason) =>
      _t('检查更新失败：$reason', 'Update check failed: $reason');

  // Desktop lyrics card, styles, karaoke & EQ upgrade (v1.5.0)
  String get desktopLyricsStyle => _t('悬浮样式', 'Overlay Style');
  String get desktopLyricsStyleClassic => _t('经典歌词', 'Classic Lyrics');
  String get desktopLyricsStyleCard => _t('封面卡片', 'Cover Card');
  String get desktopLyricsOpacity => _t('背景透明度', 'Background Opacity');
  String get lyricsSimulateKaraoke => _t('普通歌词平滑扫过', 'Smooth LRC Sweep');
  String get lyricsSimulateKaraokeHint =>
      _t('无逐字时间戳时按行时长模拟逐字染色', 'Simulate word sweep on line-timed LRC');
  String eqPreampAuto(double db) => _t(
    '防削波前级：${db.toStringAsFixed(1)} dB',
    'Auto Preamp: ${db.toStringAsFixed(1)} dB',
  );
  String get eqPreampManual => _t('手动前级微调', 'Preamp Trim');
  String get eqSavePreset => _t('保存预设', 'Save Preset');
  String get eqSavePresetTitle => _t('保存为自定义预设', 'Save Custom Preset');
  String get eqPresetNamePlaceholder => _t('预设名称', 'Preset name');
  String get eqDeletePreset => _t('删除预设', 'Delete');
  String eqPresetSaved(String name) =>
      _t('已保存预设「$name」', 'Saved preset "$name"');
  String eqPresetDeleted(String name) =>
      _t('已删除预设「$name」', 'Deleted preset "$name"');
  String get eqQuickTitle => _t('10 段均衡器', '10-Band Equalizer');
  String get eqMenuLabel => _t('均衡器', 'Equalizer');
  String get eqCustomPresetsHeader => _t('我的预设', 'Saved Presets');

  // Reorganized settings tabs & fine-grained desktop lyrics (v1.6.0)
  String get settingsTabAppearance => _t('外观与主题', 'Appearance');
  String get settingsTabAudio => _t('播放与音频', 'Audio & Playback');
  String get settingsTabLyrics => _t('歌词与悬浮窗', 'Lyrics & Overlay');
  String get settingsSystemSection => _t('系统与窗口', 'System & Window');
  String get settingsColorScheme => _t('深浅外观', 'Appearance Mode');
  String get settingsInAppLyrics => _t('页内歌词', 'In-App Lyrics');
  String get connectTooltip =>
      _t('Connect 设备接力与遥控', 'Connect & Remote Control');
  String get desktopLyricsShowCover => _t('显示歌曲封面', 'Show Cover Art');
  String get desktopLyricsShowProgress => _t('显示底部进度条', 'Show Progress Bar');
  String get desktopLyricsBoldFont => _t('粗体文字', 'Bold Text');
  String get desktopLyricsTextStroke => _t('文字描边（增强对比）', 'Text Outline');
  String get desktopLyricsGlow => _t('逐字柔光效果', 'Karaoke Glow');
  String get desktopLyricsWidth => _t('悬浮窗宽度', 'Window Width');
  String get desktopLyricsWidthCompact => _t('紧凑', 'Compact');
  String get desktopLyricsWidthStandard => _t('标准', 'Standard');
  String get desktopLyricsWidthWide => _t('加宽', 'Wide');
  String get desktopLyricsColorMode => _t('配色模式', 'Color Mode');
  String get desktopLyricsFollowTheme => _t('跟随主题', 'Follow Theme');
  String get desktopLyricsCustomColors => _t('自定义配色', 'Custom Colors');
  String get desktopLyricsActiveColor => _t('已唱歌词色', 'Active Lyric Color');
  String get desktopLyricsInactiveColor => _t('未唱歌词色', 'Inactive Lyric Color');
  String get desktopLyricsBgColor => _t('背景底色', 'Background Color');
  String get desktopLyricsResetTheme => _t('重置为跟随主题', 'Reset to Theme');
  String get desktopLyricsTransparentHint =>
      _t('设为 0% 时完全透明并自动隐藏底框与阴影', '0% = fully transparent background');
  String get lyricsKaraokeAutoHint => _t(
    '有真逐字时间戳时精确逐字推进；普通 LRC 自动按字词权重模拟扫字（支持多行折行）',
    'Uses native word timings when available; simulates weighted sweep on line-timed LRC',
  );
  String get desktopLyricsOpenSettings =>
      _t('更多悬浮窗设置…', 'More Overlay Settings…');
  String get desktopLyricsElementsSection => _t('卡片元素', 'Card Elements');
  String get desktopLyricsTypographySection =>
      _t('字体与描边', 'Typography & Outline');
}
