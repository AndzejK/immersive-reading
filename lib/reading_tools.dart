import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Each item is either one timed word or a whole untimed subtitle block.
typedef TimedText = ({String text, int line, int start, int end});

class ReadingSentence {
  const ReadingSentence(this.first, this.start, this.end, this.text);
  final int first;
  final int start;
  final int end;
  final String text;
}

List<ReadingSentence> groupSentences(List<TimedText> tokens) {
  final punctuation = RegExp(r'''[.?!…。！？]+["'”’»)\]]*$''');
  final title = RegExp(r'^(Mr|Mrs|Ms|Dr|Prof|St|Sr|Jr|e\.g|i\.e)\.$',
      caseSensitive: false);
  bool ends(String text) => punctuation.hasMatch(text) && !title.hasMatch(text);
  final useLines = !tokens.any((t) => ends(t.text));
  final result = <ReadingSentence>[];
  int first = 0;
  for (int i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    final last = i == tokens.length - 1;
    if (!last &&
        !ends(token.text) &&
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
  static const standard = ReadingTheme(
      background: '#B94F00',
      previous: '#B0B0B0',
      current: '#FFFFFF',
      future: '#000000',
      highlight: '#00FF00',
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
      this.meaning,
      this.ipa,
      this.part});
  final String word, sentence, source;
  final String? meaning, ipa, part;
  Map<String, String?> toJson() => {
        'word': word,
        'sentence': sentence,
        'source': source,
        'meaning': meaning,
        'ipa': ipa,
        'part': part
      };
  factory VocabularyEntry.fromJson(Map data) => VocabularyEntry(
      word: data['word'],
      sentence: data['sentence'],
      source: data['source'],
      meaning: data['meaning'],
      ipa: data['ipa'],
      part: data['part']);
}

/// Stopwatch measures listening time regardless of playback speed or seeks.
class ReadingJournal {
  final words = <VocabularyEntry>[];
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
      final completed = List<String>.from(data['chapters']);
      _previousMs = data['listeningMs'] as int;
      words.addAll(entries);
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
