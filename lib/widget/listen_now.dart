import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';

import '../account/subscription_sheet.dart' show hoursLabel;
import '../library/book_stats.dart' show looseDateLabel;
import '../narration/narration_controller.dart';
import '../catalog/catalog_shelf.dart';
import '../screens/home_screen.dart' show StartedBook, findStarted;

/// Что сейчас на виджете «Продолжить слушать».
enum ListenKind {
  /// Книга, которую слушают или читают.
  book,

  /// Последняя книга дочитана, другой начатой нет.
  done,

  /// Книг в библиотеке нет.
  empty,
}

/// Книга на виджете и подписи к ней. Виджет рисует система, поэтому слова готовит приложение.
class ListenNow {
  const ListenNow({
    required this.kind,
    this.book,
    this.line = '',
    this.left = '',
    this.short = '',
    this.done = 0,
    this.playing = false,
    this.live = false,
  });

  final ListenKind kind;
  final Book? book;

  /// Глава или «Дочитана 8 января».
  final String line;

  /// «Осталось 44 мин».
  final String left;

  /// «44 мин»: для маленького виджета.
  final String short;

  /// Место в книге, 0…1.
  final double done;
  final bool playing;

  /// Книга открыта в приложении: кнопка виджета ставит паузу и продолжает, не открывая его.
  final bool live;

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'title': book?.title ?? '',
    'line': line,
    'left': left,
    'short': short,
    'done': double.parse(done.toStringAsFixed(3)),
    'playing': playing,
    'live': live,
  };

  static Future<ListenNow> read(
    NarrationController n,
    BookStore store,
    List<Book> books,
    Map<String, BookInfo> infos,
  ) async {
    final text = n.text;
    final playing = n.book;
    if (playing != null && text != null && !CatalogShelf.isSample(playing)) {
      final place = ReadingProgress.empty.withChapter(
        n.chapterIndex,
        text.progressAt(n.state.offset),
      );
      return _of(StartedBook(playing, place), playing: n.state.playing, live: true);
    }
    final started = (await findStarted(store, books, infos)).firstOrNull;
    if (started != null && !started.fresh) return _of(started);
    // Начатых нет: дочитанная книга важнее той, что ещё не открывали.
    final finished = await _lastFinished(store, books, infos);
    if (finished != null) return finished;
    return started == null ? const ListenNow(kind: ListenKind.empty) : _of(started);
  }

  static Future<ListenNow?> _lastFinished(
    BookStore store,
    List<Book> books,
    Map<String, BookInfo> infos,
  ) async {
    final ids = await store.finishedBooks();
    (Book, DateTime)? last;
    for (final book in books) {
      if (!ids.contains(book.id)) continue;
      final at = (await store.progress(book.id)).updatedAt ?? DateTime(0);
      if (last == null || at.isAfter(last.$2)) last = (book, at);
    }
    if (last == null) return null;
    final date = infos[last.$1.id]?.finished;
    return ListenNow(
      kind: ListenKind.done,
      book: last.$1,
      line: date == null ? 'Дочитана' : 'Дочитана ${looseDateLabel(date)}',
      left: 'Что дальше?',
      short: 'Дочитана',
      done: 1,
    );
  }

  static ListenNow _of(StartedBook s, {bool playing = false, bool live = false}) {
    final chapters = s.book.chapters;
    final at = (s.progress.current ?? 0).clamp(0, chapters.isEmpty ? 0 : chapters.length - 1);
    final title = chapters.isEmpty ? '' : chapters[at].title.trim();
    // Книга из одной главы, названной как она сама, говорила бы одно и то же дважды.
    final line = title.isEmpty || title == s.book.title ? s.book.author ?? '' : title;
    final short = s.left.inMinutes < 1 ? '< 1 мин' : hoursLabel(s.left);
    return ListenNow(
      kind: ListenKind.book,
      book: s.book,
      line: line,
      left: s.fresh && !live ? 'Начать слушать' : 'Осталось $short',
      short: short,
      done: s.fresh && !live ? 0 : s.done.clamp(0.0, 1.0),
      playing: playing,
      live: live,
    );
  }
}
