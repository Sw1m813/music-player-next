// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ypm_extensions_core/ypm_extensions_core.dart';

import '../l10n/l10n.dart';
import '../pages/settings.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/liquid_glass.dart';
import '../ui/modal_depth.dart';
import '../ui/tap.dart';
import 'audio_pro_ui.dart';

/// Single action entry surfaced in the global `Ctrl/Cmd+K` Command Palette.
class PaletteAction {
  const PaletteAction({
    required this.id,
    required this.category,
    required this.title,
    this.subtitle = '',
    this.keywords = '',
    required this.run,
  });

  final String id;
  final String category;
  final String title;
  final String subtitle;
  final String keywords;
  final FutureOr<void> Function() run;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final hay = '$title $subtitle $category $keywords'.toLowerCase();
    for (final token in q.split(RegExp(r'\s+'))) {
      if (!hay.contains(token)) return false;
    }
    return true;
  }
}

/// Builds the live command list reflecting current audio devices, window state,
/// EQ/PEQ mode, and navigation destinations.
List<PaletteAction> buildCommandPaletteActions(
  BuildContext context,
  AppState app, {
  required VoidCallback onToggleMiniMode,
}) {
  final s = ExtStrings.of(currentLocale.languageCode);
  final pro = app.audioPro;
  final lyrics = app.desktopLyrics;

  return [
    PaletteAction(
      id: 'play_pause',
      category: s.commandPaletteCatPlayback,
      title: s.commandTogglePlay,
      keywords: s.kwPlayPause,
      run: () => app.togglePlay(),
    ),
    PaletteAction(
      id: 'next',
      category: s.commandPaletteCatPlayback,
      title: s.commandNextTrack,
      keywords: s.kwNext,
      run: () => app.next(),
    ),
    PaletteAction(
      id: 'prev',
      category: s.commandPaletteCatPlayback,
      title: s.commandPrevTrack,
      keywords: s.kwPrev,
      run: () => app.prev(),
    ),
    PaletteAction(
      id: 'shuffle',
      category: s.commandPaletteCatPlayback,
      title: s.commandToggleShuffle,
      keywords: s.kwShuffle,
      run: () => app.toggleShuffle(),
    ),
    PaletteAction(
      id: 'repeat',
      category: s.commandPaletteCatPlayback,
      title: s.commandCycleRepeat,
      keywords: s.kwRepeat,
      run: () {
        final next = switch (app.repeatMode) {
          LoopMode.off => LoopMode.all,
          LoopMode.all => LoopMode.one,
          LoopMode.one => LoopMode.off,
        };
        app.setLoopMode(next);
      },
    ),
    PaletteAction(
      id: 'like',
      category: s.commandPaletteCatPlayback,
      title: s.commandToggleLike,
      keywords: s.kwLike,
      run: () => app.toggleLike(),
    ),
    PaletteAction(
      id: 'eq',
      category: s.commandPaletteCatAudio,
      title: s.commandToggleEq,
      keywords: s.kwEq,
      run: () => pro.toggleActiveEq(),
    ),
    if (pro.supportsExclusiveMode)
      PaletteAction(
        id: 'exclusive',
        category: s.commandPaletteCatAudio,
        title: s.commandToggleExclusive,
        subtitle: pro.exclusiveEnabled ? s.actionEnabled : s.actionDisabled,
        keywords: s.kwExclusive,
        run: () => pro.setExclusiveMode(!pro.exclusiveEnabled),
      ),
    PaletteAction(
      id: 'bit_perfect',
      category: s.commandPaletteCatAudio,
      title: s.commandToggleBitPerfect,
      subtitle: pro.bitPerfectEnabled ? s.actionEnabled : s.actionDisabled,
      keywords: s.kwBitPerfect,
      run: () => pro.setBitPerfect(!pro.bitPerfectEnabled),
    ),
    PaletteAction(
      id: 'signal_path',
      category: s.commandPaletteCatAudio,
      title: s.commandOpenSignalPath,
      keywords: s.kwSignalPath,
      run: () => showSignalPathDialog(context, app),
    ),
    if (pro.supportsDevicePicker)
      for (final dev in pro.devices)
        PaletteAction(
          id: 'device_${dev.id}',
          category: s.commandPaletteCatAudio,
          title:
              '${s.commandSwitchDevicePrefix}${dev.id == 'auto' ? s.audioSystemDefaultDevice : dev.description}',
          subtitle: dev.id == pro.selectedDeviceId ? s.actionEnabled : '',
          keywords: s.kwOutputDevice,
          run: () => pro.selectDevice(dev.id),
        ),
    if (lyrics.supported) ...[
      PaletteAction(
        id: 'desktop_lyrics',
        category: s.commandPaletteCatWindow,
        title: lyrics.visible ? s.desktopLyricsHide : s.desktopLyricsShow,
        keywords: s.kwDesktopLyrics,
        run: () => lyrics.toggleVisible(),
      ),
      PaletteAction(
        id: 'desktop_lyrics_lock',
        category: s.commandPaletteCatWindow,
        title: lyrics.locked ? s.desktopLyricsUnlock : s.desktopLyricsLock,
        keywords: s.kwDesktopLyricsLock,
        run: () => lyrics.toggleLocked(),
      ),
    ],
    if (Platform.isWindows)
      PaletteAction(
        id: 'mini_player',
        category: s.commandPaletteCatWindow,
        title: app.miniMode ? s.miniPlayerExit : s.miniPlayerEnter,
        keywords: s.kwMiniPlayer,
        run: onToggleMiniMode,
      ),
    PaletteAction(
      id: 'nav_np',
      category: s.commandPaletteCatNav,
      title: s.commandNavNowPlaying,
      keywords: s.kwNavNowPlaying,
      run: () => app.openNowPlaying(),
    ),
    PaletteAction(
      id: 'nav_home',
      category: s.commandPaletteCatNav,
      title: s.commandNavHome,
      keywords: s.kwNavHome,
      run: () => app.go('/'),
    ),
    PaletteAction(
      id: 'nav_library',
      category: s.commandPaletteCatNav,
      title: s.commandNavLibrary,
      keywords: s.kwNavLibrary,
      run: () => app.go('/library'),
    ),
    PaletteAction(
      id: 'nav_settings',
      category: s.commandPaletteCatNav,
      title: s.commandNavSettings,
      keywords: s.kwNavSettings,
      run: () => openSettings(app),
    ),
    PaletteAction(
      id: 'nav_appearance',
      category: s.commandPaletteCatNav,
      title: s.commandNavAppearance,
      keywords: s.kwNavAppearance,
      run: () => openSettings(app, SettingsTab.appearance),
    ),
    PaletteAction(
      id: 'nav_connect',
      category: s.commandPaletteCatNav,
      title: s.commandNavConnect,
      keywords: s.kwNavConnect,
      run: () => openSettings(app, SettingsTab.connect),
    ),
    PaletteAction(
      id: 'nav_plugins',
      category: s.commandPaletteCatNav,
      title: s.commandNavPlugins,
      keywords: s.kwNavPlugins,
      run: () => openSettings(app, SettingsTab.plugins),
    ),
  ];
}

bool _commandPaletteOpen = false;

/// Opens the global fuzzy-searchable Command Palette modal (`Ctrl/Cmd+K`).
Future<void> showCommandPalette(
  BuildContext context,
  AppState app, {
  required VoidCallback onToggleMiniMode,
}) async {
  if (_commandPaletteOpen) return;
  _commandPaletteOpen = true;
  final s = ExtStrings.of(currentLocale.languageCode);
  final actions = buildCommandPaletteActions(
    context,
    app,
    onToggleMiniMode: onToggleMiniMode,
  );
  final queryController = TextEditingController();
  final inputFocus = FocusNode();
  var selected = 0;
  final lease = AppModalLease()..acquire();
  try {
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: s.actionClose,
      barrierColor: const Color(0x88000000),
      transitionDuration: const Duration(milliseconds: 140),
      pageBuilder: (ctx, _, _) => StatefulBuilder(
        builder: (ctx, setState) {
          final filtered = actions
              .where((a) => a.matches(queryController.text))
              .toList();
          if (selected >= filtered.length) selected = 0;

          void runSelected() {
            if (filtered.isEmpty) return;
            final chosen = filtered[selected];
            Navigator.of(ctx).pop();
            unawaited(Future.sync(chosen.run));
          }

          return Focus(
            onKeyEvent: (_, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.escape) {
                Navigator.of(ctx).pop();
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                if (filtered.isNotEmpty) {
                  setState(() => selected = (selected + 1) % filtered.length);
                }
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                if (filtered.isNotEmpty) {
                  setState(
                    () => selected =
                        (selected - 1 + filtered.length) % filtered.length,
                  );
                }
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.enter) {
                runSelected();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Align(
              alignment: const Alignment(0, -0.35),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 560,
                  maxHeight: 460,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GlassCard(
                    popup: true,
                    decoration: squircle(
                      18,
                      color: P.surface,
                      side: BorderSide(color: P.line),
                      shadows: [
                        BoxShadow(
                          color: ba(0.45),
                          blurRadius: 32,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [
                                    if (queryController.text.isEmpty)
                                      IgnorePointer(
                                        child: tx(
                                          s.commandPalettePlaceholder,
                                          14,
                                          w: w500,
                                          c: P.muted,
                                        ),
                                      ),
                                    EditableText(
                                      controller: queryController,
                                      focusNode: inputFocus,
                                      autofocus: true,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: P.ink,
                                      ),
                                      cursorColor: accent,
                                      backgroundCursorColor: P.muted,
                                      onChanged: (_) =>
                                          setState(() => selected = 0),
                                      onSubmitted: (_) => runSelected(),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: squircle(
                                  6,
                                  color: P.raised,
                                  side: BorderSide(color: P.line),
                                ),
                                child: tx('ESC', 10, w: w700, c: P.muted),
                              ),
                            ],
                          ),
                        ),
                        Container(height: 1, color: P.line),
                        Flexible(
                          child: filtered.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: tx(
                                    s.commandPaletteEmpty,
                                    13,
                                    w: w500,
                                    c: P.muted,
                                  ),
                                )
                              : ListView.builder(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                    horizontal: 6,
                                  ),
                                  itemCount: filtered.length,
                                  itemBuilder: (_, i) {
                                    final item = filtered[i];
                                    final active = i == selected;
                                    return Tap(
                                      onTap: () {
                                        selected = i;
                                        runSelected();
                                      },
                                      builder: (_, h, _) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 9,
                                        ),
                                        decoration: squircle(
                                          10,
                                          color: active
                                              ? accent.withValues(alpha: 0.16)
                                              : (h
                                                    ? P.hover
                                                    : const Color(0x00000000)),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  tx(
                                                    item.title,
                                                    13,
                                                    w: active ? w700 : w600,
                                                    c: active ? accent : P.ink,
                                                    lines: 1,
                                                  ),
                                                  if (item.subtitle.isNotEmpty)
                                                    tx(
                                                      item.subtitle,
                                                      11,
                                                      w: w500,
                                                      c: P.muted,
                                                      lines: 1,
                                                    ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            tx(
                                              item.category,
                                              11,
                                              w: w500,
                                              c: P.muted,
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  } finally {
    _commandPaletteOpen = false;
    inputFocus.dispose();
    queryController.dispose();
    lease.release();
  }
}
