import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/transcript_search.dart';

void main() {
  const lines = ['Go, go again.', 'Try (this).'];
  test('matches repeated words, phrases and literal punctuation', () {
    final hits = findPassages(lines, 'GO');
    expect(hits, hasLength(2));
    expect(matchingWord(lines.first, hits.last.start), 1);
    expect(findPassages(lines, ' Go  again ').single.start, 4);
    expect(findPassages(lines, '(this)').single.line, 1);
    expect(findPassages(lines, '  '), isEmpty);
    expect(findPassages(lines, 'again. Try'), isEmpty);
  });

  testWidgets('search updates as you type and returns the selected occurrence',
      (tester) async {
    SearchHit? selected;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                    body: TextButton(
                  onPressed: () async {
                    selected = await showDialog<SearchHit>(
                      context: context,
                      builder: (_) => TranscriptSearch(
                          lines: lines, timeLabel: (hit) => '0:0${hit.start}'),
                    );
                  },
                  child: const Text('Open'),
                )))));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'absent');
    await tester.pump();
    expect(find.text('No matches'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'go');
    await tester.pumpAndSettle();
    expect(find.text('2 matches'), findsOneWidget);
    await tester.tap(find.text('Line 1 · 0:04'));
    await tester.pumpAndSettle();
    expect(selected, (line: 0, start: 4, end: 6));
  });
}
