import 'dart:convert';
import 'dart:io';

import 'book_library.dart';

class SavedBook {
  SavedBook({
    required this.folder,
    required this.title,
    required this.chapters,
    this.bookmark,
    this.chapterIndex = 0,
    this.positionMs = 0,
    this.durationMs = 0,
    this.completed = false,
    this.lastOpened = 0,
    String? documentKey,
  }) : documentKey = documentKey ?? folder.toString();

  final Uri folder;
  final String? bookmark;
  final String title;
  // Word corrections and bookmarks must follow a relocated folder.
  final String documentKey;
  final List<BookChapter> chapters;
  int chapterIndex, positionMs, durationMs, lastOpened;
  bool completed;

  double get progress => completed
      ? 1
      : (chapterIndex +
              (durationMs > 0 ? (positionMs / durationMs).clamp(0, 1) : 0)) /
          chapters.length;

  factory SavedBook.fromJson(Map<String, dynamic> data) {
    final chapters = (data['chapters'] as List)
        .map((item) => BookChapter.fromJson(item as Map<String, dynamic>))
        .toList();
    if (chapters.isEmpty) throw const FormatException('Empty book');
    return SavedBook(
      folder: Uri.parse(data['folderUri'] as String),
      bookmark: data['folderBookmark'] as String?,
      documentKey: data['documentKey'] as String?,
      title: data['title'] as String? ?? 'Audiobook',
      chapters: chapters,
      chapterIndex:
          (data['chapterIndex'] as int? ?? 0).clamp(0, chapters.length - 1),
      positionMs: data['positionMs'] as int? ?? 0,
      durationMs: data['durationMs'] as int? ?? 0,
      lastOpened: data['lastOpened'] as int? ?? 0,
      completed: data['completed'] == true,
    );
  }

  Map<String, Object?> toJson() => {
        'folderUri': folder.toString(),
        'folderBookmark': bookmark,
        'title': title,
        'documentKey': documentKey,
        'chapters': chapters,
        'chapterIndex': chapterIndex,
        'positionMs': positionMs,
        'durationMs': durationMs,
        'completed': completed,
        'lastOpened': lastOpened,
      };
}

class AudiobookLibrary {
  final books = <Uri, SavedBook>{};
  Uri? active;
  List<SavedBook> get recent => books.values.toList()
    ..sort((a, b) => b.lastOpened.compareTo(a.lastOpened));

  factory AudiobookLibrary.decode(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final library = AudiobookLibrary();
    if (data['version'] == null && data['chapters'] is List) {
      final book = SavedBook.fromJson(data);
      library.books[book.folder] = book;
      library.active = book.folder;
    } else {
      if (data['version'] != 2) {
        throw const FormatException('Unknown library version');
      }
      for (final item in data['books'] as List) {
        final book = SavedBook.fromJson(item as Map<String, dynamic>);
        library.books[book.folder] = book;
      }
      if (data['active'] != null) {
        library.active = Uri.parse(data['active'] as String);
      }
    }
    return library;
  }
  AudiobookLibrary();

  // Refresh from disk before replacing the saved entry. Chapter indices can
  // shift when new files appear, so match the actual media filename.
  SavedBook prepare(Uri folder, String? bookmark, List<BookFileEntry> files,
      {SavedBook? previous,
      bool restart = false,
      required Uri transcriptRoot}) {
    // macOS pickers and resolved bookmarks may differ by a trailing slash.
    final existing = books[folder] ??
        (folder.scheme == 'file'
            ? books.values
                .where((entry) =>
                    entry.folder.scheme == 'file' &&
                    Uri.directory(entry.folder.toFilePath()) ==
                        Uri.directory(folder.toFilePath()))
                .firstOrNull
            : null);
    if (previous != null && existing != null && previous != existing) {
      throw const FormatException('That folder belongs to another book.');
    }
    final old = previous ?? existing;
    final chapters = pairBookFiles(files);
    if (chapters.isEmpty) {
      throw const FormatException('No supported media in this folder.');
    }
    var index = 0;
    if (old != null) {
      final byName = {for (final c in old.chapters) c.mediaName: c};
      for (var i = 0; i < chapters.length; i++) {
        final saved = byName[chapters[i].mediaName];
        final uri = saved?.transcriptUri;
        if (uri != null &&
            uri.toString().startsWith(transcriptRoot.toString())) {
          chapters[i] = chapters[i].withTranscript(
              saved!.transcriptName ?? uri.pathSegments.last, uri);
        }
      }
      if (!restart) {
        final name = old.chapters[old.chapterIndex].mediaName;
        index = chapters.indexWhere((c) => c.mediaName == name);
        if (index < 0) {
          throw FormatException(
              'Missing chapter "$name". Locate the original folder or start from beginning.');
        }
      }
    }
    final name = folder.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    return SavedBook(
        folder: existing?.folder ?? folder,
        bookmark: bookmark,
        title:
            old?.title ?? name?.split('/').last.split(':').last ?? 'Audiobook',
        documentKey: old?.documentKey,
        chapters: chapters,
        chapterIndex: index,
        positionMs: restart ? 0 : old?.positionMs ?? 0,
        durationMs: restart ? 0 : old?.durationMs ?? 0,
        completed: !restart && (old?.completed ?? false),
        lastOpened: DateTime.now().millisecondsSinceEpoch);
  }

  void activate(SavedBook book, {SavedBook? previous}) {
    if (previous != null) books.remove(previous.folder);
    books[book.folder] = book;
    active = book.folder;
  }

  // Lifecycle, pause and timer saves can overlap. Serialize snapshots so
  // an older write cannot replace newer progress or resurrect a removed book.
  Future<void> _pending = Future.value();
  Future<void> save(File file) {
    final snapshot = jsonEncode({
      'version': 2,
      'active': active?.toString(),
      'books': books.values.toList()
    });
    final write = _pending.then((_) async {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(snapshot, flush: true);
      await temporary.rename(file.path);
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}
