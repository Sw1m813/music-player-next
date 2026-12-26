import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sonara/data.dart';
import 'package:sonara/extensions/desktop_lyrics_controller.dart';
import 'package:sonara/extensions/karaoke_lyric_text.dart';
import 'package:sonara/l10n/l10n.dart';
import 'package:sonara/music/lrc.dart' as lrc;
import 'package:sonara/music/models.dart' as m;
import 'package:sonara/pages/settings.dart';
import 'package:sonara/state.dart';
import 'package:sonara/theme.dart';

void _clearPrefs() {
  final f = File(p.join(AppState.supportDir(), 'prefs.json'));
  if (f.existsSync()) f.deleteSync();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(_clearPrefs);
  tearDown(_clearPrefs);

  test('simulateKaraokeLrc defaults to true when unset', () {
    final app = AppState();
    addTearDown(app.dispose);
    expect(app.simulateKaraokeLrc, isTrue);
  });

  test('Lyrics.fromJson parses yrc and qrc fallbacks', () {
    final yrc = m.Lyrics.fromJson({
      'yrc': '[1000,2000](1000,1000,0)你(2000,1000,0)好',
      'translation': '[00:01.00]Hello',
    });
    expect(yrc.lines, hasLength(1));
    expect(yrc.lines.first.words, hasLength(2));
    expect(yrc.lines.first.text, '你好');
    final merged = lrc.lyricLines(yrc);
    expect(merged.first.words, hasLength(2));
    expect(merged.first.translation, 'Hello');

    final qrc = m.Lyrics.fromJson({
      'qrc': '[1000,2000]你(1000,1000)好(2000,1000)',
    });
    expect(qrc.lines, hasLength(1));
    expect(qrc.lines.first.words, hasLength(2));
    expect(qrc.lines.first.text, '你好');
  });

  test(
    'DesktopLyricsController supports 0% opacity and persists settings',
    () async {
      final app = AppState();
      addTearDown(app.dispose);
      final ctrl = DesktopLyricsController(app);
      addTearDown(ctrl.dispose);
      ctrl.attach();

      await ctrl.setOpacity(0.0);
      await ctrl.setShowCover(false);
      await ctrl.setShowProgress(false);
      await ctrl.setBoldFont(false);
      await ctrl.setTextStroke(false);
      await ctrl.setWidthScale(1.25);
      await ctrl.setCustomActiveColor(0xFF34C759);

      expect(ctrl.effectiveOpacity, 0.0);

      final second = DesktopLyricsController(app);
      addTearDown(second.dispose);
      second.attach();
      expect(second.effectiveOpacity, 0.0);
      expect(second.showCover, isFalse);
      expect(second.showProgress, isFalse);
      expect(second.boldFont, isFalse);
      expect(second.textStroke, isFalse);
      expect(second.widthScale, closeTo(1.25, 0.001));
      expect(second.customColorsEnabled, isTrue);
      expect(second.customActiveColor, 0xFF34C759);

      await second.resetThemeOverrides();
      expect(second.customColorsEnabled, isFalse);
      expect(second.userOpacityOverride, isNull);
    },
  );

  testWidgets(
    'KaraokeLyricText preserves the original CJK paragraph for simulated timing',
    (t) async {
      final app = AppState();
      addTearDown(app.dispose);
      await t.pumpWidget(
        AppScope(
          state: app,
          child: Localizations(
            locale: const Locale('zh'),
            delegates: AppLocalizations.localizationsDelegates,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: KaraokeLyricText(
                line: const LyricLine('你好世界测试折行', '', 1000, null, 5000),
                text: '你好世界测试折行',
                style: ts(20),
                activeColor: P.ink,
                inactiveColor: P.muted,
              ),
            ),
          ),
        ),
      );
      await t.pump();
      expect(find.byType(CjkText), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  test('SettingsTab exposes dedicated appearance, audio, and lyrics tabs', () {
    expect(
      SettingsTab.values,
      containsAll([
        SettingsTab.general,
        SettingsTab.appearance,
        SettingsTab.audio,
        SettingsTab.lyrics,
        SettingsTab.connect,
        SettingsTab.shortcuts,
        SettingsTab.plugins,
        SettingsTab.mcp,
        SettingsTab.about,
      ]),
    );
  });
}
