import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' hide TextRange;
import 'package:flutter/services.dart' hide TextRange;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart'
    show CatalogChapterState, SpeechBlock, SpeechPart, SpeechText;
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/book_transitions.dart';
import '../library/chapter_content.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/music.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/narration_sheets.dart';
import '../narration/preparing_bar.dart';
import '../reader/chapter_header.dart';
import '../reader/full_player.dart';
import '../reader/narration_controls.dart';
import '../reader/player_sheet.dart';
import '../reader/voice_problem.dart';
import '../reading/page_reader.dart';
import '../reading/book_text.dart';
import '../reading/reader_controls.dart' show PageLight, ReaderIcons;
import '../reading/reader_look.dart';
import '../reading/spread.dart';
import '../shell/tabs.dart';
import '../shell/app_shell.dart' show TabSwitcher;
import '../theme/fading_glass.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Открытая книга (Брэд, 27.11.2026): сразу текст — с места, где читатель
/// остановился, или с начала книги. Отдельной страницы со списком глав нет,
/// главы — кнопкой «Главы» в плеере.
///
/// Пока обложка летит к центру и вырастает до ~85 % экрана, книга читается
/// в фоне; когда перелёт закончен и книга готова, обложка гаснет, а текст
/// (уже разложенный и стоящий на нужном абзаце) проявляется.
class BookScreen extends StatefulWidget {
  const BookScreen({super.key, required this.bookId, this.preview, this.openChapter, this.mode});

  final String bookId;

  /// Читать страницами или слушать; `null` — как эту книгу открывали в прошлый раз.
  final BookMode? mode;

  /// Открыть эту главу (мини-плеер: глава, которая звучит); `null` — где остановился.
  final int? openChapter;

  /// Книга из списка (без глав): её обложка видна сразу, пока книга грузится.
  final Book? preview;

  /// Глава, с которой открыть книгу: заданная, иначе текущая; дочитанная
  /// текущая — следующая за ней; книгу ещё не открывали — первая.
  static int startChapter(ReadingProgress progress, int chapters, [int? asked]) {
    if (chapters == 0) return 0;
    if (asked != null && asked >= 0 && asked < chapters) return asked;
    final current = progress.current;
    if (current == null || current >= chapters) return 0;
    if (progress.finished(current) && current + 1 < chapters) return current + 1;
    return current;
  }

  @override
  State<BookScreen> createState() => _BookScreenState();
}

/// Переход к книге: обложка вырастает посреди размытого экрана, потом проявляется текст.
Route<void> bookRoute(Book book, {int? chapter, BookMode? mode}) => BlurPageRoute<void>(
  duration: const Duration(milliseconds: 650),
  pageFrom: .5,
  builder: (_) => BookScreen(bookId: book.id, preview: book, openChapter: chapter, mode: mode),
);

/// Как открыта книга: страницами без звука или текстом под голосом.
enum BookMode {
  read,
  listen;

  static String _key(String bookId) => 'reader.mode.$bookId';

  /// Как книгу открывали в прошлый раз; впервые — слушать (книги из каталога озвучены).
  static BookMode of(NarrationController n, String bookId) =>
      n.prefs.getString(_key(bookId)) == 'read' ? read : listen;

  void remember(NarrationController n, String bookId) => n.prefs.setString(_key(bookId), name);
}

class _BookScreenState extends State<BookScreen> {
  Book? _book;
  ReadingProgress _progress = ReadingProgress.empty;
  var _loaded = false;
  late BookMode _mode;

  /// Сколько раз меняли «Читать» / «Слушать»: экран текста строится заново на своём месте.
  var _switches = 0;

  /// Перелёт обложки закончен: можно менять её на текст.
  var _landed = false;
  Animation<double>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_route == null) {
      final n = NarrationScope.read(context);
      _mode = widget.mode ?? BookMode.of(n, widget.bookId);
      _mode.remember(n, widget.bookId);
      _route = ModalRoute.of(context)?.animation;
      _route?.addStatusListener(_onRoute);
      _landed = _route == null || _route!.status == AnimationStatus.completed;
      _load();
    }
  }

  @override
  void dispose() {
    _route?.removeStatusListener(_onRoute);
    super.dispose();
  }

  void _onRoute(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_landed) setState(() => _landed = true);
  }

  Future<void> _load() async {
    final store = LibraryScope.of(context).store;
    // Книга и место читаются одновременно; книга — в фоновом потоке.
    final narration = NarrationScope.read(context);
    final (book, progress) = await (store.book(widget.bookId), store.progress(widget.bookId)).wait;
    // Книга из каталога: какие главы уже озвучены.
    if (book != null) await narration.catalog.prepare(book);
    if (!mounted) return;
    if (book != null) narration.bookOpened(book);
    setState(() {
      _book = book;
      _progress = progress;
      _loaded = true;
    });
  }

  /// «Читать» ↔ «Слушать» на том же месте. Слушать со страницы — голос читает с её начала.
  Future<void> _switch(BookMode mode, {int? chapter, int? offset}) async {
    final book = _book;
    if (book == null) return;
    final n = NarrationScope.read(context);
    final store = LibraryScope.of(context).store;
    mode.remember(n, book.id);
    if (mode == BookMode.read && n.book?.id == book.id && n.state.playing) n.pause();
    // Экран, который уходит, уже записал место; читаем его заново.
    await Future<void>.delayed(Duration.zero);
    final progress = await store.progress(book.id);
    if (!mounted) return;
    if (mode == BookMode.listen && chapter != null) {
      n
        ..attachStore(store)
        ..open(book, chapter, offset: offset)
        ..play();
    }
    setState(() {
      _progress = progress;
      _mode = mode;
      _switches++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final cover = _book ?? widget.preview;
    final ready = _loaded && _landed;
    final screen = MediaQuery.sizeOf(context);
    final big = bigCoverRect(screen);
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          if (book != null && book.chapters.isNotEmpty)
            // Текст строится сразу, как только книга прочитана, но виден только
            // после перелёта: за это время он раскладывается и встаёт на место.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !ready,
                child: AnimatedOpacity(
                  opacity: ready ? 1 : 0,
                  // Большая обложка ещё мгновение стоит, потом её сменяет текст.
                  duration: const Duration(milliseconds: 560),
                  curve: const Interval(.4, 1, curve: Curves.easeOut),
                  child: _mode == BookMode.read
                      ? PageReader(
                          key: ValueKey(('read', _switches)),
                          book: book,
                          index: BookScreen.startChapter(
                            _progress,
                            book.chapters.length,
                            _switches == 0 ? widget.openChapter : null,
                          ),
                          progress: _progress,
                          onListen: (chapter, offset) =>
                              _switch(BookMode.listen, chapter: chapter, offset: offset),
                        )
                      : ChapterTextScreen(
                          key: ValueKey(('listen', _switches)),
                          book: book,
                          index: NarrationScope.read(context).catalog.nearest(
                            book,
                            BookScreen.startChapter(
                              _progress,
                              book.chapters.length,
                              _switches == 0 ? widget.openChapter : _progress.current,
                            ),
                          ),
                          progress: _progress,
                          onRead: () => _switch(BookMode.read),
                        ),
                ),
              ),
            ),
          // Под шапкой книги: первый раз она готовится к прослушиванию.
          if (ready && book != null)
            Positioned(
              left: 16,
              right: 16,
              top: ChapterHeader.heightOf(context) + 8,
              child: Center(child: PreparingCard(bookId: book.id)),
            ),
          if (_loaded && (book == null || book.chapters.isEmpty))
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 16,
                children: [
                  const Text('В этой книге нет текста', style: TextStyle(fontSize: 17)),
                  GlassIconButton(
                    icon: Icons24.back,
                    label: 'Назад',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
          // Обложка посреди экрана: сюда прилетает обложка из библиотеки
          // и сюда же возвращается при закрытии книги.
          if (cover != null)
            Positioned.fromRect(
              rect: big,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: ready ? 0 : 1,
                  duration: const Duration(milliseconds: 560),
                  curve: const Interval(.4, 1, curve: Curves.easeIn),
                  child: FlyingCover(
                    book: cover,
                    child: BigCover(book: cover),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Текст главы, как его разобрал Lumen. Внизу над островом — прогресс главы
/// и кнопки соседних глав; главы меняются на месте, без перехода экрана.
/// Подсветка слова под голосом — отдельный этап.
class ChapterTextScreen extends StatefulWidget {
  const ChapterTextScreen({
    super.key,
    required this.book,
    required this.index,
    this.progress = ReadingProgress.empty,
    this.onProgress,
    this.onRead,
  });

  /// Книга целиком, с главами.
  final Book book;

  /// «Читать»: та же книга страницами, без звука.
  final VoidCallback? onRead;

  /// Номер открытой главы.
  final int index;

  /// Сколько уже прочитано: глава открывается на своём месте.
  final ReadingProgress progress;

  /// Новое место: карточка книги под этим экраном сразу его показывает.
  final ValueChanged<ReadingProgress>? onProgress;

  @override
  State<ChapterTextScreen> createState() => _ChapterTextScreenState();
}

class _ChapterTextScreenState extends State<ChapterTextScreen> {
  final _scroll = ScrollController();
  final _progress = ValueNotifier<double>(0);
  late int _index = widget.index;

  /// Места глав, открытых в этот раз; пишутся в библиотеку с задержкой.
  late var _places = widget.progress;

  /// Пока глава не встала на сохранённое место, прокрутку не запоминаем:
  /// иначе первый кадр (начало главы) затрёт место.
  var _restoring = true;
  Timer? _saveTimer;
  late BookStore _store;

  /// Построенные сейчас абзацы и картинки (номер → их место в дереве):
  /// по ним считается и восстанавливается точное место в главе.
  final _built = <int, BuildContext>{};

  /// Сверху место под шапку: верх видимого текста — «линия чтения».
  double _topInset = 0;

  /// Озвучка на всё приложение: эта глава может играть, а может играть другая книга.
  late NarrationController _narration;
  var _listening = false;

  /// Вид текста — общий с чтением страницами: прослушивание выглядит так же.
  late ReaderLook _look;

  /// Что видно в блоке озвучки; экран перестраивается, только когда это меняется.
  var _view = const NarrationView();

  /// Слово и предложение под голосом (места в главе) — их слушают абзацы.
  final _marks = ValueNotifier<VoiceMarks?>(null);

  /// Глава или вид сменились: открытая шторка плеера перестраивается.
  final _screenChanged = ValueNotifier<int>(0);

  Chapter? _sentencesChapter;
  List<SpeechPart> _sentences = const [];

  /// Предложения главы для пластинки; считаем один раз на главу.
  List<SpeechPart> _sentencesOf(Chapter chapter) {
    if (!identical(chapter, _sentencesChapter)) {
      _sentencesChapter = chapter;
      _sentences = SpeechText.parts(SpeechBlock.paragraphs(chapter.text, chapter.paragraphs));
    }
    return _sentences;
  }

  /// Глава, которую голос читал в прошлый раз: голос перешёл к следующей — экран за ним.
  int? _narratedChapter;

  /// Читатель сам листал: какое-то время текст за голосом не едет.
  var _userScrolledAt = DateTime(0);
  var _autoScroll = false;

  /// Где голос, если его строки нет на экране: −1 — выше, 1 — ниже, 0 — видна.
  /// По нему появляется кнопка возврата ([ReturnToVoiceButton]).
  final _voiceAway = ValueNotifier<int>(0);
  var _awayCheck = false;

  /// Поиск ещё не построенного абзаца: какой ищем и между какими местами прокрутки он лежит.
  int? _soughtItem;
  double _soughtFrom = 0;
  double _soughtTo = double.infinity;

  double _bottomInset = 0;

  /// На широком окне глава стоит разворотами в две колонки, иначе — лентой ([_scroll]).
  final _spread = SpreadPages();
  bool? _two;

  /// Предыдущая глава открывается с конца: в неё пролистали назад.
  var _toEnd = false;

  /// Восстановление места, начатое последним: прежние больше не двигают текст.
  var _restoreRun = 0;

  List<Chapter> get _chapters => widget.book.chapters;

  Chapter? _itemsChapter;
  List<ChapterItem> _items = const [];

  List<ChapterItem> _itemsOf(Chapter chapter) {
    if (!identical(chapter, _itemsChapter)) {
      _itemsChapter = chapter;
      _items = chapterItems(chapter);
    }
    return _items;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Библиотека нужна и в dispose, где искать её по дереву уже нельзя.
    _store = LibraryScope.of(context).store;
    if (!_listening) {
      _listening = true;
      _narration = NarrationScope.read(context)
        ..attachStore(_store)
        ..attachReader(widget.book.id)
        ..addListener(_onNarration);
      _narration.live.addListener(_onNarration);
      _look = ReaderLook.of(_narration.prefs)..addListener(_onLook);
      _onNarration();
    }
  }

  @override
  void initState() {
    super.initState();
    _restore();
  }

  void _onLook() {
    if (!mounted) return;
    setState(() {});
    _screenChanged.value++;
  }

  @override
  void dispose() {
    _look.removeListener(_onLook);
    _save(notify: false);
    _narration.live.removeListener(_onNarration);
    _narration
      ..removeListener(_onNarration)
      ..detachReader(widget.book.id);
    _scroll.dispose();
    _spread.controller?.dispose();
    _progress.dispose();
    _marks.dispose();
    _voiceAway.dispose();
    _screenChanged.dispose();
    super.dispose();
  }

  /// Записать место текущей главы сразу; [finished] — глава дослушана до конца.
  void _save({bool notify = true, bool finished = false}) {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_restoring && !finished) return;
    final fraction = finished ? 1.0 : _progress.value;
    // При закрытии экрана абзацы уже убраны: тогда остаётся последнее известное место.
    final place = finished
        ? null
        : notify
        ? _placeNow()
        : _places.places[_index];
    _places = _places.withChapter(_index, fraction, place: place);
    // При закрытии экрана дерево виджетов уже нельзя перестраивать.
    if (notify) widget.onProgress?.call(_places);
    final saved = _store.saveProgress(widget.book.id, _index, fraction, place: place);
    final done = fraction >= .99 && _index == _chapters.length - 1;
    unawaited(done ? saved.then((_) => _store.noteFinished(widget.book.id)) : saved);
  }

  /// Абзац под линией чтения и сколько его уже ушло под шапку.
  ChapterPlace? _placeNow() {
    if (_two ?? false) {
      final chapter = _chapters[_index];
      // Голос на этом развороте — место точное, а не начало разворота.
      if (_voiceHere case final at?) return placeOfOffset(chapter, at);
      final saved = _places.places[_index];
      if (saved != null && _spread.spreadOfPlace(saved) == _spread.spread) return saved;
      return _spread.place;
    }
    if (!_scroll.hasClients) return null;
    final line = _scroll.position.pixels + _topInset;
    ChapterPlace? below;
    var belowItem = 1 << 30;
    for (final MapEntry(key: i, value: context) in _built.entries) {
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
      final height = box.size.height;
      if (line >= top && line < top + height) {
        return ChapterPlace(item: i, within: height > 0 ? (line - top) / height : 0);
      }
      if (top >= line && i < belowItem) {
        belowItem = i;
        below = ChapterPlace(item: i);
      }
    }
    return below;
  }

  /// Поставить [place] на линию чтения. `false` — абзац ещё не построен:
  /// тогда прыгаем ближе к нему, точное место — в одном из следующих кадров.
  bool _showPlace(ChapterPlace place) {
    if (_two ?? false) return _jumpSpread(_spread.spreadOfPlace(place));
    if (!_scroll.hasClients) return false;
    final position = _scroll.position;
    final box = _built[place.item]?.findRenderObject();
    if (box is RenderBox && box.attached && box.hasSize) {
      _soughtItem = null;
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
      final target = top + place.within * box.size.height - _topInset;
      final clamped = target.clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((clamped - position.pixels).abs() > 0.5) _scroll.jumpTo(clamped);
      return true;
    }
    final target = _towards(place.item);
    if (target != null) _scroll.jumpTo(target);
    return false;
  }

  /// Куда прыгнуть, чтобы приблизиться к непостроенному абзацу [item]. Высоты абзацев разные,
  /// и доля от длины главы промахивается; каждый прыжок сужает границы, пока абзац не найдётся.
  double? _towards(int item) {
    final position = _scroll.position;
    final count = _itemsOf(_chapters[_index]).length;
    if (_built.isEmpty || count == 0) return null;
    if (_soughtItem != item || _soughtTo - _soughtFrom < 1) {
      _soughtItem = item;
      _soughtFrom = 0;
      _soughtTo = double.infinity;
    }
    final here = position.pixels;
    final first = _built.keys.reduce(math.min);
    final last = _built.keys.reduce(math.max);
    final double guess;
    if (item < first) {
      _soughtTo = here;
      guess = here * item / first;
    } else {
      _soughtFrom = here;
      guess = here + (position.maxScrollExtent - here) * (item - last) / math.max(1, count - last);
    }
    final inside = guess > _soughtFrom && guess < _soughtTo;
    final target = inside || _soughtTo.isInfinite ? guess : (_soughtFrom + _soughtTo) / 2;
    return target.clamp(position.minScrollExtent, position.maxScrollExtent);
  }

  /// Открыть разворот без листания; `false` — его ещё нет на экране.
  bool _jumpSpread(int spread) {
    if (!(_spread.controller?.hasClients ?? false)) return false;
    _spread.show(spread, animate: false);
    return true;
  }

  /// Прыгнуть на долю главы (старые записи без точного места).
  bool _showFraction(double fraction) {
    if (_two ?? false) return _jumpSpread(_spread.spreadOfFraction(fraction));
    if (!_scroll.hasClients) return false;
    _scroll.jumpTo(fraction * _scroll.position.maxScrollExtent);
    return true;
  }

  /// Глава открывается там, где её оставили; дочитанная — с начала.
  /// Абзацы и картинки достраиваются после первого кадра (картинки ещё и
  /// грузятся), и высота текста выше места меняется. Поэтому место держим
  /// каждый кадр, пока всё не уляжется (~2 с после того, как абзац нашёлся),
  /// или пока читатель сам не начнёт листать.
  ///
  /// [reopen] — `false`, когда глава та же, а сменился её вид (лента ↔ разворот):
  /// тогда и конец дочитанной главы остаётся на месте.
  void _restore({bool reopen = true}) {
    _restoring = true;
    final run = ++_restoreRun;
    final fraction = _places.of(_index);
    final finished = reopen && fraction >= 0.99;
    final place = finished ? null : _places.places[_index];
    // Старые записи без точного места — по доле главы.
    final estimate = finished || place != null ? 0.0 : fraction;
    if (place == null && estimate == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (run == _restoreRun) _endRestore();
      });
      return;
    }
    // Время кадров, а не часов: в тестах и при паузах оно идёт вместе с кадрами.
    Duration? started;
    Duration? found;
    void frame(Duration now) {
      if (!mounted || !_restoring || run != _restoreRun) return;
      started ??= now;
      bool ok;
      if (place != null) {
        ok = _showPlace(place);
      } else {
        ok = _showFraction(estimate);
      }
      if (ok) found ??= now;
      final done =
          (found != null && now - found! > const Duration(seconds: 2)) ||
          now - started! > const Duration(seconds: 6);
      if (done) {
        _endRestore();
      } else {
        WidgetsBinding.instance.addPostFrameCallback(frame);
        WidgetsBinding.instance.scheduleFrame();
      }
    }

    WidgetsBinding.instance.addPostFrameCallback(frame);
  }

  void _endRestore() {
    if (!mounted || !_restoring) return;
    _restoring = false;
    if (_two ?? false) _showSpreadProgress();
    // Открытая глава сразу становится текущей.
    _save();
  }

  void _go(int index, {bool byVoice = false, bool toEnd = false}) {
    if (index < 0 || index >= _chapters.length || index == _index) return;
    // Книга из каталога: эту главу сервер ещё не озвучил.
    if (!byVoice && !_narration.catalog.available(widget.book, index)) {
      showNotice(context, 'Эта глава ещё не озвучена');
      return;
    }
    final voiceToo = !byVoice && _narrated;
    // Голос сам ушёл дальше — глава дослушана, даже если экран не докручен до низа.
    _save(finished: byVoice && index > _index);
    setState(() => _index = index);
    _progress.value = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (toEnd && (_two ?? false)) {
      // Прежнее место этой главы не нужно: открывается её последний разворот.
      _toEnd = true;
      _places = _places.withChapter(index, 1);
      final run = ++_restoreRun;
      _restoring = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (run == _restoreRun) _endRestore();
      });
    } else {
      _restore();
    }
    _screenChanged.value++;
    // Голос читал эту главу — он тоже переходит, когда экран уже на новой.
    if (voiceToo) _narration.goToChapter(index);
  }

  void _seek(double fraction) {
    if (_two ?? false) {
      _endRestore();
      final chapter = _chapters[_index];
      // Голос этой главы идёт за полосой и на паузе: «Слушать» продолжит отсюда.
      if (_narrated) {
        _userScrolledAt = DateTime(0);
        _narration.seekFraction(fraction);
      }
      _jumpSpread(_spread.spreadOfOffset((fraction * chapter.text.length).floor()));
      return;
    }
    if (_narrated && _narration.state.playing) {
      _narration.seekFraction(fraction);
      _userScrolledAt = DateTime(0);
    }
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    _scroll.jumpTo(fraction * position.maxScrollExtent);
  }

  /// Голос читает именно эту главу этой книги.
  bool get _narrated =>
      _narration.book?.id == widget.book.id &&
      _narration.chapterIndex == _index &&
      _narration.text != null;

  void _onNarration() {
    if (!mounted) return;
    final n = _narration;
    final sameBook = n.book?.id == widget.book.id;
    // Глава дочитана, голос пошёл дальше — и экран за ним. На `playing` не смотрим: новая
    // глава сначала встаёт на паузу и только потом звучит, а таймер сна на ней и оставляет.
    if (sameBook && n.chapterIndex != _index && _narratedChapter == _index) {
      _narratedChapter = n.chapterIndex;
      _go(n.chapterIndex, byVoice: true);
      return;
    }
    _narratedChapter = sameBook ? n.chapterIndex : null;
    final narrated = _narrated;
    final s = n.state;
    final view = _viewNow();
    if (view != _view) setState(() => _view = view);
    final marks = narrated && (s.word != null || s.sentence != null)
        ? VoiceMarks(word: s.word, sentence: s.sentence)
        : null;
    if (marks != _marks.value) {
      _marks.value = marks;
      _checkVoiceAway();
      if (_two ?? false) _showSpreadProgress();
      if (marks != null && s.playing) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _followVoice());
      }
    }
  }

  NarrationView _viewNow() {
    final n = _narration;
    final narrated = _narrated;
    final s = n.state;
    return NarrationView(
      playing: narrated && s.playing,
      loading: narrated && s.playing && s.loading,
      speed: n.speed,
      voiceName: n.voiceName,
      musicOn: n.mix.musicOn,
      musicVolume: n.mix.musicVolume,
      voiceVolume: n.voiceVolume,
      musicTrack: n.track == null ? 0 : n.track!.index + 1,
      musicNote: narrated ? n.musicNote : null,
      sleepTimer: n.sleep.remaining ?? (n.sleep.endOfChapter ? Duration.zero : null),
      sleepChoice: n.sleep.chosen,
      fallingAsleep: n.fallingAsleep,
      notice: _preparingNotice(n) ?? (narrated ? _noticeOf(n) : null),
      problem: switch (narrated ? n.problem : null) {
        final error? => (title: error.title, text: n.problemText!),
        null => null,
      },
      heroes: castSummary(n.castOf(widget.book.id)),
    );
  }

  /// Герои книги готовятся: виден и до первой фразы, сразу после «Слушать».
  String? _preparingNotice(NarrationController n) {
    final p = n.preparation(widget.book.id);
    if (p == null || n.state.playing) return null;
    return 'Книга готовится · ${(p.share * 100).floor()} %';
  }

  static String? _noticeOf(NarrationController n) {
    if (n.waitingText case final waiting?) return waiting;
    final fallback = n.state.fallback;
    if (fallback != null) return '${fallback.title} · чтение остановлено';
    return null;
  }

  /// «Слушать» / «Пауза».
  void _playPause() {
    final n = _narration;
    _userScrolledAt = DateTime(0);
    if (!_narrated) {
      // С места, где читатель сейчас, а не с начала главы.
      if (_two ?? false) {
        n.open(widget.book, _index, offset: _startHere());
      } else {
        n.open(widget.book, _index, place: _placeNow() ?? _places.places[_index]);
      }
      n.play();
      return;
    }
    if (n.state.playing) {
      n.pause();
      return;
    }
    // На паузе ушёл листать далеко от голоса — читать с места на экране.
    if (_two ?? false) {
      if (_voiceHere == null) n.jumpTo(_startHere());
    } else if (_wordTop() == null || !_isVisible(_wordTop()!)) {
      final place = _placeNow();
      if (place != null) n.jumpTo(offsetOfPlace(_chapters[_index], place));
    }
    n.play();
  }

  /// Нажатие на слово в тексте: голос читает отсюда.
  void _readFrom(int offset) {
    if (!_narrated) return;
    _userScrolledAt = DateTime(0);
    _narration.jumpTo(offset);
  }

  // ——— Две колонки ———

  /// Буква, на которой голос, если она на открытом развороте.
  int? get _voiceHere {
    final at = _narrated ? _marks.value?.at : null;
    return at != null && _spread.shows(at) ? at : null;
  }

  /// Откуда читать, когда голоса на развороте нет: сохранённое место, иначе начало разворота.
  /// Голос начинает с начала предложения; если оно осталось на прошлом развороте — со
  /// следующего, иначе экран тут же перелистнуло бы назад.
  int _startHere() {
    final chapter = _chapters[_index];
    final saved = _places.places[_index];
    final at = saved != null && _spread.spreadOfPlace(saved) == _spread.spread
        ? offsetOfPlace(chapter, saved)
        : _spread.offset;
    final sentences = _sentencesOf(chapter);
    final i = sentences.lastIndexWhere((s) => s.start <= at);
    if (i < 0 || _spread.shows(sentences[i].start)) return at;
    return i + 1 < sentences.length ? sentences[i + 1].start : at;
  }

  /// Полоса плеера: где голос, а если он не здесь — сколько главы пролистано.
  void _showSpreadProgress() {
    if (_restoring) return;
    final at = _voiceHere;
    final length = _chapters[_index].text.length;
    // Последний разворот под голосом — ещё не конец главы: её закроет сам голос.
    final value = at == null || length == 0 ? _spread.fraction : (at / length).clamp(0.0, .98);
    if ((value - _progress.value).abs() <= 0.001) return;
    _progress.value = value;
    // Голос двигает полосу всё время: место пишется раз в несколько секунд.
    if (at != null) {
      _saveTimer ??= Timer(const Duration(seconds: 5), _save);
    } else {
      _saveTimer?.cancel();
      _saveTimer = Timer(const Duration(milliseconds: 600), _save);
    }
  }

  void _onSpread(int spread) {
    setState(() => _spread.page = spread * 2);
    if (_restoring) return;
    if (!_autoScroll) _userScrolledAt = DateTime.now();
    _showSpreadProgress();
    _checkVoiceAway();
  }

  /// Перелистнуть разворот; за краем главы — соседняя глава. Пока голос читает эту главу,
  /// за край не листаем: иначе он перескочил бы вместе с экраном.
  void _turn(int by) {
    _endRestore();
    final target = _spread.spread + by;
    if (target >= 0 && target < _spread.spreads) {
      _spread.show(target);
    } else if (!(_narrated && _narration.state.playing)) {
      _go(_index + by, toEnd: by < 0);
    }
  }

  /// Где по прокрутке стоит строка звучащего слова; `null` — абзац ещё не построен.
  double? _wordTop() {
    final marks = _marks.value;
    final range = marks?.word ?? marks?.sentence;
    if (range == null || !_scroll.hasClients) return null;
    final chapter = _chapters[_index];
    final p = _paragraphOf(chapter, range.start);
    if (p == null) return null;
    final item = _itemsOf(chapter).indexWhere((it) => it is ParagraphItem && it.index == p);
    final paragraph = _paragraphBox(_built[item]);
    if (paragraph == null || !paragraph.attached) return null;
    final start = (range.start - chapter.paragraphs[p].start).clamp(
      0,
      paragraph.text.toPlainText().length,
    );
    final caret = paragraph.getOffsetForCaret(TextPosition(offset: start), Rect.zero);
    final top = RenderAbstractViewport.of(paragraph).getOffsetToReveal(paragraph, 0).offset;
    return top + caret.dy;
  }

  bool _isVisible(double y) {
    final position = _scroll.position;
    final top = position.pixels + _topInset;
    final bottom = position.pixels + position.viewportDimension - _bottomInset;
    return y >= top && y + 24 <= bottom;
  }

  /// После кадра: видна ли строка под голосом, и если нет — в какой она стороне.
  void _checkVoiceAway() {
    if (_awayCheck) return;
    _awayCheck = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _awayCheck = false;
      // Пока экран сам едет к месту, кнопка не мигает.
      if (mounted && !_autoScroll && !_restoring) _voiceAway.value = _whereVoice();
    });
  }

  int _whereVoice() {
    final at = _narrated ? _marks.value?.at : null;
    if (at == null) return 0;
    if (_two ?? false) return _spread.spreadOfOffset(at).compareTo(_spread.spread);
    if (!_scroll.hasClients) return 0;
    final y = _wordTop();
    if (y != null) {
      return _isVisible(y) ? 0 : (y < _scroll.position.pixels + _topInset ? -1 : 1);
    }
    final item = _itemOfOffset(at);
    if (item == null || _built.isEmpty) return 0;
    return item < _built.keys.reduce(math.min) ? -1 : 1;
  }

  /// Кнопка возврата: экран сразу едет к голосу и дальше снова идёт за ним.
  void _returnToVoice() {
    _endRestore();
    _userScrolledAt = DateTime(0);
    _voiceAway.value = 0;
    _followVoice();
  }

  /// Пункт списка главы, в котором стоит буква [offset].
  int? _itemOfOffset(int offset) {
    final chapter = _chapters[_index];
    final p = _paragraphOf(chapter, offset);
    if (p == null) return null;
    final item = _itemsOf(chapter).indexWhere((it) => it is ParagraphItem && it.index == p);
    return item < 0 ? null : item;
  }

  /// Текст едет за голосом: строка со словом держится в верхней трети видимого текста.
  /// [tries] — сколько ещё кадров искать далёкий абзац, который пока не построен.
  void _followVoice([int tries = 40]) {
    if (!mounted || _restoring || !_narrated) return;
    if (DateTime.now().difference(_userScrolledAt) < const Duration(seconds: 6)) return;
    if (_two ?? false) {
      final at = _marks.value?.at;
      if (at == null || _autoScroll || _spread.shows(at)) return;
      _autoScroll = true;
      _spread.show(_spread.spreadOfOffset(at)).whenComplete(_autoScrolled);
      return;
    }
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final visible = position.viewportDimension - _topInset - _bottomInset;
    final y = _wordTop();
    if (y == null) {
      // Абзац далеко и ещё не построен: прыжками ближе к нему, по одному за кадр.
      final at = _marks.value?.at;
      final item = at == null ? null : _itemOfOffset(at);
      if (item == null || tries <= 0) return;
      _autoScroll = true;
      _showPlace(ChapterPlace(item: item));
      _autoScroll = false;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) => _followVoice(tries - 1))
        ..scheduleFrame();
      return;
    }
    final top = position.pixels + _topInset;
    final inZone = y >= top + visible * 0.08 && y <= top + visible * 0.62;
    if (inZone) return;
    final target = (y - _topInset - visible * 0.3).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    _autoScroll = true;
    _scroll
        .animateTo(
          target,
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(_autoScrolled);
  }

  void _autoScrolled() {
    _autoScroll = false;
    if (mounted) _checkVoiceAway();
  }

  static int? _paragraphOf(Chapter chapter, int offset) {
    int? found;
    for (var i = 0; i < chapter.paragraphs.length; i++) {
      if (chapter.paragraphs[i].start <= offset) found = i;
    }
    return found;
  }

  static RenderParagraph? _paragraphBox(BuildContext? context) {
    RenderParagraph? found;
    void visit(RenderObject object) {
      if (found != null) return;
      if (object is RenderParagraph) {
        found = object;
        return;
      }
      object.visitChildren(visit);
    }

    final root = context?.findRenderObject();
    if (root != null) visit(root);
    return found;
  }

  NarrationActions get _actions {
    final n = _narration;
    final here = _narrated;
    return NarrationActions(
      playPause: _playPause,
      back15: here ? () => n.skip(-15) : null,
      forward15: here ? () => n.skip(15) : null,
      previousPhrase: here ? n.previousPhrase : null,
      nextPhrase: here ? n.nextPhrase : null,
      speed: n.setSpeed,
      sleep: n.setSleep,
      voice: () => showVoicePicker(context, n, openServer: _openServer),
      music: n.setMusic,
      musicVolume: n.setMusicVolume,
      voiceVolume: n.setVoiceVolume,
      musicTrack: (i) => n.setTrack(i == 0 ? null : MusicTrack.values[i - 1]),
      heroes: () => showBookCast(context),
    );
  }

  /// «Подключить сервер» из окна голоса: «Профиль и настройки», где сервер голоса
  /// (книга в библиотеке остаётся).
  void _openServer() {
    Navigator.of(context, rootNavigator: true).popUntil((route) => route is! RawDialogRoute);
    TabSwitcher.of(context)(AppTab.profile);
  }

  /// Шторка плеера: всё, что не поместилось на экран; [tab] — открыть на этой вкладке.
  void _openSheet([PlayerTab? tab]) => showPlayerSheet(
    context,
    tab: tab,
    changes: Listenable.merge([_narration, _narration.live, _progress, _screenChanged]),
    data: () => PlayerSheetData(
      view: _viewNow(),
      actions: _actions,
      chapters: [for (final c in _chapters) c.title],
      chapterNotes: [
        if (widget.book.catalog != null)
          for (var i = 0; i < _chapters.length; i++)
            switch (_narration.catalog.state(widget.book, i)) {
              null || CatalogChapterState.ready => null,
              CatalogChapterState.working || CatalogChapterState.queued => 'Озвучивается',
              CatalogChapterState.none => 'Не озвучена',
            },
      ],
      chapter: _index,
      progress: _progress.value,
      onSeek: _seek,
      onChapter: _go,
      look: _look,
    ),
  );

  bool _onScroll(ScrollNotification n) {
    // Читатель сам начал листать — место больше не держим.
    if (n is ScrollStartNotification && n.dragDetails != null) _endRestore();
    // Читатель сам листает (пальцем, колесом, полосой) — текст пока не едет за голосом.
    if (n is ScrollUpdateNotification && !_autoScroll && !_restoring) {
      _userScrolledAt = DateTime.now();
    }
    return _onMetrics(n.metrics);
  }

  bool _onMetrics(ScrollMetrics m) {
    _checkVoiceAway();
    // Глава целиком на экране — прочитана.
    final value = m.maxScrollExtent <= 0 ? 1.0 : (m.pixels / m.maxScrollExtent).clamp(0.0, 1.0);
    if ((value - _progress.value).abs() > 0.001) {
      _progress.value = value;
      if (!_restoring) {
        _saveTimer?.cancel();
        _saveTimer = Timer(const Duration(milliseconds: 600), _save);
      }
    }
    return false;
  }

  /// Примерная длина главы при текущей скорости: время под полосой плеера.
  double get _chapterSeconds =>
      _narration.catalog.seconds(widget.book, _index) ??
      SpeechText.estimatedSeconds(_sentencesOf(_chapters[_index]), rate: _view.speed);

  @override
  Widget build(BuildContext context) {
    final chapter = _chapters[_index];
    final theme = _look.theme;
    final style = _look.textStyle;
    _topInset = ChapterHeader.heightOf(context) + ChapterHeader.fade - 2 + _look.marginTop;
    // Абзацы и иллюстрации по порядку; считаем один раз на главу.
    final items = _itemsOf(chapter);
    // Плеер — панель у низа окна (остров в книге спрятан).
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final panelBottom = (safeBottom > 0 ? safeBottom : 0) + 10.0;
    // Две колонки: плеер в одну строку, под текстом номера страниц.
    final window = MediaQuery.sizeOf(context);
    final spreadTop =
        ChapterHeader.heightOf(context) + math.max(ChapterHeader.fade - 2, _look.marginTop);
    final wideTop = panelBottom + TextPlayerPanel.wideHeight;
    final geometry = _look.spreadFor(
      window,
      window.height - spreadTop - wideTop - _look.marginBottom,
    );
    final two = geometry != null;
    if (_two != two) {
      final first = _two == null;
      // Окно стало уже или шире: глава в другом виде на том же месте.
      final place = first || _restoring ? null : _placeNow();
      if (place != null) _places = _places.withChapter(_index, _progress.value, place: place);
      _two = two;
      if (!first) {
        _saveTimer?.cancel();
        _saveTimer = null;
        if (!two) _spread.clear();
        _restore(reopen: false);
      }
    }
    if (geometry != null) {
      final fresh = _spread.layout(
        chapter: chapter,
        items: items,
        look: _look,
        area: geometry.page,
        keep: _voiceHere,
        toEnd: _toEnd,
      );
      _toEnd = false;
      if (fresh) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && (_two ?? false)) _showSpreadProgress();
        });
      }
    }
    // Последние строки встают целиком над панелью.
    final textBottom = panelBottom + TextPlayerPanel.height - 16 + _look.marginBottom;
    // Колонка текста — как у страницы в чтении.
    final screen = window.width;
    final column = _look.columnFor(screen).floorToDouble();
    final side = ((screen - column) / 2).clamp(0.0, double.infinity);
    _bottomInset = textBottom;
    Widget list() => NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ListView.builder(
          // Новая глава — новый список, без следов прошлой прокрутки.
          key: ValueKey(_index),
          controller: _scroll,
          // Сверху место под шапку вместе с её стеклянной кромкой: в начале
          // главы ничего не размыто, при прокрутке текст уходит под шапку.
          padding: EdgeInsets.fromLTRB(side, _topInset, side, textBottom),
          itemCount: items.length,
          itemBuilder: (context, i) {
            // Первый абзац повторяет название главы — он сам и есть заголовок.
            final heading = switch (items[i]) {
              ParagraphItem(index: final p) => repeatsTitle(chapter, p),
              _ => false,
            };
            final Widget body = switch (items[i]) {
              final ParagraphItem item => _NarratedParagraph(
                item: item,
                range: chapter.paragraphs[item.index],
                marks: _marks,
                sentenceColor: theme.sentenceMark,
                onTap: _readFrom,
                style: heading ? chapterTitleStyle(style) : style,
                justify: _look.justify,
                heading: heading,
              ),
              final item => ChapterItemView(item: item),
            };
            final titlePadding = EdgeInsets.only(top: _look.size * .4, bottom: _look.size * 1.8);
            return _ItemSlot(
              index: i,
              built: _built,
              child: heading
                  ? Padding(padding: titlePadding, child: body)
                  : i > 0
                  ? body
                  // Название главы над текстом, как на первой странице в чтении.
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: titlePadding,
                          child: Text(
                            chapter.title,
                            textAlign: TextAlign.center,
                            maxLines: 4,
                            overflow: TextOverflow.ellipsis,
                            style: chapterTitleStyle(style),
                          ),
                        ),
                        body,
                      ],
                    ),
            );
          },
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        // ⌥← / ⌥→ (Alt на Windows) — соседняя глава.
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () => _go(_index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () => _go(_index + 1),
        const SingleActivator(LogicalKeyboardKey.space): _playPause,
        if (two) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _turn(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _turn(1),
        },
      },
      // Свой фокус, чтобы клавиши экрана работали; ⌘1…⌘5 окна выше по дереву.
      child: Focus(
        autofocus: true,
        // Уходя из книги, сразу запоминаем место.
        child: PopScope<Object?>(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _save();
          },
          child: Shade.over(
            theme.palette,
            child: Material(
              type: MaterialType.transparency,
              child: Stack(
                children: [
                  // Цвет страницы и свет — из вида текста, как в чтении.
                  Positioned.fill(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      color: theme.page,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: geometry == null
                                ? list()
                                : NotificationListener<ScrollStartNotification>(
                                    onNotification: (n) {
                                      if (n.dragDetails != null) _endRestore();
                                      return false;
                                    },
                                    child: SpreadView(
                                      spread: _spread,
                                      chapter: chapter,
                                      look: _look,
                                      geometry: geometry,
                                      top: spreadTop,
                                      marks: _marks,
                                      onSpread: _onSpread,
                                      onTurn: _turn,
                                      onTap: _readFrom,
                                    ),
                                  ),
                          ),
                          if (geometry != null)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: wideTop + 12,
                              child: Text(
                                _spread.pagesText,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  letterSpacing: .3,
                                  color: theme.muted,
                                ),
                              ),
                            ),
                          Positioned.fill(child: PageLight(light: _look.light)),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: ChapterHeader(
                      book: widget.book,
                      chapterTitle: chapter.title,
                      onMore: _openSheet,
                      actions: [
                        if (widget.onRead != null)
                          HeaderAction(
                            label: 'Читать страницами',
                            icon: ReaderIcons.book,
                            onPressed: () {
                              _save();
                              widget.onRead!();
                            },
                          ),
                      ],
                    ),
                  ),
                  // Текст, уходящий под панель плеера, размывается и тает.
                  if (!two)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: panelBottom + TextPlayerPanel.height + ChapterHeader.fade,
                      child: const FadingGlass(
                        fadeEdge: AxisDirection.up,
                        fade: ChapterHeader.fade,
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: panelBottom,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // У правого края текста, над плеером.
                        Padding(
                          padding: EdgeInsets.only(
                            right: two
                                ? 24
                                : math.max(BookPanel.margin, side - ReturnToVoiceButton.size),
                            bottom: 12,
                          ),
                          child: Align(
                            alignment: Alignment.centerRight,
                            heightFactor: 1,
                            child: ReturnToVoiceButton(away: _voiceAway, onPressed: _returnToVoice),
                          ),
                        ),
                        if (_view.problem case final problem?)
                          VoiceProblemCard(title: problem.title, text: problem.text),
                        TextPlayerPanel(
                          wide: two,
                          view: _view,
                          actions: _actions,
                          progress: _progress,
                          seconds: _chapterSeconds,
                          onSeek: _seek,
                          onTab: _openSheet,
                        ),
                      ],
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
}

/// Абзац с подсветкой голоса. Нажатие на слово — голос читает отсюда.
class _NarratedParagraph extends StatelessWidget {
  const _NarratedParagraph({
    required this.item,
    required this.range,
    required this.marks,
    required this.onTap,
    required this.style,
    required this.justify,
    required this.sentenceColor,
    this.heading = false,
  });

  final ParagraphItem item;
  final Color sentenceColor;
  final TextStyle style;
  final bool justify;
  final bool heading;

  /// Место абзаца в главе.
  final TextRange range;
  final ValueNotifier<VoiceMarks?> marks;
  final ValueChanged<int> onTap;

  void _tap(BuildContext context, TapUpDetails details) {
    RenderParagraph? paragraph;
    void visit(RenderObject object) {
      if (paragraph != null) return;
      if (object is RenderParagraph) {
        paragraph = object;
        return;
      }
      object.visitChildren(visit);
    }

    final root = context.findRenderObject();
    if (root != null) visit(root);
    final found = paragraph;
    if (found == null) return;
    final shown = found.getPositionForOffset(found.globalToLocal(details.globalPosition)).offset;
    final text = ShownParagraph(item.text);
    final at = heading ? shown + text.lead : text.toParagraph(shown);
    onTap(range.start + at.clamp(0, range.length));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapUp: (d) => _tap(context, d),
    child: VoiceMarked(
      range: range,
      marks: marks,
      builder: (context, local) => ChapterItemView(
        item: item,
        style: style,
        justify: justify,
        heading: heading,
        word: local?.word,
        sentence: local?.sentence,
        sentenceColor: sentenceColor,
      ),
    ),
  );
}

/// Абзац или картинка в списке главы: пока построены, отмечены в [built],
/// чтобы экран мог найти и восстановить место чтения.
class _ItemSlot extends StatefulWidget {
  const _ItemSlot({required this.index, required this.built, required this.child});

  final int index;
  final Map<int, BuildContext> built;
  final Widget child;

  @override
  State<_ItemSlot> createState() => _ItemSlotState();
}

class _ItemSlotState extends State<_ItemSlot> {
  @override
  void initState() {
    super.initState();
    widget.built[widget.index] = context;
  }

  @override
  void didUpdateWidget(_ItemSlot old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      if (identical(old.built[old.index], context)) old.built.remove(old.index);
      widget.built[widget.index] = context;
    }
  }

  @override
  void dispose() {
    if (identical(widget.built[widget.index], context)) widget.built.remove(widget.index);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Стеклянная плашка «подпись / значение» (Формат, Глав, Звука).
class FactTile extends StatelessWidget {
  const FactTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 14,
    shadow: false,
    fill: Graphite.glassFillStrong,
    padding: const EdgeInsets.all(10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11, color: Graphite.textMuted)),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}
