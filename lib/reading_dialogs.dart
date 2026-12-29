import 'package:flutter/material.dart';
import 'reading_tools.dart';
import 'dictionary.dart' show dictionaryWord;

Future<int?> chooseSleepTimer(BuildContext context, Duration? remaining) {
  return showDialog<int>(
      context: context,
      builder: (context) =>
          SimpleDialog(title: const Text('Sleep timer'), children: [
            if (remaining != null)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, 0),
                  child: Text(
                      'Turn off · ${(remaining.inSeconds / 60).ceil()} min left')),
            for (final minutes in [5, 10, 15, 20, 30, 45, 60, 90])
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, minutes),
                  child: Text('$minutes minutes')),
          ]));
}

Future<void> showStatistics(BuildContext context, ReadingJournal journal) {
  final time = journal.listening;
  final unique = journal.words.map((e) => e.word).toSet().length;
  return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
              title: const Text('Reading statistics'),
              scrollable: true,
              content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${time.inHours}h ${time.inMinutes % 60}m ${time.inSeconds % 60}s listened'),
                    const SizedBox(height: 12),
                    Text(
                        '${journal.chapters.length} distinct chapters finished'),
                    const SizedBox(height: 12),
                    Text('$unique unique words in your notebook'),
                    const Divider(height: 28),
                    const Text(
                        'All time on this device. Listening time excludes pauses and buffering.'),
                  ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'))
              ]));
}

Future<String?> _editExample(BuildContext context, VocabularyEntry item) {
  var draft = item.example ?? '';
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text('Example for “${item.word}”'),
      content: TextFormField(
        initialValue: draft,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        decoration:
            const InputDecoration(hintText: 'Use the word in a short sentence'),
        onChanged: (value) => draft = value,
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: const Text('Apply')),
      ],
    ),
  );
}

Widget _passage(
    BuildContext context, String label, String sentence, String word) {
  final matches = RegExp(r'[\p{L}’\x27-]+', unicode: true).allMatches(sentence);
  final spans = <TextSpan>[];
  int start = 0;
  for (final match in matches) {
    if (dictionaryWord(match[0]!) != word) continue;
    spans.add(TextSpan(text: sentence.substring(start, match.start)));
    spans.add(TextSpan(
        text: match[0],
        style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.bold)));
    start = match.end;
  }
  spans.add(TextSpan(text: sentence.substring(start)));
  return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text.rich(TextSpan(children: spans),
            style: const TextStyle(height: 1.45)),
      ]));
}

Future<List<VocabularyEntry>?> editNotebook(
    BuildContext context, List<VocabularyEntry> entries) {
  final draft = [...entries];
  var query = '';
  var edited = false;
  return showDialog<List<VocabularyEntry>>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) {
            final results = draft
                .where((e) =>
                    e.word.contains(query) ||
                    e.sentence.toLowerCase().contains(query) ||
                    (e.legacy && e.excerpt.toLowerCase().contains(query)) ||
                    (e.example?.toLowerCase().contains(query) ?? false))
                .toList();
            return AlertDialog(
                title: const Text('Vocabulary notebook'),
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                content: SizedBox(
                    width: 460,
                    height: 440,
                    child: Column(children: [
                      if (entries.isNotEmpty)
                        TextField(
                            decoration: const InputDecoration(
                                prefixIcon: Icon(Icons.search),
                                hintText: 'Find a word or phrase'),
                            onChanged: (v) =>
                                update(() => query = v.trim().toLowerCase())),
                      Expanded(
                          child: results.isEmpty
                              ? Center(
                                  child: Text(entries.isEmpty
                                      ? 'Tap a word, open Definition and choose Save to notebook.'
                                      : draft.isEmpty
                                          ? 'Save to remove all entries.'
                                          : 'No matches.'))
                              : ListView.separated(
                                  itemCount: results.length,
                                  separatorBuilder: (_, index) =>
                                      const Divider(),
                                  itemBuilder: (context, index) {
                                    final item = results[index];
                                    final excerpt = item.excerpt;
                                    return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            Expanded(
                                                child: Text(item.word,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleLarge)),
                                            IconButton(
                                                tooltip: 'Remove ${item.word}',
                                                onPressed: () => update(
                                                    () => draft.remove(item)),
                                                icon: const Icon(
                                                    Icons.delete_outline)),
                                          ]),
                                          if (item.ipa != null ||
                                              item.part != null)
                                            Text([item.ipa, item.part]
                                                .whereType<String>()
                                                .join(' · ')),
                                          if (item.meaning != null)
                                            Text(item.meaning!),
                                          _passage(context, 'From the book',
                                              excerpt, item.word),
                                          if (excerpt != item.sentence)
                                            ExpansionTile(
                                                key: ObjectKey(item),
                                                tilePadding: EdgeInsets.zero,
                                                title: const Text(
                                                    'Original saved text'),
                                                children: [
                                                  Text(item.sentence)
                                                ]),
                                          const SizedBox(height: 4),
                                          Text(item.source,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                          if (item.example != null)
                                            _passage(context, 'Example',
                                                item.example!, item.word),
                                          TextButton.icon(
                                              onPressed: () async {
                                                final value =
                                                    await _editExample(
                                                        context, item);
                                                if (value == null ||
                                                    !context.mounted) {
                                                  return;
                                                }
                                                update(() {
                                                  draft[draft.indexOf(item)] =
                                                      item.withExample(
                                                          value.isEmpty
                                                              ? null
                                                              : value);
                                                  edited = true;
                                                });
                                              },
                                              icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 16),
                                              label: Text(item.example == null
                                                  ? 'Add example'
                                                  : 'Edit example')),
                                          if (item.meaning != null)
                                            Text(
                                                'Free Dictionary API · Wiktionary',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall),
                                        ]);
                                  })),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close')),
                  if (edited || draft.length != entries.length)
                    FilledButton(
                        onPressed: () => Navigator.pop(context, draft),
                        child: const Text('Save')),
                ]);
          }));
}

// The parent owns a draft of the theme library until Save settings.
class ThemeLibrary extends StatelessWidget {
  const ThemeLibrary(
      {super.key,
      this.initiallyExpanded = false,
      required this.themes,
      required this.current,
      required this.apply,
      required this.update});
  final bool initiallyExpanded;
  final Map<String, ReadingTheme> themes;
  final ReadingTheme current;
  final ValueChanged<ReadingTheme> apply;
  final StateSetter update;

  Future<void> _nameTheme(BuildContext context) async {
    var name = '';
    final key = GlobalKey<FormState>();
    final result = await showDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
                scrollable: true,
                title: const Text('Save current theme'),
                content: Form(
                    key: key,
                    child: TextFormField(
                        autofocus: true,
                        maxLength: 40,
                        decoration:
                            const InputDecoration(labelText: 'Theme name'),
                        onChanged: (v) => name = v.trim(),
                        validator: (_) => name.isEmpty
                            ? 'Enter a name'
                            : themes.keys.any((k) =>
                                    k.toLowerCase() == name.toLowerCase())
                                ? 'Choose a different name'
                                : null)),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate()) {
                          Navigator.pop(dialog, name);
                        }
                      },
                      child: const Text('Add theme')),
                ]));
    if (context.mounted && result != null) {
      update(() => themes[result] = current);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          tilePadding: EdgeInsets.zero,
          title: const Text('Reading themes'),
          leading: const Icon(Icons.palette_outlined),
          children: [
            const Text(
                'Save colors and text layout together. Tap a theme to apply it. Save settings to keep changes.'),
            for (final item in themes.entries)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                      backgroundColor: Color(int.parse(
                              item.value.background.substring(1),
                              radix: 16) |
                          0xff000000),
                      child: Text('Aa',
                          style: TextStyle(
                              color: Color(int.parse(
                                      item.value.current.substring(1),
                                      radix: 16) |
                                  0xff000000)))),
                  title: Text(item.key),
                  onTap: () => apply(item.value),
                  trailing: IconButton(
                      tooltip: 'Remove ${item.key}',
                      onPressed: () => update(() => themes.remove(item.key)),
                      icon: const Icon(Icons.delete_outline))),
            TextButton.icon(
                onPressed: () => _nameTheme(context),
                icon: const Icon(Icons.add),
                label: const Text('Save current theme')),
          ]);
}
