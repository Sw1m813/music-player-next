// Copyright (c) 2026 Sw1m813
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:ypm_extensions_core/ypm_extensions_core.dart';

import '../data.dart';
import '../music/lyric_formats.dart';

/// UTF-16 ranges address both Flutter paragraphs and Core Text, including
/// mixed-width text. Whitespace belongs to the layout, not to the singer.
typedef LyricCue = ({int from, int to, int startMs, int endMs});

/// Use the actual displayed string. A source may trim a word or insert spaces
/// between words, and a translation must never borrow the original's offsets.
List<LyricCue> lyricCues(
  LyricLine line, {
  required String text,
  required bool simulate,
  required int trackEndMs,
  bool translation = false,
}) {
  if (text.isEmpty || line.start < 0 || line.start >= untimedLyricStart) {
    return const [];
  }
  final end = line.end > line.start
      ? line.end
      : trackEndMs > line.start
      ? trackEndMs
      : line.start + 4000;
  if (!translation && line.hasWordTimings) {
    final units = expandWordTimingsForDisplay([
      for (final w in line.words)
        (startMs: w.start, endMs: w.end, text: w.text),
    ], end);
    final matched = _matchCues(text, units);
    if (matched.isNotEmpty) return matched;
  }
  if (!simulate) return const [];
  return _matchCues(
    text,
    buildSimulatedWordTimings(
      text: text,
      lineStartMs: line.start,
      lineEndMs: end,
    ),
  );
}

final _space = RegExp(r'\s+');

List<LyricCue> _matchCues(String text, List<KaraokeWordTiming> units) {
  if (units.isEmpty) return const [];
  // Map code units back to complete grapheme clusters. Timings can split a
  // combining mark, a variation selector, or even a joined emoji.
  final offsets = <({int from, int to})>[];
  var offset = 0;
  for (final cluster in text.characters) {
    final next = offset + cluster.length;
    final length = cluster.replaceAll(_space, '').length;
    for (var i = 0; i < length; i++) {
      offsets.add((from: offset, to: next));
    }
    offset = next;
  }
  final compact = text.replaceAll(_space, '');
  final result = <LyricCue>[];
  var cursor = 0;
  for (final unit in units) {
    final part = unit.text.replaceAll(_space, '');
    if (part.isEmpty) continue;
    if (!compact.startsWith(part, cursor)) return const [];
    var from = offsets[cursor].from;
    cursor += part.length;
    final to = offsets[cursor - 1].to;
    var start = unit.startMs;
    var end = unit.endMs;
    if (result.isNotEmpty && from < result.last.to) {
      final previous = result.removeLast();
      from = previous.from;
      start = previous.startMs;
      if (end < previous.endMs) end = previous.endMs;
    }
    result.add((
      from: from,
      to: to,
      startMs: start,
      endMs: end > start ? end : start + 1,
    ));
  }
  return cursor == compact.length ? result : const [];
}
