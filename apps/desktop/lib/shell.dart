import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/liquid_glass.dart'
    show LiquidGlassHost, LiquidGlassFallback, LiquidGlassPage;

import 'data.dart';
import 'l10n/l10n.dart';
import 'menus.dart';
import 'pages/album.dart';
import 'pages/coverflow.dart';
import 'pages/library.dart';
import 'pages/now_playing.dart';
import 'pages/plugin_dialog_layer.dart';
import 'pages/plugin_ui.dart';
import 'pages/profile.dart';
import 'pages/remote.dart';

import 'package:ypm_extensions_core/ypm_extensions_core.dart';

import 'extensions/command_palette.dart';
import 'extensions/connect_ui.dart';
import 'extensions/ext_settings_widgets.dart';
import 'extensions/mini_player_view.dart';
import 'extensions/theme_controller.dart' show GlassMode;
import 'ui/liquid_glass.dart';
import 'ui/native_glass.dart';
import 'pages/settings.dart';
import 'pages/sign_in_dialog.dart';
import 'pages/source_switcher.dart';
import 'state.dart';
import 'theme.dart';
import 'ui.dart';

const _window = MethodChannel('yesplaymusic/window');

/// Tells the native side whether closing the window should keep the app running,
/// plus the localized tray menu labels (Windows). Only sends when something changed.
String? _sentWindowPrefs;
void _syncWindowPrefs(bool keepRunning, AppLocalizations l) {
  final args = {
    'keepRunning': keepRunning,
    if (Platform.isMacOS) ...{
      'backgroundColor': P.ground.toARGB32(),
      'dark': P.dark,
    },
    'show': l.trayShowWindow,
    'quit': l.trayQuit,
    if (Platform.isWindows) ...{
      'play': l.actionPlay,
      'pause': l.actionPause,
      'prev': l.actionPrev,
      'next': l.actionNext,
      'like': l.actionLike,
      'unlike': l.actionUnlike,
      'shuffle': l.actionShuffle,
      'repeat': l.miniRepeatOn,
      'repeatOne': l.miniRepeatOne,
    },
  };
  final key = '$args';
  if (key == _sentWindowPrefs) return;
  _sentWindowPrefs = key;
  _window.invokeMethod('prefs', args).catchError((_) => null);
}

/// Drag the window from empty content in addition to the native title bar.
class DragWindow extends StatelessWidget {
  const DragWindow({super.key, this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) =>
          _window.invokeMethod('startDrag').catchError((_) => null),
      onDoubleTap: () => _window.invokeMethod('zoom').catchError((_) => null),
      child: child ?? const SizedBox.expand(),
    );
  }
}

/// Window state the native side reports (Windows only).
final _maximized = ValueNotifier(false);
final _active = ValueNotifier(true);
final windowPaused = ValueNotifier(false);

void _applyWindowState(Object? state) {
  if (state is! Map) return;
  _maximized.value = state['maximized'] == true;
  _active.value = state['active'] != false;
  windowPaused.value =
      (state['hidden'] == true) || (state['minimized'] == true);
}

/// Minimize, maximize and close for Windows, where the app draws its own title bar.
/// Sized and styled like the Windows 11 caption buttons (46 × 32, Segoe glyphs).
class WindowButtons extends StatefulWidget {
  const WindowButtons({super.key});

  static bool get shown => Platform.isWindows;

  @override
  State<WindowButtons> createState() => _WindowButtonsState();
}

class _WindowButtonsState extends State<WindowButtons> {
  @override
  void initState() {
    super.initState();
    _window.setMethodCallHandler((call) async {
      if (call.method == 'state') _applyWindowState(call.arguments);
    });
    _window
        .invokeMethod('state')
        .then(_applyWindowState)
        .catchError((_) => null);
  }

  @override
  void dispose() {
    _window.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return ListenableBuilder(
      listenable: Listenable.merge([_maximized, _active]),
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CaptionButton(
            glyph: '\uE921',
            label: l.windowMinimize,
            onTap: () => _window.invokeMethod('minimize'),
          ),
          _CaptionButton(
            glyph: _maximized.value ? '\uE923' : '\uE922',
            label: _maximized.value ? l.windowRestore : l.windowMaximize,
            onTap: () => _window.invokeMethod('zoom'),
          ),
          _CaptionButton(
            glyph: '\uE8BB',
            label: l.actionClose,
            close: true,
            onTap: () => _window.invokeMethod('close'),
          ),
        ],
      ),
    );
  }
}

class _CaptionButton extends StatelessWidget {
  const _CaptionButton({
    required this.glyph,
    required this.label,
    required this.onTap,
    this.close = false,
  });

  final String glyph, label;
  final VoidCallback onTap;
  final bool close;

  /// Windows 11 close button red.
  static const _red = Color(0xFFC42B1C);

  @override
  Widget build(BuildContext context) {
    return Tap(
      semanticLabel: label,
      cursor: SystemMouseCursors.basic,
      onTap: onTap,
      builder: (_, hover, pressed) {
        final Color bg;
        if (close) {
          bg = pressed
              ? _red.withValues(alpha: 0.9)
              : hover
              ? _red
              : const Color(0x00000000);
        } else {
          bg = P.ink.withValues(
            alpha: pressed
                ? 0.04
                : hover
                ? 0.08
                : 0,
          );
        }
        final fg = close && (hover || pressed)
            ? const Color(0xFFFFFFFF)
            : P.ink.withValues(alpha: _active.value ? 1 : 0.4);
        return Container(
          width: 46,
          height: 32,
          color: bg,
          alignment: Alignment.center,
          child: Text(
            glyph,
            style: TextStyle(
              fontFamily: 'Segoe Fluent Icons',
              fontFamilyFallback: const ['Segoe MDL2 Assets'],
              fontSize: 10,
              color: fg,
            ),
          ),
        );
      },
    );
  }
}

/// Root overlay entries must share the backdrop with the page below them.
class AppGlassOverlay extends StatelessWidget {
  const AppGlassOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final prefs = context.app.themeEngine.prefs;
    return GlassHost(
      mode:
          (Platform.isWindows || Platform.isMacOS) &&
              !prefs.reducedBlurMode &&
              !appRenderPaused
          ? prefs.glassMode
          : GlassMode.off,
      child: Overlay(initialEntries: [OverlayEntry(builder: (_) => child)]),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
  // Only reserve space actually reported by the native full-size window.
  double _titlebarHeight = 0;

  void _updateTitlebarHeight(Object? value) {
    if (!mounted || value is! num || !value.isFinite || value < 0) return;
    final height = value.toDouble();
    if (_titlebarHeight != height) setState(() => _titlebarHeight = height);
  }

  late final AnimationController _npController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
    reverseDuration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
    if (Platform.isMacOS) {
      _window.setMethodCallHandler((call) async {
        if (call.method == 'titlebarHeight') {
          _updateTitlebarHeight(call.arguments);
        }
      });
      _window
          .invokeMethod<num>('titlebarHeight')
          // Hosts without the full-size title-bar bridge already reserve their
          // own native chrome, so do not add a second inset in that case.
          .then((height) => _updateTitlebarHeight(height ?? 0))
          .catchError((_) => _updateTitlebarHeight(0));
    }
  }

  bool _onGlobalKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    final app = context.appRead;
    if (app.editingShortcut || event.logicalKey != LogicalKeyboardKey.keyK) {
      return false;
    }
    final hw = HardwareKeyboard.instance;
    final mod = Platform.isMacOS ? hw.isMetaPressed : hw.isControlPressed;
    if (!mod || hw.isAltPressed) return false;
    showCommandPalette(
      context,
      app,
      onToggleMiniMode: () => app.toggleMiniMode(),
    );
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    if (Platform.isMacOS) _window.setMethodCallHandler(null);
    _npController.dispose();
    super.dispose();
  }

  Widget _withTitlebar({
    required Widget background,
    required Widget child,
    bool insetContent = false,
  }) => Stack(
    children: [
      Positioned.fill(child: background),
      Positioned.fill(top: insetContent ? _titlebarHeight : 0, child: child),
      if (_titlebarHeight > 0)
        Positioned(
          top: 0,
          left: 80,
          right: 0,
          height: _titlebarHeight,
          child: const DragWindow(),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    _syncWindowPrefs(app.keepRunning, context.l10n);
    if (app.miniMode) {
      return _withTitlebar(
        background: ColoredBox(color: P.surface),
        insetContent: true,
        child: MiniPlayerWindowView(
          app: app,
          alwaysOnTop: app.miniAlwaysOnTop,
          onTogglePin: () =>
              app.setMiniMode(true, alwaysOnTop: !app.miniAlwaysOnTop),
          onExitMini: () => app.setMiniMode(false),
        ),
      );
    }
    final full = app.path.startsWith('/coverflow');
    final showNav =
        activeTheme.showSidebar &&
        activeTheme.sidebarStyle != ThemeSidebarStyle.hidden;
    final railW = !showNav
        ? 0.0
        : (activeTheme.sidebarStyle == ThemeSidebarStyle.compact
              ? 56.0
              : activeTheme.sidebarWidth);
    final contentLeft = !showNav
        ? 0.0
        : (activeTheme.sidebarStyle == ThemeSidebarStyle.floating
              ? railW + 16.0
              : railW);
    final pageInsets = EdgeInsets.only(left: contentLeft, top: _titlebarHeight);
    final underlay = Stack(
      children: [
        if (full) ...[
          const Positioned.fill(child: RepaintBoundary(child: PageHost())),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: TipScope(
              child: RepaintBoundary(
                child: MiniPlayer(onDark: true, collapse: true),
              ),
            ),
          ),
        ] else ...[
          // Page, sidebar and player bar each get a RepaintBoundary, so the
          // player bar's progress updates don't re-record the whole page.
          // Only the backdrop extends under the rail and native title bar.
          // Keep the content and its hit targets inside the original bounds.
          Positioned(
            left: contentLeft,
            top: 0,
            right: 0,
            bottom: 0,
            child: ClipRect(
              clipper: _PageClip(pageInsets),
              child: _PageInsets(
                insets: pageInsets,
                child: const RepaintBoundary(child: PageHost()),
              ),
            ),
          ),
          // Full-width bottom fade below the sidebar so content dissolves
          // seamlessly with zero vertical seam at the rail edge.
          if (!GlassSurface.enabled(context) &&
              activeTheme.miniPlayerStyle != ThemeMiniPlayerStyle.docked &&
              (app.hasQueue || app.connect.shouldShowRemotePlayer))
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: MiniPlayer.bottomInset,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        P.ground.withValues(alpha: 0),
                        P.ground.withValues(
                          alpha: activeTheme.hasBackdrop ? 0.16 : 0.85,
                        ),
                        P.ground.withValues(
                          alpha: activeTheme.hasBackdrop ? 0.28 : 1.0,
                        ),
                      ],
                      stops: const [0, 0.45, 1],
                    ),
                  ),
                ),
              ),
            ),
          if (showNav)
            Positioned(
              left: activeTheme.sidebarStyle == ThemeSidebarStyle.floating
                  ? 10
                  : 0,
              top: activeTheme.sidebarStyle == ThemeSidebarStyle.floating
                  ? 12
                  : 0,
              bottom: activeTheme.sidebarStyle == ThemeSidebarStyle.floating
                  ? 12
                  : 0,
              width: railW,
              child: const RepaintBoundary(child: Rail()),
            )
          else
            Positioned(
              left: 12,
              top: 12,
              child: Tap(
                tip: ExtStrings.of(context.l10n.localeName).showSidebarTooltip,
                onTap: () => app.themeEngine.updatePrefs(
                  app.themeEngine.prefs.copyWith(
                    showSidebarOverride: true,
                    sidebarStyleOverride: ThemeSidebarStyle.rail,
                  ),
                ),
                builder: (_, h, p) => Container(
                  width: 36,
                  height: 36,
                  decoration: squircle(
                    12,
                    color: h ? P.hover : P.surface.withValues(alpha: 0.9),
                    side: BorderSide(color: P.line),
                  ),
                  alignment: Alignment.center,
                  child: Ico('settings', size: 16, color: P.ink),
                ),
              ),
            ),
          // The empty area of the top title bar supports dragging and double-click to zoom (avoiding the back button on the left and buttons on the right)
          const Positioned(
            left: 168,
            right: 96,
            top: 0,
            height: 72,
            child: DragWindow(),
          ),
          Positioned(
            left: contentLeft,
            right: 0,
            bottom: 0,
            child: const TipScope(child: RepaintBoundary(child: MiniPlayer())),
          ),
        ],
      ],
    );
    return _withTitlebar(
      background: ColoredBox(color: P.ground),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _npController,
              builder: (context, child) {
                // Keep the underlay live until the opaque page finishes opening;
                // npOpen turning false restores it before the closing frames.
                final culled =
                    app.npOpen &&
                    _npController.status == AnimationStatus.completed;
                return Visibility(
                  key: const Key('now-playing-underlay'),
                  visible: !culled,
                  maintainState: true,
                  child: _UnderlaySnapshot(
                    status: _npController.status,
                    child: child!,
                  ),
                );
              },
              child: RepaintBoundary(
                child: Stack(
                  fit: StackFit.expand,
                  // Fit the wallpaper once to the whole window, including the
                  // transparent title bar. Only interactive content is inset.
                  children: [
                    const ThemeBackdropLayer(),
                    Positioned.fill(
                      top: full ? 0 : _titlebarHeight,
                      child: underlay,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(child: NowPlayingHost(controller: _npController)),
          // Plugin dialogs live in the Shell rather than in the root Overlay:
          // app dialogs opened as overlay entries stay above them instead of being removed or replaced.
          Positioned.fill(
            top: _titlebarHeight,
            child: const PluginDialogLayer(),
          ),
          Positioned.fill(
            top: _titlebarHeight,
            child: const SignInPromptLayer(),
          ),
          Positioned.fill(
            top: _titlebarHeight,
            child: ConnectPinPromptOverlay(connect: app.connect),
          ),
          // Toasts sit at the bottom, 12 above the player bar, centered in the page area like the player bar:
          // floating player bar bottom 16 + height 64; on Now Playing the bar's bottom is 32 + height 72.
          Positioned(
            left: full || app.npOpen ? 0 : contentLeft,
            right: 0,
            bottom: app.npOpen ? 116 : (app.hasQueue ? 92 : 32),
            child: const ToastView(),
          ),
          // Windows has no system title bar; the caption buttons sit above every page
          if (WindowButtons.shown)
            const Positioned(top: 0, right: 0, child: WindowButtons()),
        ],
      ),
    );
  }
}

/// The avatar at the bottom left of the sidebar, showing the current music source:
/// - plugin signed in with an avatar: the account avatar, with the plugin icon overlaid at the bottom right;
/// - plugin without an avatar: the plugin icon clipped to a circle;
/// - local music: the Music icon.
/// Click (or right-click) opens the "Music source" menu, which also leads to the profile page.
class _Avatar extends StatelessWidget {
  const _Avatar({this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pending = app.pendingPluginSource;
    final id = app.sourceId;
    final plugin = app.plugins.where((x) => x.id == id).firstOrNull;
    final l = context.l10n;
    final img = pending || plugin == null
        ? ''
        : app.accounts[id]?.imageUrl ?? '';
    final name = plugin == null ? l.sourceLocal : plugin.tr(plugin.info.name);
    final r = size / 2;
    final content = pending
        ? SizedBox.square(
            key: const ValueKey('pending'),
            dimension: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: P.raised,
              ),
            ),
          )
        : img.isNotEmpty
        ? KeyedSubtree(
            key: ValueKey('avatar:$id:$img'),
            child: Cover(img, w: size, h: size, r: r),
          )
        : SourceIcon(
            key: ValueKey('icon:$id'),
            id: id,
            name: name,
            size: size,
            round: true,
          );
    return Tap(
      tip: l.sourceMusicSource,
      onTap: () => showSourceSwitcher(context),
      onMenu: (_) => showSourceSwitcher(context),
      builder: (_, h, p) => PressScale(
        pressed: p,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: AnimatedSwitcher(duration: fast, child: content),
              ),
              // Slightly brighter on hover
              Positioned.fill(
                child: AnimatedContainer(
                  duration: fast,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: wa(h ? 0.12 : 0),
                  ),
                ),
              ),
              if (img.isNotEmpty)
                Positioned(
                  right: -1,
                  bottom: -1,
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: P.dark
                          ? const Color(0xD91A1A1E)
                          : const Color(0xF2FFFFFF),
                      border: Border.all(
                        color: P.dark ? wa(0.18) : ba(0.12),
                        width: 0.75,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: ba(0.28),
                          blurRadius: 5,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: SourceIcon(
                        id: id,
                        name: name,
                        size: 14,
                        round: true,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageInsets extends InheritedWidget {
  const _PageInsets({required this.insets, required super.child});
  final EdgeInsets insets;

  @override
  bool updateShouldNotify(_PageInsets oldWidget) => oldWidget.insets != insets;
}

class _PageClip extends CustomClipper<Rect> {
  const _PageClip(this.insets);
  final EdgeInsets insets;

  @override
  Rect getClip(Size size) => insets.inflateRect(Offset.zero & size);

  @override
  bool shouldReclip(_PageClip old) => old.insets != insets;
}

// ───────────── Page transitions ─────────────

/// Switches between keyed pages with the shell's fade and horizontal slide.
///
/// Unlike [AnimatedSwitcher], returning to a page that is still leaving reuses
/// that entry and runs the same transition backwards. At most two page entries
/// exist at once. If navigation is retargeted to a third page mid-transition,
/// the visually dominant page becomes the outgoing page; the replacement
/// transition starts at the progress whose outgoing opacity matches that
/// page's current opacity, then continues at the same speed. Interrupted
/// reversals therefore take only the time needed for their remaining distance,
/// while retargets never restart a mostly hidden page as fully visible.
class PageTransitionSwitcher extends StatefulWidget {
  const PageTransitionSwitcher({
    super.key,
    required this.child,
    required this.back,
    this.isolatePageGlass = false,
    this.duration = const Duration(milliseconds: 320),
  });

  /// The active page. Its key identifies the logical page for interruption reuse.
  final Widget child;

  /// Whether the latest navigation was backwards.
  final bool back;
  final bool isolatePageGlass;

  /// The time a full uninterrupted transition takes.
  final Duration duration;

  static const _slide = 24.0;

  @override
  State<PageTransitionSwitcher> createState() => _PageTransitionSwitcherState();
}

class _TransitionPage {
  _TransitionPage(this.child);

  Widget child;

  bool isSamePage(Widget other) =>
      child.key == other.key && child.runtimeType == other.runtimeType;
}

class _PageTransitionSwitcherState extends State<PageTransitionSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late _TransitionPage _current;
  _TransitionPage? _outgoing;
  _TransitionPage? _incoming;

  /// +1 forward (incoming from the right), -1 backward (incoming from the left).
  double _direction = 1;

  /// The end of the interpolation the controller is navigating toward.
  int _target = 1;
  bool _arming = false;

  static double _incomingOpacity(double t) => Curves.easeOutCubic.transform(t);
  static double _outgoingOpacity(double t) =>
      Curves.easeInCubic.transform(1 - t);
  static double _unit(double x) => x.clamp(0.0, 1.0).toDouble();

  /// Inverts [_outgoingOpacity], which decreases monotonically from 1 to 0.
  static double _progressForOutgoingOpacity(double opacity) {
    final target = _unit(opacity);
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 32; i++) {
      final mid = (low + high) / 2;
      if (_outgoingOpacity(mid) > target) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return (low + high) / 2;
  }

  @override
  void initState() {
    super.initState();
    assert(widget.child.key != null);
    _controller = AnimationController(
      duration: widget.duration,
      reverseDuration: widget.duration,
      vsync: this,
    )..addStatusListener(_settleIfFinished);
    _current = _TransitionPage(widget.child);
  }

  void _settleIfFinished(AnimationStatus status) {
    if (_arming || !mounted || _outgoing == null || _incoming == null) return;
    if (status == AnimationStatus.completed && _target == 1) {
      setState(() {
        _current = _incoming!;
        _outgoing = null;
        _incoming = null;
      });
    } else if (status == AnimationStatus.dismissed && _target == 0) {
      setState(() {
        _current = _outgoing!;
        _outgoing = null;
        _incoming = null;
      });
    }
  }

  /// Assigning a controller value can synchronously report an endpoint status;
  /// that status belongs to the re-arm, not to a completed transition.
  void _setProgress(double value) {
    _arming = true;
    _controller.value = value;
    _arming = false;
  }

  @override
  void didUpdateWidget(PageTransitionSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    _controller.reverseDuration = widget.duration;
    assert(widget.child.key != null);

    final outgoing = _outgoing, incoming = _incoming;
    if (outgoing != null && incoming != null) {
      if (outgoing.isSamePage(widget.child) ||
          incoming.isSamePage(widget.child)) {
        _retargetActive(widget.child);
      } else {
        _navigateToNewPage(widget.child);
      }
    } else if (_current.isSamePage(widget.child)) {
      _current.child = widget.child;
    } else {
      _navigateToNewPage(widget.child);
    }
  }

  /// A navigation target matching either active endpoint continues or reverses
  /// the current interpolation instead of creating another copy of that page.
  void _retargetActive(Widget child) {
    final outgoing = _outgoing!, incoming = _incoming!;
    if (outgoing.isSamePage(child)) {
      outgoing.child = child;
      if (_target != 0) {
        _target = 0;
        _controller.reverse();
      }
    } else {
      incoming.child = child;
      if (_target != 1) {
        _target = 1;
        _controller.forward();
      }
    }
  }

  void _navigateToNewPage(Widget child) {
    final direction = widget.back ? -1.0 : 1.0;
    final outgoing = _outgoing, incoming = _incoming;
    _target = 1;
    if (outgoing == null || incoming == null) {
      _setProgress(0);
      _outgoing = _current;
      _incoming = _TransitionPage(child);
      _direction = direction;
      _controller.forward();
      return;
    }

    // A third destination cannot be composited without unbounded stale pages.
    // Keep the visually dominant side of the interrupted pair and preserve its
    // opacity by starting the replacement transition at the equivalent progress.
    final progress = _controller.value;
    final incomingOpacity = _incomingOpacity(progress);
    final outgoingOpacity = _outgoingOpacity(progress);
    final keepIncoming = incomingOpacity >= outgoingOpacity;
    final kept = keepIncoming ? incoming : outgoing;
    final keptOpacity = keepIncoming ? incomingOpacity : outgoingOpacity;
    _outgoing = kept;
    _incoming = _TransitionPage(child);
    _direction = direction;
    _setProgress(_progressForOutgoingOpacity(keptOpacity));
    _controller.forward();
  }

  Widget _page(_TransitionPage page, double opacity, double x) {
    return KeyedSubtree(
      key: ObjectKey(page),
      child: IgnorePointer(
        ignoring: !page.isSamePage(widget.child),
        child: Opacity(
          opacity: _unit(opacity),
          child: Transform.translate(
            offset: Offset(x, 0),
            child: LiquidGlassPage(
              moving: widget.isolatePageGlass && _incoming != null,
              child: RepaintBoundary(child: page.child),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final outgoing = _outgoing, incoming = _incoming;
        final children = <Widget>[];
        if (outgoing == null || incoming == null) {
          children.add(_page(_current, 1, 0));
        } else {
          final progress = _unit(_controller.value);
          final inOpacity = _incomingOpacity(progress);
          final outOpacity = _outgoingOpacity(progress);
          children.add(
            _page(
              outgoing,
              outOpacity,
              -_direction * PageTransitionSwitcher._slide * (1 - outOpacity),
            ),
          );
          children.add(
            _page(
              incoming,
              inOpacity,
              _direction * PageTransitionSwitcher._slide * (1 - inOpacity),
            ),
          );
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: children,
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}

class PageHost extends StatelessWidget {
  const PageHost({super.key});

  /// Include the full slide on both sides so neither endpoint reveals a seam.
  static EdgeInsets backdropInsetsOf(BuildContext context) {
    final insets =
        context.dependOnInheritedWidgetOfExactType<_PageInsets>()?.insets ??
        EdgeInsets.zero;
    return insets +
        const EdgeInsets.symmetric(horizontal: PageTransitionSwitcher._slide);
  }

  Widget _page(BuildContext context, AppState app, String path) {
    final seg = path.split('/');
    // Plugin albums, artists, playlists: /album/@<source>/<id>
    final kind = seg.length > 1 ? seg[1] : '';
    if (seg.length > 3 && seg[2].startsWith('@')) {
      final src = seg[2].substring(1), id = Uri.decodeComponent(seg[3]);
      switch (kind) {
        case 'album':
          return RemoteAlbumPage(source: src, id: id);
        case 'artist':
          return RemoteArtistPage(source: src, id: id);
        case 'playlist':
          return RemotePlaylistPage(source: src, id: id);
      }
    }
    switch (kind) {
      // The current source has no home or Discover (local mode, or the plugin doesn't provide them; when going back to these pages)
      case 'home' when !app.hasHome:
        return LibraryPage(tab: app.libraryDefaultTab.name);
      case 'discover' when !app.hasDiscover:
        return LibraryPage(tab: app.libraryDefaultTab.name);
      case 'home' || 'discover':
        // Home and Discover both come from the current music source; while the plugin is still loading,
        // show a skeleton for the source chosen in settings. While local music has found no songs yet, show the library's empty state.
        final src = app.effectiveSourceId;
        if (src == 'local' && app.local == null) {
          return LibraryPage(tab: app.libraryDefaultTab.name);
        }
        return kind == 'home'
            ? RemoteHomePage(source: src, greeting: true)
            : RemoteHomePage(
                source: src,
                title: context.l10n.navDiscover,
                discover: true,
              );
      case 'library':
        return LibraryPage(
          tab: seg.length > 2 ? seg[2] : app.libraryDefaultTab.name,
        );
      case 'coverflow':
        return CoverflowPage(
          tab: seg.length > 2 ? seg[2] : app.libraryDefaultTab.name,
        );
      case 'album' when seg.length > 2:
        return AlbumPage(id: Uri.decodeComponent(seg[2]));
      case 'settings':
        return const SettingsPage();
      case 'profile':
        return const ProfilePage();
      case 'search':
        return RemoteSearchPage(source: app.sourceId);
    }
    return LibraryPage(tab: app.libraryDefaultTab.name);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final path = app.path;
    // No full-page transition between the four library subpages; the page handles it internally.
    // When the music source changes, pages whose content comes from it are replaced entirely; Settings etc. aren't,
    // or switching the music source in Settings would flash the whole page.
    final base = path.startsWith('/library') ? '/library' : path;
    final bySource = RegExp(
      r'^/(library|coverflow|home|discover|search|profile)(/|$)',
    ).hasMatch(path);
    final key = bySource ? '$base#${app.effectiveSourceId}' : base;
    final back = app.navBack;
    return ScrollConfiguration(
      behavior: const NoBars(),
      child: PageTransitionSwitcher(
        back: back,
        isolatePageGlass:
            (bySource || path == '/settings') && GlassSurface.enabled(context),
        child: KeyedSubtree(
          key: ValueKey(key),
          child: PageEntrance(
            grouped: bySource && GlassSurface.enabled(context),
            child: _page(context, app, path),
          ),
        ),
      ),
    );
  }
}

// Nav icon tints: semi-transparent white/black so cover color bleeding under the rail shows
// through; over plain P.ground they composite to the opaque P.ink / P.muted tones.
Color navIcoInk(bool dark) =>
    dark ? const Color(0xF2FFFFFF) : const Color(0xFA000000);
Color navIcoMuted(bool dark) =>
    dark ? const Color(0xA8FFFFFF) : const Color(0xB8000000);

// ───────────── Left icon bar ─────────────

class Rail extends StatelessWidget {
  const Rail({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final path = app.path;
    bool on(String p) => path.startsWith(p);
    final isFloating = activeTheme.sidebarStyle == ThemeSidebarStyle.floating;
    final isCompact = activeTheme.sidebarStyle == ThemeSidebarStyle.compact;
    final railW = isCompact ? 56.0 : activeTheme.sidebarWidth;
    const blackLogo = Color(0xFF000000);
    const whiteLogo = Color(0xFFFFFFFF);
    final logoInk = app.isDark ? blackLogo : whiteLogo;
    final useBlur =
        isFloating &&
        !activeTheme.reducedBlurMode &&
        !appRenderPaused &&
        activeTheme.glassBlur > 0.1;
    Widget content = SizedBox(
      width: railW,
      child: Stack(
        children: [
          const Positioned.fill(child: DragWindow()),
          Positioned.fill(
            child: Column(
              children: [
                SizedBox(height: isFloating ? 24 : 92),
                Container(
                  width: isCompact ? 34 : 40,
                  height: isCompact ? 34 : 40,
                  alignment: Alignment.center,
                  decoration: squircle(
                    14,
                    color: app.isDark ? whiteLogo : blackLogo,
                  ),
                  child: activeTheme.iconOverrides.containsKey('logo')
                      ? Ico('logo', size: isCompact ? 18 : 22, color: logoInk)
                      : Image.asset(
                          'assets/app_icons/monochrome.png',
                          color: logoInk,
                          width: isCompact ? 34 : 40,
                          height: isCompact ? 34 : 40,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                          excludeFromSemantics: true,
                        ),
                ),
                SizedBox(height: isFloating ? 24 : 36),
                // Hidden when the current source provides no home or Discover (local mode has neither)
                if (app.hasHome) ...[
                  _NavBtn(
                    'home',
                    context.l10n.navHome,
                    on('/home'),
                    () => app.goTab(0),
                  ),
                  const SizedBox(height: 8),
                ],
                if (app.hasDiscover) ...[
                  _NavBtn(
                    'compass',
                    context.l10n.navDiscover,
                    on('/discover'),
                    () => app.goTab(1),
                  ),
                  const SizedBox(height: 8),
                ],
                _NavBtn(
                  'library',
                  context.l10n.navLibrary,
                  on('/library') || on('/album') || on('/playlist'),
                  () => app.goTab(2),
                ),
                const SizedBox(height: 8),
                _NavBtn(
                  'search',
                  context.l10n.navSearch,
                  on('/search'),
                  () => app.goTab(3),
                ),
                const Spacer(),
                _NavBtn(
                  'gear',
                  context.l10n.navSettings,
                  on('/settings'),
                  () => app.go('/settings'),
                ),
                const SizedBox(height: 12),
                _Avatar(size: isCompact ? 36 : 40),
                SizedBox(height: isFloating ? 16 : 24),
              ],
            ),
          ),
        ],
      ),
    );
    if (GlassSurface.enabled(context)) {
      return Padding(
        padding: isFloating
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
        child: GlassSurface(
          tint: P.floating,
          dark: P.dark,
          cornerRadius: resolveRadius(20, isCard: true),
          interactive: false,
          child: content,
        ),
      );
    }
    if (isFloating) {
      final rad = resolveRadius(20, isCard: true);
      content = DecoratedBox(
        decoration: squircle(
          20,
          color: useBlur
              ? P.floating.withValues(
                  alpha: activeTheme.glassOpacity.clamp(0.45, 0.96),
                )
              : P.floating,
          side: BorderSide(color: P.border ?? P.line),
          shadows: [_segShadow(P.dark)],
        ),
        child: content,
      );
      if (useBlur) {
        content = ClipRSuperellipse(
          borderRadius: BorderRadius.circular(rad),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: activeTheme.glassBlur,
              sigmaY: activeTheme.glassBlur,
            ),
            child: content,
          ),
        );
      }
    }
    return content;
  }
}

class _NavBtn extends StatelessWidget {
  const _NavBtn(this.icon, this.label, this.active, this.onTap);
  final String icon, label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      tip: label,
      onTap: onTap,
      builder: (_, h, p) => PressScale(
        pressed: p,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: squircle(
            16,
            color: active
                ? glass(P.raised)
                : (h
                      ? glass(P.surface)
                      : glass(P.surface).withValues(alpha: 0)),
          ),
          child: withUpdateBadge(
            Ico(
              icon,
              size: 24,
              color: active || h ? navIcoInk(P.dark) : navIcoMuted(P.dark),
            ),
            enabled: icon == 'gear',
          ),
        ),
      ),
    );
  }
}

// ───────────── Mini player bar ─────────────

BoxShadow _segShadow(bool dark) => BoxShadow(
  color: ba(dark ? 0.63 : 0.12),
  blurRadius: 32,
  offset: const Offset(0, 12),
  spreadRadius: -8,
);

bool _playerGlass(BuildContext context, bool onDark) =>
    GlassSurface.enabled(context) &&
    (onDark || activeTheme.miniPlayerStyle != ThemeMiniPlayerStyle.docked);

class _Seg extends StatelessWidget {
  const _Seg({
    required this.width,
    required this.child,
    this.hover = false,
    this.onDark = false,
  });
  final double width;
  final bool hover, onDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pal = onDark ? Palette.darkPalette : P;
    final radius = activeTheme.isDefault
        ? 22.0
        : (activeTheme.radiusMd * 1.5).clamp(8.0, 26.0);
    final useBlur =
        !onDark &&
        !activeTheme.isDefault &&
        !activeTheme.reducedBlurMode &&
        !appRenderPaused &&
        activeTheme.glassBlur > 0.1;
    final baseColor = hover ? pal.hover : pal.floating;
    if (_playerGlass(context, onDark)) {
      return SizedBox(
        width: width,
        height: 64,
        child: GlassSurface(
          tint: baseColor,
          dark: pal.dark,
          cornerRadius: resolveRadius(radius, isCard: radius >= 14),
          child: child,
        ),
      );
    }
    final seg = AnimatedContainer(
      duration: fast,
      width: width,
      height: 64,
      decoration: squircle(
        radius,
        color: useBlur
            ? baseColor.withValues(
                alpha: activeTheme.glassOpacity.clamp(0.72, 1.0),
              )
            : baseColor,
        shadows: [_segShadow(pal.dark)],
        side: pal.dark ? null : BorderSide(color: ba(0.06)),
      ),
      child: child,
    );
    if (!useBlur) return seg;
    return ClipRSuperellipse(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(
          sigmaX: activeTheme.glassBlur,
          sigmaY: activeTheme.glassBlur,
        ),
        child: seg,
      ),
    );
  }
}

class MiniPlayer extends StatefulWidget {
  const MiniPlayer({super.key, this.onDark = false, this.collapse = false});

  /// Clear space below page controls, including the fade above the bar.
  static const bottomInset = 110.0;

  final bool onDark;

  /// In Coverflow, "Collapse" is added at the far left (final v33); with an empty queue only this part remains
  final bool collapse;

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final onDark = widget.onDark;
    final pal = onDark ? Palette.darkPalette : P;
    final fade = onDark ? black : P.ground;
    final collapseSeg = _IconSeg(
      icon: 'chevron-down',
      tip: context.l10n.actionCollapse,
      color: pal.ink,
      onDark: onDark,
      onTap: app.back,
    );
    final isDocked =
        !widget.collapse &&
        !onDark &&
        activeTheme.miniPlayerStyle == ThemeMiniPlayerStyle.docked;
    final fadeAlpha = (!onDark && activeTheme.hasBackdrop) ? 0.55 : 1.0;
    return ListenableBuilder(
      listenable: app.connect,
      builder: (context, _) {
        final c = app.connect;
        final isRemote = c.shouldShowRemotePlayer;
        final showBar = app.hasQueue || isRemote;
        final effShuffle = isRemote ? c.remoteShuffle : app.shuffle;
        final effRepeat = isRemote ? c.remoteRepeatMode : app.repeatMode;
        // Hidden when the queue is empty (final · empty state); Coverflow keeps the collapse button
        if (!showBar && !widget.collapse) return const SizedBox();
        final barRow = LiquidGlassSiblings(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!showBar)
                collapseSeg
              else ...[
                if (widget.collapse) ...[collapseSeg, const SizedBox(width: 6)],
                _NowSeg(onDark: onDark),
                const SizedBox(width: 6),
                // Progress repaints stay inside this section
                RepaintBoundary(child: _LyricSeg(onDark: onDark)),
                const SizedBox(width: 6),
                _IconSeg(
                  icon: 'shuffle',
                  tip: effShuffle
                      ? context.l10n.miniShuffleOn
                      : context.l10n.actionShuffle,
                  color: effShuffle ? accent : pal.muted,
                  dot: effShuffle,
                  onDark: onDark,
                  onTap: isRemote ? c.remoteToggleShuffle : app.toggleShuffle,
                ),
                const SizedBox(width: 6),
                _ControlsSeg(onDark: onDark),
                const SizedBox(width: 6),
                _IconSeg(
                  icon: effRepeat == LoopMode.one ? 'repeat-one' : 'repeat',
                  tip: switch (effRepeat) {
                    LoopMode.all => context.l10n.miniRepeatOn,
                    LoopMode.one => context.l10n.miniRepeatOne,
                    LoopMode.off => context.l10n.miniRepeatOff,
                  },
                  color: effRepeat != LoopMode.off ? accent : pal.muted,
                  dot: effRepeat != LoopMode.off,
                  onDark: onDark,
                  onTap: isRemote ? c.remoteToggleRepeat : app.toggleRepeat,
                ),
                const SizedBox(width: 6),
                VolumeSeg(
                  width: 52,
                  base: 64,
                  radius: resolveRadius(22, isButton: true),
                  bg: pal.floating,
                  fill: pal.dark ? wa(0.18) : ba(0.1),
                  shadow: !isDocked,
                  forceDark: onDark,
                ),
                const SizedBox(width: 6),
                _IconSeg(
                  icon: 'queue',
                  tip: context.l10n.miniQueue,
                  color: pal.ink,
                  onDark: onDark,
                  onTap: () => app.openNowPlaying(NpTab.queue),
                ),
                const SizedBox(width: 6),
                Tap(
                  tip: ExtStrings.of(context.l10n.localeName).connectTooltip,
                  onTap: () => showConnectModal(context, app),
                  builder: (_, h, p) => _Seg(
                    width: 52,
                    hover: h,
                    onDark: onDark,
                    child: Center(
                      child: PressScale(
                        pressed: p,
                        down: 0.86,
                        child: ConnectGlyph(
                          size: 20,
                          color: c.isControllingRemote
                              ? accent
                              : (c.isAnyPeerConnected
                                    ? accent.withValues(alpha: 0.65)
                                    : pal.muted),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
        return SizedBox(
          height: 260,
          child: Stack(
            children: [
              // Full-width bottom fade lives in Shell so there is no vertical seam at the rail edge.
              if (!isDocked && onDark && !GlassSurface.enabled(context))
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: MiniPlayer.bottomInset,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            fade.withValues(alpha: 0),
                            fade.withValues(alpha: 0.85 * fadeAlpha),
                            fade.withValues(alpha: fadeAlpha),
                          ],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                    ),
                  ),
                ),
              if (c.isControllingRemote)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: isDocked ? 76 : 88,
                  child: Center(
                    child: ConnectActiveBanner(app: app, floating: true),
                  ),
                ),
              if (isDocked)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: P.floating.withValues(
                        alpha: activeTheme.glassOpacity.clamp(0.75, 1.0),
                      ),
                      border: Border(
                        top: BorderSide(
                          color: P.border ?? P.line,
                          width: activeTheme.borderWidth > 0
                              ? activeTheme.borderWidth
                              : 1.0,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Center(child: barRow),
                    ),
                  ),
                )
              else
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 16,
                  height: 240,
                  // Align to the bottom: the expanded volume bar (160) is shorter than this area, so centering would lift the whole player bar.
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: barRow,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _IconSeg extends StatelessWidget {
  const _IconSeg({
    required this.icon,
    required this.tip,
    required this.color,
    required this.onTap,
    this.dot = false,
    this.onDark = false,
  });
  final String icon, tip;
  final Color color;
  final bool dot, onDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      tip: tip,
      onTap: onTap,
      builder: (_, h, p) => _Seg(
        width: 52,
        hover: h,
        onDark: onDark,
        child: Stack(
          alignment: Alignment.center,
          children: [
            PressScale(
              pressed: p,
              down: 0.86,
              child: Ico(icon, size: 24, color: color),
            ),
            Positioned(
              top: 46,
              child: AnimatedScale(
                scale: dot ? 1 : 0,
                duration: const Duration(milliseconds: 260),
                curve: bouncy,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NowSeg extends StatelessWidget {
  const _NowSeg({this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = app.connect;
    final isRemote = c.shouldShowRemotePlayer;
    final rt = c.remoteTrack;
    final t = app.track;
    final title = isRemote && rt != null ? rt.title : t.title;
    final subtitle = isRemote && rt != null
        ? '${c.remoteDeviceLabel} · ${rt.artist}'
        : t.artist;
    final coverId = isRemote && rt != null ? rt.coverUrl : t.cover;
    final pal = onDark ? Palette.darkPalette : P;
    return Tap(
      tip: context.l10n.miniOpenNowPlaying,
      onTap: () => app.openNowPlaying(NpTab.lyrics),
      onMenu: isRemote
          ? null
          : (pos) => showMenu(context, pos, trackMenu(context, t)),
      builder: (_, h, p) => _Seg(
        width: 264,
        hover: h,
        onDark: onDark,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: _SmoothRRectMask(
                  radius: activeTheme.isDefault
                      ? 14
                      : (activeTheme.radiusMd * 0.9).clamp(4.0, 18.0),
                  child: Stack(
                    children: [
                      AnimatedSwitcher(
                        transitionBuilder: fadeOnly,
                        duration: const Duration(milliseconds: 300),
                        child: Cover(
                          coverId,
                          key: ValueKey(coverId),
                          w: 48,
                          h: 48,
                          r: 0,
                        ),
                      ),
                      AnimatedOpacity(
                        duration: fast,
                        opacity: h ? 1 : 0,
                        child: Container(
                          color: ba(0.6),
                          alignment: Alignment.center,
                          child: AnimatedSlide(
                            duration: const Duration(milliseconds: 200),
                            offset: Offset(0, h ? 0 : 0.3),
                            child: const Ico(
                              'chevron-up',
                              size: 24,
                              color: white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Title and artist use the same font: the wide face is too cramped in such a narrow space
                    tx(title, 15, w: w700, c: pal.ink),
                    const SizedBox(height: 4),
                    // The artist is display-only, not clickable: a click here opens Now Playing, so a link would be easy to hit by mistake
                    tx(subtitle, 13, w: w500, c: isRemote ? accent : pal.muted),
                  ],
                ),
              ),
              if (!isRemote) ...[
                HeartButton(
                  liked: app.isLiked,
                  onTap: () => app.toggleLike(),
                  size: 20,
                  offColor: pal.muted,
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Rounded mask for the floating player cover: renders an offscreen mask with analytically anti-aliased drawRSuperellipse and composites with dstIn,
/// avoiding the jagged rounded corners of ClipRRect/ClipRSuperellipse, which clip with a 4x MSAA stencil under Impeller,
/// and clipping the cover and hover overlay together so two stacked rounded corners don't leak at the edges.
class _SmoothRRectMask extends StatefulWidget {
  const _SmoothRRectMask({required this.radius, required this.child});
  final double radius;
  final Widget child;

  @override
  State<_SmoothRRectMask> createState() => _SmoothRRectMaskState();
}

class _SmoothRRectMaskState extends State<_SmoothRRectMask> {
  ui.Image? _mask;
  ui.ImageShader? _shader;
  int _pw = 0;
  int _ph = 0;
  double _dpr = 0;
  double _radius = 0;

  ui.Shader _shaderFor(Rect bounds, double dpr) {
    final pw = (bounds.width * dpr).round().clamp(1, 4096);
    final ph = (bounds.height * dpr).round().clamp(1, 4096);
    if (_shader == null ||
        _pw != pw ||
        _ph != ph ||
        _dpr != dpr ||
        _radius != widget.radius) {
      _mask?.dispose();
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      canvas.scale(pw / bounds.width, ph / bounds.height);
      canvas.drawRSuperellipse(
        ui.RSuperellipse.fromRectAndRadius(
          Rect.fromLTWH(0, 0, bounds.width, bounds.height),
          Radius.circular(widget.radius),
        ),
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..isAntiAlias = true,
      );
      final pic = rec.endRecording();
      _mask = pic.toImageSync(pw, ph);
      pic.dispose();
      _shader = ui.ImageShader(
        _mask!,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.diagonal3Values(
          bounds.width / pw,
          bounds.height / ph,
          1,
        ).storage,
      );
      _pw = pw;
      _ph = ph;
      _dpr = dpr;
      _radius = widget.radius;
    }
    return _shader!;
  }

  @override
  void dispose() {
    _mask?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => _shaderFor(bounds, dpr),
      child: widget.child,
    );
  }
}

/// Like button: pops when lit.
class HeartButton extends StatelessWidget {
  const HeartButton({
    super.key,
    required this.liked,
    required this.onTap,
    this.size = 20,
    this.offColor,
    this.box = 32,
  });
  final bool liked;
  final VoidCallback onTap;
  final double size, box;
  final Color? offColor;

  @override
  Widget build(BuildContext context) {
    return Tap(
      tip: liked ? context.l10n.actionUnlike : context.l10n.actionLike,
      onTap: onTap,
      builder: (_, h, p) => SizedBox(
        width: box,
        height: box,
        child: Center(
          child: TweenAnimationBuilder<double>(
            key: ValueKey(liked),
            tween: Tween(begin: liked ? 1.45 : 0.8, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: bouncy,
            builder: (_, s, c) =>
                Transform.scale(scale: s * (p ? 0.85 : 1), child: c),
            child: Ico(
              liked ? 'heart-filled' : 'heart',
              size: size,
              color: liked ? heart : (h ? P.ink : (offColor ?? P.muted)),
            ),
          ),
        ),
      ),
    );
  }
}

/// The progress bar section: played part is translucent white; a purple line at the edge for hover preview and dragging.
class _LyricSeg extends StatefulWidget {
  const _LyricSeg({this.onDark = false});
  final bool onDark;

  @override
  State<_LyricSeg> createState() => _LyricSegState();
}

/// What the mini player's progress section shows for a position: the elapsed
/// second (as [fmtTime] rounds it), the played width in physical pixels and
/// the lyric line. It only needs a rebuild when one of these changes.
@visibleForTesting
(int, int, int) miniProgressKey({
  required double position,
  required double progress,
  required int lyric,
  required double width,
  required double dpr,
}) => (position.round(), (width * progress * dpr).round(), lyric);

class _LyricSegState extends State<_LyricSeg> {
  static const w = 300.0;

  DistinctListenable<(int, int, int)>? _shown;
  late AppState _app;
  double _dpr = 2;

  (int, int, int) _key() => miniProgressKey(
    position: _app.position,
    progress: _app.progress,
    lyric: _app.hasLyrics ? _app.lyricIndex : -1,
    width: w,
    dpr: _dpr,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = context.app;
    _dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2;
    final shown = _shown;
    if (shown == null || !identical(shown.source, _app.pos)) {
      shown?.dispose();
      _shown = DistinctListenable(_app.pos, _key);
    } else {
      shown.select = _key;
    }
  }

  @override
  void dispose() {
    _shown?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = app.connect;
    final isRemote = c.shouldShowRemotePlayer;
    final pal = widget.onDark ? Palette.darkPalette : P;
    final radius = activeTheme.isDefault
        ? 22.0
        : (activeTheme.radiusMd * 1.5).clamp(8.0, 26.0);
    final glass = _playerGlass(context, widget.onDark);
    final clipRadius = resolveRadius(radius, isCard: radius >= 14);
    Widget track({required Widget child}) => glass
        ? SizedBox(
            width: w,
            height: 64,
            child: GlassSurface(
              tint: pal.floating,
              dark: pal.dark,
              cornerRadius: clipRadius,
              interactive: false,
              child: child,
            ),
          )
        : Container(
            width: w,
            height: 64,
            decoration: squircle(radius, shadows: [_segShadow(pal.dark)]),
            child: child,
          );
    if (isRemote) {
      final duration = c.remoteDurationSec;
      final prog = c.remoteProgress;
      return track(
        child: Scrubber(
          onChanged: (_) {},
          onCommit: (at) {
            if (duration > 0) c.remoteSeek(at * duration);
          },
          builder: (_, at, dragging) {
            final shownProg = dragging && at != null ? at : prog;
            final elapsed = dragging && at != null
                ? at * duration
                : c.remotePositionSec;
            return ClipRSuperellipse(
              borderRadius: BorderRadius.circular(glass ? clipRadius : radius),
              child: Container(
                color: glass ? null : pal.floating,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: w * shownProg,
                      child: Container(color: accent.withValues(alpha: 0.25)),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      top: 0,
                      bottom: 0,
                      child: Row(
                        children: [
                          tx(
                            fmtTime(elapsed),
                            12,
                            w: w600,
                            c: pal.ink,
                            tnum: true,
                          ),
                          const Spacer(),
                          tx(
                            fmtTime(duration),
                            12,
                            w: w600,
                            c: pal.muted,
                            tnum: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    }
    return track(
      // The position ticks 10× a second; rebuild only when the shown second,
      // played pixel or lyric line changes
      child: ValueListenableBuilder<(int, int, int)>(
        valueListenable: _shown!,
        builder: (context, _, _) {
          final prog = app.progress;
          final duration = app.playbackDuration;
          return Scrubber(
            onChanged: app.scrub,
            onCancel: app.cancelScrub,
            onCommit: app.seek,
            builder: (_, at, dragging) {
              final lyricIdx = app.lyricIndex;
              final activeLyric = lyricIdx >= 0
                  ? app.lyricLines[lyricIdx].text
                  : null;
              // With the mini lyric setting on, the lyric is always shown; off, only while the mouse is over the
              // progress bar (or dragging). Hovering other player bar buttons doesn't count.
              final showLyric =
                  activeLyric != null &&
                  (app.miniLyric || at != null || dragging);
              // While dragging, the time on the left follows the hand.
              final elapsed = dragging && at != null
                  ? at * duration
                  : app.position;
              return TipAnchor(
                text: fmtTime((at ?? 0) * duration),
                show: at != null && !dragging,
                dx: (at ?? 0) * w,
                child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(glass ? clipRadius : 22),
                  child: Container(
                    color: glass ? null : pal.floating,
                    child: Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: w * prog,
                          child: Container(
                            color: pal.dark ? wa(0.18) : ba(0.08),
                          ),
                        ),
                        if (at != null && !dragging && at > prog)
                          Positioned(
                            left: w * prog,
                            top: 0,
                            bottom: 0,
                            width: w * (at - prog),
                            child: Container(
                              color: pal.dark ? wa(0.08) : ba(0.04),
                            ),
                          ),
                        if (dragging)
                          Positioned(
                            left: w * prog - 1,
                            top: 12,
                            bottom: 12,
                            width: 2,
                            child: Container(
                              decoration: squircle(1, color: accent),
                            ),
                          )
                        else if (at != null)
                          Positioned(
                            left: w * at - 1,
                            top: 0,
                            bottom: 0,
                            width: 2,
                            child: Container(color: pal.ink),
                          ),
                        // Final: normally "played … total" is vertically centered; when hovering with lyrics, this line
                        // slides down and the current lyric fades in above. Lyric changes replace directly without animation.
                        // With keys: on hover a preview bar and cursor line are inserted before; without keys
                        // these two layers would rebuild as new widgets and the implicit animations would be lost.
                        Positioned(
                          key: const ValueKey('lyric'),
                          left: 18,
                          right: 18,
                          top: 13,
                          child: IgnorePointer(
                            child: AnimatedOpacity(
                              opacity: showLyric ? 1 : 0,
                              duration: _lyricAnim,
                              curve: Curves.easeOutCubic,
                              child: AnimatedSlide(
                                offset: showLyric
                                    ? Offset.zero
                                    : const Offset(0, 0.4),
                                duration: _lyricAnim,
                                curve: Curves.easeOutCubic,
                                child: tx(
                                  activeLyric ?? '',
                                  14,
                                  w: w600,
                                  c: pal.ink,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          key: const ValueKey('time'),
                          left: 18,
                          right: 18,
                          top: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: AnimatedAlign(
                              // In the 64-high bar: 0 is centered (top 25), 0.44 is about top 36.
                              alignment: Alignment(-1, showLyric ? 0.44 : 0),
                              duration: _lyricAnim,
                              curve: Curves.easeOutCubic,
                              child: Row(
                                children: [
                                  // Make room for lyrics on hover: played time goes from white to gray.
                                  TweenAnimationBuilder<Color?>(
                                    tween: ColorTween(
                                      end: showLyric ? pal.muted : pal.ink,
                                    ),
                                    duration: _lyricAnim,
                                    curve: Curves.easeOutCubic,
                                    builder: (_, c, _) => tx(
                                      fmtTime(elapsed),
                                      12,
                                      w: w600,
                                      c: c,
                                      tnum: true,
                                    ),
                                  ),
                                  const Spacer(),
                                  tx(
                                    fmtTime(duration),
                                    12,
                                    w: w600,
                                    c: pal.muted,
                                    tnum: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

const _lyricAnim = Duration(milliseconds: 260);

class _ControlsSeg extends StatelessWidget {
  const _ControlsSeg({this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final pal = onDark ? Palette.darkPalette : P;
    // The three controls share one AppKit pane. Keep it visible on hover.
    final native = NativeGlass.supported && _playerGlass(context, onDark);
    Widget btn(String icon, String tip, double size, VoidCallback onTap) => Tap(
      tip: tip,
      onTap: onTap,
      builder: (_, h, p) => AnimatedContainer(
        duration: fast,
        width: 52,
        height: 64,
        alignment: Alignment.center,
        decoration: squircle(
          22,
          color: !h
              ? const Color(0x00000000)
              : native
              ? pal.ink.withValues(alpha: p ? .18 : .11)
              : pal.hover,
        ),
        child: PressScale(
          pressed: p,
          down: 0.86,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (c, a) => ScaleTransition(
              scale: a,
              child: FadeTransition(opacity: a, child: c),
            ),
            child: Ico(icon, key: ValueKey(icon), size: size, color: pal.ink),
          ),
        ),
      ),
    );
    return _Seg(
      width: 156,
      onDark: onDark,
      child: Builder(
        builder: (context) {
          final c = app.connect;
          final isRemote = c.shouldShowRemotePlayer;
          final isPlaying = isRemote ? c.remotePlaying : app.playing;
          return Row(
            children: [
              btn(
                'previous',
                context.l10n.actionPrev,
                24,
                isRemote ? c.remotePrev : app.prev,
              ),
              btn(
                isPlaying ? 'pause' : 'play',
                isPlaying ? context.l10n.actionPause : context.l10n.actionPlay,
                28,
                isRemote ? c.remoteTogglePlay : app.togglePlay,
              ),
              btn(
                'next',
                context.l10n.actionNext,
                24,
                isRemote ? c.remoteNext : app.next,
              ),
            ],
          );
        },
      ),
    );
  }
}

// ───────────── Volume (expands vertically) ─────────────

/// When collapsed, the button shows the volume level; on hover it expands upward into a vertical bar, adjusted by drag or wheel; clicking the icon mutes.
class VolumeSeg extends StatefulWidget {
  const VolumeSeg({
    super.key,
    required this.width,
    required this.base,
    required this.radius,
    required this.bg,
    required this.fill,
    this.onCover = false,
    this.shadow = false,
    this.forceDark = false,
  });
  final double width, base, radius;
  final Color bg, fill;
  final bool onCover, shadow, forceDark;

  @override
  State<VolumeSeg> createState() => _VolumeSegState();
}

class _VolumeSegState extends State<VolumeSeg> {
  bool _hover = false;
  bool _drag = false;
  // Expanded height: 2/3 of the original 240, kept even
  static const _open = 160.0;

  void _setFrom(double dy, double h) {
    final app = context.appRead;
    final next = (1 - dy / h).clamp(0.0, 1.0);
    if (app.connect.isControllingRemote) {
      app.connect.remoteSetVolume(next);
    } else {
      app.setVolume(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final c = app.connect;
    final isRemote = c.isControllingRemote;
    final open = _hover || _drag;
    final vol = isRemote
        ? (c.remoteMuted ? 0.0 : c.remoteVolume)
        : app.effectiveVolume;
    final isMuted = isRemote ? c.remoteMuted : app.muted;
    final w = widget.width;
    final base = widget.base;
    final glass = widget.onCover
        ? GlassSurface.enabled(context)
        : _playerGlass(context, widget.forceDark);
    Widget volumeSurface({required double height, required Widget child}) {
      final dark = widget.onCover || widget.forceDark || P.dark;
      final shadows = widget.shadow ? [_segShadow(dark)] : null;
      if (glass) {
        final radius = resolveRadius(
          widget.radius,
          isCard: widget.radius >= 14,
        );
        return SizedBox(
          width: w,
          height: height,
          child: GlassSurface(
            tint: widget.bg,
            dark: dark,
            cornerRadius: radius,
            interactive: false,
            child: ClipRSuperellipse(
              borderRadius: BorderRadius.circular(radius),
              child: child,
            ),
          ),
        );
      }
      return Container(
        width: w,
        height: height,
        decoration: squircle(
          widget.radius,
          color: widget.bg,
          shadows: shadows,
          side: !widget.onCover && !dark ? BorderSide(color: ba(0.06)) : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
    }

    return SizedBox(
      width: w,
      height: _open,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: open ? _open : base),
            duration: const Duration(milliseconds: 380),
            curve: const SpringCurve(bounce: 0.12),
            builder: (context, h, _) {
              // The number starts appearing at 1/4 expanded and is fully shown at 3/4 (proportional, so changing the height needs no retuning)
              final span = _open - base;
              final reveal = ((h - base - span / 4) / (span / 2)).clamp(
                0.0,
                1.0,
              );
              final fillH = (h * vol).clamp(0.0, h);
              final numOnFill = fillH > h - 36;
              Widget icon(Color c) => isMuted || vol == 0
                  ? Ico('mute', size: 24, color: c)
                  : Ico('volume', size: 24, color: c);
              return Listener(
                onPointerSignal: (e) {
                  if (e is PointerScrollEvent) {
                    if (isRemote) {
                      c.remoteSetVolume(
                        c.remoteVolume - e.scrollDelta.dy / 600,
                      );
                    } else {
                      app.setVolume(app.volume - e.scrollDelta.dy / 600);
                    }
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    if (d.localPosition.dy > h - base) {
                      if (isRemote) {
                        c.remoteToggleMute();
                      } else {
                        app.toggleMute();
                      }
                    } else {
                      _setFrom(d.localPosition.dy, h);
                    }
                  },
                  onVerticalDragStart: (d) => setState(() => _drag = true),
                  onVerticalDragUpdate: (d) => _setFrom(d.localPosition.dy, h),
                  onVerticalDragEnd: (_) => setState(() => _drag = false),
                  onVerticalDragCancel: () => setState(() => _drag = false),
                  child: volumeSurface(
                    height: h,
                    child: Stack(
                      children: [
                        // Fill = current volume
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: fillH,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 90),
                            color: glass
                                ? widget.fill.withValues(alpha: .72)
                                : widget.fill,
                          ),
                        ),
                        if (_drag)
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: fillH - 1,
                            height: 2,
                            child: Container(
                              decoration: squircle(1, color: accent),
                            ),
                          ),
                        if (reveal > 0)
                          Positioned(
                            top: 16,
                            left: 0,
                            right: 0,
                            child: Opacity(
                              opacity: reveal,
                              child: tx(
                                isMuted || vol == 0
                                    ? context.l10n.miniMute
                                    : '${(vol * 100).round()}',
                                13,
                                w: w800,
                                tnum: true,
                                align: TextAlign.center,
                                c: widget.onCover
                                    ? (numOnFill ? darkInk : wa(0.85))
                                    : (_drag
                                          ? (widget.forceDark
                                                ? Palette.darkPalette.muted
                                                : P.muted)
                                          : (widget.forceDark || P.dark
                                                ? const Color(0xFFC4C4CC)
                                                : P.muted)),
                              ),
                            ),
                          ),
                        Positioned(
                          left: (w - 24) / 2,
                          bottom: (base - 24) / 2,
                          child: icon(
                            widget.onCover
                                ? white
                                : (widget.forceDark
                                      ? Palette.darkPalette.ink
                                      : P.ink),
                          ),
                        ),
                        // On the cover: the icon inside the white fill turns dark (simulating a difference blend)
                        if (widget.onCover)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: fillH,
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.bottomCenter,
                                maxHeight: base,
                                minHeight: base,
                                child: Center(child: icon(darkInk)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// ───────────── Now Playing: rises from the bottom ─────────────

// Composite the stationary library once per slide. Opening can reuse the last
// painted glass. Closing needs a fresh capture after the library was offstage.
class _UnderlaySnapshot extends StatefulWidget {
  const _UnderlaySnapshot({required this.status, required this.child});
  final AnimationStatus status;
  final Widget child;

  @override
  State<_UnderlaySnapshot> createState() => _UnderlaySnapshotState();
}

class _UnderlaySnapshotState extends State<_UnderlaySnapshot> {
  final _snapshot = SnapshotController();

  @override
  void dispose() {
    _snapshot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _snapshot.allowSnapshotting =
        GlassSurface.enabled(context) && widget.status.isAnimating;
    return SnapshotWidget(
      controller: _snapshot,
      mode: SnapshotMode.permissive,
      autoresize: true,
      child: LiquidGlassHost(
        enabled:
            _snapshot.allowSnapshotting &&
            widget.status == AnimationStatus.reverse,
        child: widget.child,
      ),
    );
  }
}

class NowPlayingHost extends StatefulWidget {
  const NowPlayingHost({super.key, required this.controller});

  final AnimationController controller;

  @override
  State<NowPlayingHost> createState() => _NowPlayingHostState();
}

class _NowPlayingHostState extends State<NowPlayingHost> {
  AnimationController get _c => widget.controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final open = context.app.npOpen;
    if (open && _c.status != AnimationStatus.forward && _c.value < 1) {
      _c.forward();
    }
    if (!open && _c.status != AnimationStatus.reverse && _c.value > 0) {
      _c.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    context.app; // subscribe
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        if (_c.value == 0) return const SizedBox.shrink();
        final t = _c.status == AnimationStatus.reverse
            ? Curves.easeInCubic.transform(_c.value)
            : const SpringCurve(bounce: 0.04).transform(_c.value);
        return FractionalTranslation(
          translation: Offset(0, 1 - t),
          child: LiquidGlassFallback(
            enabled: _c.isAnimating && GlassSurface.enabled(context),
            child: child!,
          ),
        );
      },
      child: Shortcuts(
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
        },
        child: Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) => context.appRead.closeNowPlaying(),
            ),
          },
          child: const RepaintBoundary(
            child: Focus(autofocus: true, child: NowPlayingPage()),
          ),
        ),
      ),
    );
  }
}

// ───────────── Toast ─────────────

class ToastView extends StatelessWidget {
  const ToastView({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ValueListenableBuilder<String?>(
        valueListenable: toast,
        builder: (_, s, _) => Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.5),
                  end: Offset.zero,
                ).animate(a),
                child: c,
              ),
            ),
            child: s == null
                ? const SizedBox.shrink()
                : Container(
                    key: ValueKey(s),
                    height: 36,
                    constraints: const BoxConstraints(maxWidth: 560),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: squircle(
                      18,
                      color: const Color(0xFF2E2E33),
                      shadows: [
                        BoxShadow(
                          color: ba(0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    // Shrink to the text: no alignment, or Container fills the whole row.
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: tx(s, 13, w: w700, c: const Color(0xFFF7F7F8)),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
