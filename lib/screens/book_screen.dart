import 'dart:async';

import 'package:flutter/rendering.dart' hide TextRange;
import 'package:flutter/services.dart' hide TextRange;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart' show SpeechBlock, SpeechPart, SpeechText;
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/book_cover.dart';
import '../library/book_transitions.dart';
import '../library/chapter_content.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/music.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/narration_sheets.dart';
import '../reader/full_player.dart';
import '../reader/narration_controls.dart';
import '../reader/player_sheet.dart';
import '../reader/vinyl_view.dart';
import '../reading/page_reader.dart';
import '../reading/book_text.dart';
import '../reading/reader_controls.dart' show PageLight, ReaderIcons;
import '../reading/reader_look.dart';
import '../shell/profile_button.dart';
import '../shell/tabs.dart';
import '../shell/app_shell.dart' show TabSwitcher;
import '../theme/fading_glass.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';

/// Верх экрана: кнопки стоят на одной высоте с кружком профиля
/// (на Mac под полосой с кнопками окна).
double _top(BuildContext context) =>
    MediaQuery.paddingOf(context).top + TabPage.windowBar + ProfileButton.top;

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

  /// Как книгу открывали в прошлый раз; впервые — слушать.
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
    final (book, progress) = await (store.book(widget.bookId), store.progress(widget.bookId)).wait;
    if (!mounted) return;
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
                          index: BookScreen.startChapter(
                            _progress,
                            book.chapters.length,
                            _switches == 0 ? widget.openChapter : _progress.current,
                          ),
                          progress: _progress,
                          onRead: () => _switch(BookMode.read),
                        ),
                ),
              ),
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
  final _marks = ValueNotifier<_Marks?>(null);

  /// Вид «Пластинка» вместо текста; у каждой книги свой.
  var _vinyl = false;

  /// Что показывает пластинка: звучащее предложение и следующее.
  final _line = ValueNotifier<VinylLine?>(null);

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
  double _bottomInset = 0;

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
      _vinyl = _narration.vinylView(widget.book.id);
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
    _progress.dispose();
    _marks.dispose();
    _line.dispose();
    _screenChanged.dispose();
    super.dispose();
  }

  /// Записать место текущей главы сразу.
  void _save({bool notify = true}) {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_restoring) return;
    final fraction = _progress.value;
    // При закрытии экрана абзацы уже убраны: тогда остаётся последнее известное место.
    final place = notify ? _placeNow() : _places.places[_index];
    _places = _places.withChapter(_index, fraction, place: place);
    // При закрытии экрана дерево виджетов уже нельзя перестраивать.
    if (notify) widget.onProgress?.call(_places);
    _store.saveProgress(widget.book.id, _index, fraction, place: place);
  }

  /// Абзац под линией чтения и сколько его уже ушло под шапку.
  ChapterPlace? _placeNow() {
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
  /// тогда прыгаем примерно к нему, точное место — в следующем кадре.
  bool _showPlace(ChapterPlace place) {
    if (!_scroll.hasClients) return false;
    final position = _scroll.position;
    final box = _built[place.item]?.findRenderObject();
    if (box is RenderBox && box.attached && box.hasSize) {
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
      final target = top + place.within * box.size.height - _topInset;
      final clamped = target.clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((clamped - position.pixels).abs() > 0.5) _scroll.jumpTo(clamped);
      return true;
    }
    final count = _itemsOf(_chapters[_index]).length;
    if (count > 0) _scroll.jumpTo(position.maxScrollExtent * place.item / count);
    return false;
  }

  /// Глава открывается там, где её оставили; дочитанная — с начала.
  /// Абзацы и картинки достраиваются после первого кадра (картинки ещё и
  /// грузятся), и высота текста выше места меняется. Поэтому место держим
  /// каждый кадр, пока всё не уляжется (~2 с после того, как абзац нашёлся),
  /// или пока читатель сам не начнёт листать.
  void _restore() {
    _restoring = true;
    final fraction = _places.of(_index);
    final finished = fraction >= 0.99;
    final place = finished ? null : _places.places[_index];
    // Старые записи без точного места — по доле главы.
    final estimate = finished || place != null ? 0.0 : fraction;
    if (place == null && estimate == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _endRestore());
      return;
    }
    // Время кадров, а не часов: в тестах и при паузах оно идёт вместе с кадрами.
    Duration? started;
    Duration? found;
    void frame(Duration now) {
      if (!mounted || !_restoring) return;
      started ??= now;
      bool ok;
      if (place != null) {
        ok = _showPlace(place);
      } else {
        ok = _scroll.hasClients;
        if (ok) _scroll.jumpTo(estimate * _scroll.position.maxScrollExtent);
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
    // Открытая глава сразу становится текущей.
    _save();
    _updateLine();
  }

  void _go(int index, {bool byVoice = false}) {
    if (index < 0 || index >= _chapters.length || index == _index) return;
    // Голос читает эту главу — он тоже переходит.
    if (!byVoice && _narrated) _narration.goToChapter(index);
    _save();
    setState(() => _index = index);
    _progress.value = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _restore();
    _screenChanged.value++;
  }

  /// Переключить «Текст» / «Пластинка» и запомнить для этой книги.
  void _setVinyl(bool on) {
    if (on == _vinyl) return;
    _narration.setVinylView(widget.book.id, on);
    setState(() => _vinyl = on);
    _updateLine();
    _screenChanged.value++;
  }

  /// Предложение для пластинки: то, что звучит, а без голоса — на месте чтения.
  void _updateLine() {
    if (!mounted) return;
    final chapter = _chapters[_index];
    final sentences = _sentencesOf(chapter);
    final marks = _marks.value;
    final text = chapter.text;
    String? nextAfter(int end) {
      final i = SpeechText.indexOf(end, sentences);
      if (i == null) return null;
      final next = sentences[i];
      return next.start >= end ? next.raw.trim() : null;
    }

    final sentence = marks?.sentence;
    if (sentence != null && sentence.end <= text.length) {
      final word = marks?.word;
      _line.value = VinylLine(
        sentence: sentence.of(text),
        word: word == null || word.start < sentence.start || word.end > sentence.end
            ? null
            : TextRange(word.start - sentence.start, word.length),
        next: nextAfter(sentence.end),
      );
      return;
    }
    final at = offsetOfPlace(chapter, _placeNow() ?? _places.places[_index]);
    final i = SpeechText.indexOf(at, sentences);
    if (i == null) {
      _line.value = null;
      return;
    }
    final part = sentences[i];
    _line.value = VinylLine(sentence: part.raw.trim(), next: nextAfter(part.end));
  }

  void _seek(double fraction) {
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
    // Глава дочитана, голос пошёл дальше — и экран за ним.
    if (sameBook && n.state.playing && n.chapterIndex != _index && _narratedChapter == _index) {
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
        ? _Marks(word: s.word, sentence: s.sentence)
        : null;
    if (marks != _marks.value) {
      _marks.value = marks;
      if (marks != null && s.playing) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _followVoice());
      }
      if (_vinyl) _updateLine();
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
      musicTrack: n.track.index,
      sleepTimer: n.sleep.remaining ?? (n.sleep.endOfChapter ? Duration.zero : null),
      notice: narrated ? _noticeOf(n) : null,
    );
  }

  static String? _noticeOf(NarrationController n) {
    final waiting = n.state.waiting;
    if (waiting != null) return '${waiting.title} · жду';
    final fallback = n.state.fallback;
    if (fallback != null) return '${fallback.title} · читает системный голос';
    return null;
  }

  /// «Слушать» / «Пауза».
  void _playPause() {
    final n = _narration;
    _userScrolledAt = DateTime(0);
    if (!_narrated) {
      // С места, где читатель сейчас, а не с начала главы.
      n.open(widget.book, _index, place: _placeNow() ?? _places.places[_index]);
      n.play();
      return;
    }
    if (n.state.playing) {
      n.pause();
      return;
    }
    // На паузе ушёл листать далеко от голоса — читать с места на экране.
    if (_wordTop() == null || !_isVisible(_wordTop()!)) {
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

  /// Текст едет за голосом: строка со словом держится в верхней трети видимого текста.
  void _followVoice() {
    if (!mounted || _restoring || !_scroll.hasClients || !_narrated) return;
    if (DateTime.now().difference(_userScrolledAt) < const Duration(seconds: 6)) return;
    final position = _scroll.position;
    final visible = position.viewportDimension - _topInset - _bottomInset;
    final y = _wordTop();
    if (y == null) {
      // Абзац далеко и ещё не построен: прыжок к нему, точнее — на следующем слове.
      final marks = _marks.value;
      final range = marks?.word ?? marks?.sentence;
      if (range == null) return;
      final chapter = _chapters[_index];
      final p = _paragraphOf(chapter, range.start);
      if (p == null) return;
      final item = _itemsOf(chapter).indexWhere((it) => it is ParagraphItem && it.index == p);
      if (item >= 0) {
        _autoScroll = true;
        _showPlace(ChapterPlace(item: item));
        _autoScroll = false;
      }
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
        .whenComplete(() => _autoScroll = false);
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
      musicTrack: (i) => n.setTrack(MusicTrack.values[i]),
    );
  }

  /// «Подключить сервер» из окна голоса: вкладка «Голоса» (книга в библиотеке остаётся).
  void _openServer() {
    Navigator.of(context, rootNavigator: true).popUntil((route) => route is! RawDialogRoute);
    TabSwitcher.of(context)(AppTab.voices);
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
      chapter: _index,
      progress: _progress.value,
      vinyl: _vinyl,
      onSeek: _seek,
      onChapter: _go,
      onVinyl: _setVinyl,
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
      SpeechText.estimatedSeconds(_sentencesOf(_chapters[_index]), rate: _view.speed);

  @override
  Widget build(BuildContext context) {
    final chapter = _chapters[_index];
    final theme = _look.theme;
    final style = _look.textStyle;
    _topInset = _ChapterHeader.heightOf(context) + _ChapterHeader._fade - 2 + _look.marginTop;
    // Абзацы и иллюстрации по порядку; считаем один раз на главу.
    final items = _itemsOf(chapter);
    // Плеер — панель у низа окна (остров в книге спрятан).
    final safeBottom = MediaQuery.paddingOf(context).bottom;
    final panelBottom = (safeBottom > 0 ? safeBottom : 0) + 10.0;
    // Последние строки встают целиком над панелью.
    final textBottom = panelBottom + TextPlayerPanel.height - 16 + _look.marginBottom;
    // Колонка текста — как у страницы в чтении.
    final screen = MediaQuery.sizeOf(context).width;
    final column = _look.columnFor(screen).floorToDouble();
    final side = ((screen - column) / 2).clamp(0.0, double.infinity);
    _bottomInset = textBottom;
    final list = NotificationListener<ScrollMetricsNotification>(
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
      },
      // Свой фокус, чтобы клавиши экрана работали; ⌘1…⌘4 окна выше по дереву.
      child: Focus(
        autofocus: true,
        // Уходя из книги, сразу запоминаем место.
        child: PopScope<Object?>(
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) _save();
          },
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              children: [
                // Текст строится и в виде «Пластинка» (невидимым): по нему считается
                // место, он едет за голосом и сразу на месте, когда вернёшься к тексту.
                Positioned.fill(
                  child: Offstage(
                    offstage: _vinyl,
                    // Цвет страницы и свет — из вида текста, как в чтении.
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      color: theme.page,
                      child: Stack(
                        children: [
                          Positioned.fill(child: list),
                          Positioned.fill(child: PageLight(light: _look.light)),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_vinyl)
                  Positioned.fill(
                    child: FullPlayer(
                      book: widget.book,
                      chapterTitle: chapter.title,
                      view: _view,
                      actions: _actions,
                      progress: _progress,
                      seconds: _chapterSeconds,
                      line: _line,
                      onSeek: _seek,
                      onVinyl: _setVinyl,
                      onTab: _openSheet,
                      top: _ChapterHeader.heightOf(context),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: _ChapterHeader(
                    book: widget.book,
                    chapterTitle: chapter.title,
                    // На широком «Назад» стоит по началу текста, в узком — на месте профиля.
                    column: side >= 60 ? column : screen - 40,
                    vinyl: _vinyl,
                    onVinyl: _setVinyl,
                    onMore: _openSheet,
                    onRead: widget.onRead == null
                        ? null
                        : () {
                            _save();
                            widget.onRead!();
                          },
                  ),
                ),
                // Текст, уходящий под панель плеера, размывается и тает.
                if (!_vinyl) ...[
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: panelBottom + TextPlayerPanel.height + _ChapterHeader._fade,
                    child: const FadingGlass(
                      fadeEdge: AxisDirection.up,
                      fade: _ChapterHeader._fade,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: panelBottom,
                    child: Center(
                      child: TextPlayerPanel(
                        view: _view,
                        actions: _actions,
                        progress: _progress,
                        seconds: _chapterSeconds,
                        onSeek: _seek,
                        onVinyl: _setVinyl,
                        onTab: _openSheet,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Слово и предложение под голосом, места в главе.
class _Marks {
  const _Marks({this.word, this.sentence});

  final TextRange? word;
  final TextRange? sentence;

  @override
  bool operator ==(Object other) =>
      other is _Marks && other.word == word && other.sentence == sentence;

  @override
  int get hashCode => Object.hash(word, sentence);
}

/// Абзац с подсветкой голоса. Перестраивается, только когда подсветка задевает именно его,
/// а не на каждое слово главы. Нажатие на слово — голос читает отсюда.
class _NarratedParagraph extends StatefulWidget {
  const _NarratedParagraph({
    required this.item,
    required this.range,
    required this.marks,
    required this.onTap,
    required this.style,
    required this.justify,
    this.heading = false,
  });

  final ParagraphItem item;
  final TextStyle style;
  final bool justify;
  final bool heading;

  /// Место абзаца в главе.
  final TextRange range;
  final ValueNotifier<_Marks?> marks;
  final ValueChanged<int> onTap;

  @override
  State<_NarratedParagraph> createState() => _NarratedParagraphState();
}

class _NarratedParagraphState extends State<_NarratedParagraph> {
  _Marks? _local;
  double _shade = 1;

  @override
  void initState() {
    super.initState();
    _local = _localOf(widget.marks.value);
    _shade = _shadeOf(widget.marks.value);
    widget.marks.addListener(_changed);
  }

  @override
  void didUpdateWidget(_NarratedParagraph old) {
    super.didUpdateWidget(old);
    if (old.marks != widget.marks) {
      old.marks.removeListener(_changed);
      widget.marks.addListener(_changed);
    }
    _local = _localOf(widget.marks.value);
    _shade = _shadeOf(widget.marks.value);
  }

  @override
  void dispose() {
    widget.marks.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final marks = widget.marks.value;
    final local = _localOf(marks);
    final shade = _shadeOf(marks);
    if (local != _local || shade != _shade) {
      setState(() {
        _local = local;
        _shade = shade;
      });
    }
  }

  /// Как слова песни в Apple Music: пока голос читает главу, звучащий абзац белый,
  /// прочитанные бледные, следующие чуть ярче. Без голоса весь текст белый.
  double _shadeOf(_Marks? marks) {
    final at = marks?.sentence ?? marks?.word;
    if (at == null) return 1;
    if (at.start >= widget.range.end) return .34;
    if (at.end <= widget.range.start) return .58;
    return 1;
  }

  /// Часть подсветки внутри этого абзаца, в его местах.
  _Marks? _localOf(_Marks? marks) {
    if (marks == null) return null;
    TextRange? cut(TextRange? r) {
      if (r == null) return null;
      final start = r.start > widget.range.start ? r.start : widget.range.start;
      final end = r.end < widget.range.end ? r.end : widget.range.end;
      if (end <= start) return null;
      return TextRange(start - widget.range.start, end - start);
    }

    final word = cut(marks.word);
    final sentence = cut(marks.sentence);
    return word == null && sentence == null ? null : _Marks(word: word, sentence: sentence);
  }

  void _tap(TapUpDetails details) {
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
    final text = ShownParagraph(widget.item.text);
    final at = widget.heading ? shown + text.lead : text.toParagraph(shown);
    widget.onTap(widget.range.start + at.clamp(0, widget.range.length));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTapUp: _tap,
    child: AnimatedOpacity(
      opacity: _shade,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOut,
      child: ChapterItemView(
        item: widget.item,
        style: widget.style,
        justify: widget.justify,
        heading: widget.heading,
        word: _local?.word,
        sentence: _local?.sentence,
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

/// Шапка главы, закреплённая сверху: «Назад» в тонком стеклянном кружке на месте
/// профиля, справа такой же кружок «⋯» — шторка плеера. В виде «Текст» между ними
/// обложка, глава и книга, как над словами песни в Apple Music (нажатие — плеер
/// с пластинкой), а под шапкой жидкое стекло: уходящий под неё текст размывается.
/// В плеере глава и книга написаны под пластинкой, поэтому шапка пустая.
class _ChapterHeader extends StatelessWidget {
  const _ChapterHeader({
    required this.book,
    required this.chapterTitle,
    required this.column,
    required this.vinyl,
    required this.onVinyl,
    required this.onMore,
    this.onRead,
  });

  final Book book;
  final String chapterTitle;

  /// «Читать страницами»: кружок с книгой рядом с «⋯».
  final VoidCallback? onRead;

  /// Ширина колонки текста: кнопки стоят по её краям, когда окно широкое.
  final double column;
  final bool vinyl;
  final ValueChanged<bool> onVinyl;
  final VoidCallback onMore;

  /// Высота строки кнопок вместе с отступом сверху (под ней начинается текст).
  static double heightOf(BuildContext context) => _top(context) + _bar + _gap;

  static const _bar = 44.0;
  static const _gap = 12.0;

  /// Полоса, где стекло сходит на нет.
  static const _fade = 30.0;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final height = heightOf(context);
    // «Назад» на месте кружка профиля (профиль в книге скрыт), а в широком
    // окне — по краю колонки текста; «⋯» — у правого края так же.
    // В плеере кнопки по краям окна: пластинка и кнопки занимают всю ширину.
    final edge = vinyl ? 20.0 : 20 + ((width - 40 - column).clamp(0, double.infinity) / 2);
    final side = edge + _bar + 12;
    final right = onRead == null ? side : side + _bar + 8;
    return SizedBox(
      height: height + _fade,
      child: Stack(
        children: [
          if (!vinyl)
            const Positioned.fill(
              child: FadingGlass(fadeEdge: AxisDirection.down, fade: _fade),
            ),
          Positioned(
            left: edge,
            top: _top(context),
            child: _CircleButton(
              label: 'Назад',
              icon: PlayerPaths.back,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
          if (!vinyl)
            Positioned(
              left: side,
              right: right,
              top: _top(context),
              height: _bar,
              child: _NowReading(book: book, chapter: chapterTitle, onTap: () => onVinyl(true)),
            ),
          if (onRead != null)
            Positioned(
              right: edge + _bar + 8,
              top: _top(context),
              child: _CircleButton(
                label: 'Читать страницами',
                icon: ReaderIcons.book,
                onPressed: onRead!,
              ),
            ),
          Positioned(
            right: edge,
            top: _top(context),
            child: _CircleButton(
              label: 'Плеер и настройки',
              icon: PlayerPaths.more,
              filled: true,
              onPressed: onMore,
            ),
          ),
        ],
      ),
    );
  }
}

/// Обложка, глава и книга в шапке текста; нажатие — плеер с пластинкой.
class _NowReading extends StatelessWidget {
  const _NowReading({required this.book, required this.chapter, required this.onTap});

  final Book book;
  final String chapter;
  final VoidCallback onTap;

  /// Две строки по 15 и 13 pt с высотой строки 1,2 — 34 pt в полосе 44 pt.
  /// Высота задана явно: без неё строку меряют по шрифту системы, и на Windows
  /// (Segoe UI, кириллица) она выше, чем на Mac, — подпись вылезала за полосу.
  /// Крупный системный шрифт растит строки не больше чем в 1,25 раза: 42 pt.
  static const _line = 1.2;
  static const _maxScale = 1.25;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Плеер: $chapter',
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Row(
        spacing: 10,
        children: [
          SizedBox(width: 30, height: 42, child: BookCover(book: book, radius: 5, titleSize: 5)),
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: _maxScale,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chapter,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      height: _line,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, height: _line, color: Graphite.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Кнопка шапки: иконка в тонком стеклянном кружке 44 pt.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final String icon;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: HairlineGlass(
        radius: 22,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 44,
            child: Center(
              child: PlayerIcon(icon, size: 20, filled: filled, color: Graphite.textMuted),
            ),
          ),
        ),
      ),
    ),
  );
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
        Text(label, style: const TextStyle(fontSize: 11, color: Graphite.textMuted)),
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
