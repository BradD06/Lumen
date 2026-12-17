import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_editor.dart';
import '../library/book_infos.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../reading/reader_controls.dart' show ReaderIcons;
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../shelves/book_stage.dart';
import '../shelves/shelf_art.dart';
import '../shelves/shelf_sheets.dart' show showToShelf;
import '../shelves/shelves_data.dart';
import '../theme/graphite.dart';
import 'book_screen.dart' show BookMode;
import 'library_screen.dart' show openBookInLibrary, openShelfInLibrary;
import 'tab_page.dart';

/// Главная в стиле Apple Music (Брэд, 02.12.2026): крупный заголовок, карточка
/// «Продолжить» и полка недавно добавленных книг со стрелкой «›».
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Library? _library;
  Stream<List<Book>>? _books;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final library = LibraryScope.of(context);
    if (library != _library) {
      _library = library;
      _books = library.store.watchBooks();
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: _books,
      builder: (context, snapshot) {
        final books = snapshot.data ?? const <Book>[];
        return TabPage(
          // Как в Apple Music: просто «Главная», поиск — кружок справа вверху
          // (Брэд, 02.12.2026).
          title: 'Главная',
          children: [
            if (books.isEmpty)
              EmptyCard(
                iconPath: AppTab.library.iconPath,
                title: 'Здесь будет «Читаю»',
                text: 'Добавьте книгу, и с главной можно будет продолжить читать или слушать с того же места.',
                action: 'Добавить книгу',
                onAction: () => TabSwitcher.of(context)(AppTab.add),
              )
            else ...[
              _ContinueCard(books: books, store: _library!.store),
              _GoalCard(store: _library!.store),
              const _HomeShelf(),
              _StartedShelf(books: books, store: _library!.store),
              _BooksShelf(title: 'Недавно добавлены', id: 'home-recent', books: _recent(books)),
            ],
          ],
        );
      },
    );
  }

  static List<Book> _recent(List<Book> books) {
    final sorted = [...books]
      ..sort((a, b) => (b.addedAt ?? DateTime(0)).compareTo(a.addedAt ?? DateTime(0)));
    return sorted.take(12).toList();
  }
}

/// Полка «Читаю»: начатые и не дочитанные книги (читаемые и слушаемые).
class _StartedShelf extends StatefulWidget {
  const _StartedShelf({required this.books, required this.store});

  final List<Book> books;
  final BookStore store;

  @override
  State<_StartedShelf> createState() => _StartedShelfState();
}

class _StartedShelfState extends State<_StartedShelf> {
  Future<List<Book>>? _started;
  List<Book>? _for;
  Map<String, BookInfo>? _infosFor;

  /// Начатые книги; свой статус главнее места чтения (Брэд, 16.12.2026): «Читаю»
  /// и «Перечитываю» — на полке, «Хочу прочитать», «Дочитана», «Отложена», «Брошена» — нет.
  Future<List<Book>> _find(List<Book> books, Map<String, BookInfo> infos) async {
    final started = <Book>[];
    for (final book in books) {
      switch (infos[book.id]?.status) {
        case ReadStatus.reading || ReadStatus.rereading:
          started.add(book);
          continue;
        case null:
          break;
        default:
          continue;
      }
      final p = await widget.store.progress(book.id);
      final current = p.current;
      if (current == null) continue;
      final last = book.chapters.isEmpty ? current : book.chapters.length - 1;
      if (current >= last && p.finished(current)) continue;
      started.add(book);
    }
    return started;
  }

  @override
  Widget build(BuildContext context) {
    final infos = BookInfosScope.maybeOf(context)?.all ?? const <String, BookInfo>{};
    if (!identical(_for, widget.books) || !identical(_infosFor, infos)) {
      _for = widget.books;
      _infosFor = infos;
      _started = _find(widget.books, infos);
    }
    return FutureBuilder<List<Book>>(
      future: _started,
      builder: (context, snapshot) {
        final books = snapshot.data ?? const <Book>[];
        if (books.isEmpty) return const SizedBox.shrink();
        return _BooksShelf(title: 'Читаю', id: 'home-reading', books: books);
      },
    );
  }
}

/// Открыть книгу из главной: раздел «Библиотека», книга с места чтения.
void _openBook(BuildContext context, Book book, [int? chapter, BookMode? mode]) {
  TabSwitcher.of(context)(AppTab.library);
  openBookInLibrary(book, chapter, mode);
}

/// Книга с полки на главной: подлетает обложкой вперёд, под ней кнопки.
Future<void> _bookStage(BuildContext context, Book book, Rect rect, {bool front = true}) async {
  final choice = await showBookStage(
    context,
    book: book,
    from: rect,
    fromSpine: !front,
    actions: [
      ('read', 'Читать', ReaderIcons.book),
      ('listen', 'Слушать', ReaderIcons.listen),
      ('look', 'Изменить книгу', editIcon),
      ('shelf', 'На полку…', Icons24.books),
    ],
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'read':
      _openBook(context, book, null, BookMode.read);
    case 'listen':
      _openBook(context, book, null, BookMode.listen);
    case 'look':
      await showBookEditor(context, book);
    case 'shelf':
      await showToShelf(context, book);
  }
}

/// Сколько минут звука осталось в главе: ~15 знаков в секунду.
int _minutesLeft(Chapter chapter, double done) =>
    (chapter.text.length * (1 - done.clamp(0.0, 1.0)) / 15 / 60).ceil();

/// «Продолжить»: играющая книга, иначе последняя добавленная из начатых.
/// Белый круг — слушать (пауза, если книга уже играет), нажатие на карточку — открыть.
class _ContinueCard extends StatefulWidget {
  const _ContinueCard({required this.books, required this.store});

  final List<Book> books;
  final BookStore store;

  @override
  State<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<_ContinueCard> {
  Future<(Book, ReadingProgress)?>? _pick;
  List<Book>? _for;

  Future<(Book, ReadingProgress)?> _find(List<Book> books) async {
    final sorted = [...books]
      ..sort((a, b) => (b.addedAt ?? DateTime(0)).compareTo(a.addedAt ?? DateTime(0)));
    for (final book in sorted) {
      final progress = await widget.store.progress(book.id);
      if (progress.current != null) {
        // Книга целиком, с текстом глав: сколько осталось и чем начать озвучку.
        return (await widget.store.book(book.id) ?? book, progress);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final playing = n.book;
    final text = n.text;
    if (playing != null && text != null) {
      final chapter = playing.chapters[n.chapterIndex];
      return ValueListenableBuilder(
        valueListenable: n.live,
        builder: (context, live, _) {
          final done = text.progressAt(live.offset);
          return _Card(
            book: playing,
            overline: n.state.playing ? 'Сейчас играет' : 'Продолжить',
            detail: '${chapter.title} · осталось ${_minutesLeft(chapter, done)} мин',
            progress: done,
            playing: n.state.playing,
            onPlay: n.toggle,
            onRead: () => _openBook(context, playing, n.chapterIndex, BookMode.read),
            onTap: () => _openBook(context, playing, n.chapterIndex),
          );
        },
      );
    }
    if (!identical(_for, widget.books)) {
      _for = widget.books;
      _pick = _find(widget.books);
    }
    return FutureBuilder<(Book, ReadingProgress)?>(
      future: _pick,
      builder: (context, snapshot) {
        final found = snapshot.data;
        if (found == null) return const SizedBox.shrink();
        final (book, progress) = found;
        final current = progress.current!;
        final chapters = book.chapters;
        final chapter = current < chapters.length ? chapters[current] : null;
        final done = progress.of(current);
        return _Card(
          book: book,
          overline: 'Продолжить',
          detail: chapter == null
              ? 'Глава ${current + 1}'
              : '${chapter.title} · осталось ${_minutesLeft(chapter, done)} мин',
          progress: done,
          playing: false,
          onPlay: chapter == null
              ? null
              : () {
                  n
                    ..attachStore(widget.store)
                    ..open(book, current, place: progress.places[current])
                    ..play();
                },
          onRead: () => _openBook(context, book, null, BookMode.read),
          onTap: () => _openBook(context, book),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.book,
    required this.overline,
    required this.detail,
    required this.progress,
    required this.playing,
    required this.onPlay,
    required this.onRead,
    required this.onTap,
  });

  final Book book;
  final String overline;
  final String detail;

  /// Доля главы.
  final double progress;
  final bool playing;
  final VoidCallback? onPlay;
  final VoidCallback onRead;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(
          overline.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
            color: Graphite.textMuted,
          ),
        ),
        Text(
          book.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: wide ? 24 : 17, fontWeight: FontWeight.w700),
        ),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 4,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        // Пара кнопок, как «Play / Shuffle» в Apple Music: читать страницами или слушать.
        SizedBox(height: wide ? 14 : 10),
        Row(
          spacing: 10,
          children: [
            if (wide) ...[
              AccentButton(label: 'Читать', onPressed: onRead),
              QuietButton(label: playing ? 'Пауза' : 'Слушать', onPressed: onPlay ?? onTap),
            ] else ...[
              Expanded(
                child: AccentButton(label: 'Читать', onPressed: onRead),
              ),
              Expanded(
                child: QuietButton(
                  label: playing ? 'Пауза' : 'Слушать',
                  onPressed: onPlay ?? onTap,
                ),
              ),
            ],
          ],
        ),
      ],
    );
    return Semantics(
      container: true,
      label: '$overline: ${book.title}',
      child: Material(
        color: Graphite.glassFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Graphite.hairlineBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(wide ? 20 : 14),
            child: Row(
              spacing: wide ? 22 : 14,
              children: [
                SizedBox(
                  width: wide ? 120 : 64,
                  child: BookCover(book: book, radius: 10, titleSize: wide ? 14 : 9),
                ),
                Expanded(child: info),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String greeting(DateTime t) => switch (t.hour) {
  >= 5 && < 12 => 'Доброе утро',
  >= 12 && < 18 => 'Добрый день',
  >= 18 && < 23 => 'Добрый вечер',
  _ => 'Доброй ночи',
};

String russianDate(DateTime t) {
  const days = ['Понедельник', 'Вторник', 'Среда', 'Четверг', 'Пятница', 'Суббота', 'Воскресенье'];
  const months = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];
  return '${days[t.weekday - 1]}, ${t.day} ${months[t.month - 1]}';
}

/// Цель дня (30 минут чтения или слушания): янтарное кольцо, дни подряд и неделя точками.
class _GoalCard extends StatefulWidget {
  const _GoalCard({required this.store});

  final BookStore store;

  static const goalMinutes = 30;

  @override
  State<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<_GoalCard> {
  Future<ReadingDays>? _days;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _days = widget.store.readingDays();
    // Минуты добавляются, пока книга играет или листается: обновляем раз в полминуты.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _days = widget.store.readingDays());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ReadingDays>(
    future: _days,
    builder: (context, snapshot) {
      final days = snapshot.data ?? ReadingDays.empty;
      final today = DateTime.now();
      final minutes = days.minutesOn(today);
      final streak = days.streak(today);
      final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
      const names = ['П', 'В', 'С', 'Ч', 'П', 'С', 'В'];
      return Semantics(
        container: true,
        label: 'Цель дня: $minutes из ${_GoalCard.goalMinutes} минут, дней подряд: $streak',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Graphite.glassFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Graphite.hairlineBorder),
          ),
          child: Row(
            spacing: 16,
            children: [
              SizedBox.square(
                dimension: 64,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CircularProgressIndicator(
                      value: (minutes / _GoalCard.goalMinutes).clamp(0.0, 1.0),
                      strokeWidth: 6,
                      strokeCap: StrokeCap.round,
                      color: Graphite.amber,
                      backgroundColor: Graphite.track,
                    ),
                    Center(
                      child: Text(
                        '$minutes',
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      minutes >= _GoalCard.goalMinutes
                          ? 'Цель дня выполнена'
                          : '$minutes из ${_GoalCard.goalMinutes} мин сегодня',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      streak == 0
                          ? 'Читайте или слушайте каждый день: откроются новые предметы для полок'
                          : 'Дней подряд: $streak',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      spacing: 8,
                      children: [
                        for (var i = 0; i < 7; i++)
                          () {
                            final day = DateTime(monday.year, monday.month, monday.day + i);
                            final read = days.read(day);
                            final isToday = i == today.weekday - 1;
                            return Column(
                              spacing: 3,
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: read ? Graphite.amber : Graphite.track,
                                    border: isToday
                                        ? Border.all(color: Graphite.text, width: 1.5)
                                        : null,
                                  ),
                                ),
                                Text(
                                  names[i],
                                  style: const TextStyle(fontSize: 10, color: Graphite.textFaint),
                                ),
                              ],
                            );
                          }(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// «Моя полка» на главной: полка с «Показывать на главной», иначе первая.
class _HomeShelf extends StatelessWidget {
  const _HomeShelf();

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      if (data.shelves.isEmpty) return const SizedBox.shrink();
      final shelf = data.shelves.firstWhere((s) => s.onHome, orElse: () => data.shelves.first);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SectionHeader(
            title: shelf.name,
            onTap: () {
              TabSwitcher.of(context)(AppTab.library);
              openShelfInLibrary(shelf.id);
            },
          ),
          _shelfPreview(context, shelf, data.thingsOf(shelf), data.finished),
        ],
      );
    },
  );
}

/// Полка на главной в том же виде, что в библиотеке: дерево, корешки, один ряд.
Widget _shelfPreview(
  BuildContext context,
  Shelf shelf,
  List<ShelfThing> things,
  Set<String> finished,
) => ClipRRect(
  borderRadius: BorderRadius.circular(14),
  child: ColoredBox(
    color: Graphite.hairlineFill,
    child: Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ShelfArt(
        shelf: shelf,
        things: things,
        finished: finished,
        // Тот же размер, что в шкафу библиотеки (Брэд, 15.12.2026).
        scale: ShelfArt.sizeFor(context),
        maxRows: 1,
        onBook: (book, rect) => _bookStage(
          context,
          book,
          rect,
          front: things.firstWhere((t) => t.book?.id == book.id).item.front,
        ),
      ),
    ),
  ),
);

/// «Читаю» и «Недавно добавлены» полками (Брэд, 15.12.2026): полки нет в базе,
/// она только для показа, как «Без полки» в шкафу.
class _BooksShelf extends StatelessWidget {
  const _BooksShelf({required this.title, required this.id, required this.books});

  final String title;
  final String id;
  final List<Book> books;

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final shelf = Shelf(
        id: id,
        name: title,
        crown: false,
        items: [for (final b in books) ShelfItem.book(b.id)],
      );
      final things = [
        for (final (i, book) in books.indexed)
          ShelfThing(index: i, item: shelf.items[i], book: data.books[book.id] ?? book),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SectionHeader(title: title, onTap: () => TabSwitcher.of(context)(AppTab.library)),
          _shelfPreview(context, shelf, things, data.finished),
        ],
      );
    },
  );
}
