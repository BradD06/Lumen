import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Что пользователь написал о книгах (статус, оценка, цикл…) и «Одни миры»; экраны берут
/// их через [BookInfosScope]. Заодно держит книги одного мира и одного цикла на общей полке
/// рядом: после любого изменения полки, книг, сведений или миров полка, где они стоят не по
/// порядку, переписывается (когда всё уже на месте, ничего не меняется).
class BookInfos extends ChangeNotifier {
  BookInfos(this.store) {
    _subs = [
      store.watchInfos().listen((v) {
        _infos = v;
        notifyListeners();
        _arrangeSoon();
      }),
      store.watchWorlds().listen((v) {
        _worlds = v;
        notifyListeners();
        _arrangeSoon();
      }),
      store.watchShelves().listen((v) {
        _shelves = v;
        _arrangeSoon();
      }),
      store.watchBooks().listen((v) {
        _books = v;
        _arrangeSoon();
      }),
    ];
  }

  final BookStore store;
  Map<String, BookInfo> _infos = const {};
  List<BookWorld> _worlds = const [];
  List<Shelf> _shelves = const [];
  List<Book> _books = const [];
  late final List<StreamSubscription<Object?>> _subs;
  Timer? _arrange;

  BookInfo of(String bookId) => _infos[bookId] ?? BookInfo.none;

  Map<String, BookInfo> get all => _infos;

  List<BookWorld> get worlds => _worlds;

  /// Мир, в который входит книга (сама или своим циклом).
  BookWorld? worldOf(String bookId) {
    final info = _infos[bookId];
    for (final w in _worlds) {
      if (w.includes(bookId, info)) return w;
    }
    return null;
  }

  /// Все циклы библиотеки (как их написали в книгах), по алфавиту.
  List<String> get seriesNames {
    final seen = <String, String>{};
    for (final info in _infos.values) {
      final s = info.series.trim();
      if (s.isNotEmpty) seen.putIfAbsent(s.toLowerCase(), () => s);
    }
    return seen.values.toList()..sort();
  }

  /// Все жанры и теги, какие уже ставили.
  List<String> get usedTags => {for (final info in _infos.values) ...info.tags}.toList()..sort();

  /// Дочитана ли книга: свой статус главнее места чтения.
  bool finished(String bookId, {required bool byPlace}) => switch (_infos[bookId]?.status) {
    null => byPlace,
    final s => s == ReadStatus.finished,
  };

  void _arrangeSoon() {
    _arrange?.cancel();
    _arrange = Timer(const Duration(milliseconds: 250), _arrangeShelf);
  }

  Future<void> _arrangeShelf() async {
    final shelf = Shelf.common(_shelves, _books);
    final titles = {for (final b in _books) b.id: b.title};
    // Хранится только порядок: таблички циклов полка собирает сама, когда её показывают.
    final arranged = shelf
        .withWorlds(_worlds, _infos, titles)
        .withCycles(_infos, titles)
        .withoutGroups();
    if (!listEquals(arranged.items, shelf.items)) await store.saveShelf(arranged);
  }

  @override
  void dispose() {
    _arrange?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

/// Даёт [BookInfos] экранам; без него у книг нет своих сведений.
class BookInfosScope extends InheritedNotifier<BookInfos> {
  const BookInfosScope({super.key, required BookInfos infos, required super.child})
    : super(notifier: infos);

  static BookInfos? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BookInfosScope>()?.notifier;

  static BookInfo infoOf(BuildContext context, String bookId) =>
      maybeOf(context)?.of(bookId) ?? BookInfo.none;
}
