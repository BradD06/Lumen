import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, setEquals;

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_infos.dart';
import '../library/library_scope.dart';
import '../screens/book_screen.dart';
import 'shelf_art.dart';

/// Всё, что нужно экранам полки: общая полка, книги библиотеки и дочитанные книги.
final class ShelvesData {
  const ShelvesData({required this.shelf, required this.books, required this.finished, this.infos});

  /// Общая полка: на ней все книги (Брэд, 27.12.2026), книги циклов рядом и под табличками
  /// (28.12.2026). Таблички не хранятся: записывать полку — с `withoutGroups()`.
  final Shelf shelf;
  final Map<String, Book> books;
  final Set<String> finished;
  final BookInfos? infos;

  /// Переставить вещи [what] на полке [shelf] перед вещью [to] и сохранить: внутри «Одного
  /// мира» меняется и порядок в его списке, за его пределы уезжает весь мир.
  /// [cell] — ячейка стеллажа; без неё (на телефоне) вещи встают к соседу слева. Возвращает мир,
  /// каким он был, если его порядок изменился.
  Future<BookWorld?> move(BookStore store, Shelf shelf, Set<int> what, int to, {int? cell}) async {
    if (cell == null && shelf.plan != null) {
      final cells = shelf.cellsIn(shelf.plan!);
      bool stays(int i) => !what.contains(i);
      final near =
          [for (var i = to - 1; i >= 0; i--) i].where(stays).firstOrNull ??
          [for (var i = to; i < cells.length; i++) i].where(stays).firstOrNull;
      cell = near == null ? null : cells[near];
    }
    final (moved, world) = shelf.rearranged(
      what,
      to,
      infos?.worlds ?? const [],
      infos?.all ?? const {},
      {for (final b in books.values) b.id: b.title},
      cell: cell,
    );
    // Сначала мир: полка сверяется с его списком.
    if (world != null) await store.saveWorld(world);
    if (moved.plan != this.shelf.plan ||
        !listEquals(moved.items, this.shelf.withoutGroups().items)) {
      await store.saveShelf(moved);
    }
    return world == null ? null : infos?.worlds.where((w) => w.id == world.id).firstOrNull;
  }

  /// Что стоит на полке [shelf], с книгами. Книги, которой на устройстве нет, не видно.
  List<ShelfThing> thingsOf(Shelf shelf) => [
    for (final (i, item) in shelf.items.indexed)
      if (!item.isBook || books.containsKey(item.bookId))
        ShelfThing(index: i, item: item, book: books[item.bookId]),
  ];
}

/// Следит за полкой и книгами и строит [builder] заново, когда они меняются.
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
    final infos = BookInfosScope.maybeOf(context);
    return widget.builder(
      context,
      ShelvesData(
        shelf: Shelf.common(
          shelves,
          books,
        ).withCycles(infos?.all ?? const {}, {for (final b in books) b.id: b.title}),
        books: {for (final b in books) b.id: b},
        finished: _finished,
        infos: infos,
      ),
    );
  }
}

/// Открыть книгу с полки: читать или слушать.
void openBookFrom(BuildContext context, Book book, BookMode mode) =>
    Navigator.of(context).push(bookRoute(book, mode: mode));
