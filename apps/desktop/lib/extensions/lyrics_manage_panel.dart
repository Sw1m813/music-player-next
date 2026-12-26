// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:ypm_extensions_core/ypm_extensions_core.dart';

import '../l10n/l10n.dart';
import '../pages/settings.dart' show SettingsTab, openSettings;
import '../state.dart';
import '../theme.dart';
import '../ui/dialog.dart';
import '../ui/liquid_glass.dart';
import '../ui/misc.dart' show showToast;
import '../ui/tap.dart';
import 'ext_settings_widgets.dart';

ExtStrings _extStrings() => ExtStrings.of(currentLocale.languageCode);

/// Opens the interactive lyrics management & appearance quick control card.
void showLyricsManagePanel(BuildContext context, AppState app) {
  final s = _extStrings();
  showDialogCard(
    context,
    title: s.lyricsAppearanceTitle,
    width: 440,
    body: (close) => _LyricsManageBody(app: app, onClose: close),
  );
}

class _LyricsManageBody extends StatelessWidget {
  const _LyricsManageBody({required this.app, required this.onClose});

  final AppState app;
  final VoidCallback onClose;

  Widget _pill({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) => Tap(
    onTap: onTap,
    builder: (context, hover, _) {
      final glass = GlassSurface.enabled(context);
      final tint = active ? accent : (hover ? P.hover : P.raised);
      final pill = Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: glass ? null : squircle(10, color: tint),
        child: Center(
          widthFactor: 1,
          child: tx(
            label,
            12,
            w: w600,
            c: active
                ? (accent.computeLuminance() > .32 ? darkInk : white)
                : P.ink,
            lines: 1,
          ),
        ),
      );
      return glass
          ? GlassSwitchTrack(
              tint: tint,
              amount: active ? 1 : 0,
              height: 36,
              radius: 10,
              child: pill,
            )
          : pill;
    },
  );

  Widget _sectionLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: tx(text, 12, w: w700, c: P.muted),
  );

  @override
  Widget build(BuildContext context) {
    final s = _extStrings();
    return ListenableBuilder(
      listenable: Listenable.merge([
        app,
        app.themeEngine,
        if (app.desktopLyrics.supported) app.desktopLyrics,
      ]),
      builder: (_, _) {
        final offsetMs = app.lyricOffsetMs;
        final te = app.themeEngine;
        final fontSize =
            te.prefs.lyricsFontSizeOverride ?? activeTheme.lyricsFontSize;
        final blur =
            te.prefs.inactiveLyricsBlurOverride ??
            activeTheme.inactiveLyricsBlur;
        final align = te.prefs.lyricsAlignOverride ?? ThemeLyricsAlign.left;
        final plugins = app.lyricsCapablePlugins;

        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Timing Offset
              _sectionLabel(s.lyricsOffset),
              Row(
                children: [
                  ExtActionChip(
                    label: '-0.5s',
                    onTap: () => app.adjustLyricOffset(-500),
                  ),
                  const SizedBox(width: 6),
                  ExtActionChip(
                    label: '-0.1s',
                    onTap: () => app.adjustLyricOffset(-100),
                  ),
                  Expanded(
                    child: Center(
                      child: tx(
                        s.lyricsOffsetValue(offsetMs),
                        14,
                        w: w700,
                        c: offsetMs == 0 ? P.muted : accent,
                        tnum: true,
                      ),
                    ),
                  ),
                  ExtActionChip(
                    label: '+0.1s',
                    onTap: () => app.adjustLyricOffset(100),
                  ),
                  const SizedBox(width: 6),
                  ExtActionChip(
                    label: '+0.5s',
                    onTap: () => app.adjustLyricOffset(500),
                  ),
                ],
              ),
              if (offsetMs != 0) ...[
                const SizedBox(height: 8),
                ExtActionChip(
                  label: s.lyricsOffsetReset,
                  onTap: app.resetLyricOffset,
                ),
              ],
              const SizedBox(height: 18),

              // Translation Mode
              _sectionLabel(s.lyricsDisplayMode),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: s.lyricsModeOriginal,
                    active: app.lyricMode == LyricMode.original,
                    onTap: () => app.setLyricMode(LyricMode.original),
                  ),
                  _pill(
                    label: s.lyricsModeBoth,
                    active: app.lyricMode == LyricMode.both,
                    onTap: () => app.setLyricMode(LyricMode.both),
                  ),
                  _pill(
                    label: s.lyricsModeTrans,
                    active: app.lyricMode == LyricMode.trans,
                    onTap: () => app.setLyricMode(LyricMode.trans),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Lyrics Source
              _sectionLabel(s.lyricsSource),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: s.lyricsSourceAuto,
                    active: app.lyricsSourceId.isEmpty,
                    onTap: () => app.setLyricsSourceId(''),
                  ),
                  for (final src in plugins)
                    _pill(
                      label: src.info.name,
                      active: app.lyricsSourceId == src.id,
                      onTap: () => app.setLyricsSourceId(src.id),
                    ),
                ],
              ),
              const SizedBox(height: 18),

              // Typography & Appearance
              _sectionLabel(s.lyricsFontSize),
              Row(
                children: [
                  ExtActionChip(
                    label: 'A-',
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        lyricsFontSizeOverride: ExtConfig.lyricsFontSize.clamp(
                          fontSize - 2,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: tx(
                        '${fontSize.round()} px',
                        14,
                        w: w700,
                        c: P.ink,
                        tnum: true,
                      ),
                    ),
                  ),
                  ExtActionChip(
                    label: 'A+',
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        lyricsFontSizeOverride: ExtConfig.lyricsFontSize.clamp(
                          fontSize + 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              _sectionLabel(s.lyricsAlignment),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: s.lyricsAlignLeft,
                    active: align == ThemeLyricsAlign.left,
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        lyricsAlignOverride: ThemeLyricsAlign.left,
                      ),
                    ),
                  ),
                  _pill(
                    label: s.lyricsAlignCenter,
                    active: align == ThemeLyricsAlign.center,
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        lyricsAlignOverride: ThemeLyricsAlign.center,
                      ),
                    ),
                  ),
                  _pill(
                    label: s.lyricsAlignRight,
                    active: align == ThemeLyricsAlign.right,
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        lyricsAlignOverride: ThemeLyricsAlign.right,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              _sectionLabel(s.lyricsBlur),
              Row(
                children: [
                  ExtActionChip(
                    label: '-',
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        inactiveLyricsBlurOverride: ExtConfig.inactiveLyricsBlur
                            .clamp(blur - 1.0),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: tx(
                        blur.toStringAsFixed(1),
                        14,
                        w: w700,
                        c: P.ink,
                        tnum: true,
                      ),
                    ),
                  ),
                  ExtActionChip(
                    label: '+',
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        inactiveLyricsBlurOverride: ExtConfig.inactiveLyricsBlur
                            .clamp(blur + 1.0),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExtActionChip(
                    label: s.lyricsResetAppearance,
                    onTap: () => te.updatePrefs(
                      te.prefs.copyWith(
                        clearLyricsAlign: true,
                        clearLyricsFontSize: true,
                        clearInactiveLyricsBlur: true,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),
              _pill(
                label: s.lyricsSimulateKaraoke,
                active: app.simulateKaraokeLrc,
                onTap: () => app.setSimulateKaraokeLrc(!app.simulateKaraokeLrc),
              ),

              if (app.desktopLyrics.supported) ...[
                const SizedBox(height: 18),
                _sectionLabel(s.desktopLyricsStyle),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _pill(
                      label: s.desktopLyricsToggle,
                      active: app.desktopLyrics.visible,
                      onTap: () => app.desktopLyrics.toggleVisible(),
                    ),
                    _pill(
                      label: s.desktopLyricsLock,
                      active: app.desktopLyrics.locked,
                      onTap: () => app.desktopLyrics.toggleLocked(),
                    ),
                    _pill(
                      label: s.desktopLyricsStyleCard,
                      active:
                          app.desktopLyrics.effectiveStyle ==
                          ThemeDesktopLyricsStyle.card,
                      onTap: () => app.desktopLyrics.setStyle(
                        ThemeDesktopLyricsStyle.card,
                      ),
                    ),
                    _pill(
                      label: s.desktopLyricsStyleClassic,
                      active:
                          app.desktopLyrics.effectiveStyle ==
                          ThemeDesktopLyricsStyle.classic,
                      onTap: () => app.desktopLyrics.setStyle(
                        ThemeDesktopLyricsStyle.classic,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _sectionLabel(s.desktopLyricsOpacity),
                Row(
                  children: [
                    ExtActionChip(
                      label: '-10%',
                      onTap: () => app.desktopLyrics.setOpacity(
                        app.desktopLyrics.effectiveOpacity - 0.1,
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: tx(
                          '${(app.desktopLyrics.effectiveOpacity * 100).round()}%',
                          13,
                          w: w700,
                          c: P.ink,
                          tnum: true,
                        ),
                      ),
                    ),
                    ExtActionChip(
                      label: '+10%',
                      onTap: () => app.desktopLyrics.setOpacity(
                        app.desktopLyrics.effectiveOpacity + 0.1,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                tx(s.desktopLyricsTransparentHint, 11, w: w500, c: P.faint),
                const SizedBox(height: 8),
                ExtActionChip(
                  label: s.desktopLyricsOpenSettings,
                  onTap: () {
                    Navigator.of(context).pop();
                    openSettings(app, SettingsTab.lyrics);
                  },
                ),
              ],

              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ExtActionChip(
                    label: s.lyricsReload,
                    onTap: () {
                      if (!app.hasQueue) return;
                      app.reloadLyrics();
                      showToast(s.lyricsReloaded);
                    },
                  ),
                  ExtActionChip(
                    label: s.lyricsCopy,
                    onTap: () {
                      final text = app.formatCurrentLyricsForCopy();
                      if (text.isEmpty) {
                        showToast(s.lyricsEmptyCopy);
                        return;
                      }
                      Clipboard.setData(ClipboardData(text: text));
                      showToast(s.lyricsCopied);
                    },
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
