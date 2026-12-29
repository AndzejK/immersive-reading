import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

String dictionaryWord(String text) => text
    .replaceAll('’', "'")
    .replaceAll(RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true), '')
    .toLowerCase();

typedef Definition = ({
  String meaning,
  String? ipa,
  String? part,
  String? example
});

Definition parseDefinition(Object? data) {
  String? text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;
  Iterable<Map> items(Object? value) =>
      value is List ? value.whereType<Map>() : const [];

  for (final entry in items(data)) {
    var ipa = text(entry['phonetic']);
    for (final sound in items(entry['phonetics'])) {
      ipa ??= text(sound['text']);
    }
    for (final sense in items(entry['meanings'])) {
      String? meaning, example;
      for (final item in items(sense['definitions'])) {
        final candidate = text(item['definition']);
        if (candidate == null) continue;
        if (meaning == null || candidate.length < meaning.length) {
          meaning = candidate;
          example = text(item['example']);
        }
        if (meaning.length <= 160) break;
      }
      if (meaning != null) {
        return (
          meaning: meaning,
          example: example,
          ipa: ipa,
          part: text(sense['partOfSpeech'])
        );
      }
    }
  }
  throw const FormatException('Missing definition');
}

Future<Definition?> lookupDefinition(String word) async {
  if (word.isEmpty) return null;
  final client = HttpClient();
  Future<Definition?> fetch() async {
    final uri = Uri.https('api.dictionaryapi.dev', '/api/v2/entries/en/$word');
    final request = await client.getUrl(uri);
    final response = await request.close();
    if (response.statusCode == HttpStatus.notFound) return null;
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Dictionary returned ${response.statusCode}');
    }
    return parseDefinition(
        jsonDecode(await response.transform(utf8.decoder).join()));
  }

  try {
    return await fetch().timeout(const Duration(seconds: 8));
  } finally {
    client.close(force: true);
  }
}

class DefinitionDialog extends StatefulWidget {
  const DefinitionDialog(
      {super.key,
      required this.word,
      this.onSave,
      this.lookup = lookupDefinition});

  final String word;
  final ValueChanged<Definition?>? onSave;
  final Future<Definition?> Function(String) lookup;

  @override
  State<DefinitionDialog> createState() => _DefinitionDialogState();
}

class _DefinitionDialogState extends State<DefinitionDialog> {
  late Future<Definition?> result = widget.lookup(widget.word);

  @override
  Widget build(BuildContext context) => FutureBuilder<Definition?>(
        future: result,
        builder: (context, snapshot) {
          final entry = snapshot.data;
          final loading = snapshot.connectionState != ConnectionState.done;
          return AlertDialog(
            scrollable: true,
            title: Text(widget.word.isEmpty ? 'Definition' : widget.word),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (loading)
                  const LinearProgressIndicator(
                      semanticsLabel: 'Looking up definition')
                else if (snapshot.hasError)
                  const Text(
                      'Couldn’t load the definition. Check your connection and try again.')
                else if (entry == null)
                  const Text(
                      'No English definition found. Check the spelling with Correct word.')
                else ...[
                  SelectableText(entry.ipa == null
                      ? 'IPA unavailable'
                      : 'IPA  ${entry.ipa}'),
                  const SizedBox(height: 12),
                  if (entry.part != null)
                    Text(entry.part!,
                        style: const TextStyle(fontStyle: FontStyle.italic)),
                  SelectableText(entry.meaning),
                  if (entry.example != null) ...[
                    const SizedBox(height: 12),
                    SelectableText(entry.example!,
                        style: const TextStyle(fontStyle: FontStyle.italic)),
                  ],
                  const SizedBox(height: 16),
                  Text('Free Dictionary API · Wiktionary',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
            actions: [
              if (!loading && widget.onSave != null)
                FilledButton(
                    onPressed: () => widget.onSave!(entry),
                    child: Text(entry == null
                        ? 'Save word without definition'
                        : 'Save to notebook')),
              if (!loading && snapshot.hasError)
                TextButton(
                  onPressed: () {
                    final next = widget.lookup(widget.word);
                    setState(() {
                      result = next;
                    });
                  },
                  child: const Text('Retry'),
                ),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ],
          );
        },
      );
}
