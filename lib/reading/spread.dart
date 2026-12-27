import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/chapter_content.dart';
import '../theme/graphite.dart';
import 'pages.dart';
import 'reader_look.dart';

/// Слово и предложение под голосом, места в главе.
class VoiceMarks {
  const VoiceMarks({this.word, this.sentence});

  final TextRange? word;
  final TextRange? sentence;

  /// Где сейчас голос: слово, а пока его нет — начало предложения.
  int? get at => (word ?? sentence)?.start;

  /// Часть подсветки внутри абзаца [range], в его местах; `null` — абзац не задет.
  VoiceMarks? within(TextRange range) {
    TextRange? cut(TextRange? r) {
      if (r == null) return null;
      final start = math.max(r.start, range.start);
      final end = math.min(r.end, range.end);
      return end <= start ? null : TextRange(start - range.start, end - start);
    }

    final word = cut(this.word);
    final sentence = cut(this.sentence);
    return word == null && sentence == null ? null : VoiceMarks(word: word, sentence: sentence);
  }

  /// Как слова песни в Apple Music: пока голос читает главу, звучащий абзац яркий,
  /// прочитанные бледные, следующие чуть ярче. Без голоса весь текст яркий.
  static double shadeOf(VoiceMarks? marks, TextRange range) {
    final at = marks?.sentence ?? marks?.word;
    if (at == null) return 1;
    if (at.start >= range.end) return .34;
    if (at.end <= range.start) return .58;
    return 1;
  }

  @override
  bool operator ==(Object other) =>
      other is VoiceMarks && other.word == word && other.sentence == sentence;

  @override
  int get hashCode => Object.hash(word, sentence);
}

/// Абзац под голосом: перестраивается, только когда подсветка задевает именно его,
/// а не на каждое слово главы.
class VoiceMarked extends StatefulWidget {
  const VoiceMarked({super.key, required this.range, required this.marks, required this.builder});

  /// Место абзаца в главе.
  final TextRange range;
  final ValueNotifier<VoiceMarks?> marks;

  /// Получает подсветку в местах абзаца.
  final Widget Function(BuildContext context, VoiceMarks? local) builder;

  @override
  State<VoiceMarked> createState() => _VoiceMarkedState();
}

class _VoiceMarkedState extends State<VoiceMarked> {
  VoiceMarks? _local;
  double _shade = 1;

  void _read() {
    _local = widget.marks.value?.within(widget.range);
    _shade = VoiceMarks.shadeOf(widget.marks.value, widget.range);
  }

  @override
  void initState() {
    super.initState();
    _read();
    widget.marks.addListener(_changed);
  }

  @override
  void didUpdateWidget(VoiceMarked old) {
    super.didUpdateWidget(old);
    if (old.marks != widget.marks) {
      old.marks.removeListener(_changed);
      widget.marks.addListener(_changed);
    }
    _read();
  }

  @override
  void dispose() {
    widget.marks.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final (local, shade) = (_local, _shade);
    _read();
    if (local != _local || shade != _shade) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: _shade,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOut,
    child: widget.builder(context, _local),
  );
}

/// Глава, разложенная разворотами по две страницы: какие страницы есть и какой разворот открыт.
class SpreadPages {
  List<ReaderPage> pages = const [];

  /// Левая страница открытого разворота.
  int page = 0;

  PageController? controller;
  Chapter? _chapter;
  Object? _key;

  /// Меняется с каждой новой раскладкой.
  Object? get layoutKey => _key;

  int get spreads => math.max(1, (pages.length / 2).ceil());
  int get spread => page ~/ 2;
  bool get isLast => page + 2 >= pages.length;

  /// Сколько главы пролистано, 0…1. Конец главы на экране — прочитана.
  double get fraction => isLast ? 1 : page / math.max(1, pages.length - 1);

  /// «3–4 из 12».
  String get pagesText {
    final last = math.min(page + 2, pages.length);
    return last > page + 1 ? '${page + 1}–$last из ${pages.length}' : '$last из ${pages.length}';
  }

  ChapterPlace? get place => pages.elementAtOrNull(page)?.place;

  /// Буква главы, с которой начинается разворот; с первого — глава целиком, с названием.
  int get offset {
    final chapter = _chapter;
    if (page == 0 || chapter == null) return 0;
    for (final p in pages.skip(page)) {
      if (p.blocks.any((b) => b is LinesBlock)) return offsetOfPage(chapter, p);
    }
    return chapter.text.length;
  }

  int spreadOfOffset(int offset) {
    final chapter = _chapter;
    return chapter == null ? 0 : pageOfOffset(chapter, pages, offset) ~/ 2;
  }

  int spreadOfPlace(ChapterPlace place) => (pageOfPlace(pages, place) ?? 0) ~/ 2;

  int spreadOfFraction(double fraction) =>
      (fraction.clamp(0.0, 1.0) * (pages.length - 1)).round() ~/ 2;

  bool shows(int offset) => spreadOfOffset(offset) == spread;

  /// Разложить главу; считается заново, только когда меняются глава, размер или вид текста.
  /// После смены размера открыт разворот с буквой [keep], новая глава — с начала
  /// или, если [toEnd], с последнего разворота. `true` — раскладка новая.
  bool layout({
    required Chapter chapter,
    required List<ChapterItem> items,
    required ReaderLook look,
    required Size area,
    int? keep,
    bool toEnd = false,
  }) {
    final key = (chapter, area, look.textStyle, look.justify);
    if (key == _key) return false;
    final same = identical(chapter, _chapter);
    final at = same ? keep ?? offset : 0;
    _key = key;
    _chapter = chapter;
    pages = paginate(
      chapter: chapter,
      items: items,
      style: look.textStyle,
      size: area,
      justify: look.justify,
      scaler: TextScaler.noScaling,
    );
    page = (toEnd ? spreads - 1 : spreadOfOffset(at)) * 2;
    controller?.dispose();
    controller = PageController(initialPage: spread);
    return true;
  }

  /// Открыть разворот: соседний — листанием, далёкий — сразу.
  Future<void> show(int spread, {bool animate = true}) async {
    final c = controller;
    if (c == null || !c.hasClients) return;
    final target = spread.clamp(0, spreads - 1);
    if (target == this.spread) return;
    if (!animate || (target - this.spread).abs() > 1) {
      c.jumpToPage(target);
      return;
    }
    await c.animateToPage(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// Экран снова показывает главу лентой: раскладка больше не нужна.
  void clear() {
    controller?.dispose();
    controller = null;
    pages = const [];
    page = 0;
    _key = null;
    _chapter = null;
  }
}

/// Текст главы под голосом в две колонки (Брэд, 27.12.2026): разворот на широком окне.
/// Листают стрелки по краям, колесо и тачпад; нажатие на слово — голос читает отсюда.
class SpreadView extends StatefulWidget {
  const SpreadView({
    super.key,
    required this.spread,
    required this.chapter,
    required this.look,
    required this.geometry,
    required this.top,
    required this.marks,
    required this.onSpread,
    required this.onTurn,
    required this.onTap,
  });

  final SpreadPages spread;
  final Chapter chapter;
  final ReaderLook look;
  final SpreadGeometry geometry;

  /// Место под шапку.
  final double top;
  final ValueNotifier<VoiceMarks?> marks;

  /// Открыт разворот с этим номером.
  final ValueChanged<int> onSpread;

  /// Листать: −1 — назад, 1 — вперёд.
  final ValueChanged<int> onTurn;

  /// Нажали на букву главы.
  final ValueChanged<int> onTap;

  @override
  State<SpreadView> createState() => _SpreadViewState();
}

class _SpreadViewState extends State<SpreadView> {
  /// Одно движение колеса или тачпада — одно листание, сколько бы событий в нём ни было.
  var _wheelAt = Duration.zero;
  var _dragged = 0.0;

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final d = event.scrollDelta;
    if (d.dy == 0 || d.dy.abs() < d.dx.abs()) return;
    final quiet = event.timeStamp - _wheelAt > const Duration(milliseconds: 120);
    _wheelAt = event.timeStamp;
    if (quiet) widget.onTurn(d.dy > 0 ? 1 : -1);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.geometry;
    final s = widget.spread;
    return Listener(
      onPointerSignal: _onSignal,
      child: GestureDetector(
        // Тачпад на Mac: два пальца вверх или вниз, как при прокрутке.
        supportedDevices: const {PointerDeviceKind.trackpad},
        onVerticalDragStart: (_) => _dragged = 0,
        onVerticalDragUpdate: (d) => _dragged += d.delta.dy,
        onVerticalDragEnd: (_) {
          if (_dragged.abs() > 24) widget.onTurn(_dragged < 0 ? 1 : -1);
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: PageView.builder(
                key: ValueKey(s.layoutKey),
                controller: s.controller,
                itemCount: s.spreads,
                onPageChanged: widget.onSpread,
                itemBuilder: (context, i) => Padding(
                  padding: EdgeInsets.only(top: widget.top),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _page(i * 2),
                      const SizedBox(width: SpreadGeometry.gap),
                      _page(i * 2 + 1),
                    ],
                  ),
                ),
              ),
            ),
            for (final by in const [-1, 1])
              Positioned(
                left: by < 0 ? 0 : null,
                right: by > 0 ? 0 : null,
                top: widget.top,
                width: g.side,
                height: g.page.height,
                child: _Edge(
                  by: by,
                  color: widget.look.theme.muted,
                  onPressed: () => widget.onTurn(by),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _page(int i) {
    final page = widget.spread.pages.elementAtOrNull(i);
    return SizedBox.fromSize(
      size: widget.geometry.page,
      child: page == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final b in page.blocks) _block(b)],
            ),
    );
  }

  Widget _block(PageBlock block) => switch (block) {
    TitleBlock(:final painter, :final height) => Semantics(
      header: true,
      label: widget.chapter.title,
      child: SizedBox(
        height: height,
        child: CustomPaint(painter: TitlePainter(painter)),
      ),
    ),
    PictureBlock(:final image, :final height) => SizedBox(
      height: height,
      child: ChapterImageView(image: image),
    ),
    LinesBlock() => _lines(block),
  };

  Widget _lines(LinesBlock block) {
    final range = widget.chapter.paragraphs[block.paragraph];
    return VoiceMarked(
      range: range,
      marks: widget.marks,
      builder: (context, local) => Semantics(
        label: range.of(widget.chapter.text).substring(block.start, block.end).trim(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            final at = block.shown.lead + letterAt(block, d.localPosition).at;
            widget.onTap(range.start + at.clamp(0, range.length));
          },
          child: SizedBox(
            height: block.height,
            child: CustomPaint(
              painter: VoiceLinesPainter(
                block,
                marks: local,
                sentenceColor: widget.look.theme.sentenceMark,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Поле у края окна: нажатие листает, едва заметная стрелка посередине.
class _Edge extends StatelessWidget {
  const _Edge({required this.by, required this.color, required this.onPressed});

  final int by;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: by < 0 ? 'Предыдущий разворот  ←' : 'Следующий разворот  →',
    child: Semantics(
      button: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Center(
            child: Icon(
              by < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              size: 26,
              color: color.withValues(alpha: .7),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Строки абзаца на странице с подсветкой голоса — такой же, как в ленте ([NarrationMarks]).
class VoiceLinesPainter extends CustomPainter {
  const VoiceLinesPainter(this.block, {required this.sentenceColor, this.marks});

  final LinesBlock block;
  final Color sentenceColor;

  /// Подсветка в местах абзаца.
  final VoiceMarks? marks;

  List<RRect> _plates(TextRange? range) {
    if (range == null) return const [];
    final start = block.shown.toShown(range.start);
    final end = block.shown.toShown(range.end);
    if (end <= start) return const [];
    final boxes = block.painter.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: end),
    );
    return [
      for (final r in RenderNarrationMarks.merge(boxes))
        RRect.fromRectAndRadius(r, RenderNarrationMarks.radius),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      // Плашки чуть шире строк.
      ..clipRect(Rect.fromLTRB(-6, 0, size.width + 6, block.height))
      ..translate(0, -block.top);
    for (final plate in _plates(marks?.sentence)) {
      canvas.drawRRect(plate, Paint()..color = sentenceColor);
    }
    block.painter.paint(canvas, Offset.zero);
    for (final plate in _plates(marks?.word)) {
      canvas
        ..drawRRect(plate, Paint()..color = Graphite.accent)
        ..save()
        ..clipRRect(plate)
        ..saveLayer(
          plate.outerRect,
          Paint()..colorFilter = ColorFilter.mode(Graphite.onAccent, BlendMode.srcIn),
        );
      block.painter.paint(canvas, Offset.zero);
      canvas
        ..restore()
        ..restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(VoiceLinesPainter old) =>
      !identical(old.block, block) || old.marks != marks || old.sentenceColor != sentenceColor;
}
