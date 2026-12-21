import 'package:flutter_test/flutter_test.dart';
import 'package:immersive_reading/book_library.dart';

void main() {
  test('pairs matching SRTs, including generated color suffixes', () {
    final chapters = pairBookFiles([
      BookFileEntry(
          name: 'Chapter 1.mp3', uri: Uri.file('/book/Chapter 1.mp3')),
      BookFileEntry(
          name: 'Chapter 1_color.srt',
          uri: Uri.file('/book/Chapter 1_color.srt')),
      BookFileEntry(
          name: 'Chapter 2.mp3', uri: Uri.file('/book/Chapter 2.mp3')),
      BookFileEntry(
          name: 'Chapter 2.srt', uri: Uri.file('/book/Chapter 2.srt')),
    ]);

    expect(chapters, hasLength(2));
    expect(chapters[0].title, 'Chapter 1');
    expect(chapters[0].transcriptName, 'Chapter 1_color.srt');
    expect(chapters[1].transcriptName, 'Chapter 2.srt');
  });

  test('sorts numbered chapters naturally and leaves unmatched SRT empty', () {
    final chapters = pairBookFiles([
      BookFileEntry(
          name: 'Chapter 10.mp3', uri: Uri.file('/book/Chapter 10.mp3')),
      BookFileEntry(
          name: 'Chapter 2.mp3', uri: Uri.file('/book/Chapter 2.mp3')),
      BookFileEntry(
          name: 'Chapter 10.srt', uri: Uri.file('/book/Chapter 10.srt')),
    ]);

    expect(
        chapters.map((chapter) => chapter.title), ['Chapter 2', 'Chapter 10']);
    expect(chapters.first.transcriptUri, isNull);
    expect(chapters.last.transcriptName, 'Chapter 10.srt');
  });

  test('prefers the exact SRT when a generated variant is also present', () {
    final chapters = pairBookFiles([
      BookFileEntry(name: 'Chapter.mp3', uri: Uri.file('/book/Chapter.mp3')),
      BookFileEntry(name: 'Chapter.srt', uri: Uri.file('/book/Chapter.srt')),
      BookFileEntry(
          name: 'Chapter_color.srt', uri: Uri.file('/book/Chapter_color.srt')),
    ]);

    expect(chapters.single.transcriptName, 'Chapter.srt');
  });
}
