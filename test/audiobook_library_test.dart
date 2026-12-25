import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/audiobook_library.dart';
import 'package:immersive_reading/book_library.dart';

void main() {
  final a = Uri.directory('/a/Book');
  final b = Uri.directory('/b/Book');
  final root = Uri.directory('/support/BookTranscripts');
  List<BookFileEntry> files(Uri folder,
          [List<String> names = const ['2.mp3', '3.mp3', '3.srt']]) =>
      [
        for (final name in names)
          BookFileEntry(name: name, uri: folder.resolve(name))
      ];

  test(
      'migrate a single book, switch between identical titles and restore from disk',
      () async {
    final directory = await Directory.systemTemp.createTemp('book-test');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/audiobook_progress.json');
    final library = AudiobookLibrary.decode(jsonEncode({
      'title': 'Book',
      'folderUri': a.toString(),
      'folderBookmark': 'grant',
      'chapterIndex': 1,
      'positionMs': 12345,
      'chapters': pairBookFiles(files(a))
    }));
    expect(library.active, a);
    final original = library.books[a]!;
    expect(original.bookmark, 'grant');
    final second = library.prepare(b, 'grant2', files(b), transcriptRoot: root)
      ..positionMs = 5678;
    library.activate(second);
    final saving = library.save(file);
    final first = library.prepare(Uri.file('/a/Book'), 'grant', files(a),
        transcriptRoot: root);
    library.activate(first);
    await Future.wait([saving, library.save(file)]);
    final restored = AudiobookLibrary.decode(await file.readAsString());
    expect(restored.books, hasLength(2));
    expect(restored.active, a);
    expect(restored.books[a]!.chapterIndex, 1);
    expect(restored.books[a]!.positionMs, 12345);
    expect(restored.books[b]!.positionMs, 5678);
    expect(restored.books[b]!.bookmark, 'grant2');
  });

  test(
      'relocation and inserted chapters keep managed transcripts and word keys',
      () {
    final library = AudiobookLibrary();
    final old = library.prepare(a, null, files(a), transcriptRoot: root)
      ..chapterIndex = 1
      ..positionMs = 501;
    final managed = root.resolve('3_color.srt');
    old.chapters[1] = old.chapters[1].withTranscript('3_color.srt', managed);
    library.activate(old);
    final moved = library.prepare(
        b, 'fresh', files(b, ['1.mp3', '2.mp3', '3.mp3', '3.srt']),
        previous: old, transcriptRoot: root);
    library.activate(moved, previous: old);
    expect(library.books.keys, [b]);
    expect(moved.chapterIndex, 2);
    expect(moved.positionMs, 501);
    expect(moved.chapters.last.mediaUri, b.resolve('3.mp3'));
    expect(moved.chapters.last.transcriptUri, managed);
    expect(moved.documentKey, old.documentKey);
  });

  test('missing chapter or conflicting folder leaves saved state intact', () {
    final library = AudiobookLibrary();
    final old = library.prepare(a, null, files(a), transcriptRoot: root)
      ..chapterIndex = 1
      ..positionMs = 500
      ..durationMs = 1000;
    library.activate(old);
    expect(old.progress, 0.75);
    expect(
        () =>
            library.prepare(a, null, files(a, ['2.mp3']), transcriptRoot: root),
        throwsFormatException);
    library.activate(library.prepare(b, null, files(b), transcriptRoot: root));
    expect(
        () => library.prepare(b, null, files(b),
            previous: old, transcriptRoot: root),
        throwsFormatException);
    expect(library.books[a]!.positionMs, 500);
    old.completed = true;
    final restart =
        library.prepare(a, null, files(a), restart: true, transcriptRoot: root);
    expect(restart.progress, 0);
    expect(restart.positionMs, 0);
    expect(restart.completed, isFalse);
    expect(old.completed, isTrue);
  });

  test('Android tree grants survive serialization and sort by last open', () {
    final library = AudiobookLibrary();
    final tree =
        Uri.parse('content://provider/tree/primary%3ABooks%2FMy%20Book');
    final book = library.prepare(tree, null, files(tree), transcriptRoot: root)
      ..lastOpened = 2;
    library.activate(book);
    library.activate(library.prepare(a, null, files(a), transcriptRoot: root)
      ..lastOpened = 1);
    expect(library.recent.first, book);
    expect(book.title, 'My Book');
    expect(SavedBook.fromJson(jsonDecode(jsonEncode(book))).folder, tree);
  });
}
