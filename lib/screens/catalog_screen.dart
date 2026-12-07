import 'dart:typed_data';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../shell/app_shell.dart' show TabSwitcher;
import '../shell/tabs.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'library_screen.dart' show openBookInLibrary;
import 'tab_page.dart';

/// Каталог: книги, которые сервер голоса озвучил заранее, по разделам. Книга видна, как
/// только готова хоть одна глава; на её странице видно, какие главы уже можно слушать.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  NarrationController? _narration;
  Future<Catalog?>? _catalog;
  ServerLink? _link;
  CatalogEntry? _open;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final narration = NarrationScope.of(context);
    // Подключили другой сервер — каталог заново.
    if (narration != _narration || narration.serverLink != _link) {
      _narration = narration;
      _link = narration.serverLink;
      _reload();
    }
  }

  void _reload() => _catalog = _narration!.loadCatalog();

  @override
  Widget build(BuildContext context) {
    final open = _open;
    if (open != null) {
      return CatalogBookPage(
        key: ValueKey(open.id),
        entry: open,
        onBack: () => setState(() {
          _open = null;
          _reload();
        }),
      );
    }
    return FutureBuilder<Catalog?>(
      future: _catalog,
      builder: (context, snapshot) {
        final catalog = snapshot.data;
        return TabPage(
          title: 'Каталог',
          children: [
            if (_link == null)
              EmptyCard(
                iconPath: AppTab.catalog.iconPath,
                title: 'Книги, готовые к прослушиванию',
                text:
                    'Здесь книги, которые сервер голоса озвучил заранее. '
                    'Подключите сервер во вкладке «Голоса», и они появятся.',
                action: 'Подключить сервер',
                onAction: () => TabSwitcher.of(context)(AppTab.voices),
              )
            else if (snapshot.connectionState != ConnectionState.done)
              const _Waiting()
            else if (snapshot.error case final VoiceError error)
              EmptyCard(
                iconPath: AppTab.catalog.iconPath,
                title: error.title,
                text: error.message,
                action: 'Попробовать снова',
                onAction: () => setState(_reload),
              )
            else if (catalog == null || !catalog.visible || catalog.isEmpty)
              EmptyCard(
                iconPath: AppTab.catalog.iconPath,
                title: 'Каталог пока пуст',
                text:
                    'Как только на сервере озвучат первую главу книги, она появится здесь. '
                    'Остальные главы станут доступны по мере озвучки.',
                action: 'Обновить',
                onAction: () => setState(_reload),
              )
            else
              for (final section in catalog.sections)
                if (section.books.isNotEmpty) ...[
                  SectionHeader(title: section.name),
                  _CatalogShelf(
                    books: section.books,
                    onOpen: (entry) => setState(() => _open = entry),
                  ),
                ],
          ],
        );
      },
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 60),
    child: Center(
      child: SizedBox.square(
        dimension: 26,
        child: CircularProgressIndicator(strokeWidth: 2.4, color: Graphite.textMuted),
      ),
    ),
  );
}

/// «Глав: 3 из 12» или длина всей книги, когда она озвучена целиком.
String catalogProgress(CatalogEntry entry) => entry.complete
    ? durationLabel(entry.seconds)
    : 'Глав готово: ${entry.readyChapters} из ${entry.chapters}';

/// «12 мин», «1 ч 5 мин», «40 с».
String durationLabel(int seconds) {
  if (seconds < 60) return '$seconds с';
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes мин';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} ч' : '${minutes ~/ 60} ч $rest мин';
}

/// Полка обложек вбок, как на главной.
class _CatalogShelf extends StatelessWidget {
  const _CatalogShelf({required this.books, required this.onOpen});

  final List<CatalogEntry> books;
  final ValueChanged<CatalogEntry> onOpen;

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
          final entry = books[i];
          return SizedBox(
            width: _width,
            child: Semantics(
              button: true,
              label: '${entry.title}, ${catalogProgress(entry)}',
              excludeSemantics: true,
              child: FocusRing(
                radius: 12,
                onActivate: () => onOpen(entry),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onOpen(entry),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CatalogCover(
                        id: entry.id,
                        title: entry.title,
                        author: entry.author,
                        hasCover: entry.hasCover,
                        radius: 10,
                        titleSize: 11,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        catalogProgress(entry),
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

/// Обложка книги с сервера; пока её нет или у книги её нет — нарисованная.
class CatalogCover extends StatelessWidget {
  const CatalogCover({
    super.key,
    required this.id,
    required this.title,
    this.author = '',
    this.hasCover = false,
    this.radius = 14,
    this.titleSize = 12,
  });

  final String id;
  final String title;
  final String author;
  final bool hasCover;
  final double radius;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final drawn = BookCover(
      book: Book(id: id, title: title, author: author.isEmpty ? null : author),
      radius: radius,
      titleSize: titleSize,
    );
    if (!hasCover) return drawn;
    return FutureBuilder<Uint8List?>(
      future: NarrationScope.of(context).catalogCover(id),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return drawn;
        return AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              cacheWidth: 400,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => drawn,
            ),
          ),
        );
      },
    );
  }
}

/// Страница книги каталога: обложка, «Слушать» и главы — какие озвучены, какие ещё нет.
class CatalogBookPage extends StatefulWidget {
  const CatalogBookPage({super.key, required this.entry, required this.onBack});

  final CatalogEntry entry;
  final VoidCallback onBack;

  @override
  State<CatalogBookPage> createState() => _CatalogBookPageState();
}

class _CatalogBookPageState extends State<CatalogBookPage> {
  late Future<(CatalogBook, String)?> _book;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _book = NarrationScope.read(context)
        .fetchCatalogBook(widget.entry.id, voice: widget.entry.voice);
  }

  /// В библиотеку (если её там ещё нет) и сразу слушать: с главы [chapter], а без неё —
  /// с места, где остановились, или с первой озвученной.
  Future<void> _listen((CatalogBook, String) loaded, [int? chapter]) async {
    if (_busy) return;
    setState(() => _busy = true);
    final narration = NarrationScope.read(context);
    final library = LibraryScope.of(context);
    final switchTab = TabSwitcher.of(context);
    try {
      final (info, json) = loaded;
      final cover = info.hasCover ? await narration.catalogCover(info.id) : null;
      final book = await library.addFromCatalog(info, cover: cover);
      await narration.keepCatalogBook(book.id, info, json);
      switchTab(AppTab.library);
      openBookInLibrary(book, chapter);
    } catch (error) {
      if (mounted) showNotice(context, 'Книгу не удалось добавить: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return FutureBuilder<(CatalogBook, String)?>(
      future: _book,
      builder: (context, snapshot) {
        final loaded = snapshot.data;
        final book = loaded?.$1;
        final ready = book?.readyChapters ?? entry.readyChapters;
        final total = book?.chapters.length ?? entry.chapters;
        return TabPage(
          overline: '‹ Каталог',
          onOverline: widget.onBack,
          title: entry.title,
          children: [
            _Head(
              entry: entry,
              ready: ready,
              total: total,
              busy: _busy,
              onListen: loaded == null || ready == 0 ? null : () => _listen(loaded),
            ),
            if (snapshot.connectionState != ConnectionState.done)
              const _Waiting()
            else if (snapshot.error case final VoiceError error)
              EmptyCard(
                iconPath: AppTab.catalog.iconPath,
                title: error.title,
                text: error.message,
                action: 'Попробовать снова',
                onAction: () => setState(_load),
              )
            else if (book == null)
              EmptyCard(
                iconPath: AppTab.catalog.iconPath,
                title: 'Книги больше нет',
                text: 'Её убрали с сервера.',
                action: 'Назад в каталог',
                onAction: widget.onBack,
              )
            else ...[
              const SectionHeader(title: 'Главы'),
              _ChapterList(book: book, onListen: (i) => _listen(loaded!, i)),
            ],
          ],
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({
    required this.entry,
    required this.ready,
    required this.total,
    required this.busy,
    required this.onListen,
  });

  final CatalogEntry entry;
  final int ready;
  final int total;
  final bool busy;
  final VoidCallback? onListen;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 640;
    final info = Column(
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 6,
      children: [
        if (entry.author.isNotEmpty)
          Text(entry.author, style: const TextStyle(fontSize: 17, color: Graphite.textMuted)),
        Text(
          [
            if (entry.voiceName.isNotEmpty) 'Голос «${entry.voiceName}»',
            ready >= total && total > 0 ? 'Озвучена вся книга' : 'Озвучено глав: $ready из $total',
          ].join(' · '),
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: const TextStyle(fontSize: 14, color: Graphite.textFaint),
        ),
        if (total > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: SizedBox(
              width: 260,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: ready / total,
                  minHeight: 6,
                  color: Graphite.amber,
                  backgroundColor: Graphite.track,
                ),
              ),
            ),
          ),
        AccentButton(label: busy ? 'Открываю…' : 'Слушать', onPressed: busy ? null : onListen),
      ],
    );
    final cover = SizedBox(
      width: wide ? 200 : 180,
      child: CatalogCover(
        id: entry.id,
        title: entry.title,
        author: entry.author,
        hasCover: entry.hasCover,
        radius: 12,
        titleSize: 15,
      ),
    );
    if (!wide) return Column(spacing: 16, children: [cover, info]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 24,
      children: [
        cover,
        Expanded(child: info),
      ],
    );
  }
}

/// Список глав: озвученная — с длиной звука, нажатие слушает её; остальные бледные,
/// с подписью, когда будут.
class _ChapterList extends StatelessWidget {
  const _ChapterList({required this.book, required this.onListen});

  final CatalogBook book;
  final ValueChanged<int> onListen;

  @override
  Widget build(BuildContext context) {
    return Glass(
      radius: 18,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < book.chapters.length; i++)
            _ChapterRow(
              index: i,
              chapter: book.chapters[i],
              last: i == book.chapters.length - 1,
              onTap: book.chapters[i].ready ? () => onListen(i) : null,
            ),
        ],
      ),
    );
  }
}

/// Подпись главы, которую ещё нельзя слушать; `null` — можно.
String? chapterNote(CatalogChapterState state) => switch (state) {
  CatalogChapterState.ready => null,
  CatalogChapterState.working => 'Озвучивается',
  CatalogChapterState.queued => 'Скоро',
  CatalogChapterState.none => 'Не озвучена',
};

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.index,
    required this.chapter,
    required this.last,
    required this.onTap,
  });

  final int index;
  final CatalogChapter chapter;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final note = chapterNote(chapter.state);
    final ready = note == null;
    final row = Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: Graphite.line)),
      ),
      child: Row(
        spacing: 14,
        children: [
          SizedBox(
            width: 26,
            child: Text(
              '${index + 1}',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, color: Graphite.textFaint),
            ),
          ),
          Expanded(
            child: Text(
              chapter.title.isEmpty ? 'Глава ${index + 1}' : chapter.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, color: ready ? Graphite.text : Graphite.textFaint),
            ),
          ),
          Text(
            ready ? durationLabel(chapter.seconds) : note,
            style: TextStyle(fontSize: 14, color: ready ? Graphite.textMuted : Graphite.textFaint),
          ),
          if (ready)
            const LineIcon(_play, size: 16, color: Graphite.textMuted)
          else
            const LineIcon(_lock, size: 16, color: Graphite.textFaint),
        ],
      ),
    );
    return Semantics(
      button: ready,
      label: ready
          ? 'Глава ${index + 1}, ${chapter.title}, ${durationLabel(chapter.seconds)}'
          : 'Глава ${index + 1}, ${chapter.title}, $note',
      excludeSemantics: true,
      child: ready ? InkWell(onTap: onTap, child: row) : row,
    );
  }

  static const _play = 'M8 5v14l11-7z';
  static const _lock = 'M7 11V8a5 5 0 0 1 10 0v3M6 11h12v9H6z';
}
