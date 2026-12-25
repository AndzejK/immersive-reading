import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/main.dart';

void main() {
  test('a late clock reply cannot overwrite or unlock a later seek', () async {
    final reads = PlaybackPositionReads();
    final old = Completer<Duration?>();
    final fresh = Completer<Duration?>();
    final before = reads.read(() => old.future);
    reads.invalidate();
    final after = reads.read(() => fresh.future);
    old.complete(const Duration(seconds: 100));
    expect(await before, isNull);
    expect(await reads.read(() async => Duration.zero), isNull);
    fresh.complete(const Duration(seconds: 90));
    expect(await after, const Duration(seconds: 90));
    expect(await reads.read(() async => const Duration(seconds: 91)),
        const Duration(seconds: 91));
  });

  test('restart accepts elapsed media time but detects late jumps', () {
    const start = Duration(seconds: 90);
    const elapsed = Duration(milliseconds: 100);
    expect(positionAfterRestartMatches(start, start + elapsed * 2, elapsed, 2),
        isTrue);
    expect(positionAfterRestartMatches(start, start, elapsed, 0.75), isTrue);
    for (final shift in [-10, -1, 1, 10]) {
      expect(
          positionAfterRestartMatches(
              start, start + Duration(seconds: shift), elapsed, 1),
          isFalse);
    }
  });

  const middle = TranscriptCue(
    startMs: 120000,
    endMs: 120230,
    text: 'a word',
    wordIndex: 1,
    lineIndex: 60,
  );
  test('direct playback targets the word with timing adjustment applied once',
      () {
    expect(cuePlaybackPosition(middle, 0), const Duration(minutes: 2));
    expect(
        cuePlaybackPosition(middle, 350), const Duration(milliseconds: 119650));
    expect(cuePlaybackPosition(middle, -350),
        const Duration(milliseconds: 120350));
    expect(
        cuePositionMatches(middle, const Duration(milliseconds: 119650), 350),
        isTrue);
  });

  test('rejects adjacent words and a stale chapter-end position', () {
    for (final ms in [119600, 120250, 300000]) {
      expect(
          cuePositionMatches(middle, Duration(milliseconds: ms), 0), isFalse);
    }
    const short = TranscriptCue(
        startMs: 100, endMs: 130, text: 'a', wordIndex: 0, lineIndex: 0);
    expect(cuePositionMatches(short, const Duration(milliseconds: 131), 0),
        isFalse);
    expect(cuePlaybackPosition(short, 200), Duration.zero);
  });

  test('parses timed word highlights and HTML entities from SRT', () {
    final cues = parseSrt('''
1
00:00:02,440 --> 00:00:03,280
<font color="#FFFF00">The</font> Science &amp; Rich

2
00:00:03.280 --> 00:00:03.660
The <font color="#FFFF00">Science</font> &amp; Rich
''');

    expect(cues, hasLength(2));
    expect(cues.first.text, 'The Science & Rich');
    expect(cues.first.wordIndex, 0);
    expect(cues.last.wordIndex, 1);
    expect(cues.first.startMs, 2440);
  });

  test('groups progressive word-highlight cues into transcript lines', () {
    final cues = parseSrt('''
1
00:00:00,000 --> 00:00:00,400
<font color="#FFFF00">Hello</font> world

2
00:00:00,400 --> 00:00:00,800
Hello <font color="#FFFF00">world</font> again

3
00:00:01,000 --> 00:00:01,400
<font color="#FFFF00">Next</font> sentence.
''');

    final lines = groupCues(cues);

    expect(lines, hasLength(2));
    expect(lines.first.text, 'Hello world again');
    expect(lines.last.text, 'Next sentence.');
  });
}
