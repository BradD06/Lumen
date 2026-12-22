import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_actions.dart';
import '../library/book_infos.dart';
import '../library/bookcase.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../shelves/shelf_art.dart';
import '../shelves/shelves_data.dart';
import '../theme/graphite.dart';
import 'book_screen.dart' show BookMode;
import 'library_screen.dart' show openBookInLibrary;
import 'tab_page.dart';

/// Главная (Брэд, 21.12.2026: вместе с библиотекой): «Продолжить», свои полки и «Читаю»,
/// книги без полки, внизу «Книги», «Авторы», «Дочитаны» и «Новая полка». Приветствие,
/// цель дня и поиск — в шапке ([HomeHeader]).
class HomeBody extends StatelessWidget {
  const HomeBody({
    super.key,
    required this.books,
    required this.store,
    required this.titles,
    required this.onOpenShelf,
    required this.rows,
  });

  final List<Book> books;
  final BookStore store;

  /// Названия над полками.
  final bool titles;
  final ValueChanged<String> onOpenShelf;
  final Widget rows;

  @override
  Widget build(BuildContext context) => TabPage(
    title: 'Главная',
    showTitle: false,
    children: [
      if (books.isEmpty)
        EmptyCard(
          iconPath: Icons24.books,
          title: 'Здесь будет «Читаю»',
          text: 'Добавьте книгу, и с главной можно будет продолжить читать или слушать с того же места.',
          action: 'Добавить книгу',
          onAction: () => TabSwitcher.of(context)(AppTab.add),
        )
      else
        // Каждый блок сам держит отступ 32 под собой: пустой не оставляет дыры.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ContinueCard(books: books, store: store),
            LibraryBookcase(
              titles: titles,
              onOpenShelf: onOpenShelf,
              afterFirst: _StartedShelf(books: books, store: store, title: titles),
            ),
            rows,
          ],
        ),
    ],
  );
}

/// Полка «Читаю»: начатые и не дочитанные книги (читаемые и слушаемые).
class _StartedShelf extends StatefulWidget {
  const _StartedShelf({required this.books, required this.store, required this.title});

  final List<Book> books;
  final BookStore store;
  final bool title;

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
        return Padding(
          padding: const EdgeInsets.only(bottom: 32),
          child: _ReadingShelf(books: books, title: widget.title),
        );
      },
    );
  }
}

/// Открыть книгу из главной с места чтения.
void _openBook(BuildContext context, Book book, [int? chapter, BookMode? mode]) {
  openBookInLibrary(book, chapter, mode);
}

/// Книга с полки на главной: подлетает обложкой вперёд, под ней кнопки.
Future<void> _bookStage(BuildContext context, Book book, Rect rect, {bool front = true}) =>
    showBookActions(
      context,
      book: book,
      from: rect,
      fromSpine: !front,
      open: (mode) => _openBook(context, book, null, mode),
    );

/// Сколько минут звука осталось в главе: ~15 знаков в секунду.
int _minutesLeft(Chapter chapter, double done) =>
    (chapter.text.length * (1 - done.clamp(0.0, 1.0)) / 15 / 60).ceil();

/// «Продолжить»: играющая книга, иначе та, что читали или слушали последней.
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

  /// Книга, которую читали или слушали последней (не последняя добавленная:
  /// после перезапуска главная показывала её, Брэд, 18.12.2026).
  Future<(Book, ReadingProgress)?> _find(List<Book> books) async {
    (Book, ReadingProgress)? best;
    for (final book in books) {
      final progress = await widget.store.progress(book.id);
      if (progress.current == null) continue;
      if (best == null || _later(book, progress, best.$1, best.$2)) best = (book, progress);
    }
    if (best == null) return null;
    // Книга целиком, с текстом глав: сколько осталось и чем начать озвучку.
    return (await widget.store.book(best.$1.id) ?? best.$1, best.$2);
  }

  /// Книгу [a] трогали позже [b]; без времени — та, что добавлена позже.
  static bool _later(Book a, ReadingProgress pa, Book b, ReadingProgress pb) {
    final ta = pa.updatedAt, tb = pb.updatedAt;
    if (ta != null && tb != null && ta != tb) return ta.isAfter(tb);
    if (ta != null && tb == null) return true;
    if (ta == null && tb != null) return false;
    return (a.addedAt ?? DateTime(0)).isAfter(b.addedAt ?? DateTime(0));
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
    final buttons = Row(
      spacing: 8,
      children: [
        for (final (i, button) in [
          AccentButton(label: playing ? 'Пауза' : 'Слушать', onPressed: onPlay ?? onTap),
          QuietButton(label: 'Читать', onPressed: onRead),
        ].indexed)
          wide ? button : Expanded(flex: i == 0 ? 3 : 2, child: button),
      ],
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          overline,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Graphite.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          book.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: wide ? 32 : 24,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -.4,
          ),
        ),
        if (book.author case final author?) ...[
          const SizedBox(height: 8),
          Text(
            author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, color: Graphite.textMuted),
          ),
        ],
        const SizedBox(height: 16),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 4,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          detail,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
        ),
        if (wide) ...[const SizedBox(height: 24), buttons],
      ],
    );
    final card = Semantics(
      container: true,
      label: '$overline: ${book.title}',
      child: Material(
        color: Graphite.glassFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Graphite.hairlineBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(wide ? 24 : 16),
            child: Column(
              spacing: 16,
              children: [
                Row(
                  spacing: wide ? 32 : 16,
                  children: [
                    SizedBox(
                      width: wide ? 200 : 136,
                      child: BookCover(book: book, radius: 12, titleSize: wide ? 21 : 15),
                    ),
                    Expanded(child: info),
                  ],
                ),
                if (!wide) buttons,
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(padding: const EdgeInsets.only(bottom: 32), child: card);
  }
}

/// Шапка главной справа от профиля: приветствие с датой, кольцо цели дня и поиск.
class HomeHeader extends StatefulWidget {
  const HomeHeader({super.key, required this.onSearch});

  final VoidCallback onSearch;

  @override
  State<HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends State<HomeHeader> {
  BookStore? _store;
  Future<ReadingDays>? _days;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Минуты идут, пока книга играет или листается, а приветствие меняется со временем дня.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() => _days = _store?.readingDays());
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = LibraryScope.of(context).store;
    if (store != _store) {
      _store = store;
      _days = store.readingDays();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _openGoal() => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Graphite.background,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        child: _GoalCard(store: _store!),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: MediaQuery.withClampedTextScaling(
            // Строка высотой с кружок профиля: крупный шрифт системы из неё не вылезает.
            maxScaleFactor: 1,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    greeting(now),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  ),
                ),
                Text(
                  russianDate(now),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, height: 1.3, color: Graphite.textMuted),
                ),
              ],
            ),
          ),
        ),
        FutureBuilder<ReadingDays>(
          future: _days,
          builder: (context, snapshot) => _GoalRing(
            minutes: (snapshot.data ?? ReadingDays.empty).minutesOn(now),
            onTap: _openGoal,
          ),
        ),
        GlassIconButton(icon: Icons24.search, label: 'Поиск', onPressed: widget.onSearch),
      ],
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

/// Цель дня в шапке: маленькое кольцо с минутами, нажатие — неделя и дни подряд.
class _GoalRing extends StatelessWidget {
  const _GoalRing({required this.minutes, required this.onTap});

  final int minutes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Цель дня',
    child: Semantics(
      button: true,
      label: 'Цель дня: $minutes из ${_GoalCard.goalMinutes} минут',
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox.square(
          dimension: 44,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: (minutes / _GoalCard.goalMinutes).clamp(0.0, 1.0),
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  color: Graphite.amber,
                  backgroundColor: Graphite.track,
                ),
                Center(
                  child: MediaQuery.withNoTextScaling(
                    child: Text(
                      '$minutes',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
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

/// «Читаю» полкой (Брэд, 15.12.2026): полки нет в базе, она только для показа, как
/// «Без полки» в шкафу; один ряд, того же размера, что остальные полки.
class _ReadingShelf extends StatelessWidget {
  const _ReadingShelf({required this.books, required this.title});

  final List<Book> books;
  final bool title;

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final shelf = Shelf(
        id: 'home-reading',
        name: 'Читаю',
        crown: false,
        items: [for (final b in books) ShelfItem.book(b.id)],
      );
      final things = [
        for (final (i, book) in books.indexed)
          ShelfThing(index: i, item: shelf.items[i], book: data.books[book.id] ?? book),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (title) const SectionHeader(title: 'Читаю'),
          ShelfArt(
            shelf: shelf,
            things: things,
            finished: data.finished,
            scale: ShelfArt.sizeFor(context),
            maxRows: 1,
            onBook: (book, rect) => _bookStage(context, book, rect, front: false),
          ),
        ],
      );
    },
  );
}
