import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/library_scope.dart';
import '../screens/book_screen.dart';
import 'shelf_art.dart';

/// Всё, что нужно экранам полок: полки, книги библиотеки и дочитанные книги.
final class ShelvesData {
  const ShelvesData({required this.shelves, required this.books, required this.finished});

  final List<Shelf> shelves;
  final Map<String, Book> books;
  final Set<String> finished;

  /// Дочитанные книги в порядке библиотеки — для умной полки.
  List<String> get finishedIds => [
    for (final id in books.keys)
      if (finished.contains(id)) id,
  ];

  Shelf? byId(String id) {
    for (final s in shelves) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Что стоит на полке, с книгами (умная полка набирает дочитанные сама).
  List<ShelfThing> thingsOf(Shelf shelf) {
    final items = shelf.shown(finishedIds);
    return [
      for (final (i, item) in items.indexed)
        if (item.decor != null || item.figure != null || books.containsKey(item.bookId))
          ShelfThing(index: i, item: item, book: books[item.bookId]),
    ];
  }

  /// Полка с видимыми вещами (для записи после перестановки на умной полке).
  Shelf settled(Shelf shelf) => shelf.copyWith(items: shelf.shown(finishedIds));
}

/// Следит за полками и книгами и строит [builder] заново, когда они меняются.
class ShelvesBuilder extends StatefulWidget {
  const ShelvesBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, ShelvesData data) builder;

  @override
  State<ShelvesBuilder> createState() => _ShelvesBuilderState();
}

class _ShelvesBuilderState extends State<ShelvesBuilder> {
  Library? _library;
  StreamSubscription<List<Shelf>>? _shelvesSub;
  StreamSubscription<List<Book>>? _booksSub;
  List<Shelf>? _shelves;
  List<Book>? _books;
  Set<String> _finished = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final library = LibraryScope.of(context);
    if (library == _library) return;
    _library = library;
    _shelvesSub?.cancel();
    _booksSub?.cancel();
    _shelvesSub = library.store.watchShelves().listen((s) {
      setState(() => _shelves = s);
      _refreshFinished();
    });
    _booksSub = library.store.watchBooks().listen((b) {
      setState(() => _books = b);
      _refreshFinished();
    });
  }

  Future<void> _refreshFinished() async {
    final done = await _library!.store.finishedBooks();
    if (mounted && !setEquals(done, _finished)) setState(() => _finished = done);
  }

  @override
  void dispose() {
    _shelvesSub?.cancel();
    _booksSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shelves = _shelves;
    final books = _books;
    if (shelves == null || books == null) return const SizedBox.shrink();
    return widget.builder(
      context,
      ShelvesData(shelves: shelves, books: {for (final b in books) b.id: b}, finished: _finished),
    );
  }
}

/// Открыть книгу с полки: читать или слушать.
void openBookFrom(BuildContext context, Book book, BookMode mode) =>
    Navigator.of(context).push(bookRoute(book, mode: mode));
