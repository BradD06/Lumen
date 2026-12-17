import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart' hide TextRange;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:lumen_voice/lumen_voice.dart' show sentenceSpans;
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/chapter_content.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart' show showNotice;
import '../narration/narration_scope.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'pages.dart';
import 'reader_controls.dart';
import 'reader_look.dart';

/// Просто читать (Брэд, 14.12.2026, как в Berry): на экране только текст страницами,
/// внизу едва заметно глава и номер страницы. Края экрана листают, касание посередине
/// показывает одну стеклянную строку внизу; настройка открывается карточкой над ней.
/// На широком окне — разворот из двух страниц.
class PageReader extends StatefulWidget {
  const PageReader({
    super.key,
    required this.book,
    required this.index,
    this.progress = ReadingProgress.empty,
    this.onListen,
  });

  /// Книга целиком, с главами.
  final Book book;
  final int index;
  final ReadingProgress progress;

  /// «Слушать отсюда»: глава и буква, с которой начинается страница.
  final void Function(int chapter, int offset)? onListen;

  @override
  State<PageReader> createState() => _PageReaderState();
}

class _PageReaderState extends State<PageReader> {
  late int _chapter = widget.index;
  late var _places = widget.progress;
  late ReaderLook _look;
  late BookStore _store;
  var _started = false;

  /// Страница в главе (на развороте — левая).
  var _page = 0;
  List<ReaderPage> _pages = const [];
  Object? _pagesKey;

  /// Место, на которое надо встать после новой раскладки (сменили размер или шрифт).
  ChapterPlace? _keep;
  bool _toLastPage = false;

  PageController? _controller;
  var _bar = false;
  ReaderCard? _card;

  /// Чтение идёт, пока листают страницы (как в Berry): с прошлого листания, не больше 2 мин.
  var _lastTurn = DateTime.now();
  var _todaySeconds = 0;
  Timer? _saveTimer;

  final _search = TextEditingController();
  final _focus = FocusNode();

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
    if (_started) return;
    _started = true;
    _store = LibraryScope.of(context).store;
    _look = ReaderLook.of(NarrationScope.read(context).prefs)..addListener(_onLook);
    _keep = _places.places[_chapter];
    if (_keep == null) {
      final f = _places.of(_chapter);
      if (f > 0 && f < .99) _keepFraction = f;
    }
    unawaited(
      _store.readingDays().then((d) {
        if (mounted) setState(() => _todaySeconds = d.secondsOn(DateTime.now()));
      }),
    );
  }

  /// Старое место без точной позиции: доля главы.
  double? _keepFraction;

  @override
  void dispose() {
    _countTime();
    _save();
    _look.removeListener(_onLook);
    _controller?.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onLook() {
    if (!mounted) return;
    // Шрифт или ширина поменялись: страница та же по смыслу, номер — новый.
    _keep = _pages.elementAtOrNull(_page)?.place;
    setState(() {});
  }

  void _countTime() {
    final now = DateTime.now();
    final seconds = math.min(now.difference(_lastTurn).inSeconds, 120);
    _lastTurn = now;
    if (seconds <= 0) return;
    _todaySeconds += seconds;
    unawaited(_store.addReadingTime(now, seconds));
  }

  void _save() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_pages.isEmpty) return;
    final page = _pages[_page.clamp(0, _pages.length - 1)];
    final last = _page + _perView >= _pages.length;
    final fraction = last ? 1.0 : _page / math.max(1, _pages.length - 1);
    final place = last && _pages.length > 1 ? null : page.place;
    _places = _places.withChapter(_chapter, fraction, place: place);
    unawaited(_store.saveProgress(widget.book.id, _chapter, fraction, place: place));
  }

  var _perView = 1;

  // ——— Листание ———

  int get _lead => _chapter > 0 ? 1 : 0;
  bool get _hasNext => _chapter < _chapters.length - 1;
  int get _spreads => (_pages.length / _perView).ceil();

  void _turn(int by) {
    final c = _controller;
    if (c == null || !c.hasClients) return;
    final target = (c.page ?? c.initialPage.toDouble()).round() + by;
    final last = _lead + _spreads + (_hasNext ? 1 : 0) - 1;
    if (target < 0 || target > last) return;
    c.animateToPage(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPageChanged(int view) {
    if (view < _lead) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goChapter(_chapter - 1, end: true));
      return;
    }
    final spread = view - _lead;
    if (spread >= _spreads) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goChapter(_chapter + 1));
      return;
    }
    _countTime();
    setState(() => _page = spread * _perView);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  void _goChapter(int index, {bool end = false, ChapterPlace? place, int? offset}) {
    if (!mounted || index < 0 || index >= _chapters.length) return;
    _save();
    _countTime();
    setState(() {
      _chapter = index;
      _pagesKey = null;
      _keep = place;
      _keepFraction = null;
      _toLastPage = end;
      _keepOffset = offset;
    });
  }

  int? _keepOffset;

  void _toggleBar() => setState(() {
    if (_card != null) {
      _card = null;
    } else {
      _bar = !_bar;
    }
  });

  void _tap(TapUpDetails d, double width) {
    final x = d.localPosition.dx;
    // Поля по краям одинаковые (как в Berry): назад и вперёд.
    if (x < width * .28) {
      if (_card != null || _bar) return _toggleBar();
      _turn(-1);
    } else if (x > width * .72) {
      if (_card != null || _bar) return _toggleBar();
      _turn(1);
    } else {
      _toggleBar();
    }
  }

  void _listen() {
    final chapter = _chapters[_chapter];
    final page = _pages.elementAtOrNull(_page);
    final offset = page == null ? 0 : offsetOfPage(chapter, page);
    _save();
    widget.onListen?.call(_chapter, offset);
  }

  // ——— Раскладка ———

  /// Раскладка страниц под размер и вид; считается заново, только когда они меняются.
  void _layout(Size area, int perView, TextScaler scaler) {
    final key = (_chapter, area, perView, _look.textStyle, _look.justify, scaler);
    if (key == _pagesKey) return;
    final keep = _keep ?? _pages.elementAtOrNull(_page)?.place;
    final first = _pagesKey == null;
    _pagesKey = key;
    _perView = perView;
    final chapter = _chapters[_chapter];
    _pages = paginate(
      chapter: chapter,
      items: _itemsOf(chapter),
      style: _look.textStyle,
      size: area,
      justify: _look.justify,
      scaler: scaler,
    );
    var page = 0;
    if (_toLastPage) {
      page = _pages.length - 1;
    } else if (_keepOffset != null) {
      page = pageOfOffset(chapter, _pages, _keepOffset!);
    } else if (keep != null && (!first || _keep != null)) {
      page = pageOfPlace(_pages, keep) ?? 0;
    } else if (_keepFraction != null) {
      page = (_keepFraction! * (_pages.length - 1)).round();
    }
    _toLastPage = false;
    _keep = null;
    _keepFraction = null;
    _keepOffset = null;
    _page = (page ~/ perView) * perView;
    _controller?.dispose();
    _controller = PageController(initialPage: _lead + _page ~/ perView);
    if (!first) WidgetsBinding.instance.addPostFrameCallback((_) => _save());
  }

  // ——— Поиск ———

  List<(int, int, String)> _found = const [];
  String _foundFor = '';

  List<(int, int, String)> _searchBook(String query) {
    final q = query.trim().toLowerCase().replaceAll('ё', 'е');
    if (q.length < 2) return const [];
    final out = <(int, int, String)>[];
    for (final (i, c) in _chapters.indexed) {
      final text = c.text.toLowerCase().replaceAll('ё', 'е');
      var at = text.indexOf(q);
      while (at >= 0 && out.length < 60) {
        final from = math.max(0, at - 40);
        final to = math.min(c.text.length, at + q.length + 60);
        out.add((
          i,
          at,
          '${from > 0 ? '…' : ''}${c.text.substring(from, to).replaceAll('\n', ' ')}…',
        ));
        at = text.indexOf(q, at + q.length);
      }
      if (out.length >= 60) break;
    }
    return out;
  }

  /// Предложение под пальцем — в цитаты книги (Брэд, 16.12.2026); можно взять весь абзац.
  Future<void> _quote(LinesBlock block, Offset local) async {
    HapticFeedback.mediumImpact();
    final (:text, :at) = letterAt(block, local);
    final spans = sentenceSpans(text);
    final span = spans.firstWhere(
      (s) => at >= s.start && at < s.end,
      orElse: () => (start: 0, end: text.length),
    );
    final sentence = text.substring(span.start, span.end).trim();
    if (sentence.isEmpty) return;
    final picked = await showGlassDialog<String>(
      context,
      maxWidth: 480,
      maxHeight: 520,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            const Text('В цитаты', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  '«$sentence»',
                  style: const TextStyle(fontFamily: 'Literata', fontSize: 17, height: 1.45),
                ),
              ),
            ),
            Row(
              spacing: 10,
              children: [
                if (spans.length > 1)
                  Expanded(
                    child: QuietButton(
                      label: 'Весь абзац',
                      onPressed: () => Navigator.of(context).pop(text.trim()),
                    ),
                  ),
                Expanded(
                  child: AccentButton(
                    label: 'Сохранить',
                    onPressed: () => Navigator.of(context).pop(sentence),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    final info = (await _store.watchInfos().first)[widget.book.id] ?? BookInfo.none;
    await _store.saveInfo(
      widget.book.id,
      info.copyWith(
        quotes: [
          Quote(
            id: 'q${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
            text: picked,
            chapter: _chapter,
            item: block.item,
          ),
          ...info.quotes,
        ],
      ),
    );
    if (mounted) showNotice(context, 'Цитата сохранена — она в «Изменить книгу» → «Цитаты»');
  }

  @override
  Widget build(BuildContext context) {
    final theme = _look.theme;
    final media = MediaQuery.of(context);
    final size = media.size;
    final top = media.padding.top + TabPage.windowBar + 34;
    final bottom = math.max(media.padding.bottom, 8.0) + 40;
    final spread = size.width >= 1000 && size.width > size.height * 1.15;
    final perView = spread ? 2 : 1;
    // Ширина: на телефоне поля от 40 до 14 pt, на широком — колонка от 520 до 820.
    final double column;
    if (spread) {
      column = math.min((size.width - 160) / 2, 480 + 160 * _look.width);
    } else if (size.width >= 700) {
      column = math.min(size.width - 80, 520 + 300 * _look.width);
    } else {
      column = size.width - 2 * (40 - 26 * _look.width);
    }
    final gap = spread ? math.min(120.0, size.width - 2 * column - 80) : 0.0;
    final area = Size(column.floorToDouble(), (size.height - top - bottom).floorToDouble());
    const scaler = TextScaler.noScaling;
    _layout(area, perView, scaler);
    final chapter = _chapters[_chapter];
    final pageNo = _page + 1;
    final views = _lead + _spreads + (_hasNext ? 1 : 0);

    Widget pageView(int i) {
      final page = _pages.elementAtOrNull(i);
      if (page == null) return SizedBox(width: area.width, height: area.height);
      return SizedBox(
        width: area.width,
        height: area.height,
        child: _PageBody(page: page, onQuote: _quote),
      );
    }

    Widget spreadOf(int view) {
      if (view < _lead || view - _lead >= _spreads) {
        final other = view < _lead ? _chapter - 1 : _chapter + 1;
        return Center(
          child: Text(
            _chapters[other].title,
            textAlign: TextAlign.center,
            style: _look.textStyle.copyWith(color: theme.muted, fontSize: _look.size * 1.2),
          ),
        );
      }
      final first = (view - _lead) * perView;
      return Padding(
        padding: EdgeInsets.only(top: top),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            pageView(first),
            if (spread) ...[SizedBox(width: gap), pageView(first + 1)],
          ],
        ),
      );
    }

    final footerStyle = TextStyle(fontSize: 11, letterSpacing: .3, color: theme.muted);
    final footerWidth = spread ? 2 * area.width + gap : area.width;
    final overlay = theme.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _turn(-1),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _turn(-1),
          const SingleActivator(LogicalKeyboardKey.space): () => _turn(1),
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_card != null || _bar) {
              setState(() {
                _card = null;
                _bar = false;
              });
            } else {
              Navigator.of(context).maybePop();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: PopScope<Object?>(
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) _save();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              color: theme.page,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, c) => GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _tap(d, c.maxWidth),
                        child: PageView.builder(
                          key: ValueKey(_pagesKey),
                          controller: _controller,
                          itemCount: views,
                          onPageChanged: _onPageChanged,
                          itemBuilder: (context, view) => spreadOf(view),
                        ),
                      ),
                    ),
                  ),
                  // Внизу едва заметно: глава и страница.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: math.max(media.padding.bottom, 8.0) + 12,
                    child: IgnorePointer(
                      child: Center(
                        child: SizedBox(
                          width: footerWidth,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  chapter.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: footerStyle,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Text(
                                spread && pageNo + 1 <= _pages.length
                                    ? '$pageNo–${pageNo + 1} из ${_pages.length}'
                                    : '$pageNo из ${_pages.length}',
                                style: footerStyle,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(child: PageLight(light: _look.light)),
                  _controls(context, media),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context, MediaQueryData media) {
    final bottom = math.max(media.padding.bottom, 8.0) + 12;
    final book = ReadingProgress(
      chapters: _places.chapters,
      current: _chapter,
    ).ofBook([for (final c in _chapters) math.max(1, c.text.length)]);
    final minutes = _todaySeconds ~/ 60;
    return Positioned(
      left: 12,
      right: 12,
      bottom: bottom,
      child: IgnorePointer(
        ignoring: !_bar,
        child: AnimatedOpacity(
          opacity: _bar ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: AnimatedSlide(
            offset: _bar ? Offset.zero : const Offset(0, .1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (_card != null) _cardOf(_card!, media),
                if (_card == null)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: _Status(
                      left: '${_chapters[_chapter].title} · стр. ${_page + 1} из ${_pages.length}',
                      right: minutes > 0 ? '$minutes мин сегодня' : 'сегодня ещё не читали',
                      progress: book,
                      color: Graphite.textMuted,
                    ),
                  ),
                ReaderBar(
                  open: _card,
                  onCard: (c) => setState(() {
                    _card = _card == c ? null : c;
                    if (_card == ReaderCard.search) _focus.requestFocus();
                  }),
                  onClose: () => Navigator.of(context).maybePop(),
                  onListen: widget.onListen == null ? null : _listen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardOf(ReaderCard card, MediaQueryData media) => ReaderCardPanel(
    child: switch (card) {
      ReaderCard.type => TypeCard(look: _look),
      ReaderCard.theme => ThemeCard(look: _look),
      ReaderCard.width => WidthCard(look: _look),
      ReaderCard.chapters => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * .5),
        child: ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: _chapters.length,
          // Открытая глава сразу видна.
          controller: ScrollController(initialScrollOffset: math.max(0.0, (_chapter - 3) * 44.0)),
          itemExtent: 44,
          itemBuilder: (context, i) => InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              setState(() => _card = null);
              _goChapter(i);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Text(
                      _chapters[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: i == _chapter ? FontWeight.w700 : FontWeight.w400,
                        color: i == _chapter ? Graphite.text : Graphite.textMuted,
                      ),
                    ),
                  ),
                  if (_places.finished(i))
                    const Text('✓', style: TextStyle(color: Graphite.textMuted)),
                ],
              ),
            ),
          ),
        ),
      ),
      ReaderCard.search => ListenableBuilder(
        listenable: _search,
        builder: (context, _) {
          if (_search.text != _foundFor) {
            _foundFor = _search.text;
            _found = _searchBook(_foundFor);
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              TextField(
                controller: _search,
                focusNode: _focus,
                style: const TextStyle(fontSize: 15),
                cursorColor: Graphite.text,
                decoration: InputDecoration(
                  hintText: 'Слово или фраза в книге',
                  hintStyle: const TextStyle(color: Graphite.textMuted),
                  filled: true,
                  fillColor: Graphite.glassFillStrong,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (_found.isEmpty && _foundFor.trim().length >= 2)
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Ничего не нашлось', style: TextStyle(color: Graphite.textMuted)),
                ),
              if (_found.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: media.size.height * .38),
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: _found.length,
                    itemBuilder: (context, i) {
                      final (chapter, offset, snippet) = _found[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () {
                          setState(() {
                            _card = null;
                            _bar = false;
                          });
                          if (chapter == _chapter) {
                            final page = pageOfOffset(_chapters[chapter], _pages, offset);
                            _controller?.jumpToPage(_lead + page ~/ _perView);
                          } else {
                            _goChapter(chapter, offset: offset);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                _chapters[chapter].title,
                                style: const TextStyle(fontSize: 12, color: Graphite.textMuted),
                              ),
                              Text(
                                snippet,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    },
  );
}

/// Страница, прогресс книги и минуты чтения сегодня — над строкой.
class _Status extends StatelessWidget {
  const _Status({
    required this.left,
    required this.right,
    required this.progress,
    required this.color,
  });

  final String left;
  final String right;
  final double progress;
  final Color color;

  @override
  // На стекле, как строка под ним: иначе подпись ложится прямо на текст страницы.
  Widget build(BuildContext context) => GlassPanel(
    radius: 16,
    padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
    child: Column(
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ),
            const SizedBox(width: 10),
            Text(right, style: TextStyle(fontSize: 12, color: color)),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 2,
            color: Graphite.amber,
            backgroundColor: color.withValues(alpha: .25),
          ),
        ),
      ],
    ),
  );
}

/// Страница: заголовок главы, куски абзацев и иллюстрации.
class _PageBody extends StatelessWidget {
  const _PageBody({required this.page, this.onQuote});

  final ReaderPage page;

  /// Долгое нажатие на текст — предложение в цитаты.
  final void Function(LinesBlock block, Offset local)? onQuote;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final b in page.blocks)
        switch (b) {
          TitleBlock(:final painter, :final height) => SizedBox(
            height: height,
            child: CustomPaint(painter: TitlePainter(painter)),
          ),
          LinesBlock() => GestureDetector(
            onLongPressStart: onQuote == null ? null : (d) => onQuote!(b, d.localPosition),
            child: SizedBox(
              height: b.height,
              child: CustomPaint(painter: LinesPainter(b)),
            ),
          ),
          PictureBlock(:final image, :final height) => SizedBox(
            height: height,
            child: Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(image.path!),
                  fit: BoxFit.contain,
                  cacheWidth: 1600,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        },
    ],
  );
}
