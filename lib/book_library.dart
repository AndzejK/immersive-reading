class BookFileEntry {
  const BookFileEntry({required this.name, required this.uri});

  final String name;
  final Uri uri;
}

class BookChapter {
  const BookChapter({
    required this.title,
    required this.mediaName,
    required this.mediaUri,
    this.transcriptName,
    this.transcriptUri,
  });

  final String title;
  final String mediaName;
  final Uri mediaUri;
  final String? transcriptName;
  final Uri? transcriptUri;

  BookChapter withTranscript(String name, Uri uri) => BookChapter(
        title: title,
        mediaName: mediaName,
        mediaUri: mediaUri,
        transcriptName: name,
        transcriptUri: uri,
      );

  Map<String, Object?> toJson() => {
        'title': title,
        'mediaName': mediaName,
        'mediaUri': mediaUri.toString(),
        'transcriptName': transcriptName,
        'transcriptUri': transcriptUri?.toString(),
      };

  factory BookChapter.fromJson(Map<String, dynamic> json) => BookChapter(
        title: json['title'] as String,
        mediaName: json['mediaName'] as String,
        mediaUri: Uri.parse(json['mediaUri'] as String),
        transcriptName: json['transcriptName'] as String?,
        transcriptUri: json['transcriptUri'] is String
            ? Uri.parse(json['transcriptUri'] as String)
            : null,
      );
}

const bookMediaExtensions = <String>{
  'mp3',
  'm4a',
  'aac',
  'wav',
  'flac',
  'mp4',
  'm4v',
  'mov',
  'mkv',
  'avi',
  'webm',
};

List<BookChapter> pairBookFiles(List<BookFileEntry> files) {
  final exactTranscripts = <String, List<BookFileEntry>>{};
  final fallbackTranscripts = <String, List<BookFileEntry>>{};
  final media = <BookFileEntry>[];

  for (final file in files) {
    final extension = _extension(file.name);
    if (extension == 'srt') {
      final transcriptStem = _stem(file.name);
      exactTranscripts
          .putIfAbsent(_normalize(transcriptStem), () => [])
          .add(file);
      final fallbackKey = _normalizedTranscriptStem(transcriptStem);
      if (fallbackKey != _normalize(transcriptStem)) {
        fallbackTranscripts.putIfAbsent(fallbackKey, () => []).add(file);
      }
    } else if (bookMediaExtensions.contains(extension)) {
      media.add(file);
    }
  }

  media.sort((a, b) => _naturalCompare(_stem(a.name), _stem(b.name)));
  return media.map((mediaFile) {
    final stem = _stem(mediaFile.name);
    final exact = exactTranscripts[_normalize(stem)] ?? const <BookFileEntry>[];
    final matches = exact.isNotEmpty
        ? exact
        : fallbackTranscripts[_normalizedTranscriptStem(stem)] ??
            const <BookFileEntry>[];
    final transcript = matches.length == 1 ? matches.single : null;
    return BookChapter(
      title: stem,
      mediaName: mediaFile.name,
      mediaUri: mediaFile.uri,
      transcriptName: transcript?.name,
      transcriptUri: transcript?.uri,
    );
  }).toList();
}

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

String _stem(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? name : name.substring(0, dot);
}

String _normalize(String value) => value.trim().toLowerCase();

String _normalizedTranscriptStem(String value) {
  final normalized = _normalize(value);
  return normalized.replaceFirst(RegExp(r'[_ -](color|transcript)$'), '');
}

int _naturalCompare(String a, String b) {
  final chunksA = RegExp(r'\d+|\D+').allMatches(a.toLowerCase()).toList();
  final chunksB = RegExp(r'\d+|\D+').allMatches(b.toLowerCase()).toList();
  final count =
      chunksA.length < chunksB.length ? chunksA.length : chunksB.length;
  for (var index = 0; index < count; index++) {
    final partA = chunksA[index].group(0)!;
    final partB = chunksB[index].group(0)!;
    final numberA = int.tryParse(partA);
    final numberB = int.tryParse(partB);
    final comparison = numberA != null && numberB != null
        ? numberA.compareTo(numberB)
        : partA.compareTo(partB);
    if (comparison != 0) return comparison;
  }
  return chunksA.length.compareTo(chunksB.length);
}
