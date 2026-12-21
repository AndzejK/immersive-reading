import 'package:flutter/material.dart';

typedef SearchHit = ({int line, int start, int end});

List<SearchHit> findPassages(List<String> lines, String query) {
  final term = query.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (term.isEmpty) return [];
  final pattern =
      RegExp(RegExp.escape(term), caseSensitive: false, unicode: true);
  return [
    for (var i = 0; i < lines.length; i++)
      for (final match in pattern.allMatches(lines[i]))
        (line: i, start: match.start, end: match.end),
  ];
}

int matchingWord(String line, int start) =>
    RegExp(r'\S+').allMatches(line).takeWhile((m) => m.end <= start).length;

class TranscriptSearch extends StatefulWidget {
  const TranscriptSearch(
      {super.key, required this.lines, required this.timeLabel});

  final List<String> lines;
  final String Function(SearchHit) timeLabel;

  @override
  State<TranscriptSearch> createState() => _TranscriptSearchState();
}

class _TranscriptSearchState extends State<TranscriptSearch> {
  List<SearchHit> hits = [];
  bool searching = false;
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      title: const Text('Search transcript'),
      content: SizedBox(
        width: 520,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                  hintText: 'Word or phrase', prefixIcon: Icon(Icons.search)),
              onChanged: (value) {
                if (scroll.hasClients) scroll.jumpTo(0);
                setState(() {
                  searching = value.trim().isNotEmpty;
                  hits = findPassages(widget.lines, value);
                });
              },
              onSubmitted: (_) {
                if (hits.isNotEmpty) Navigator.pop(context, hits.first);
              },
            ),
            if (searching)
              Text(hits.isEmpty
                  ? 'No matches'
                  : '${hits.length} ${hits.length == 1 ? "match" : "matches"}'),
            Expanded(
              child: ListView.builder(
                controller: scroll,
                itemCount: hits.length,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemBuilder: (context, index) {
                  final hit = hits[index];
                  final line = widget.lines[hit.line];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text.rich(TextSpan(children: [
                      TextSpan(text: line.substring(0, hit.start)),
                      TextSpan(
                          text: line.substring(hit.start, hit.end),
                          style: TextStyle(
                              backgroundColor: colors.primary,
                              color: colors.onPrimary)),
                      TextSpan(text: line.substring(hit.end)),
                    ])),
                    subtitle:
                        Text('Line ${hit.line + 1} · ${widget.timeLabel(hit)}'),
                    onTap: () => Navigator.pop(context, hit),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
