import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/main.dart';

void main() {
  Future<void> open(
      WidgetTester tester, void Function(BuildContext) action) async {
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => action(context),
                    child: const Text('Open'))))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  for (final draft in ['original', '', 'edited']) {
    testWidgets('Cancel discards "$draft" without validation', (tester) async {
      String? result = 'pending';
      await open(tester, (context) async {
        result = await showWordCorrection(context, 'original');
      });
      if (draft != 'original') {
        await tester.enterText(find.byType(TextFormField), draft);
      }
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('invalid correction can be fixed', (tester) async {
    String? result;
    await open(tester, (context) async {
      result = await showWordCorrection(context, 'old');
    });
    await tester.enterText(find.byType(TextFormField), '');
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a word or choose Cancel.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'new');
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
    expect(result, 'new');
  });

  for (final button in ['Close', 'Save']) {
    testWidgets('bookmark removal with $button', (tester) async {
      const item = WordBookmark(
          documentKey: 'doc',
          mediaName: 'media',
          lineIndex: 0,
          wordIndex: 0,
          word: 'test',
          startMs: 0);
      final saved = [item];
      await open(
          tester,
          (context) => showBookmarkEditor(context, saved, (_) => '0:00',
                  (removed) async {
                saved.removeWhere(removed.contains);
                return true;
              }));
      await tester.tap(find.byTooltip('Remove bookmark'));
      await tester.pumpAndSettle();
      expect(saved, [item]);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(saved.length, button == 'Close' ? 1 : 0);
    });
  }

  for (final button in ['Stay here', 'Play next chapter']) {
    testWidgets('chapter confirmation $button', (tester) async {
      bool? result;
      await open(tester, (context) async {
        result = await confirmNextChapter(context, 'Two');
      });
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(result, button == 'Play next chapter');
    });
  }

  test('bookmarks use saved time and up to three prior word cues across lines',
      () {
    final cues = List.generate(
        10,
        (i) => TranscriptCue(
            startMs: i * 300,
            endMs: (i + 1) * 300,
            text: 'one two',
            lineIndex: i ~/ 2,
            wordIndex: i % 2));
    WordBookmark mark(int ms) => WordBookmark(
        documentKey: 'doc',
        mediaName: 'media',
        lineIndex: 0,
        wordIndex: 0,
        word: 'one',
        startMs: ms);
    final plan = bookmarkPlayback(mark(1800), cues)!;
    expect(plan.word, same(cues[6]));
    expect(plan.start, same(cues[3]));
    expect(bookmarkPlayback(mark(600), cues)!.start, same(cues.first));
    expect(bookmarkPlayback(mark(0), cues)!.start, same(cues.first));
    expect(bookmarkPlayback(mark(9999), cues), isNull);
  });

  testWidgets('reveals offscreen bookmarks in both directions before returning',
      (tester) async {
    final lines =
        List.generate(500, (i) => TranscriptLine(index: i, text: 'line $i'));
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final targets = {485: GlobalKey(), 8: GlobalKey()};
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ListView.builder(
                controller: controller,
                itemCount: lines.length,
                itemBuilder: (_, i) => SizedBox(
                    key: GlobalObjectKey(lines[i]),
                    height: i < 200 ? 120 : 55,
                    child: Center(
                        child: Text(lines[i].text, key: targets[i])))))));
    for (final entry in targets.entries) {
      bool? visible;
      revealTranscriptWord(controller, lines, entry.key, entry.value)
          .then((value) => visible = value);
      await tester.pumpAndSettle();
      expect(visible, isTrue);
      expect(find.byKey(entry.value).hitTestable(), findsOneWidget);
    }
  });
}
