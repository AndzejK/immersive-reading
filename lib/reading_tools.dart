import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'dictionary.dart' show dictionaryWord;
import 'reading_note.dart';

/// Each item is either one timed word or a whole untimed subtitle block.
typedef TimedText = ({String text, int line, int start, int end});

class ReadingSentence {
  const ReadingSentence(this.first, this.start, this.end, this.text);
  final int first;
  final int start;
  final int end;
  final String text;
}

final _punctuation = RegExp(r'''[.?!…。！？]+["'”’»)\]]*$''');
final _title =
    RegExp(r'^(Mr|Mrs|Ms|Dr|Prof|St|Sr|Jr|e\.g|i\.e)\.$', caseSensitive: false);
bool _endsSentence(String text) =>
    _punctuation.hasMatch(text) && !_title.hasMatch(text);

/// Read the displayed words once, even when a subtitle block has many cues.
/// Limit unpunctuated passages to a short excerpt around the selected word.
String notebookSentence(List<String> lines, int lineIndex, int wordIndex) {
  final spaces = RegExp(r'\s+');
  final words = lines[lineIndex].trim().split(spaces);
  if (wordIndex < 0 || wordIndex >= words.length) return lines[lineIndex];
  final before = words.take(wordIndex).toList();
  final after = words.skip(wordIndex).toList();
  const limit = 24;
  for (int i = lineIndex - 1; i >= 0 && before.length <= limit; i--) {
    if (before.any(_endsSentence)) break;
    before.insertAll(0, lines[i].trim().split(spaces));
  }
  for (int i = lineIndex + 1; i < lines.length && after.length <= limit; i++) {
    if (after.any(_endsSentence)) break;
    after.addAll(lines[i].trim().split(spaces));
  }
  final start = before.lastIndexWhere(_endsSentence) + 1;
  final stop = after.indexWhere(_endsSentence);
  final left = before.sublist(start);
  final right = after.take(stop < 0 ? after.length : stop + 1);
  return [
    if (left.length > limit) '…',
    ...left.skip(left.length > limit ? left.length - limit : 0),
    ...right.take(limit),
    if (right.length > limit) '…',
  ].join(' ');
}

/// Only suggest a cleaned view for older saves with multiple repeated runs.
/// Never rewrite a saved passage or collapse isolated intentional repetitions.
String legacyExcerpt(String sentence, String word) {
  final words = sentence.split(RegExp(r'\s+'));
  if (words.length > 500) return sentence;
  int runs = 0;
  for (int i = 0; i < words.length; i++) {
    for (int n = 12; n >= 2; n--) {
      if (i + 2 * n > words.length) continue;
      if (words.getRange(i, i + n).join(' ') !=
          words.getRange(i + n, i + 2 * n).join(' ')) {
        continue;
      }
      words.removeRange(i + n, i + 2 * n);
      runs++;
      break;
    }
  }
  if (runs < 2) return sentence;
  // A repeated subtitle block may also contain a single word.
  for (int i = words.length - 1; i > 0; i--) {
    if (words[i] == words[i - 1]) words.removeAt(i);
  }
  final index = words.indexWhere((w) => dictionaryWord(w) == word);
  return index < 0 ? sentence : notebookSentence([words.join(' ')], 0, index);
}

List<ReadingSentence> groupSentences(List<TimedText> tokens) {
  final useLines = !tokens.any((t) => _endsSentence(t.text));
  final result = <ReadingSentence>[];
  int first = 0;
  for (int i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    final last = i == tokens.length - 1;
    if (!last &&
        !_endsSentence(token.text) &&
        !(useLines && token.line != tokens[i + 1].line)) {
      continue;
    }
    final end = !last && token.end > tokens[i + 1].start
        ? tokens[i + 1].start
        : token.end;
    result.add(ReadingSentence(first, tokens[first].start, end,
        tokens.getRange(first, i + 1).map((t) => t.text).join(' ')));
    first = i + 1;
  }
  return result;
}

ReadingSentence? sentenceAt(List<ReadingSentence> sentences, int ms) {
  if (sentences.isEmpty) return null;
  var low = 0;
  var high = sentences.length;
  while (low + 1 < high) {
    final mid = (low + high) ~/ 2;
    if (sentences[mid].start <= ms) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return sentences[low];
}

// A confirmed native seek may land up to 40 ms after the requested cue.
// Use the playback position, so waiting between presses never resets rewind.
ReadingSentence? rewindTarget(List<ReadingSentence> sentences, int transcriptMs,
    {ReadingSentence? pausedAfter}) {
  if (pausedAfter != null) return pausedAfter;
  final current = sentenceAt(sentences, transcriptMs);
  if (current == null || transcriptMs > current.start + 40) return current;
  return sentenceAt(sentences, current.start - 1);
}

/// Only appearance belongs in a theme. Audio timing stays with the reader.
class ReadingTheme {
  const ReadingTheme(
      {required this.background,
      required this.previous,
      required this.current,
      required this.future,
      required this.highlight,
      required this.size,
      required this.matchSizes,
      required this.justify,
      required this.hideSpoken,
      required this.keepRead});
  static const darkViolet = '#2B2730';
  static const indigo = '#645CBB';
  static const softViolet = '#A084DC';
  static const lavender = '#BFACE2';
  static const paleViolet = '#F3F0FF';
  static const standard = ReadingTheme(
      background: darkViolet,
      previous: softViolet,
      current: softViolet,
      future: lavender,
      highlight: paleViolet,
      size: 31,
      matchSizes: false,
      justify: false,
      hideSpoken: false,
      keepRead: false);

  ReadingTheme copyWith(
          {String? background,
          String? previous,
          String? current,
          String? future,
          String? highlight,
          double? size,
          bool? matchSizes,
          bool? justify,
          bool? hideSpoken,
          bool? keepRead}) =>
      ReadingTheme(
          background: background ?? this.background,
          previous: previous ?? this.previous,
          current: current ?? this.current,
          future: future ?? this.future,
          highlight: highlight ?? this.highlight,
          size: size ?? this.size,
          matchSizes: matchSizes ?? this.matchSizes,
          justify: justify ?? this.justify,
          hideSpoken: hideSpoken ?? this.hideSpoken,
          keepRead: keepRead ?? this.keepRead);

  final String background, previous, current, future, highlight;
  final double size;
  final bool matchSizes, justify, hideSpoken, keepRead;

  Map<String, Object> toJson() => {
        'background': background,
        'previous': previous,
        'current': current,
        'future': future,
        'highlight': highlight,
        'size': size,
        'matchSizes': matchSizes,
        'justify': justify,
        'hideSpoken': hideSpoken,
        'keepRead': keepRead,
      };

  static ReadingTheme? parse(Object? data) {
    if (data is! Map) return null;
    final colors = ['background', 'previous', 'current', 'future', 'highlight']
        .map((key) => data[key])
        .toList();
    if (colors.any(
        (c) => c is! String || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(c))) {
      return null;
    }
    final size = data['size'];
    if (size is! num || size < 20 || size > 48) return null;
    return ReadingTheme(
        background: colors[0],
        previous: colors[1],
        current: colors[2],
        future: colors[3],
        highlight: colors[4],
        size: size.toDouble(),
        matchSizes: data['matchSizes'] == true,
        justify: data['justify'] == true,
        hideSpoken: data['hideSpoken'] == true,
        keepRead: data['keepRead'] == true);
  }
}

class VocabularyEntry {
  const VocabularyEntry(
      {required this.word,
      required this.sentence,
      required this.source,
      this.example,
      this.legacy = false,
      this.meaning,
      this.ipa,
      this.part});
  final String word, sentence, source;
  final String? meaning, ipa, part, example;
  final bool legacy;
  String get excerpt => legacy ? legacyExcerpt(sentence, word) : sentence;
  VocabularyEntry withExample(String? value) => VocabularyEntry(
      word: word,
      sentence: sentence,
      source: source,
      legacy: legacy,
      meaning: meaning,
      ipa: ipa,
      part: part,
      example: value);
  Map<String, String?> toJson() => {
        'word': word,
        'example': example,
        if (!legacy) 'context': 'transcript',
        'sentence': sentence,
        'source': source,
        'meaning': meaning,
        'ipa': ipa,
        'part': part
      };
  factory VocabularyEntry.fromJson(Map data) => VocabularyEntry(
      word: data['word'],
      example: data['example'],
      legacy: data['context'] == null,
      sentence: data['sentence'],
      source: data['source'],
      meaning: data['meaning'],
      ipa: data['ipa'],
      part: data['part']);
}

/// Stopwatch measures listening time regardless of playback speed or seeks.
class ReadingJournal {
  final words = <VocabularyEntry>[];
  final notes = <ReadingNote>[];
  final chapters = <String>{};
  final _clock = Stopwatch();
  int _previousMs = 0;
  Duration get listening =>
      Duration(milliseconds: _previousMs + _clock.elapsedMilliseconds);
  bool get running => _clock.isRunning;
  void track(bool playing) => playing ? _clock.start() : _clock.stop();

  File? _file;
  Future<void> load({File? file}) async {
    final target = file ??
        File(
            '${(await getApplicationSupportDirectory()).path}/reading_journal.json');
    if (await target.exists()) {
      final data = jsonDecode(await target.readAsString()) as Map;
      final entries = (data['words'] as List)
          .map((v) => VocabularyEntry.fromJson(v))
          .toList();
      final savedNotes = (data['notes'] as List? ?? const [])
          .map((item) => ReadingNote.fromJson(item))
          .toList();
      final completed = List<String>.from(data['chapters']);
      _previousMs = data['listeningMs'] as int;
      words.addAll(entries);
      notes.addAll(savedNotes);
      chapters.addAll(completed);
    }
    _file = target;
  }

  Future<void> _pending = Future.value();
  Future<void> save() {
    final file = _file;
    if (file == null) {
      return Future.error(const FileSystemException('Journal unavailable'));
    }
    final contents = jsonEncode({
      'listeningMs': listening.inMilliseconds,
      'chapters': chapters.toList(),
      'notes': notes,
      'words': words
    });
    final write = _pending.then((_) async {
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(contents, flush: true);
      await temp.rename(file.path);
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}
