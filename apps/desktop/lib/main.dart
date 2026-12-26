import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;

import 'analytics.dart';
import 'binding.dart';
import 'cover_color.dart';
import 'global_shortcuts.dart';
import 'l10n/l10n.dart';
import 'log.dart';
import 'music/live_spectrum.dart';
import 'music/player.dart';
import 'media_session.dart';
import 'net/proxy.dart';
import 'shell.dart';
import 'shortcuts.dart';
import 'state.dart';
import 'track_notification.dart';
import 'ui/frame_clock.dart';
import 'updater.dart';
import 'version.dart';
import 'theme.dart';

Future<void> main() async {
  AppBinding.init();
  // Cap decoded image memory so browsing large playlists does not grow RAM unbounded.
  PaintingBinding.instance.imageCache
    ..maximumSize = 120
    ..maximumSizeBytes = 120 << 20;
  // Open the log first so errors during later initialization are recorded too
  AppLog.init(p.join(AppState.supportDir(), 'logs'));
  AppLog.captureErrors();
  AppLog.write(
    'I',
    'Sonara $appVersion starting (${Platform.operatingSystem} '
        '${Platform.operatingSystemVersion}）',
  );
  // Network covers etc. also use the system proxy (HttpClient doesn't read macOS proxy settings itself).
  HttpOverrides.global = _AppHttpOverrides(systemProxy());
  AudioEngine.init();
  // The home page date line is formatted with DateFormat for the UI language, so load date data for all locales first
  await initializeDateFormatting();
  // Hydrate previously extracted cover colors from disk so cached covers hit synchronously on launch.
  CoverColors.instance.initDiskCache(
    p.join(AppState.resolvedCacheRoot(), 'cover_colors.json'),
  );
  // Precompute the dominant color of every cover (48×48 thumbnails, tens of ms) so pages get colors synchronously without flicker
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  await CoverColors.instance.preload(
    manifest
        .listAssets()
        .where((a) => a.startsWith('assets/covers/') && a.endsWith('.jpg'))
        .map((a) => a.substring('assets/covers/'.length, a.length - 4)),
  );
  runApp(const Sonara());
}

class _AppHttpOverrides extends HttpOverrides {
  _AppHttpOverrides(this.proxy);
  final HttpProxy? proxy;

  // Some image hosts reject requests with "Dart" in the UA and return 403. Adding
  // User-Agent in the headers only appends to the default value, so replace the client's userAgent instead.
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final c = super.createHttpClient(context)..userAgent = 'Sonara';
    if (proxy != null) c.findProxy = proxy!.findProxy;
    return c;
  }
}

class Sonara extends StatefulWidget {
  const Sonara({super.key});

  @override
  State<Sonara> createState() => _SonaraState();
}

class _SonaraState extends State<Sonara> {
  final state = AppState();
  late int _swatch = state.swatch;
  late int _themeRev = state.themeRevision;
  late String _lang = state.lang;
  late int _accentArgb = accent.toARGB32();
  late String _coverKey = state.track.cover;
  late final _keys = ShortcutHandler(state);
  late final _globalKeys = GlobalShortcutService(state);
  late final _media = MediaSession(state);
  late final _notifications = TrackNotificationService(state);
  late final AppLifecycleListener _lifecycle;
  bool _lifecyclePaused = false;

  void _onWindowPausedChanged() => _syncRenderPaused();

  bool _markScheduled = false;

  void _markTreeNeedsBuild() {
    if (!mounted) return;
    final phase = WidgetsBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks) {
      if (_markScheduled) return;
      _markScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _markScheduled = false;
        _markTreeNow();
      });
      return;
    }
    _markTreeNow();
  }

  void _markTreeNow() {
    if (!mounted) return;
    void mark(Element e) {
      if (!e.mounted) return;
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  void _syncRenderPaused() {
    final effective = _lifecyclePaused || windowPaused.value;
    if (appRenderPaused == effective) return;
    appRenderPaused = effective;
    FrameClock.instance.setPaused(effective);
    LiveSpectrum.instance.setVisible(!effective);
    state.connect.setAppBackgrounded(effective);
    if (!effective) _markTreeNeedsBuild();
  }

  @override
  void initState() {
    super.initState();
    state.addListener(_onState);
    state.themeEngine.addListener(_onThemeChanged);
    CoverColors.instance.addListener(_onCoverColorsChanged);
    windowPaused.addListener(_onWindowPausedChanged);
    _keys.attach();
    _globalKeys.attach();
    _media.attach();
    _notifications.attach();
    // Refetch the library when the window comes back to the front (a song may have just been liked in the official client)
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _lifecyclePaused = false;
        _syncRenderPaused();
      },
      onResume: () {
        _lifecyclePaused = false;
        _syncRenderPaused();
        state.onAppResume();
      },
      onHide: () {
        _lifecyclePaused = true;
        _syncRenderPaused();
      },
      onPause: () {
        _lifecyclePaused = true;
        _syncRenderPaused();
      },
      onExitRequested: () async {
        await _globalKeys.detach();
        await state.flushPlayerState().timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
        await Analytics.instance.flush(timeout: const Duration(seconds: 2));
        return AppExitResponse.exit;
      },
    );
    state.initLocalLibrary();
    state.loadPlugins();
    state.startMcpIfEnabled();
    state.initExtensions();
    Updater.instance.start(savePlayback: state.flushPlayerState);
    Analytics.instance.start(snapshot: state.analyticsSnapshot);
  }

  /// Theme colors are globals; const widgets don't rebuild on their own.
  /// We used to remount the whole tree with a key, which replayed the pages' entrance animations;
  /// now every element is marked for rebuild in place, keeping state and animations.
  void _onThemeChanged() {
    if (!mounted) return;
    if (state.themeRevision == _themeRev) return;
    _themeRev = state.themeRevision;
    state.applyTheme();
    _markTreeNeedsBuild();
  }

  void _onCoverColorsChanged() {
    if (!mounted || !activeTheme.dynamicPaletteEnabled) return;
    state.applyTheme();
    final nextAccent = accent.toARGB32();
    if (nextAccent != _accentArgb) {
      _accentArgb = nextAccent;
      _markTreeNeedsBuild();
    }
  }

  void _onState() {
    final swatchChanged = state.swatch != _swatch;
    final themeChanged = state.themeRevision != _themeRev;
    final langChanged = state.lang != _lang;
    final coverChanged = state.track.cover != _coverKey;
    var accentChanged = false;
    if (coverChanged && activeTheme.dynamicPaletteEnabled) {
      _coverKey = state.track.cover;
      state.applyTheme();
      final nextAccent = accent.toARGB32();
      if (nextAccent != _accentArgb) {
        _accentArgb = nextAccent;
        accentChanged = true;
      }
    } else if (coverChanged) {
      _coverKey = state.track.cover;
    }
    if (!swatchChanged && !themeChanged && !langChanged && !accentChanged) {
      return;
    }
    _swatch = state.swatch;
    _themeRev = state.themeRevision;
    _lang = state.lang;
    if (swatchChanged || themeChanged) {
      state.applyTheme();
      _accentArgb = accent.toARGB32();
    }
    if (langChanged) setState(() {});
    _markTreeNeedsBuild();
  }

  @override
  void dispose() {
    state.removeListener(_onState);
    state.themeEngine.removeListener(_onThemeChanged);
    CoverColors.instance.removeListener(_onCoverColorsChanged);
    windowPaused.removeListener(_onWindowPausedChanged);
    _keys.detach();
    _globalKeys.detach();
    _media.detach();
    _notifications.detach();
    _lifecycle.dispose();
    state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      onGenerateTitle: (context) => context.l10n.appName,
      color: const Color(0xFF0B0B0D),
      debugShowCheckedModeBanner: false,
      locale: state.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: resolveAppLocale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      builder: (context, _) {
        syncGlobalL10n(context);
        return ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            state.applyTheme();
            return KeyedSubtree(
              child: AppScope(
                state: state,
                child: DefaultTextStyle(
                  style: ts(14),
                  child: AppMenuBar(
                    app: state,
                    child: const AppGlassOverlay(child: Shell()),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
