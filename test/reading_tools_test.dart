import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/dictionary.dart';
import 'package:immersive_reading/main.dart';
import 'package:immersive_reading/reading_dialogs.dart';
import 'package:immersive_reading/reading_tools.dart';

void main() {
  test('sentence navigation crosses blocks, handles titles and closing quotes',
      () {
    final sentences = groupSentences([
      (text: 'Dr.', line: 0, start: 0, end: 90),
      (text: 'Bell', line: 0, start: 100, end: 200),
      (text: 'said', line: 1, start: 200, end: 290),
      (text: '“Hi!”', line: 1, start: 300, end: 460),
      (text: 'Bye.', line: 1, start: 450, end: 650),
    ]);
    expect(sentences.length, 2);
    expect(sentenceAt(sentences, 449)!.text, 'Dr. Bell said “Hi!”');
    expect(sentences.first.end, 450);
    expect(sentenceAt(sentences, 450)!.first, 4);
    expect(sentenceAt(sentences, -1)!.first, 0);
    expect(sentenceAt([], 0), isNull);
  });
  test('rewind steps through short sentences and stops at the first', () {
    final sentences = groupSentences([
      (text: 'Wait.', line: 0, start: 100, end: 500),
      (text: 'Really?', line: 0, start: 500, end: 800),
      (text: 'Yes.', line: 1, start: 800, end: 1200),
    ]);
    expect(rewindTarget(sentences, 1000), sentences.last);
    expect(rewindTarget(sentences, 840), sentences[1]);
    expect(rewindTarget(sentences, 500), sentences.first);
    expect(rewindTarget(sentences, 100), sentences.first);
    expect(
        rewindTarget(sentences, 801, pausedAfter: sentences[1]), sentences[1]);
    expect(rewindTarget([], 100), isNull);
  });
  test('unpunctuated transcripts use line boundaries', () {
    final sentences = groupSentences([
      (text: 'hello', line: 0, start: 0, end: 80),
      (text: 'there', line: 0, start: 80, end: 150),
      (text: 'second line', line: 1, start: 170, end: 220),
    ]);
    expect(sentences.map((s) => s.text), ['hello there', 'second line']);
  });

  test('theme roundtrip includes layout and rejects invalid colors', () {
    const theme = ReadingTheme(
        background: '#ABCDEF',
        previous: '#000000',
        current: '#123456',
        future: '#FAFAFA',
        highlight: '#FFFF00',
        size: 28,
        matchSizes: true,
        justify: true,
        hideSpoken: false,
        keepRead: true);
    expect(ReadingTheme.parse(jsonDecode(jsonEncode(theme)))!.toJson(),
        theme.toJson());
    expect(
        ReadingTheme.parse({...theme.toJson(), 'background': 'red'}), isNull);
  });

  test('book context uses the selected occurrence and preserves emphasis', () {
    expect(
        notebookSentence(
            ['Old ending. This is', 'very very good. Next.'], 1, 2),
        'This is very very good.');
    expect(notebookSentence(['Go away. Go home.'], 0, 2), 'Go home.');
    expect(notebookSentence(['Dr. Bell', 'sang.'], 0, 1), 'Dr. Bell sang.');
  });
  test('old repeated cue text stays intact behind the cleaned excerpt', () {
    const raw =
        'to everybody. Feel that you are Feel that you are getting rich, and that in so doing, and that in so doing, you you are making others rich, are making others rich, and conferring and conferring benefits on all.';
    final saved = VocabularyEntry.fromJson(
        {'word': 'conferring', 'sentence': raw, 'source': 'Chapter 4'});
    expect(saved.excerpt,
        'Feel that you are getting rich, and that in so doing, you are making others rich, and conferring benefits on all.');
    expect(saved.toJson()['sentence'], raw);
    expect(legacyExcerpt('Very, very good.', 'good'), 'Very, very good.');
  });

  const entry = VocabularyEntry(
      word: 'bird',
      sentence: 'The bird sang.',
      source: 'Chapter 1',
      meaning: 'A feathered animal.',
      ipa: '/bɜːd/');
  test(
      'journal persists definitions, listening time and distinct chapters in order',
      () async {
    final folder = await Directory.systemTemp.createTemp('reader-journal-test');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/journal.json');
    await file.writeAsString('{"listeningMs":1234,"chapters":[],"words":[]}');
    final journal = ReadingJournal();
    await journal.load(file: file);
    journal.chapters.addAll(['a', 'a']);
    final first = journal.save();
    journal.words.add(entry);
    await Future.wait([first, journal.save()]);
    final restored = ReadingJournal();
    await restored.load(file: file);
    expect(restored.words.single.toJson(), entry.toJson());
    expect(restored.chapters, {'a'});
    expect(restored.listening.inMilliseconds, 1234);
  });

  Future<void> open(WidgetTester t, void Function(BuildContext) action) async {
    await t.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => action(context),
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  for (final button in ['Use this color', 'Cancel']) {
    testWidgets('edit hex directly then $button', (t) async {
      String? result;
      await open(
          t,
          (context) =>
              showColorPalette(context, '#FFFFFF', (value) => result = value));
      await t.enterText(find.byType(TextFormField), '#GG');
      await t.tap(find.text('Use this color'));
      await t.pumpAndSettle();
      expect(find.textContaining('Enter a 6-digit'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), ' #12ab34 ');
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect(result, button == 'Cancel' ? null : '#12AB34');
      expect(t.takeException(), isNull);
    });
  }

  for (final button in ['Close', 'Save']) {
    testWidgets('search and remove a notebook entry then $button', (t) async {
      List<VocabularyEntry>? result;
      await open(t, (context) async {
        result = await editNotebook(context, [entry]);
      });
      expect(find.text('/bɜːd/'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'other');
      await t.pumpAndSettle();
      expect(find.text('No matches.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'SANG');
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Remove bird'));
      await t.pumpAndSettle();
      await t.tap(find.text(button));
      await t.pumpAndSettle();
      expect(result, button == 'Close' ? isNull : isEmpty);
    });
  }

  testWidgets('add an example, search and save it offline', (t) async {
    List<VocabularyEntry>? result;
    await open(t, (context) async {
      result = await editNotebook(context, [entry]);
    });
    await t.tap(find.text('Add example'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'A bird flew away.');
    await t.tap(find.text('Apply'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'flew');
    await t.pumpAndSettle();
    expect(find.text('Example'), findsOneWidget);
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(VocabularyEntry.fromJson(result!.single.toJson()).example,
        'A bird flew away.');
    expect(entry.example, isNull);
  });
  testWidgets('save dictionary entry with IPA', (t) async {
    Definition? saved;
    await t.pumpWidget(MaterialApp(
        home: DefinitionDialog(
            word: 'bird',
            lookup: (_) async => (
                  meaning: entry.meaning!,
                  example: null,
                  ipa: entry.ipa,
                  part: 'noun'
                ),
            onSave: (e) => saved = e)));
    await t.pumpAndSettle();
    await t.tap(find.text('Save to notebook'));
    expect(saved?.ipa, entry.ipa);
    expect(saved?.meaning, entry.meaning);
  });
}
