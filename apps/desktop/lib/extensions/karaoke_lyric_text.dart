// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../data.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/frame_clock.dart';
import 'lyric_cues.dart';

/// Keeps the same shaped paragraph, selection geometry and semantics as an
/// inactive row. Only the paint of the currently sung row follows the clock.
class KaraokeLyricText extends StatefulWidget {
  const KaraokeLyricText({
    super.key,
    required this.line,
    required this.text,
    required this.style,
    required this.activeColor,
    required this.inactiveColor,
    this.textAlign,
    this.maxLines,
    this.overflow,
  });

  final LyricLine line;
  final String text;
  final TextStyle style;
  final Color activeColor;
  final Color inactiveColor;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<KaraokeLyricText> createState() => _KaraokeLyricTextState();
}

class _KaraokeLyricTextState extends State<KaraokeLyricText> {
  final _clock = FrameClock.instance;
  final _time = ValueNotifier<int>(0);
  AppState? _app;
  int _position = 0;
  double _elapsedMs = 0;
  bool _enabled = false;
  bool _running = false;
  List<LyricCue> _cues = const [];
  ({LyricLine line, String text, bool simulate, bool trans, int end})? _source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = context.app;
    final enabled = TickerMode.valuesOf(context).enabled;
    if (_enabled != enabled) {
      _enabled = enabled;
      _source = null;
    }
    if (_app != app) {
      _app?.pos.removeListener(_sync);
      _app = app;
      app.pos.addListener(_sync);
    }
    _configure();
  }

  @override
  void didUpdateWidget(KaraokeLyricText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
  }

  void _configure() {
    final app = _app!;
    final source = (
      line: widget.line,
      text: widget.text,
      simulate: app.simulateKaraokeLrc,
      trans: app.lyricMode == LyricMode.trans && widget.line.trans.isNotEmpty,
      end: (app.playbackDuration * 1000).round(),
    );
    final changed = _source != source;
    if (changed) {
      _source = source;
      _cues = lyricCues(
        source.line,
        text: source.text,
        simulate: source.simulate,
        trackEndMs: source.end,
        translation: source.trans,
      );
    }
    if (changed ||
        _position != app.effectiveLyricPositionMs ||
        _running != app.lyricClockRunning) {
      _sync();
    }
  }

  void _sync() {
    final app = _app!;
    _position = app.effectiveLyricPositionMs;
    _running = app.lyricClockRunning;
    _time.value = _position;
    _elapsedMs = 0;
    // The shared 60 Hz clock also observes minimization and hidden windows.
    // Avoid requesting frames in rests, between lyrics or after the last word.
    if (_enabled &&
        _running &&
        _cues.any((c) => c.endMs > _position && c.startMs < _position + 250)) {
      _clock.add(_tick);
    } else {
      _clock.remove(_tick);
    }
  }

  void _tick(Duration _, double dt) {
    _elapsedMs += dt * 1000;
    // A stalled source cannot run away. Pauses, seeks and offset changes
    // snap to the player position through _sync.
    _time.value = _position + math.min(_elapsedMs.round(), 250);
    if (_elapsedMs >= 250 || _time.value >= _cues.last.endMs) {
      _clock.remove(_tick);
    }
  }

  @override
  void dispose() {
    _app?.pos.removeListener(_sync);
    _clock.remove(_tick);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = CjkText(
      widget.text,
      textAlign: widget.textAlign,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      style: widget.style.copyWith(color: widget.activeColor),
    );
    if (_cues.isEmpty) return text;
    return RepaintBoundary(
      child: _Sweep(
        time: _time,
        cues: _cues,
        active: widget.activeColor,
        inactive: widget.inactiveColor,
        reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
        child: text,
      ),
    );
  }
}

class _Sweep extends SingleChildRenderObjectWidget {
  const _Sweep({
    required this.time,
    required this.cues,
    required this.active,
    required this.inactive,
    required this.reduceMotion,
    required super.child,
  });

  final ValueListenable<int> time;
  final List<LyricCue> cues;
  final Color active;
  final Color inactive;
  final bool reduceMotion;

  @override
  _RenderSweep createRenderObject(BuildContext context) => _RenderSweep(this);

  @override
  void updateRenderObject(BuildContext context, _RenderSweep renderObject) {
    renderObject.config = this;
  }
}

typedef _Fragment = ({Rect bounds, bool rtl, double start, double end});

/// Clip the already shaped text, so a word spanning a line break lights up
/// in reading order and an "i" does not consume as much space as a "W".
class _RenderSweep extends RenderProxyBox {
  _RenderSweep(this._config);
  _Sweep _config;
  List<_Fragment>? _fragments;

  set config(_Sweep value) {
    if (_config.cues != value.cues) _fragments = null;
    if (attached && _config.time != value.time) {
      _config.time.removeListener(markNeedsPaint);
      value.time.addListener(markNeedsPaint);
    }
    _config = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _config.time.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _config.time.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() {
    super.performLayout();
    _fragments = null;
  }

  List<_Fragment> _measure(RenderParagraph paragraph) {
    final result = <_Fragment>[];
    for (final cue in _config.cues) {
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: cue.from, extentOffset: cue.to),
        boxHeightStyle: ui.BoxHeightStyle.max,
      );
      final width = boxes.fold(0.0, (v, b) => v + b.right - b.left);
      if (width <= 0) continue;
      final msPerPixel = (cue.endMs - cue.startMs) / width;
      var start = cue.startMs.toDouble();
      for (final box in boxes) {
        final bounds = box.toRect();
        if (bounds.isEmpty) continue;
        final end = start + bounds.width * msPerPixel;
        result.add((
          bounds: bounds,
          rtl: box.direction == TextDirection.rtl,
          start: start,
          end: end,
        ));
        start = end;
      }
    }
    return result;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final paragraph = child;
    if (paragraph is! RenderParagraph || paragraph.needsCompositing) {
      super.paint(context, offset);
      return;
    }
    final fragments = _fragments ??= _measure(paragraph);
    final now = _config.time.value;
    final pending = Path();
    final singing = <_Fragment>[];
    for (final f in fragments) {
      if (now <= f.start) {
        pending.addRect(f.bounds);
      } else if (now < f.end) {
        singing.add(f);
      }
    }
    if (singing.isEmpty && pending.getBounds().isEmpty) {
      super.paint(context, offset);
      return;
    }
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    final layer = (Offset.zero & size).inflate(24);
    canvas.saveLayer(layer, Paint());
    super.paint(context, Offset.zero);
    canvas.drawPath(
      pending,
      Paint()
        ..isAntiAlias = false
        ..color = _config.inactive
        ..blendMode = BlendMode.srcIn,
    );
    for (final f in singing) {
      canvas.drawRect(
        f.bounds,
        Paint()
          ..isAntiAlias = false
          ..blendMode = BlendMode.clear,
      );
    }
    canvas.restore();
    for (final f in singing) {
      _paintWord(context, f, now);
    }
    canvas.restore();
  }

  void _paintWord(PaintingContext context, _Fragment f, int now) {
    final canvas = context.canvas;
    final rect = f.bounds;
    final duration = f.end - f.start;
    final fraction = (now - f.start) / duration;
    final pulse = _config.reduceMotion
        ? 0.0
        : math.sin(math.pi * fraction) * (duration / 650).clamp(0.25, 1.0);
    final feather = math.min(rect.width * .42, rect.height * .32);
    final edge = (rect.width + 2 * feather) * fraction - feather;
    final x = f.rtl ? rect.right - edge : rect.left + edge;
    final dx = f.rtl ? -feather : feather;
    final bright = Color.lerp(
      _config.active,
      const Color(0xffffffff),
      .16 * pulse,
    )!;
    final gradient = ui.Gradient.linear(Offset(x - dx, 0), Offset(x + dx, 0), [
      bright,
      _config.inactive,
    ]);
    canvas.save();
    canvas.translate(0, -rect.height * .065 * pulse);
    if (pulse > .05) {
      final blur = rect.height * .13;
      canvas.saveLayer(
        rect.inflate(blur * 3),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur)
          ..color = Color.fromRGBO(255, 255, 255, .46 * pulse),
      );
      // Keep the halo behind the moving edge, especially on held vowels.
      final lit = f.rtl
          ? Rect.fromLTRB(
              x.clamp(rect.left, rect.right),
              rect.top,
              rect.right,
              rect.bottom,
            )
          : Rect.fromLTRB(
              rect.left,
              rect.top,
              x.clamp(rect.left, rect.right),
              rect.bottom,
            );
      canvas.clipRect(lit, doAntiAlias: false);
      super.paint(context, Offset.zero);
      canvas.restore();
    }
    canvas.clipRect(rect, doAntiAlias: false);
    canvas.saveLayer(rect, Paint());
    super.paint(context, Offset.zero);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = gradient
        ..blendMode = BlendMode.srcIn,
    );
    canvas.restore();
    canvas.restore();
  }
}
