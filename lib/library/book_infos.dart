import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Что пользователь написал о книгах (статус, оценка, цикл…) и «Одни миры»; экраны берут
/// их через [BookInfosScope]. Заодно держит книги одного мира на полках рядом: после
/// любого изменения полок, книг, сведений или миров полки, где мир стоит не по порядку,
/// переписываются (`Shelf.withWorlds` ничего не меняет у полки, где всё уже на месте).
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
        _titles = {for (final b in v) b.id: b.title};
        _arrangeSoon();
      }),
    ];
  }

  final BookStore store;
  Map<String, BookInfo> _infos = const {};
  List<BookWorld> _worlds = const [];
  List<Shelf> _shelves = const [];
  Map<String, String> _titles = const {};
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
    _arrange = Timer(const Duration(milliseconds: 250), _arrangeShelves);
  }

  Future<void> _arrangeShelves() async {
    for (final shelf in _shelves) {
      final hasWorld = shelf.groups.any((g) => g.id.startsWith(BookWorld.groupPrefix));
      if (_worlds.isEmpty && !hasWorld) continue;
      final arranged = shelf.withWorlds(_worlds, _infos, _titles);
      if (_same(arranged, shelf)) continue;
      await store.saveShelf(arranged);
    }
  }

  static bool _same(Shelf a, Shelf b) {
    if (a.items.length != b.items.length || a.groups.length != b.groups.length) return false;
    for (var i = 0; i < a.items.length; i++) {
      if (a.items[i] != b.items[i]) return false;
    }
    for (var i = 0; i < a.groups.length; i++) {
      if (a.groups[i] != b.groups[i]) return false;
    }
    return true;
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
