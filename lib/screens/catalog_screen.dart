import 'package:lumen_voice/lumen_voice.dart' show Catalog, CatalogEntry;
import 'package:material_ui/material_ui.dart';

import '../catalog/catalog_shelf.dart';
import '../catalog/catalog_widgets.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../theme/graphite.dart';
import 'catalog_book_screen.dart';
import 'tab_page.dart';

/// Что показать в каталоге, когда его открыли с главной: жанр («Все» у карусели) или поиск.
class CatalogRequest {
  const CatalogRequest.genre(this.genre) : search = false;
  const CatalogRequest.search() : genre = null, search = true;

  final String? genre;
  final bool search;
}

final catalogRequests = ValueNotifier<CatalogRequest?>(null);

/// Вкладка «Каталог»: готовые книги. Поиск, жанры, «Книга недели» и карусели по жанрам.
class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  String? _genre;

  @override
  void initState() {
    super.initState();
    catalogRequests.addListener(_asked);
    _query.addListener(_rebuild);
  }

  @override
  void dispose() {
    catalogRequests.removeListener(_asked);
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _rebuild() => setState(() {});

  void _asked() {
    final request = catalogRequests.value;
    if (request == null) return;
    catalogRequests.value = null;
    _query.clear();
    setState(() => _genre = request.genre);
    if (request.search) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  static String _plain(String text) => text.trim().toLowerCase().replaceAll('ё', 'е');

  /// Книги под жанр и поиск; `null` — ничего не выбрано, показываем карусели.
  List<CatalogEntry>? _found(Catalog list) {
    final q = _plain(_query.text);
    if (_genre == null && q.isEmpty) return null;
    final from = _genre == null
        ? list.books
        : list.genres.where((g) => g.name == _genre).expand((g) => g.books);
    return [
      for (final b in from)
        if (_plain('${b.title} ${b.author}').contains(q)) b,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final shelf = NarrationScope.read(context).catalog;
    return ListenableBuilder(
      listenable: shelf,
      builder: (context, _) {
        final list = shelf.list;
        // Жанр убрали из каталога, пока он был выбран.
        if (_genre != null && list.genres.every((g) => g.name != _genre)) _genre = null;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final search = SearchPill(controller: _query, focus: _focus, hint: 'Книга или автор');
        final found = _found(list);
        return TabPage(
          key: const PageStorageKey('catalog'),
          title: 'Каталог',
          trailing: wide && !list.isEmpty ? SizedBox(width: 340, child: search) : null,
          children: [
            if (list.isEmpty)
              _Empty(shelf: shelf)
            else ...[
              if (!wide) search,
              _Genres(
                names: [
                  for (final g in list.genres)
                    if (g.books.isNotEmpty) g.name,
                ],
                value: _genre,
                onChanged: (genre) => setState(() => _genre = genre),
              ),
              if (found == null) ...[
                if (list.week case final week?) _WeekCard(entry: week),
                CatalogCarousels(
                  genres: list.genres,
                  coverWidth: wide ? 150 : 136,
                  onAll: (genre) => setState(() => _genre = genre),
                ),
              ] else
                _Found(books: found),
            ],
          ],
        );
      },
    );
  }
}

/// Каталога нет: сервер не ответил, старый или книг в нём ещё нет.
class _Empty extends StatelessWidget {
  const _Empty({required this.shelf});

  final CatalogShelf shelf;

  @override
  Widget build(BuildContext context) {
    final offline = shelf.error != null || !shelf.known;
    return EmptyCard(
      iconPath: 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
      title: offline ? 'Каталог пока не загрузился' : 'Здесь будут готовые книги',
      text: offline
          ? 'Готовые книги придут с сервера, как только он ответит. Свои книги можно слушать и '
                'без каталога.'
          : 'Они уже озвучены, их можно слушать сразу. Пока их готовят, добавьте свою книгу.',
      action: offline ? 'Попробовать ещё раз' : null,
      onAction: shelf.refresh,
    );
  }
}

/// Поле поиска: капсула 50 в высоту.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, required this.controller, required this.hint, this.focus});

  final TextEditingController controller;
  final FocusNode? focus;
  final String hint;

  @override
  Widget build(BuildContext context) => Container(
    height: 50,
    padding: const EdgeInsets.only(left: 16, right: 4),
    decoration: ShapeDecoration(shape: const StadiumBorder(), color: Graphite.glassFill),
    child: Row(
      children: [
        LineIcon(Icons24.search, color: Graphite.textMuted),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: controller,
            focusNode: focus,
            style: TextStyle(fontSize: 16, color: Graphite.text),
            cursorColor: Graphite.text,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: hint,
              hintStyle: TextStyle(color: Graphite.textMuted),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => controller.text.isEmpty
              ? const SizedBox.shrink()
              : IconButton(
                  tooltip: 'Очистить',
                  onPressed: controller.clear,
                  icon: LineIcon(Icons24.close, size: 16, color: Graphite.textMuted),
                ),
        ),
      ],
    ),
  );
}

class _Genres extends StatelessWidget {
  const _Genres({required this.names, required this.value, required this.onChanged});

  final List<String> names;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    clipBehavior: Clip.none,
    child: Row(
      spacing: 8,
      children: [
        for (final genre in [null, ...names])
          Semantics(
            button: true,
            selected: genre == value,
            child: Material(
              color: genre == value ? Graphite.accent : Graphite.glassFill,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => onChanged(genre),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: Alignment.center,
                  child: Text(
                    genre ?? 'Все',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: genre == value ? Graphite.onAccent : Graphite.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// «Книга недели», её выбирает владелец в админ-панели.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.entry});

  final CatalogEntry entry;

  static const _ink = Color(0xFFF5F6F7);

  @override
  Widget build(BuildContext context) {
    void open() => Navigator.of(context).push(catalogBookRoute(entry.id));
    final button = ExcludeSemantics(
      child: AccentButton(label: 'Открыть', onPressed: open),
    );
    return Semantics(
      button: true,
      label: 'Книга недели: ${entry.title}',
      child: GestureDetector(
        onTap: open,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: ColoredBox(
            color: Graphite.art,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 700;
                final cover = CatalogCover(entry: entry, radius: 0, titleSize: 40, sharp: true);
                if (!wide) {
                  return SizedBox(
                    height: 330,
                    child: Stack(
                      children: [
                        Positioned(left: 0, right: 0, top: 0, child: cover),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(18, 44, 18, 18),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x001C202B), Color(0xF01C202B)],
                                stops: [0, .55],
                              ),
                            ),
                            child: Row(
                              spacing: 12,
                              children: [
                                Expanded(
                                  child: Text(
                                    'Книга недели\n${catalogLength(entry)}',
                                    style: const TextStyle(fontSize: 15, height: 1.35, color: _ink),
                                  ),
                                ),
                                button,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return SizedBox(
                  height: 300,
                  child: Stack(
                    children: [
                      Positioned(
                        right: 60,
                        top: 0,
                        bottom: 0,
                        width: 360,
                        child: ShaderMask(
                          // Края обложки сходят в карточку, а не режут её.
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (rect) => const LinearGradient(
                            colors: [
                              Colors.transparent,
                              Colors.black,
                              Colors.black,
                              Colors.transparent,
                            ],
                            stops: [0, .2, .8, 1],
                          ).createShader(rect),
                          child: ClipRect(
                            child: OverflowBox(
                              alignment: const Alignment(0, -.9),
                              maxHeight: double.infinity,
                              child: cover,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 36,
                        top: 0,
                        bottom: 0,
                        width: constraints.maxWidth - 36 - 360 - 60 - 36,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Книга недели', style: TextStyle(fontSize: 16, color: _ink)),
                            const SizedBox(height: 8),
                            Text(
                              entry.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Literata',
                                fontSize: 44,
                                height: 1.08,
                                fontWeight: FontWeight.w700,
                                color: _ink,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              [
                                if (entry.author.isNotEmpty) entry.author,
                                catalogLength(entry),
                              ].join(' · '),
                              style: const TextStyle(fontSize: 17, color: _ink),
                            ),
                            const SizedBox(height: 20),
                            button,
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Книги жанра или поиска сеткой: на телефоне две в ряд, на компьютере шесть.
class _Found extends StatelessWidget {
  const _Found({required this.books});

  final List<CatalogEntry> books;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) {
      return const Text(
        'Такой книги пока нет. Добавьте её файлом, и Lumen прочитает вслух.',
        style: TextStyle(fontSize: 16, height: 1.45),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(bookCount(books.length), style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 960
                ? 6
                : width >= 700
                ? 4
                : width >= 500
                ? 3
                : 2;
            const gap = 14.0;
            final tile = (width - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: 22,
              children: [
                for (final entry in books)
                  SizedBox(
                    // Округление ширины не должно переносить последнюю книгу на новый ряд.
                    width: tile - .01,
                    child: CatalogTile(key: ValueKey(entry.id), entry: entry, author: true),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
