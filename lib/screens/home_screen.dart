import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_client.dart';
import '../account/account_controller.dart';
import '../account/subscription_sheet.dart';
import '../catalog/catalog_shelf.dart';
import '../catalog/catalog_widgets.dart';
import '../library/book_cover.dart';
import '../library/book_infos.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../reader/narration_controls.dart' show PlayerPaths;
import '../shell/app_navigator.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../theme/graphite.dart';
import 'catalog_screen.dart';
import 'tab_page.dart';

/// Вверху главной видна большая обложка: стекло под часами не нужно.
final homeUnderCover = ValueNotifier<bool>(false);

/// Начатая книга и сколько в ней осталось.
class StartedBook {
  const StartedBook(this.book, this.progress);

  final Book book;
  final ReadingProgress progress;

  /// Книгу ещё не открывали.
  bool get fresh => progress.current == null;

  double get done => progress.ofBook([for (final c in book.chapters) c.text.length]);

  /// Сколько звука осталось: диктор читает около 900 знаков в минуту.
  Duration get left {
    final chars = book.chapters.fold(0, (sum, c) => sum + c.text.length);
    return Duration(minutes: (chars * (1 - done) / 900).ceil());
  }
}

/// Начатые и не дочитанные книги, последняя — первой; пока таких нет — последняя добавленная. Свой статус главнее места чтения
/// (Брэд, 16.12.2026): «Читаю» и «Перечитываю» попадают сюда всегда, «Хочу прочитать»,
/// «Дочитана», «Отложена» и «Брошена» — никогда.
Future<List<StartedBook>> findStarted(
  BookStore store,
  List<Book> books,
  Map<String, BookInfo> infos,
) async {
  final finished = await store.finishedBooks();
  final all = await Future.wait([
    for (final book in books) store.progress(book.id).then((p) => StartedBook(book, p)),
  ]);
  bool started(StartedBook s) => switch (infos[s.book.id]?.status) {
    ReadStatus.reading || ReadStatus.rereading => true,
    null => s.progress.current != null && !finished.contains(s.book.id),
    _ => false,
  };
  final old = DateTime(0);
  DateTime touched(StartedBook s) => s.progress.updatedAt ?? s.book.addedAt ?? old;
  final found = all.where(started).toList()..sort((a, b) => touched(b).compareTo(touched(a)));
  // Главы целиком нужны, чтобы посчитать, сколько осталось, и начать озвучку.
  Future<StartedBook> whole(StartedBook s) async =>
      StartedBook(await store.book(s.book.id) ?? s.book, s.progress);
  if (found.isNotEmpty) return Future.wait(found.take(_shown).map(whole));
  // Ничего не начато — ждёт последняя добавленная из тех, что не дочитаны.
  final fresh = [
    for (final s in all)
      if (!finished.contains(s.book.id)) s,
  ]..sort((a, b) => touched(b).compareTo(touched(a)));
  return [if (fresh.isNotEmpty) await whole(fresh.first)];
}

/// Книга в баннере и строки под ним.
const _shown = 5;

/// Вкладка «Главная» (Брэд, 23.12.2026): баннер «Продолжить слушать», другие начатые
/// книги, готовые книги каруселями по жанрам, «Озвучить свою книгу» и подписка.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _scroll = ScrollController();
  BookStore? _store;
  StreamSubscription<List<Book>>? _watch;
  ValueNotifier<bool>? _bookOpen;
  Map<String, BookInfo> _infos = const {};

  /// `null` — библиотека ещё читается.
  List<Book>? _books;
  List<StartedBook>? _started;
  var _search = 0;
  double _coverHeight = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = LibraryScope.of(context).store;
    if (store != _store) {
      _store = store;
      _watch?.cancel();
      _watch = store.watchBooks().listen((books) {
        _books = books;
        _find();
      });
    }
    final infos = BookInfosScope.maybeOf(context)?.all ?? const <String, BookInfo>{};
    if (!identical(infos, _infos)) {
      _infos = infos;
      _find();
    }
    final open = TabSwitcher.bookOpenOf(context);
    if (open != _bookOpen) {
      _bookOpen?.removeListener(_find);
      _bookOpen = open?..addListener(_find);
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    _bookOpen?.removeListener(_find);
    _scroll.dispose();
    super.dispose();
  }

  /// Место чтения меняется в открытой книге, поэтому список собирается и после неё.
  Future<void> _find() async {
    final books = _books;
    if (books == null || (_bookOpen?.value ?? false)) return;
    final search = ++_search;
    final started = await findStarted(_store!, books, _infos);
    if (mounted && search == _search) setState(() => _started = started);
  }

  void _scrolled() {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    homeUnderCover.value = _coverHeight > 0 && offset < _coverHeight - 140;
  }

  @override
  Widget build(BuildContext context) {
    final books = _books, started = _started;
    if (books == null || started == null) return const SizedBox.shrink();
    final n = NarrationScope.of(context);
    // Играющая книга важнее той, что читали последней.
    final playing = n.text == null || CatalogShelf.isSample(n.book!) ? null : n.book;
    final rows = [
      for (final s in started)
        if (s.book.id != playing?.id) s,
    ];
    final StartedBook? shown = playing != null
        ? StartedBook(playing, _place(n))
        : rows.isNotEmpty
        ? rows.removeAt(0)
        : null;
    // Рядом с играющей книгой — только начатые.
    if (playing != null) rows.removeWhere((s) => s.fresh);
    final media = MediaQuery.of(context);
    final wide = media.size.width >= 760;
    final top = media.padding.top + TabPage.windowBar;
    _coverHeight = shown == null ? 0 : (wide ? 340 : 335) + top;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrolled();
    });
    final side = wide ? 40.0 : 20.0;
    return ListView(
      key: const PageStorageKey('home'),
      controller: _scroll,
      padding: EdgeInsets.only(top: shown == null ? top + 76 : 0),
      children: [
        if (shown != null) _Hero(started: shown, wide: wide, height: _coverHeight, store: _store!),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: side),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (shown == null)
                    EmptyCard(
                      iconPath: Icons24.books,
                      title: 'Здесь будет ваша книга',
                      text:
                          'Добавьте книгу, и Lumen прочитает её вслух. С главной можно будет '
                          'продолжить с того же места.',
                      action: 'Добавить книгу',
                      onAction: () => TabSwitcher.of(context)(AppTab.add),
                    ),
                  if (rows.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _StartedRows(rows: rows.take(wide ? 4 : 2).toList(), store: _store!),
                  ],
                  const SizedBox(height: 28),
                  _Offers(wide: wide, own: shown != null),
                ],
              ),
            ),
          ),
        ),
        const BottomRoom(),
      ],
    );
  }

  /// Место играющей книги: её ход идёт в плеере, в базу он пишется реже.
  static ReadingProgress _place(NarrationController n) =>
      ReadingProgress.empty.withChapter(n.chapterIndex, n.text!.progressAt(n.state.offset));
}

/// «Осталось 52 минуты», «осталось 3 ч 10 мин».
String leftLabel(Duration left) {
  final minutes = left.inMinutes;
  if (minutes >= 60) return 'осталось ${hoursLabel(left)}';
  if (minutes < 1) return 'осталось меньше минуты';
  final ten = minutes % 10;
  final word = minutes ~/ 10 == 1
      ? 'минут'
      : ten == 1
      ? 'минута'
      : ten >= 2 && ten <= 4
      ? 'минуты'
      : 'минут';
  return '${ten == 1 && minutes != 11 ? 'осталась' : 'осталось'} $minutes $word';
}

String _capital(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// Слушать с места чтения, а если книга уже играет — пауза.
void _listen(BuildContext context, StartedBook started, BookStore store) {
  final n = NarrationScope.read(context);
  final book = started.book;
  if (n.book?.id == book.id && n.text != null) {
    n.toggle();
    return;
  }
  final chapter = started.progress.current ?? 0;
  // Список книг приходит без текста: такую книгу откроет экран.
  if (book.chapters.isEmpty || book.chapters.every((c) => c.text.isEmpty)) {
    openBook(book);
    return;
  }
  unawaited(() async {
    await n.catalog.prepare(book);
    n
      ..attachStore(store)
      ..open(book, chapter, place: started.progress.places[chapter])
      ..play();
  }());
}

/// Книга, которую слушают сейчас: обложка во весь баннер, рядом подпись и «слушать».
class _Hero extends StatelessWidget {
  const _Hero({
    required this.started,
    required this.wide,
    required this.height,
    required this.store,
  });

  final StartedBook started;
  final bool wide;
  final double height;
  final BookStore store;

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final book = started.book;
    final current = n.book?.id == book.id && n.text != null;
    final playing = current && n.state.playing;
    final over = started.fresh && !current
        ? 'Начать слушать'
        : playing
        ? 'Сейчас играет'
        : 'Продолжить слушать';
    return ValueListenableBuilder(
      valueListenable: n.live,
      builder: (context, live, cover) {
        final now = current
            ? StartedBook(
                book,
                ReadingProgress.empty.withChapter(n.chapterIndex, n.text!.progressAt(live.offset)),
              )
            : started;
        final left = started.book.chapters.every((c) => c.text.isEmpty)
            ? null
            : leftLabel(now.left);
        final play = _PlayCircle(
          playing: playing,
          label: playing ? 'Пауза' : 'Слушать «${book.title}»',
          onPressed: () => _listen(context, started, store),
        );
        final open = Semantics(
          button: true,
          label: 'Открыть книгу «${book.title}»',
          excludeSemantics: true,
          child: GestureDetector(
            key: const Key('home-hero'),
            behavior: HitTestBehavior.opaque,
            onTap: () => openBook(book),
            child: cover,
          ),
        );
        if (wide) {
          return _WideHero(
            height: height,
            cover: open,
            over: over,
            book: book,
            left: left,
            done: now.done,
            play: play,
          );
        }
        return _PhoneHero(
          height: height,
          cover: open,
          over: over,
          title: left == null ? book.title : _capital(left),
          done: now.done,
          play: play,
        );
      },
      child: BookCover(book: book, radius: 0, titleSize: 44, sharp: true),
    );
  }
}

/// На телефоне обложка во всю ширину уходит вниз в тёмный фон, подпись и кнопка лежат на ней.
/// Высота — меньше половины экрана, чтобы сразу были видны другие книги (Брэд, 25.12.2026).
class _PhoneHero extends StatelessWidget {
  const _PhoneHero({
    required this.height,
    required this.cover,
    required this.over,
    required this.title,
    required this.done,
    required this.play,
  });

  final double height;
  final Widget cover;
  final String over;
  final String title;
  final double done;
  final Widget play;

  @override
  Widget build(BuildContext context) {
    const dark = Palette.dark;
    return ClipRRect(
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(Graphite.isLight ? 32 : 0)),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  maxHeight: double.infinity,
                  child: cover,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              // Нахлёст в точку: иначе по краю остаётся полоска обложки.
              bottom: -1,
              height: 165,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        dark.background.withValues(alpha: 0),
                        dark.background.withValues(alpha: .9),
                        dark.background,
                      ],
                      stops: const [0, .5, .8],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Shade.over(
                dark,
                child: Column(
                  spacing: 14,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: IgnorePointer(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Text(over, style: TextStyle(fontSize: 15, color: dark.textMuted)),
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        ),
                        play,
                      ],
                    ),
                    _Progress(value: done, height: 5),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// На компьютере обложка справа и уходит в тёмный фон, слева крупное название.
class _WideHero extends StatelessWidget {
  const _WideHero({
    required this.height,
    required this.cover,
    required this.over,
    required this.book,
    required this.left,
    required this.done,
    required this.play,
  });

  final double height;
  final Widget cover;
  final String over;
  final Book book;
  final String? left;
  final double done;
  final Widget play;

  @override
  Widget build(BuildContext context) {
    const dark = Palette.dark;
    final light = Graphite.isLight;
    final size = MediaQuery.sizeOf(context).width;
    final title = size >= 1100 ? 48.0 : 38.0;
    return Padding(
      padding: light ? const EdgeInsets.fromLTRB(20, 20, 20, 0) : EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(light ? 36 : 0),
        child: ColoredBox(
          color: dark.background,
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned(
                  right: size >= 1100 ? 80 : 20,
                  top: 0,
                  bottom: 0,
                  width: (size * .4).clamp(300.0, 460.0),
                  child: ShaderMask(
                    // Края обложки мягко сходят в фон.
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      colors: [Colors.transparent, Colors.black, Colors.black, Colors.transparent],
                      stops: [0, .22, .82, 1],
                    ).createShader(rect),
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: const Alignment(0, -.85),
                        maxHeight: double.infinity,
                        child: cover,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  // Нахлёст в точку: иначе по краю остаётся полоска обложки.
                  bottom: -1,
                  height: 121,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [dark.background.withValues(alpha: 0), dark.background],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 40,
                  bottom: 28,
                  width: size * .5 - 40,
                  child: Shade.over(
                    dark,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(over, style: TextStyle(fontSize: 16, color: dark.textMuted)),
                        const SizedBox(height: 6),
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Literata',
                            fontSize: title,
                            height: 1.05,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          [?book.author, ?left].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          spacing: 20,
                          children: [
                            play,
                            Expanded(child: _Progress(value: done, height: 5)),
                          ],
                        ),
                      ],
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

class _PlayCircle extends StatelessWidget {
  const _PlayCircle({required this.playing, required this.label, required this.onPressed});

  final bool playing;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Graphite.accent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 56,
            child: Center(
              child: LineIcon(
                playing ? PlayerPaths.pause : PlayerPaths.play,
                size: 26,
                color: Graphite.onAccent,
                filled: true,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value, required this.height});

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        color: Shade.of(context).amber,
        backgroundColor: Shade.of(context).track,
      ),
    ),
  );
}

/// Другие начатые книги: обложка, сколько осталось и «слушать».
class _StartedRows extends StatelessWidget {
  const _StartedRows({required this.rows, required this.store});

  final List<StartedBook> rows;
  final BookStore store;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 700 ? 2 : 1;
      final width = (constraints.maxWidth - 40 * (columns - 1)) / columns;
      return Wrap(
        spacing: 40,
        children: [
          for (final started in rows)
            SizedBox(
              width: width - .01,
              child: BookProgressRow(
                key: ValueKey(started.book.id),
                started: started,
                onOpen: () => openBook(started.book),
                onListen: () => _listen(context, started, store),
              ),
            ),
        ],
      );
    },
  );
}

/// Книга строкой: откуда она, сколько осталось, полоса и кружок «слушать».
class BookProgressRow extends StatelessWidget {
  const BookProgressRow({
    super.key,
    required this.started,
    required this.onOpen,
    required this.onListen,
  });

  final StartedBook started;
  final VoidCallback onOpen;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    final book = started.book;
    final from = book.catalog == null ? 'Мой файл' : 'Каталог';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Graphite.line)),
      ),
      child: Row(
        spacing: 14,
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: '${book.title}, ${leftLabel(started.left)}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOpen,
                child: Row(
                  spacing: 14,
                  children: [
                    SizedBox(width: 52, child: BookCover(book: book, radius: 6, titleSize: 8)),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$from · ${leftLabel(started.left)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 14, color: Graphite.textMuted),
                          ),
                          const SizedBox(height: 9),
                          _Progress(value: started.done, height: 4),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Tooltip(
            message: 'Слушать «${book.title}»',
            child: Semantics(
              button: true,
              label: 'Слушать «${book.title}»',
              excludeSemantics: true,
              child: Material(
                color: Graphite.glassFill,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onListen,
                  child: const SizedBox.square(
                    dimension: 44,
                    child: Center(child: LineIcon(PlayerPaths.play, filled: true)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Готовые книги каруселями и две карточки: своя книга и подписка.
class _Offers extends StatelessWidget {
  const _Offers({required this.wide, required this.own});

  final bool wide;

  /// Показать «Озвучить свою книгу» (без книг об этом говорит большая карточка вверху).
  final bool own;

  @override
  Widget build(BuildContext context) {
    final catalog = NarrationScope.read(context).catalog;
    final account = AccountScope.of(context);
    final price = account?.price;
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        final list = catalog.list;
        final plan = account?.account?.plan;
        final cards = [
          if (own)
            _OfferCard(
              title: 'Озвучить свою книгу',
              text: 'EPUB, FB2, PDF или TXT',
              plus: true,
              onTap: () => TabSwitcher.of(context)(AppTab.add),
            ),
          if (price != null && (plan == Plan.free || plan == Plan.gift))
            _OfferCard(
              title: list.isEmpty
                  ? 'Lumen без лимита за $price в месяц'
                  : 'Весь каталог за $price в месяц',
              text: list.isEmpty ? 'Свои книги сколько угодно' : 'И свои книги без ограничения',
              onTap: () => showSubscriptionSheet(context),
            ),
        ];
        return CatalogCarousels(
          genres: list.genres,
          coverWidth: 168,
          titles: false,
          onAll: (genre) {
            TabSwitcher.of(context)(AppTab.catalog);
            catalogRequests.value = CatalogRequest.genre(genre);
          },
          last: cards.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: cards,
                ),
        );
      },
    );
  }
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({
    required this.title,
    required this.text,
    required this.onTap,
    this.plus = false,
  });

  final String title;
  final String text;
  final VoidCallback onTap;
  final bool plus;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: Graphite.glassFill,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            spacing: 14,
            children: [
              if (plus)
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Graphite.accent),
                  child: LineIcon('M12 5v14M5 12h14', size: 22, color: Graphite.onAccent),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    Text(text, style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
                  ],
                ),
              ),
              LineIcon(Icons24.forward, size: 22, color: Graphite.textMuted),
            ],
          ),
        ),
      ),
    ),
  );
}
