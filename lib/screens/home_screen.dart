import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../theme/graphite.dart';
import 'library_screen.dart' show openBookInLibrary;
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
                title: 'Здесь будет «Слушаю сейчас»',
                text: 'Добавьте книгу, и с главной можно будет продолжить слушать с того же места.',
                action: 'Добавить книгу',
                onAction: () => TabSwitcher.of(context)(AppTab.add),
              )
            else ...[
              _ContinueCard(books: books, store: _library!.store),
              _StartedShelf(books: books, store: _library!.store),
              SectionHeader(
                title: 'Недавно добавлены',
                onTap: () => TabSwitcher.of(context)(AppTab.library),
              ),
              _Shelf(books: _recent(books)),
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

/// Полка «Слушаю»: начатые и не дочитанные книги.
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

  Future<List<Book>> _find(List<Book> books) async {
    final started = <Book>[];
    for (final book in books) {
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
    if (!identical(_for, widget.books)) {
      _for = widget.books;
      _started = _find(widget.books);
    }
    return FutureBuilder<List<Book>>(
      future: _started,
      builder: (context, snapshot) {
        final books = snapshot.data ?? const <Book>[];
        if (books.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 22,
          children: [
            SectionHeader(title: 'Слушаю', onTap: () => TabSwitcher.of(context)(AppTab.library)),
            _Shelf(books: books),
          ],
        );
      },
    );
  }
}

/// Открыть книгу из главной: раздел «Библиотека», книга с места чтения.
void _openBook(BuildContext context, Book book, [int? chapter]) {
  TabSwitcher.of(context)(AppTab.library);
  openBookInLibrary(book, chapter);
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
    required this.onTap,
  });

  final Book book;
  final String overline;
  final String detail;

  /// Доля главы.
  final double progress;
  final bool playing;
  final VoidCallback? onPlay;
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
        // На широком окне — пара кнопок, как «Play / Shuffle» в Apple Music.
        if (wide) ...[
          const SizedBox(height: 14),
          Row(
            spacing: 10,
            children: [
              AccentButton(label: playing ? 'Пауза' : 'Слушать', onPressed: onPlay),
              QuietButton(label: 'Текст', onPressed: onTap),
            ],
          ),
        ],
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
                if (!wide)
                  Tooltip(
                    message: playing ? 'Пауза' : 'Слушать',
                    child: Material(
                      color: Graphite.accent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onPlay ?? onTap,
                        child: SizedBox.square(
                          dimension: 44,
                          child: Center(
                            child: LineIcon(
                              playing ? 'M7 4h4v16H7zM13 4h4v16h-4z' : 'M7 4.5v15l13-7.5z',
                              size: 18,
                              color: Graphite.onAccent,
                              filled: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Полка обложек вбок, как ряды в Apple Music.
class _Shelf extends StatelessWidget {
  const _Shelf({required this.books});

  final List<Book> books;

  static const _width = 140.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _width * 1.5 + 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: 14),
        itemBuilder: (context, i) {
          final book = books[i];
          return SizedBox(
            width: _width,
            child: Semantics(
              button: true,
              label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
              excludeSemantics: true,
              child: FocusRing(
                radius: 12,
                onActivate: () => _openBook(context, book),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openBook(context, book),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BookCover(book: book, radius: 10, titleSize: 11),
                      const SizedBox(height: 6),
                      Text(
                        book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      if (book.author != null)
                        Text(
                          book.author!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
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
