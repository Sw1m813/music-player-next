// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ypm_extensions_core/ypm_extensions_core.dart';

import '../cache/image_cache.dart';
import '../data.dart';
import '../l10n/l10n.dart';
import '../state.dart';
import '../theme.dart';
import 'lyric_cues.dart';

/// Bridges live lyric lines, cover art and theme tokens to the native
/// Windows layered window or macOS non-activating lyrics panel.
class DesktopLyricsController extends ChangeNotifier {
  DesktopLyricsController(this.app);

  final AppState app;
  static const MethodChannel _channel = MethodChannel('sonara/desktop_lyrics');

  bool visible = false;
  bool locked = false;
  bool showTranslation = true;
  bool showCover = true;
  bool showProgress = true;
  bool boldFont = true;
  bool textStroke = true;
  double fontSize = 28.0;
  double widthScale = 1.0;
  double windowScale = 1.0;

  /// Null means "follow active theme's style (defaulting to card)".
  ThemeDesktopLyricsStyle? userStyleOverride;

  /// Null means "follow active theme's opacity".
  double? userOpacityOverride;

  /// Null means "follow active theme's glow setting".
  bool? glowOverride;

  /// When true, custom ARGB colors below override the active theme colors.
  bool customColorsEnabled = false;
  int? customActiveColor;
  int? customInactiveColor;
  int? customBgColor;

  bool _attached = false;
  bool _disposed = false;
  bool _prefsLoaded = false;
  String _lastPrimary = '';
  String _lastTranslation = '';
  String _lastSubtitle = '';
  bool _lastPlaying = false;
  double _lastSongProg = -1.0;
  double _lastKaraokeProg = -2.0;
  String _lastCoverKey = '';
  int _coverGen = 0;
  DateTime _lastPosPushAt = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastThemeRev = -1;
  bool _lastDark = true;

  Locale? _lastLocale;
  ({LyricLine? line, String text, bool simulate, int duration})? _lastTimeline;
  int? _lastPosition;
  bool? _lastRunning;

  bool get supported => Platform.isWindows || Platform.isMacOS;
  bool get supportsResize => Platform.isMacOS;

  ThemeDesktopLyricsStyle get effectiveStyle =>
      userStyleOverride ??
      activeTheme.desktopLyricsTheme?.style ??
      ThemeDesktopLyricsStyle.card;

  double get effectiveOpacity =>
      (userOpacityOverride ??
              activeTheme.desktopLyricsTheme?.backgroundOpacity ??
              (activeTheme.isDefault ? 0.88 : activeTheme.glassOpacity))
          .clamp(0.0, 1.0);

  bool get effectiveGlow =>
      glowOverride ??
      activeTheme.desktopLyricsTheme?.glow ??
      (activeTheme.lyricHighlightStyle == ThemeLyricHighlight.glow);

  void _loadPrefs() {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    final raw = AppState.readExtPref('desktopLyrics');
    if (raw is! Map) return;
    if (raw['showTranslation'] is bool) {
      showTranslation = raw['showTranslation'] as bool;
    }
    if (raw['showCover'] is bool) showCover = raw['showCover'] as bool;
    if (raw['showProgress'] is bool) {
      showProgress = raw['showProgress'] as bool;
    }
    if (raw['boldFont'] is bool) boldFont = raw['boldFont'] as bool;
    if (raw['textStroke'] is bool) textStroke = raw['textStroke'] as bool;
    if (raw['fontSize'] is num) {
      fontSize = (raw['fontSize'] as num).toDouble().clamp(16.0, 56.0);
    }
    if (raw['widthScale'] is num) {
      widthScale = (raw['widthScale'] as num).toDouble().clamp(0.75, 1.4);
    }
    if (supportsResize) windowScale = _scale(raw['windowScale']) ?? 1.0;
    if (raw['style'] is String) {
      userStyleOverride = ThemeDesktopLyricsStyle.fromWire(
        raw['style'] as String,
      );
    }
    if (raw['opacity'] is num) {
      userOpacityOverride = (raw['opacity'] as num).toDouble().clamp(0.0, 1.0);
    }
    if (raw['glow'] is bool) glowOverride = raw['glow'] as bool;
    if (raw['customColorsEnabled'] is bool) {
      customColorsEnabled = raw['customColorsEnabled'] as bool;
    }
    if (raw['customActiveColor'] is int) {
      customActiveColor = raw['customActiveColor'] as int;
    }
    if (raw['customInactiveColor'] is int) {
      customInactiveColor = raw['customInactiveColor'] as int;
    }
    if (raw['customBgColor'] is int) {
      customBgColor = raw['customBgColor'] as int;
    }
  }

  void _persistPrefs() {
    AppState.saveExtPref('desktopLyrics', {
      'showTranslation': showTranslation,
      'showCover': showCover,
      'showProgress': showProgress,
      'boldFont': boldFont,
      'textStroke': textStroke,
      'fontSize': fontSize,
      'widthScale': widthScale,
      if (supportsResize) 'windowScale': windowScale,
      if (userStyleOverride != null) 'style': userStyleOverride!.name,
      if (userOpacityOverride != null) 'opacity': userOpacityOverride,
      if (glowOverride != null) 'glow': glowOverride,
      'customColorsEnabled': customColorsEnabled,
      if (customActiveColor != null) 'customActiveColor': customActiveColor,
      if (customInactiveColor != null)
        'customInactiveColor': customInactiveColor,
      if (customBgColor != null) 'customBgColor': customBgColor,
    });
  }

  void attach() {
    if (_attached || _disposed) return;
    _loadPrefs();
    if (!supported) return;
    _attached = true;
    _channel.setMethodCallHandler(_onNativeCall);
    app.addListener(_onAppChanged);
    app.pos.addListener(_onPositionTick);
    app.themeEngine.addListener(_onThemeChanged);
    unawaited(_syncConfig());
  }

  Future<void> _onNativeCall(MethodCall call) async {
    if (_disposed) return;
    final args = call.arguments is Map ? call.arguments as Map : const {};
    switch (call.method) {
      case 'onStateChanged':
        final nextVis = args['visible'] == true;
        final nextLock = args['locked'] == true;
        final hasSavedStyle = args['hasSavedStyle'] == true;
        final styleStr = args['style'] as String?;
        final nextStyle = styleStr != null
            ? ThemeDesktopLyricsStyle.fromWire(styleStr)
            : null;
        final opened = nextVis && !visible;
        var changed = false;
        if (nextVis != visible || nextLock != locked) {
          visible = nextVis;
          locked = nextLock;
          changed = true;
        }
        if (hasSavedStyle && nextStyle != null && nextStyle != effectiveStyle) {
          userStyleOverride = nextStyle;
          _persistPrefs();
          changed = true;
        }
        if (changed) notifyListeners();
        if (opened && Platform.isMacOS) await _syncConfig();
        if (visible && (!Platform.isMacOS || opened)) {
          unawaited(_syncCoverIfNeeded(force: opened));
          _pushCurrentLyrics(force: true);
        }
      case 'onAction':
        final action = args['action']?.toString() ?? '';
        switch (action) {
          case 'prev':
            app.prev();
          case 'togglePlay':
            app.togglePlay();
          case 'next':
            app.next();
          case 'toggleStyle':
            await toggleStyle();
        }
      case 'onResize':
        // The native panel has already applied the gesture. Do not send a
        // stale configure back while the next gesture is starting.
        if (supportsResize) _rememberScale(args['windowScale']);
      case 'onSeek':
        final fracRaw = args['fraction'];
        final frac = fracRaw is num ? fracRaw.toDouble() : null;
        if (frac != null && frac.isFinite && app.hasQueue) {
          app.seek(frac.clamp(0.0, 1.0));
        }
    }
  }

  void _onAppChanged() {
    if (!visible) return;
    // Detect dark/light swatch or theme revision changes that bypass themeEngine.
    if (app.themeRevision != _lastThemeRev ||
        P.dark != _lastDark ||
        _lastLocale != currentLocale) {
      unawaited(_syncConfig());
    }
    unawaited(_syncCoverIfNeeded());
    _pushCurrentLyrics();
  }

  void _onThemeChanged() {
    if (!visible) return;
    unawaited(_syncConfig());
    _pushCurrentLyrics(force: true);
  }

  void _onPositionTick() {
    if (!visible) return;
    final now = DateTime.now();
    // Throttle high-frequency position ticks to ~33fps; line changes bypass below.
    final syncNow = _needsImmediateUpdate();
    if (!syncNow &&
        (!Platform.isMacOS || app.lyricClockRunning) &&
        now.difference(_lastPosPushAt).inMilliseconds < 30) {
      return;
    }
    _pushCurrentLyrics();
  }

  bool _needsImmediateUpdate() {
    final idx = app.lyricIndex;
    final lines = app.lyricLines;
    if (Platform.isMacOS) {
      final current = idx >= 0 && idx < lines.length ? lines[idx] : null;
      final delta = app.effectiveLyricPositionMs - (_lastPosition ?? 0);
      return current != _lastTimeline?.line ||
          _lastRunning != app.lyricClockRunning ||
          delta < 0 ||
          delta > 250;
    }
    String primary = app.track.title.isEmpty ? 'Sonara' : app.track.title;
    if (idx >= 0 && idx < lines.length && lines[idx].text.trim().isNotEmpty) {
      primary = lines[idx].text.trim();
    }
    return primary != _lastPrimary;
  }

  Future<void> toggleVisible() => setVisible(!visible);

  Future<void> setVisible(bool next) async {
    if (!supported) return;
    visible = next;
    notifyListeners();
    try {
      await _channel.invokeMethod<void>(next ? 'show' : 'hide');
      if (next) {
        await _syncConfig();
        unawaited(_syncCoverIfNeeded(force: true));
        _pushCurrentLyrics(force: true);
      }
    } catch (_) {}
  }

  Future<void> toggleLocked() => setLocked(!locked);

  Future<void> setLocked(bool next) async {
    if (!supported) return;
    locked = next;
    notifyListeners();
    try {
      await _channel.invokeMethod<void>('setLocked', {'locked': next});
    } catch (_) {}
  }

  Future<void> toggleStyle() => setStyle(
    effectiveStyle == ThemeDesktopLyricsStyle.card
        ? ThemeDesktopLyricsStyle.classic
        : ThemeDesktopLyricsStyle.card,
  );

  Future<void> setStyle(ThemeDesktopLyricsStyle next) async {
    userStyleOverride = next;
    _persistPrefs();
    notifyListeners();
    if (!supported) return;
    await _syncConfig();
    if (visible && next == ThemeDesktopLyricsStyle.card) {
      unawaited(_syncCoverIfNeeded(force: true));
    }
    _pushCurrentLyrics(force: true);
  }

  Future<void> setOpacity(double value) async {
    userOpacityOverride = value.clamp(0.0, 1.0);
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setFontSize(double size) async {
    fontSize = size.clamp(16.0, 56.0);
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setShowTranslation(bool show) async {
    showTranslation = show;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
    _pushCurrentLyrics(force: true);
  }

  Future<void> setShowCover(bool show) async {
    showCover = show;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
    if (visible && show && effectiveStyle == ThemeDesktopLyricsStyle.card) {
      unawaited(_syncCoverIfNeeded(force: true));
    }
  }

  Future<void> setShowProgress(bool show) async {
    showProgress = show;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setBoldFont(bool bold) async {
    boldFont = bold;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setTextStroke(bool stroke) async {
    textStroke = stroke;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setGlow(bool? glow) async {
    glowOverride = glow;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setWidthScale(double scale) async {
    widthScale = scale.clamp(0.75, 1.4);
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  static double? _scale(Object? value) => value is num && value.isFinite
      ? value.toDouble().clamp(0.75, 1.75)
      : null;

  bool _rememberScale(Object? value) {
    final next = _scale(value);
    if (next == null || next == windowScale) return false;
    windowScale = next;
    _persistPrefs();
    notifyListeners();
    return true;
  }

  Future<void> setWindowScale(double value) async {
    if (supportsResize && _rememberScale(value)) await _syncConfig();
  }

  Future<void> setCustomColorsEnabled(bool enabled) async {
    customColorsEnabled = enabled;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setCustomActiveColor(int? argb) async {
    customActiveColor = argb;
    customColorsEnabled = true;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setCustomInactiveColor(int? argb) async {
    customInactiveColor = argb;
    customColorsEnabled = true;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> setCustomBgColor(int? argb) async {
    customBgColor = argb;
    customColorsEnabled = true;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> resetThemeOverrides() async {
    userStyleOverride = null;
    userOpacityOverride = null;
    glowOverride = null;
    customColorsEnabled = false;
    customActiveColor = null;
    customInactiveColor = null;
    customBgColor = null;
    _persistPrefs();
    notifyListeners();
    await _syncConfig();
  }

  Future<void> _syncConfig() async {
    if (!supported) return;
    _lastThemeRev = app.themeRevision;
    _lastDark = P.dark;
    _lastLocale = currentLocale;
    final strings = ExtStrings.of(currentLocale.languageCode);
    final dl = activeTheme.desktopLyricsTheme;
    final themeBg = dl?.backgroundColor != null
        ? Color(dl!.backgroundColor!)
        : P.floating;
    final themeBorder = dl?.borderColor != null
        ? Color(dl!.borderColor!)
        : (P.border ?? P.line);
    final themeText = dl?.textColor != null
        ? Color(dl!.textColor!)
        : (activeTheme.lyricsTextColor ?? P.ink);
    final themeSecondary = dl?.secondaryTextColor != null
        ? Color(dl!.secondaryTextColor!)
        : (activeTheme.lyricsSecondaryTextColor ?? P.muted);
    final themeAccent = dl?.accentColor != null
        ? Color(dl!.accentColor!)
        : (activeTheme.lyricsAccentColor ?? accent);
    final themeProgress = dl?.progressColor != null
        ? Color(dl!.progressColor!)
        : themeAccent;

    final baseBg = customColorsEnabled && customBgColor != null
        ? Color(customBgColor!)
        : themeBg;
    final baseAccent = customColorsEnabled && customActiveColor != null
        ? Color(customActiveColor!)
        : themeAccent;
    final baseProgress = customColorsEnabled && customActiveColor != null
        ? Color(customActiveColor!)
        : themeProgress;
    final inactiveArgb = customColorsEnabled && customInactiveColor != null
        ? customInactiveColor!
        : 0;

    final cornerR =
        (dl?.cornerRadius ??
                (activeTheme.isDefault ? 18.0 : activeTheme.radiusMd))
            .clamp(0.0, 36.0);
    final coverR =
        (dl?.coverRadius ??
                (activeTheme.isDefault ? 12.0 : activeTheme.coverRadius))
            .clamp(0.0, 28.0);
    final fontFamily = dl?.fontFamily ?? activeTheme.lyricsFontFamily ?? '';

    try {
      await _channel.invokeMethod<void>('configure', {
        'style': effectiveStyle.name,
        'fontSize': fontSize,
        'showTranslation': showTranslation,
        'showCover': showCover,
        'showProgress': showProgress,
        'boldFont': boldFont,
        'textStroke': textStroke,
        'widthScale': widthScale,
        if (supportsResize) 'windowScale': windowScale,
        'bgArgb': baseBg.toARGB32(),
        'bgOpacity': effectiveOpacity,
        'borderArgb': themeBorder.toARGB32(),
        'textArgb': themeText.toARGB32(),
        'inactiveArgb': inactiveArgb,
        'secondaryArgb': themeSecondary.toARGB32(),
        'accentArgb': baseAccent.toARGB32(),
        if (Platform.isMacOS)
          'activeArgb':
              (customColorsEnabled && customActiveColor != null ||
                          dl?.accentColor != null ||
                          activeTheme.lyricHighlightStyle ==
                              ThemeLyricHighlight.accent
                      ? baseAccent
                      : themeText)
                  .toARGB32(),
        'progressArgb': baseProgress.toARGB32(),
        'cornerRadius': cornerR,
        'coverRadius': coverR,
        'fontFamily': fontFamily,
        'glow': effectiveGlow,
        'isDark': P.dark,
        if (Platform.isMacOS)
          'labels': {
            'title': strings.desktopLyricsTitle,
            'show': strings.desktopLyricsShow,
            'prev': strings.commandPrevTrack,
            'play': strings.connectPlayLabel,
            'pause': strings.connectPauseLabel,
            'next': strings.commandNextTrack,
            'toggleStyle': strings.desktopLyricsStyle,
            'card': strings.desktopLyricsStyleCard,
            'classic': strings.desktopLyricsStyleClassic,
            'lock': strings.desktopLyricsLock,
            'unlock': strings.desktopLyricsUnlock,
            'hide': strings.desktopLyricsHide,
            'progress': strings.desktopLyricsShowProgress,
            'size': L.desktopLyricsScale,
            'sizeHint': L.desktopLyricsScaleHint,
          },
      });
    } catch (_) {}
  }

  Future<void> _syncCoverIfNeeded({bool force = false}) async {
    if (!supported ||
        !visible ||
        !showCover ||
        effectiveStyle != ThemeDesktopLyricsStyle.card) {
      return;
    }
    final coverKey = app.track.cover.trim();
    if (!force && coverKey == _lastCoverKey) return;
    final clearPrevious =
        Platform.isMacOS &&
        _lastCoverKey.isNotEmpty &&
        coverKey != _lastCoverKey;
    _lastCoverKey = coverKey;
    final gen = ++_coverGen;
    // Never leave the previous album visible during a cache miss or failed load.
    if (coverKey.isEmpty || clearPrevious) {
      unawaited(
        _channel
            .invokeMethod<void>('setCover', {'bytes': Uint8List(0)})
            .catchError((_) {}),
      );
      if (coverKey.isEmpty) return;
    }
    try {
      Uint8List? bytes;
      final localFile = coverKey.startsWith('file://')
          ? File.fromUri(Uri.parse(coverKey))
          : File(coverKey);
      if (await localFile.exists()) {
        final len = await localFile.length();
        if (len > 0 && len <= 4 * 1024 * 1024) {
          bytes = await localFile.readAsBytes();
        }
      } else if (coverKey.startsWith('http://') ||
          coverKey.startsWith('https://')) {
        bytes = await ImageDiskCache.instance.bytes(coverKey);
      }
      if (_disposed || gen != _coverGen || !visible || !showCover) return;
      if (bytes != null && bytes.isNotEmpty) {
        await _channel.invokeMethod<void>('setCover', {'bytes': bytes});
      } else {
        await _channel.invokeMethod<void>('setCover', {'bytes': Uint8List(0)});
      }
    } catch (_) {
      if (_disposed || gen != _coverGen || !visible) return;
      await _channel
          .invokeMethod<void>('setCover', {'bytes': Uint8List(0)})
          .catchError((_) {});
    }
  }

  void _pushCurrentLyrics({bool force = false}) {
    if (!supported || !visible) return;
    final t = app.track;
    final subtitle = [
      if (t.title.trim().isNotEmpty) t.title.trim(),
      if (t.artist.trim().isNotEmpty) t.artist.trim(),
    ].join(' · ');
    String primary = t.title.trim().isEmpty ? 'Sonara' : t.title.trim();
    String translation = '';
    double karaokeProg = -1.0;

    final idx = app.lyricIndex;
    final lines = app.lyricLines;
    final line = idx >= 0 && idx < lines.length ? lines[idx] : null;
    if (line != null) {
      if (line.text.trim().isNotEmpty) {
        primary = line.text.trim();
      }
      if (showTranslation && line.trans.trim().isNotEmpty) {
        translation = line.trans.trim();
      }
      if (!Platform.isMacOS) karaokeProg = app.karaokeProgressForLine(line);
    }

    final songProg = app.progress.clamp(0.0, 1.0);
    if (Platform.isMacOS) {
      // Send ranges only for a new line or timing source. Identical refrains
      // still carry distinct times. AppKit interpolates between position ticks.
      final timeline = (
        line: line,
        text: primary,
        simulate: app.simulateKaraokeLrc,
        duration: (app.playbackDuration * 1000).round(),
      );
      final updateLine =
          force ||
          _lastTimeline != timeline ||
          _lastSubtitle != subtitle ||
          _lastTranslation != translation;
      final position = app.effectiveLyricPositionMs;
      if (!updateLine &&
          _lastPosition == position &&
          _lastRunning == app.lyricClockRunning &&
          _lastPlaying == app.playing &&
          _lastSongProg == songProg) {
        return;
      }
      final cues = updateLine && line != null && line.text.trim().isNotEmpty
          ? lyricCues(
              line,
              text: primary,
              simulate: timeline.simulate,
              trackEndMs: timeline.duration,
            )
          : const <LyricCue>[];
      _lastTimeline = timeline;
      _lastSubtitle = subtitle;
      _lastTranslation = translation;
      _lastPosition = position;
      _lastRunning = app.lyricClockRunning;
      _lastPlaying = app.playing;
      _lastSongProg = songProg;
      _lastPosPushAt = DateTime.now();
      unawaited(
        _channel
            .invokeMethod<void>('update', {
              'playing': app.playing,
              'running': app.lyricClockRunning,
              'songProgress': songProg,
              'positionMs': position,
              if (updateLine) ...{
                'primary': primary,
                'translation': translation,
                'subtitle': line == null ? t.artist.trim() : subtitle,
                'durationMs': timeline.duration,
                'cues': [
                  for (final c in cues) [c.from, c.to, c.startMs, c.endMs],
                ],
              },
            })
            .catchError((_) {}),
      );
      return;
    }
    final progDelta = (songProg - _lastSongProg).abs();
    final kDelta = (karaokeProg - _lastKaraokeProg).abs();
    final kSignChanged = (karaokeProg < 0) != (_lastKaraokeProg < 0);

    if (!force &&
        primary == _lastPrimary &&
        translation == _lastTranslation &&
        subtitle == _lastSubtitle &&
        app.playing == _lastPlaying &&
        !kSignChanged &&
        kDelta < 0.008 &&
        progDelta < 0.002) {
      return;
    }

    _lastPrimary = primary;
    _lastTranslation = translation;
    _lastSubtitle = subtitle;
    _lastPlaying = app.playing;
    _lastSongProg = songProg;
    _lastKaraokeProg = karaokeProg;
    _lastPosPushAt = DateTime.now();

    unawaited(
      _channel
          .invokeMethod<void>('update', {
            'primary': primary,
            'translation': translation,
            'subtitle': subtitle,
            'playing': app.playing,
            'songProgress': songProg,
            'karaokeProgress': karaokeProg,
          })
          .catchError((_) {}),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    if (_attached) {
      app.removeListener(_onAppChanged);
      app.pos.removeListener(_onPositionTick);
      app.themeEngine.removeListener(_onThemeChanged);
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }
}
