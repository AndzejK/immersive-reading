import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/dictionary.dart';

void main() {
  test('cleans surrounding punctuation and keeps contractions', () {
    expect(dictionaryWord('“Don’t!”'), "don't");
    expect(dictionaryWord('...'), isEmpty);
  });

  test('finds IPA after audio-only entries and tolerates missing IPA', () {
    final entry = <String, dynamic>{
      'meanings': [
        {
          'partOfSpeech': 'noun',
          'definitions': [
            {'definition': 'A greeting.'}
          ]
        }
      ],
    };
    expect(parseDefinition([entry]).ipa, isNull);
    entry['phonetics'] = [
      {'audio': 'example'},
      {'text': '/həˈləʊ/'}
    ];
    expect(parseDefinition([entry]),
        (meaning: 'A greeting.', example: null, part: 'noun', ipa: '/həˈləʊ/'));
    expect(() => parseDefinition([]), throwsFormatException);
  });

  test('keeps only an example from the selected meaning', () {
    final result = parseDefinition([
      {
        'meanings': [
          {
            'definitions': [
              {
                'definition': 'To grant.',
                'example': 'The award confers a privilege.'
              },
              {'definition': 'To discuss.', 'example': 'They confer daily.'}
            ]
          }
        ]
      }
    ]);
    expect(result.example, 'The award confers a privilege.');
  });

  testWidgets('failed request can be retried and closed', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => DefinitionDialog(
                              word: 'hello',
                              lookup: (_) async {
                                if (++attempts == 1) {
                                  throw const FormatException();
                                }
                                return (
                                  meaning: 'A greeting.',
                                  example: null,
                                  ipa: '/həˈləʊ/',
                                  part: 'noun'
                                );
                              }),
                        ),
                    child: const Text('Definition'))))));
    await tester.tap(find.text('Definition'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('A greeting.'), findsOneWidget);
    expect(find.textContaining('/həˈləʊ/'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('hello'), findsNothing);
  });

  testWidgets('missing word gives a readable message', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: DefinitionDialog(word: 'xyz', lookup: (_) async => null)));
    await tester.pumpAndSettle();
    expect(find.textContaining('No English definition'), findsOneWidget);
  });
}
