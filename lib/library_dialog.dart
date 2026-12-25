part of 'main.dart';

enum LibraryAction { add, resume, restart, complete, reopen, locate, remove }

typedef LibraryChoice = ({LibraryAction action, SavedBook? book});

class LibraryDialog extends StatelessWidget {
  const LibraryDialog(
      {super.key, required this.books, required this.unavailable});
  final List<SavedBook> books;
  final Set<Uri> unavailable;

  @override
  Widget build(BuildContext context) {
    final finished = books.where((b) => b.completed).toList();
    final reading = books.where((b) => !b.completed).toList();
    void select(LibraryAction action, [SavedBook? book]) =>
        Navigator.pop<LibraryChoice>(context, (action: action, book: book));

    Widget row(SavedBook book) {
      final missing = unavailable.contains(book.folder);
      final opened = DateTime.fromMillisecondsSinceEpoch(book.lastOpened);
      final date = MaterialLocalizations.of(context).formatShortDate(opened);
      final duplicate = books.any((b) => b != book && b.title == book.title);
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(book.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (duplicate)
            Text(book.folder.pathSegments.join('/'),
                maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(
              'Chapter ${book.chapterIndex + 1} of ${book.chapters.length} · ${_formatTime(Duration(milliseconds: book.positionMs))}'),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: LinearProgressIndicator(
                  value: book.progress,
                  borderRadius: BorderRadius.circular(4),
                  semanticsLabel: 'Chapter progress')),
          if (missing)
            Text('Folder unavailable · Tap to retry',
                style: TextStyle(color: Theme.of(context).colorScheme.error))
          else if (book.lastOpened > 0)
            Text('Last opened $date',
                style: Theme.of(context).textTheme.bodySmall),
        ]),
        onTap: () => select(LibraryAction.resume, book),
        trailing: PopupMenuButton<LibraryAction>(
          tooltip: 'Options for ${book.title}',
          onSelected: (action) => select(action, book),
          itemBuilder: (_) => [
            const PopupMenuItem(
                value: LibraryAction.restart,
                child: Text('Start from beginning')),
            if (book.completed)
              const PopupMenuItem(
                  value: LibraryAction.reopen,
                  child: Text('Move to Continue reading'))
            else
              const PopupMenuItem(
                  value: LibraryAction.complete,
                  child: Text('Mark as completed')),
            const PopupMenuItem(
                value: LibraryAction.locate, child: Text('Locate folder')),
            const PopupMenuItem(
                value: LibraryAction.remove,
                child: Text('Remove from library')),
          ],
        ),
      );
    }

    return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 24),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 510, maxHeight: 680),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                  child: Row(children: [
                    Expanded(
                        child: Text('My Library',
                            style: Theme.of(context).textTheme.headlineSmall)),
                    const CloseButton(),
                  ])),
              Flexible(
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: [
                    FilledButton.icon(
                        onPressed: () => select(LibraryAction.add),
                        icon: const Icon(Icons.add),
                        label: const Text('Add audiobook')),
                    const SizedBox(height: 16),
                    if (books.isEmpty)
                      const Text(
                          'Choose a folder of chapters. Your place in each book is saved automatically.'),
                    if (reading.isNotEmpty)
                      Text('Continue reading',
                          style: Theme.of(context).textTheme.titleMedium),
                    for (final book in reading) row(book),
                    if (finished.isNotEmpty)
                      ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: Text('Completed (${finished.length})'),
                          children: [for (final book in finished) row(book)]),
                  ])),
            ])));
  }
}
