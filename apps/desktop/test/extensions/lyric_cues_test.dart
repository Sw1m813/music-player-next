// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonara/data.dart';
import 'package:sonara/extensions/karaoke_lyric_text.dart';
import 'package:sonara/extensions/lyric_cues.dart';
import 'package:sonara/music/lyric_formats.dart';
import 'package:sonara/state.dart';

const _line = LyricLine('风  rise', '风起', 1000, null, 3000, [
  LyricWordSpan('风', 1000, 1300),
  LyricWordSpan('rise', 1700, 0),
]);

class _Player extends AppState {
  @override
  List<LyricLine> get lyricLines => const [
    _line,
    LyricLine('风  rise', '', 3000, null, 5000, [
      LyricWordSpan('风', 3000, 3450),
      LyricWordSpan('rise', 3500, 5000),
    ]),
  ];

  String artwork = '';

  void changeCover(String value) {
    artwork = value;
    notifyListeners();
  }

  @override
  Track get track =>
      Track(title: 'Preview', artist: 'Sonara', cover: artwork, seconds: 10);

  @override
  bool get hasQueue => true;

  @override
  void togglePlay() {
    playing = !playing;
    notifyListeners();
  }

  @override
  void seek(double frac) => position = frac * playbackDuration;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('UTF-16 offsets preserve source pauses, spaces, and missing ends', () {
    final cues = lyricCues(
      _line,
      text: _line.text,
      simulate: false,
      trackEndMs: 9000,
    );
    expect(cues, [
      (from: 0, to: 1, startMs: 1000, endMs: 1300),
      (from: 3, to: 7, startMs: 1700, endMs: 3000),
    ]);
  });

  test('neither simulated nor supplied timing splits grapheme clusters', () {
    const text = 'e\u0301 🌌👩‍🚀月';
    const line = LyricLine(text, '', 0, null, 4000, [
      LyricWordSpan('e', 0, 200),
      LyricWordSpan('\u0301', 200, 300),
      LyricWordSpan('🌌', 500, 1400),
      LyricWordSpan('👩‍🚀', 1500, 3000),
      LyricWordSpan('月', 3200, 4000),
    ]);
    for (final l in [line, const LyricLine(text, '', 0, null, 4000)]) {
      final cues = lyricCues(l, text: text, simulate: true, trackEndMs: 0);
      expect(cues.map((c) => text.substring(c.from, c.to)), [
        'e\u0301',
        '🌌',
        '👩‍🚀',
        '月',
      ]);
      expect(cues.every((c) => c.endMs > c.startMs), isTrue);
    }
  });

  test(
    'translation, unmatched metadata, untimed text and simulation toggles',
    () {
      expect(
        lyricCues(
          _line,
          text: _line.trans,
          translation: true,
          simulate: false,
          trackEndMs: 4000,
        ),
        isEmpty,
      );
      expect(
        lyricCues(_line, text: 'edited', simulate: false, trackEndMs: 4000),
        isEmpty,
      );
      expect(
        lyricCues(
          _line,
          text: _line.trans,
          translation: true,
          simulate: true,
          trackEndMs: 4000,
        ),
        hasLength(2),
      );
      expect(
        lyricCues(
          const LyricLine('hello', '', untimedLyricStart),
          text: 'hello',
          simulate: true,
          trackEndMs: 0,
        ),
        isEmpty,
      );
      expect(
        lyricCues(
          const LyricLine('hello', '', 80),
          text: 'hello',
          simulate: false,
          trackEndMs: 900,
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'a held word lights up across its width, freezes, and seeks back',
    (t) async {
      final app = _Player()..position = 1.5;
      addTearDown(app.dispose);
      final key = GlobalKey();
      await t.pumpWidget(
        AppScope(
          state: app,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: const SizedBox(
                  width: 200,
                  child: KaraokeLyricText(
                    line: LyricLine('WWWW', '', 1000, null, 2000, [
                      LyricWordSpan('WWWW', 1000, 2000),
                    ]),
                    text: 'WWWW',
                    style: TextStyle(
                      fontFamily: 'Ahem',
                      fontSize: 40,
                      height: 1.25,
                    ),
                    activeColor: Color(0xffffffff),
                    inactiveColor: Color(0x55ffffff),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<List<int>> samples() async {
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = box.toImageSync();
        final bytes = (await t.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        final values = [
          for (final x in [16, 78, 140])
            bytes.getUint8(((image.height ~/ 2) * image.width + x) * 4 + 3),
        ];
        image.dispose();
        return values;
      }

      final middle = await samples();
      expect(middle.first, greaterThan(230));
      expect(middle[1], inInclusiveRange(100, 220));
      expect(middle.last, lessThan(110));
      await t.pump(const Duration(milliseconds: 350));
      expect(await samples(), middle);
      app.position = 2.2;
      await t.pump();
      expect(await samples(), everyElement(greaterThan(230)));
      app.position = 0.9;
      await t.pump();
      expect(await samples(), everyElement(inInclusiveRange(80, 90)));
      app.position = 1.5;
      app.togglePlay();
      await t.pump();
      await t.pump(const Duration(milliseconds: 130));
      expect((await samples())[1], greaterThan(middle[1]));
      app.togglePlay();
      await t.pump();
      expect(await samples(), middle);
    },
  );

  testWidgets(
    'macOS overlay reuses cues, resyncs identical lines, offsets and transport',
    (t) async {
      const channel = MethodChannel('sonara/desktop_lyrics');
      final messenger = t.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final app = _Player()..position = 1.75;
      addTearDown(app.dispose);
      final overlay = app.desktopLyrics..attach();
      await overlay.setVisible(true);
      await t.pump();
      Map latest() =>
          calls.lastWhere((c) => c.method == 'update').arguments as Map;
      expect(latest()['primary'], _line.text);
      expect(latest()['cues'], [
        [0, 1, 1000, 1300],
        [3, 7, 1700, 3000],
      ]);
      app.position = 2;
      await t.pump();
      expect(latest()['positionMs'], 2000);
      expect(latest().containsKey('cues'), isFalse);
      app.position = 3.1;
      await t.pump();
      expect(latest()['cues'], [
        [0, 1, 3000, 3450],
        [3, 7, 3500, 5000],
      ]);
      app.setLyricOffset(-500);
      await t.pump();
      expect(latest()['positionMs'], 2600);
      expect((latest()['cues'] as List).first, [0, 1, 1000, 1300]);

      Future<void> native(String name, Map args) async {
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(MethodCall(name, args)),
          (_) {},
        );
        await t.pump();
      }

      await native('onAction', {'action': 'togglePlay'});
      expect(latest()['running'], isTrue);
      await native('onSeek', {'fraction': 0.42});
      expect(app.position, closeTo(4.2, 0.001));
      expect(latest()['positionMs'], 3700);
      app.scrub(0.35);
      await t.pump();
      expect(latest()['running'], isFalse);
      app.cancelScrub();
      await t.pump();
      expect(latest()['running'], isTrue);
      await native('onStateChanged', {'visible': false, 'locked': true});
      expect(overlay.locked, isTrue);
      final count = calls.length;
      app.position = 1.2;
      await t.pump();
      expect(calls, hasLength(count));
      app.setLyricOffset(0);
    },
    skip: !Platform.isMacOS,
  );

  test('macOS accepts local file URIs and clears missing artwork on a track switch', () async {
    const channel = MethodChannel('sonara/desktop_lyrics');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final loaded = Completer<Uint8List>();
    final cleared = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'setCover') return null;
      final data = (call.arguments as Map)['bytes'] as Uint8List;
      if (data.isNotEmpty && !loaded.isCompleted) loaded.complete(data);
      if (loaded.isCompleted && data.isEmpty && !cleared.isCompleted) {
        cleared.complete();
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final dir = Directory.systemTemp.createTempSync('sonara-lyrics-art-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/test art.png')..writeAsBytesSync([5, 6, 7]);
    final app = _Player()..artwork = file.uri.toString();
    addTearDown(app.dispose);
    final overlay = app.desktopLyrics..attach();
    await overlay.setVisible(true);
    expect(await loaded.future.timeout(const Duration(seconds: 4)), [5, 6, 7]);
    app.changeCover('${dir.path}/missing.png');
    await cleared.future.timeout(const Duration(seconds: 4));
    await overlay.setVisible(false);
  }, skip: !Platform.isMacOS);
}
