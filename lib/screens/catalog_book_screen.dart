import 'dart:async';

import 'package:lumen_voice/lumen_voice.dart' show CatalogBook, CatalogEntry, VoiceError;
import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../catalog/catalog_shelf.dart';
import '../catalog/catalog_widgets.dart';
import '../catalog/plans_sheet.dart';
import '../library/book_transitions.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../reader/narration_controls.dart' show PlayerPaths;
import '../theme/fading_glass.dart';
import '../theme/graphite.dart';
import 'book_screen.dart';
import 'tab_page.dart';

Route<void> catalogBookRoute(String id) => BlurPageRoute<void>(
  duration: const Duration(milliseconds: 420),
  pageFrom: .3,
  builder: (_) => CatalogBookScreen(id: id),
);

/// Книга каталога (Брэд, 23.12.2026): обложка, автор, год, о чём книга, отрывок. Всё это
/// владелец пишет в админ-панели сервера; чего он не написал, того на странице нет.
class CatalogBookScreen extends StatefulWidget {
  const CatalogBookScreen({super.key, required this.id});

  final String id;

  @override
  State<CatalogBookScreen> createState() => _CatalogBookScreenState();
}

class _CatalogBookScreenState extends State<CatalogBookScreen> {
  late final NarrationController _narration = NarrationScope.read(context);
  CatalogShelf get _catalog => _narration.catalog;

  CatalogBook? _book;
  VoiceError? _error;
  var _loading = true;

  /// Книга добавляется в библиотеку.
  var _adding = false;

  /// Страницу прокрутили: под кружком «Назад» нужно стекло.
  var _scrolled = false;
  bool? _owned;

  @override
  void initState() {
    super.initState();
    _catalog.addListener(_changed);
    _catalog.sampleEnded.addListener(_sampleEnded);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final account = AccountScope.of(context);
    if (account != null) {
      // После кадра: цена меняет аккаунт, а экран ещё строится.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(account.findBookPrice(widget.id)),
      );
    }
    if (_owned == null) unawaited(_findOwned());
  }

  @override
  void dispose() {
    _catalog.removeListener(_changed);
    _catalog.sampleEnded.removeListener(_sampleEnded);
    super.dispose();
  }

  var _wasOpen = false;

  void _changed() {
    if (!mounted) return;
    // Купили книгу или подписку: на сервере открылся её текст.
    if (!_wasOpen && !_loading && _catalog.list.open(widget.id)) _load();
    setState(() {});
  }

  Future<void> _load() async {
    _wasOpen = _catalog.list.open(widget.id);
    _loading = true;
    _error = null;
    try {
      final book = await _catalog.book(widget.id);
      if (mounted) _book = book ?? _book;
    } on VoiceError catch (e) {
      _error = e;
    } finally {
      _loading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _findOwned() async {
    _owned = false;
    final known = await LibraryScope.of(context).findCatalogBook(widget.id);
    if (mounted) setState(() => _owned = known != null);
  }

  /// Отрывок кончился, пока открыта его страница: предложить всю книгу.
  void _sampleEnded() {
    if (!mounted || _catalog.sampleEnded.value != widget.id) return;
    _catalog.sampleEnded.value = null;
    if (!_catalog.list.open(widget.id)) showPlans(context, widget.id);
  }

  bool get _samplePlaying =>
      _narration.book?.id == CatalogShelf.sampleId(widget.id) && _narration.state.playing;

  Future<void> _sample(CatalogBook book) async {
    final id = CatalogShelf.sampleId(widget.id);
    if (_narration.book?.id == id) {
      _narration.toggle();
      return;
    }
    final cover = await _catalog.coverPath(widget.id);
    if (!mounted) return;
    _narration
      ..open(catalogToBook(book, book.sample, id: id, coverPath: cover), 0)
      ..play();
  }

  Future<void> _add(CatalogBook info, {required bool listen}) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      final library = LibraryScope.of(context);
      final cover = info.entry.hasCover ? await _catalog.cover(widget.id) : null;
      final book = await library.addFromCatalog(info, cover: cover);
      if (!mounted) return;
      _owned = true;
      if (!listen) return showNotice(context, 'Книга в вашей библиотеке');
      if (CatalogShelf.isSample(_narration.book ?? book)) _narration.close();
      unawaited(Navigator.of(context).push(bookRoute(book, mode: BookMode.listen)));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    NarrationScope.of(context);
    final entry = _book?.entry ?? _catalog.list.books.where((b) => b.id == widget.id).firstOrNull;
    final media = MediaQuery.of(context);
    final wide = media.size.width >= 900;
    final top = media.padding.top + TabPage.windowBar;
    return Material(
      color: Graphite.background,
      child: Stack(
        children: [
          if (entry != null)
            NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) {
                final scrolled = n.metrics.pixels > (wide ? 20 : 390 - 80);
                if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
                return false;
              },
              child: ListView(
                padding: EdgeInsets.only(
                  top: wide ? top + 76 : 0,
                  bottom: media.padding.bottom + 40,
                ),
                children: [
                  if (wide)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 56,
                        children: [
                          SizedBox(
                            width: media.size.width >= 1120 ? 390 : 300,
                            child: CatalogCover(
                              entry: entry,
                              radius: 28,
                              titleSize: 40,
                              sharp: true,
                            ),
                          ),
                          Flexible(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 600),
                              child: _details(entry),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    HeroCover(
                      height: 390 + top,
                      child: CatalogCover(entry: entry, radius: 0, titleSize: 40, sharp: true),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                      child: _details(entry),
                    ),
                  ],
                ],
              ),
            )
          else
            Center(
              child: _loading
                  ? CircularProgressIndicator(color: Graphite.amber)
                  : Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _error?.message ?? 'Этой книги больше нет в каталоге',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Graphite.textMuted),
                      ),
                    ),
            ),
          if (_scrolled)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: top + 88,
              child: const FadingGlass(fadeEdge: AxisDirection.down),
            ),
          Positioned(
            left: 20,
            top: top + 14,
            child: Shade.over(
              Palette.dark,
              child: CoverButton(
                icon: Icons24.back,
                label: 'Назад',
                // Без обложки под ним тёмный кружок слился бы с тёмным фоном.
                color: Graphite.isLight || !(wide || _scrolled) ? null : Graphite.art,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _details(CatalogEntry entry) {
    final book = _book;
    final facts = [
      if (entry.author.isNotEmpty) ('Автор', entry.author),
      if (entry.year.isNotEmpty) ('Год выпуска', entry.year),
      if (entry.genre.isNotEmpty) ('Жанр', entry.genre),
      if (entry.readyChapters > 0)
        (
          'Длительность',
          entry.complete
              ? '${catalogLength(entry)}, ${chaptersLabel(entry.chapters)}'
              : catalogLength(entry),
        ),
      if (entry.voiceName.isNotEmpty) ('Рассказчик', entry.voiceName),
    ];
    final by = [
      if (entry.author.isNotEmpty) entry.author,
      if (entry.year.isNotEmpty) entry.year,
    ].join(', ');
    const heading = TextStyle(fontSize: 21, fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    entry.title,
                    style: const TextStyle(fontSize: 29, height: 1.12, fontWeight: FontWeight.w600),
                  ),
                  if (by.isNotEmpty)
                    Text(by, style: TextStyle(fontSize: 16, color: Graphite.textMuted)),
                ],
              ),
            ),
            if (book != null && book.sample.isNotEmpty && !_catalog.list.open(widget.id))
              _SampleButton(playing: _samplePlaying, onPressed: () => _sample(book)),
          ],
        ),
        if (book != null && book.about.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(book.about, style: const TextStyle(fontSize: 16, height: 1.5)),
        ],
        const SizedBox(height: 18),
        ..._buttons(entry),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 28),
          const Text('О книге', style: heading),
          const SizedBox(height: 4),
          for (final (name, value) in facts)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Graphite.line)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  Text(name, style: TextStyle(fontSize: 16, color: Graphite.textMuted)),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (book != null && book.excerpt.isNotEmpty) ...[
          const SizedBox(height: 28),
          Text(book.excerptTitle.isEmpty ? 'Отрывок' : book.excerptTitle, style: heading),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            decoration: BoxDecoration(
              color: Graphite.glassFill,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              book.excerpt,
              style: const TextStyle(fontFamily: 'Literata', fontSize: 18, height: 1.55),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buttons(CatalogEntry entry) {
    final book = _book;
    if (entry.readyChapters == 0) {
      return const [AccentButton(label: 'Скоро можно будет слушать')];
    }
    if (_catalog.list.open(widget.id)) {
      final ready = book != null && book.open && !_adding;
      return [
        AccentButton(
          label: _loading && book == null ? 'Открываю…' : 'Слушать',
          onPressed: ready ? () => _add(book, listen: true) : null,
        ),
        if (_owned == false) ...[
          const SizedBox(height: 10),
          QuietButton(
            label: 'Добавить в библиотеку',
            onPressed: ready ? () => _add(book, listen: false) : null,
          ),
        ],
        if (_error case final error? when !ready) ...[
          const SizedBox(height: 10),
          Text(error.message, style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
        ],
      ];
    }
    final price = AccountScope.of(context)?.bookPrice(widget.id);
    return [
      AccentButton(label: 'Слушать по подписке', onPressed: () => showPlans(context, widget.id)),
      if (price != null) ...[
        const SizedBox(height: 10),
        QuietButton(
          label: 'Купить навсегда за $price',
          onPressed: () => showPlans(context, widget.id, book: true),
        ),
      ],
    ];
  }
}

/// «Послушать»: бесплатное начало книги.
class _SampleButton extends StatelessWidget {
  const _SampleButton({required this.playing, required this.onPressed});

  final bool playing;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: Graphite.glassFill,
      foregroundColor: Graphite.text,
      minimumSize: const Size(0, 46),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        fontFamily: Graphite.font,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        LineIcon(playing ? PlayerPaths.pause : PlayerPaths.play, size: 18, filled: true),
        Text(playing ? 'Пауза' : 'Послушать'),
      ],
    ),
  );
}

/// Обложка во всю ширину телефона. В тёмном стиле низ растворяется в фоне, в светлом у неё
/// скруглённый низ.
class HeroCover extends StatelessWidget {
  const HeroCover({super.key, required this.height, required this.child});

  final double height;

  /// Обложка 2:3, лишнее снизу срезается.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cover = SizedBox(
      height: height,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: child,
        ),
      ),
    );
    if (Graphite.isLight) {
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36)),
        child: cover,
      );
    }
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Graphite.background,
            Graphite.background,
            Graphite.background.withValues(alpha: 0),
          ],
          stops: [0, 64 / height, 230 / height],
        ),
      ),
      child: cover,
    );
  }
}

/// Кружок поверх обложки: тёмный в обоих стилях, чтобы читаться на любой картинке.
class CoverButton extends StatelessWidget {
  const CoverButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.color,
  });

  final String icon;
  final String label;
  final VoidCallback onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: color ?? Palette.dark.background,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 44,
            child: Center(child: LineIcon(icon, color: Palette.dark.text)),
          ),
        ),
      ),
    ),
  );
}
