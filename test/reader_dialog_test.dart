import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/main.dart';
import 'package:immersive_reading/audiobook_library.dart';
import 'package:immersive_reading/book_library.dart';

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

  testWidgets('copy the current custom color and cancel without editing',
      (tester) async {
    String? copied;
    String? saved;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    await open(
        tester,
        (context) =>
            showColorPalette(context, '#12AB34', (value) => saved = value));
    expect(find.text('#12AB34'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy color code'));
    await tester.pumpAndSettle();
    expect(copied, '#12AB34');
    await tester.tap(find.text('Edit custom color'));
    await tester.pumpAndSettle();
    await tester.showKeyboard(find.byType(TextField));
    final editor = tester.state<EditableTextState>(find.byType(EditableText));
    editor.selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    copied = null;
    editor.copySelection(SelectionChangedCause.toolbar);
    await tester.pump();
    expect(copied, '#12AB34');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fix invalid custom input and save the normalized color',
      (tester) async {
    String? saved;
    await open(
        tester,
        (context) =>
            showColorPalette(context, '#FFFFFF', (value) => saved = value));
    await tester.tap(find.text('Edit custom color'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '#xyz');
    await tester.tap(find.text('Use this color'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(find.textContaining('Enter a 6-digit'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' #abcdef ');
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a 6-digit'), findsNothing);
    await tester.tap(find.text('Use this color'));
    await tester.pumpAndSettle();
    expect(saved, '#ABCDEF');
  });

  testWidgets('preset selection and slider edits use the same color format',
      (tester) async {
    String saved = '#FFFFFF';
    await open(
        tester,
        (context) =>
            showColorPalette(context, saved, (value) => saved = value));
    await tester.tap(find.byTooltip('#FF5252'));
    await tester.pumpAndSettle();
    expect(saved, '#FF5252');
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text(saved), findsOneWidget);
    await tester.tap(find.text('Edit custom color'));
    await tester.pumpAndSettle();
    for (final slider
        in find.byType(Slider).evaluate().map((e) => e.widget as Slider)) {
      slider.onChanged!(slider.max / 2);
    }
    await tester.pumpAndSettle();
    final hex =
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(hex, matches(r'^#[A-F0-9]{6}$'));
    expect(hex, isNot(saved));
    await tester.tap(find.text('Use this color'));
    await tester.pumpAndSettle();
    expect(saved, hex);
  });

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

  test('remaining percentage rounds up until the current chapter ends', () {
    const length = Duration(seconds: 200);
    expect(remainingPercent(Duration.zero, length), 100);
    expect(remainingPercent(const Duration(seconds: 150), length), 25);
    expect(remainingPercent(const Duration(seconds: 199), length), 1);
    expect(remainingPercent(length, length), 0);
    expect(remainingPercent(length, Duration.zero), 0);
    expect(remainingPercent(length, const Duration(seconds: 400)), 50);
  });

  testWidgets('a newer follow request supersedes a distant jump',
      (tester) async {
    final lines =
        List.generate(400, (i) => TranscriptLine(index: i, text: 'line $i'));
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
        home: ListView.builder(
      controller: controller,
      itemCount: lines.length,
      itemBuilder: (_, i) => SizedBox(
          key: GlobalObjectKey(lines[i]),
          height: i < 80 ? 180 : 50,
          child: Text(lines[i].text)),
    )));
    var current = 380;
    Future<bool> follow(int index) => revealTranscriptWord(
        controller, lines, index, GlobalObjectKey(lines[index]),
        isCurrent: () => current == index);
    final first = follow(current);
    await tester.pump();
    current = 125;
    final second = follow(current);
    await tester.pumpAndSettle();
    expect(await first, isFalse);
    expect(await second, isTrue);
    expect(find.text('line 125').hitTestable(), findsOneWidget);
  });

  testWidgets('follow reveals the spoken word inside an oversized line',
      (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final lines = [TranscriptLine(index: 0, text: 'long passage')];
    final row = GlobalObjectKey(lines.first);
    final word = GlobalKey();
    await tester.pumpWidget(MaterialApp(
        home: ListView(
      controller: controller,
      children: [
        SizedBox(
            key: row,
            height: 1800,
            child: Align(
                alignment: Alignment.bottomLeft,
                child: Text('spoken', key: word))),
      ],
    )));
    final jump =
        revealTranscriptWord(controller, lines, 0, row, spokenWordKey: word);
    await tester.pumpAndSettle();
    expect(await jump, isTrue);
    expect(find.byKey(word).hitTestable(), findsOneWidget);
  });

  test('ten second skips reverse in media time and clamp at both ends', () {
    const duration = Duration(seconds: 70);
    const start = Duration(milliseconds: 45123);
    final back = skipTarget(start, duration, -10);
    expect(back, const Duration(milliseconds: 35123));
    expect(skipTarget(back, duration, 10), start);
    expect(
        skipTarget(const Duration(seconds: 3), duration, -10), Duration.zero);
    expect(skipTarget(const Duration(seconds: 65), duration, 10), duration);
  });

  testWidgets('compact timing advances and delays by 30 ms and clamps',
      (tester) async {
    var offset = 9985;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
      builder: (context, update) => CompactTimingControl(
          offsetMs: offset, onChanged: (value) => update(() => offset = value)),
    ))));
    Future<void> tap(String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pump();
    }

    await tap('Advance highlight by 30 ms');
    expect(offset, 10000);
    await tap('Delay highlight by 30 ms');
    expect(offset, 9970);
    await tap('Delay highlight by 30 ms');
    expect(offset, 9940);
    await tap('Advance highlight by 30 ms');
    expect(offset, 9970);
  });

  group('Reading settings', () {
    ReadingSettings? result;
    int? preview;

    Future<void> launch(WidgetTester tester, {bool mac = false}) async {
      result = null;
      preview = null;
      await open(tester, (context) async {
        result = await showDialog<ReadingSettings>(
          context: context,
          builder: (_) => ReadingSettingsDialog(
            initial: const ReadingSettings(offset: 100),
            transcription: mac,
            onTimingChanged: (value) => preview = value,
            previewLabel: (value) => 'Preview $value',
          ),
        );
      });
    }

    Future<void> choose(WidgetTester tester, String label) async {
      final target = find.text(label);
      await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    testWidgets('draft survives tab changes and compact timing',
        (tester) async {
      await launch(tester);
      expect(find.text('Transcription'), findsNothing);
      await choose(tester, 'All equal');
      await choose(tester, 'Justified');
      await choose(tester, 'Highlighting');
      await choose(tester, 'One color');
      await choose(tester, 'Customize colors');
      expect(find.byKey(const ValueKey('word-highlight-color')), findsNothing);
      await choose(tester, 'Highlight color');
      expect(find.byKey(const ValueKey('previous-line-color')), findsNothing);
      expect(
          find.byKey(const ValueKey('word-highlight-color')), findsOneWidget);
      for (final tooltip in [
        'Minimize settings to preview transcript',
        'Advance highlight by 30 ms',
        'Restore reading settings'
      ]) {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pumpAndSettle();
      }
      expect(preview, 130);
      expect(find.text('Preview 130'), findsOneWidget);
      await choose(tester, 'Playback');
      await choose(tester, 'Play in background');
      await choose(tester, 'Save settings');
      expect(result!.offset, 130);
      expect(result!.backgroundPlayback, isTrue);
      expect(result!.appearance.matchSizes, isTrue);
      expect(result!.appearance.justify, isTrue);
      expect(result!.appearance.hideSpoken, isTrue);
      expect(result!.appearance.keepRead, isTrue);
    });

    testWidgets('reset only affects the selected section', (tester) async {
      await launch(tester, mac: true);
      await choose(tester, 'Transcription');
      await tester.enterText(find.byType(TextFormField), 'auto');
      await choose(tester, 'Text');
      await choose(tester, 'Justified');
      await choose(tester, 'Highlighting');
      await choose(tester, 'One color');
      await choose(tester, 'Reset highlighting defaults');
      expect(preview, 0);
      await choose(tester, 'Save settings');
      expect(result!.appearance.hideSpoken, isFalse);
      expect(result!.appearance.justify, isTrue);
      expect(result!.language, 'auto');
    });

    testWidgets('narrow screen with large text can edit and cancel',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await launch(tester);
      await choose(tester, 'All equal');
      await choose(tester, 'Highlighting');
      await choose(tester, 'One color');
      expect(find.text('The current line still follows the audio.'),
          findsOneWidget);
      await choose(tester, 'Cancel');
      expect(result, isNull);
      expect(find.byType(ReadingSettingsDialog), findsNothing);
    });
  });

  testWidgets(
      'My Library resumes, expands completed books and offers recovery on a phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SavedBook book(String title) => SavedBook(
        folder: Uri.directory('/$title'),
        title: title,
        chapters: [
          BookChapter(
              title: 'Intro',
              mediaName: 'intro.mp3',
              mediaUri: Uri.file('/intro.mp3'))
        ],
        positionMs: 90000,
        durationMs: 180000);
    final reading = book('Reading');
    final done = book('Finished')..completed = true;
    LibraryChoice? result;
    Future<void> launch() => open(tester, (context) async {
          result = await showDialog<LibraryChoice>(
              context: context,
              builder: (_) => LibraryDialog(
                  books: [reading, done], unavailable: {done.folder}));
        });
    await launch();
    expect(find.text('Chapter 1 of 1 · 1:30'), findsOneWidget);
    expect(find.text('Finished'), findsNothing);
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();
    expect(result, (action: LibraryAction.resume, book: reading));
    await launch();
    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Folder unavailable'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Options for Finished'));
    await tester.tap(find.byTooltip('Options for Finished'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Locate folder'));
    await tester.pumpAndSettle();
    expect(result, (action: LibraryAction.locate, book: done));
    await launch();
    await tester.tap(find.text('Add audiobook'));
    await tester.pumpAndSettle();
    expect(result!.action, LibraryAction.add);
  });
}
