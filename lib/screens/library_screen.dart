import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_look_sheet.dart';
import '../library/book_transitions.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../reading/reader_controls.dart' show ReaderIcons, Segments;
import '../shelves/decor_art.dart' show wallOf;
import '../shelves/shelf_art.dart';
import '../shelves/shelf_screen.dart';
import '../shelves/shelf_sheets.dart';
import '../shelves/shelves_data.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_screen.dart';
import 'tab_page.dart';

/// Вкладка «Библиотека»: свой стек экранов (список → карточка книги → текст главы),
/// чтобы остров оставался внизу.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

/// Стек экранов библиотеки: мини-плеер открывает через него играющую книгу.
final libraryNavigator = GlobalKey<NavigatorState>(debugLabel: 'Библиотека');

/// Открыть в библиотеке книгу на главе `chapter` (нажатие на мини-плеер);
/// без главы — с места, где остановился (полка на главной).
void openBookInLibrary(Book book, [int? chapter, BookMode? mode]) {
  final navigator = libraryNavigator.currentState;
  if (navigator == null) return;
  navigator.popUntil((route) => route.isFirst);
  navigator.push(bookRoute(book, chapter: chapter, mode: mode));
}

/// Открыть в библиотеке полку (заголовок «Моей полки» на главной).
void openShelfInLibrary(String shelfId) {
  final navigator = libraryNavigator.currentState;
  if (navigator == null) return;
  navigator.popUntil((route) => route.isFirst);
  navigator.push(shelfRoute(shelfId));
}

/// Переход к полке: экран полки проявляется.
Route<void> shelfRoute(String id) => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 320),
  reverseTransitionDuration: const Duration(milliseconds: 240),
  pageBuilder: (_, _, _) => ShelfScreen(shelfId: id),
  transitionsBuilder: (_, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  ),
);

class _LibraryScreenState extends State<LibraryScreen> {
  GlobalKey<NavigatorState> get _navigator => libraryNavigator;

  /// Свой контроллер перелётов: вложенному навигатору нужен отдельный.
  final _heroes = MaterialApp.createMaterialHeroController();
  late final _depth = _DepthObserver(() {
    // Окно прячет профиль, пока над списком книг открыт экран книги.
    final open = _navigator.currentState?.canPop() ?? false;
    final notifier = TabSwitcher.bookOpenOf(context);
    if (notifier != null && notifier.value != open) notifier.value = open;
  });

  @override
  Widget build(BuildContext context) {
    return NavigatorPopHandler(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: HeroControllerScope(
        controller: _heroes,
        child: Navigator(
          key: _navigator,
          // Фокус остаётся у окна, иначе ⌘1…⌘5 перестают работать.
          requestFocus: false,
          observers: [_depth],
          onGenerateRoute: (_) => PageRouteBuilder<void>(
            pageBuilder: (_, _, _) => const _LibraryList(),
            transitionDuration: Duration.zero,
          ),
        ),
      ),
    );
  }
}

/// Сообщает о каждом переходе в стеке библиотеки.
class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.changed);

  final VoidCallback changed;

  // Во время перехода Navigator занят: проверяем глубину после кадра.
  void _later() => WidgetsBinding.instance.addPostFrameCallback((_) => changed());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _later();
}

/// «Поиск» на главной: библиотека открывается с полем поиска в фокусе.
final librarySearchRequests = ValueNotifier<int>(0);

/// Что показывает библиотека: разделы и недавние, все книги, авторы, книги автора, дослушанные.
enum _Section { root, all, authors, author, finished }

class _LibraryList extends StatefulWidget {
  const _LibraryList();

  @override
  State<_LibraryList> createState() => _LibraryListState();
}

/// Библиотека в стиле Apple Music (Брэд, 02.12.2026): поиск, строки разделов
/// «Книги · Авторы · Дослушаны» со «›» и сетка «Недавно добавлены». Раздел
/// открывается на том же месте, сверху «‹ Библиотека» — назад.
class _LibraryListState extends State<_LibraryList> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Stream<List<Book>>? _books;
  Library? _library;
  var _section = _Section.root;
  String? _author;

  /// Дослушанные книги (по месту чтения), считаются при смене списка книг.
  Future<Set<String>>? _finished;
  List<Book>? _finishedFor;

  @override
  void initState() {
    super.initState();
    librarySearchRequests.addListener(_focusSearch);
  }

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
  void dispose() {
    librarySearchRequests.removeListener(_focusSearch);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _focusSearch() {
    if (!mounted) return;
    setState(() => _section = _Section.root);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _open(_Section section, [String? author]) => setState(() {
    _section = section;
    _author = author;
  });

  /// Дочитанные и дослушанные книги (место чтения в конце последней главы).
  Future<Set<String>> _findFinished(List<Book> books) => _library!.store.finishedBooks();

  /// «Полки» или «Книги» сверху библиотеки; выбор запоминается. Пока не выбирали — книги
  /// (полок ещё нет, а книги нужно видеть сразу).
  bool get _shelvesView =>
      NarrationScope.read(context).prefs.getString('library.view') == 'shelves';

  void _setView(bool shelves) {
    NarrationScope.read(context).prefs.setString('library.view', shelves ? 'shelves' : 'books');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: _books,
      builder: (context, snapshot) {
        final books = snapshot.data;
        if (books == null) return const SizedBox.shrink();
        if (books.isEmpty) {
          return TabPage(
            title: 'Библиотека',
            children: [
              EmptyCard(
                iconPath: AppTab.library.iconPath,
                title: 'Книг пока нет',
                text: 'Здесь будут все ваши книги с цветными обложками, поиском по названию и автору.',
                action: 'Добавить книгу',
                onAction: () => TabSwitcher.of(context)(AppTab.add),
              ),
            ],
          );
        }
        if (!identical(_finishedFor, books)) {
          _finishedFor = books;
          _finished = _findFinished(books);
        }
        return FutureBuilder<Set<String>>(
          future: _finished,
          builder: (context, done) => ListenableBuilder(
            listenable: _search,
            builder: (context, _) => _page(books, done.data ?? const {}),
          ),
        );
      },
    );
  }

  Widget _page(List<Book> books, Set<String> finished) {
    final back = _section == _Section.root
        ? null
        : () => _open(_section == _Section.author ? _Section.authors : _Section.root);
    final authors = _authorsOf(books);
    switch (_section) {
      case _Section.all:
        final sorted = [...books]
          ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        return TabPage(
          title: 'Книги',
          overline: '‹ Библиотека',
          onOverline: back,
          children: [_BookGrid(books: sorted)],
        );
      case _Section.authors:
        return TabPage(
          title: 'Авторы',
          overline: '‹ Библиотека',
          onOverline: back,
          children: [
            SettingsGroup(
              rows: [
                for (final (i, (name, count)) in authors.indexed)
                  SettingsRow(
                    label: name,
                    value: '$count',
                    last: i == authors.length - 1,
                    onTap: () => _open(_Section.author, name),
                  ),
              ],
            ),
          ],
        );
      case _Section.author:
        return TabPage(
          title: _author ?? '',
          overline: '‹ Авторы',
          onOverline: back,
          children: [
            _BookGrid(
              books: [
                for (final b in books)
                  if (_authorOf(b) == _author) b,
              ],
            ),
          ],
        );
      case _Section.finished:
        final done = [
          for (final b in books)
            if (finished.contains(b.id)) b,
        ];
        return TabPage(
          title: 'Дочитаны',
          overline: '‹ Библиотека',
          onOverline: back,
          children: [
            if (done.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'Здесь будут книги, которые вы дочитали или дослушали до конца',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Graphite.textMuted),
                ),
              )
            else
              _BookGrid(books: done),
          ],
        );
      case _Section.root:
        break;
    }
    final query = _search.text;
    final found = _filter(books, query);
    final recent = [...books]
      ..sort((a, b) => (b.addedAt ?? DateTime(0)).compareTo(a.addedAt ?? DateTime(0)));
    final shelvesView = _shelvesView && query.trim().isEmpty;
    return TabPage(
      title: 'Библиотека',
      children: [
        Segments<bool>(
          values: const [(true, 'Полки'), (false, 'Книги')],
          value: _shelvesView,
          onChanged: _setView,
        ),
        _SearchField(controller: _search, focus: _searchFocus),
        if (shelvesView)
          const _ShelvesList()
        else if (query.trim().isNotEmpty) ...[
          if (found.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Text(
                'Ничего не нашлось',
                textAlign: TextAlign.center,
                style: TextStyle(color: Graphite.textMuted),
              ),
            )
          else
            _BookGrid(books: found),
        ] else ...[
          _Rows(
            rows: [
              (Icons24.books, 'Книги', books.length, () => _open(_Section.all)),
              (Icons24.person, 'Авторы', authors.length, () => _open(_Section.authors)),
              (Icons24.check, 'Дочитаны', finished.length, () => _open(_Section.finished)),
            ],
          ),
          const SectionHeader(title: 'Недавно добавлены'),
          _BookGrid(books: recent.take(12).toList()),
        ],
      ],
    );
  }

  static String _authorOf(Book b) {
    final a = b.author?.trim();
    return a == null || a.isEmpty ? 'Автор не указан' : a;
  }

  /// Авторы по алфавиту и сколько у каждого книг.
  static List<(String, int)> _authorsOf(List<Book> books) {
    final counts = <String, int>{};
    for (final b in books) {
      counts.update(_authorOf(b), (n) => n + 1, ifAbsent: () => 1);
    }
    final names = counts.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [for (final n in names) (n, counts[n]!)];
  }

  static List<Book> _filter(List<Book> books, String query) {
    final q = query.trim().toLowerCase().replaceAll('ё', 'е');
    if (q.isEmpty) return books;
    return [
      for (final b in books)
        if ('${b.title} ${b.author ?? ''}'.toLowerCase().replaceAll('ё', 'е').contains(q)) b,
    ];
  }
}

/// «Полки»: каждая полка уменьшенной (один ряд), нажатие — экран полки; внизу «Новая полка».
class _ShelvesList extends StatelessWidget {
  const _ShelvesList();

  static void _open(BuildContext context, String id) => Navigator.of(context).push(shelfRoute(id));

  Future<void> _create(BuildContext context) async {
    final shelf = await showNewShelf(context);
    if (shelf != null && context.mounted) _open(context, shelf.id);
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 26,
      children: [
        if (data.shelves.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Соберите книги на свои полки: по настроению, по сезону, «прочитать летом». '
              'Полку можно украсить растением, лампой или котом.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Graphite.textMuted, height: 1.4),
            ),
          ),
        for (final shelf in data.shelves)
          Semantics(
            button: true,
            label: 'Полка ${shelf.name}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(context, shelf.id),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Expanded(
                        child: Text(
                          shelf.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        '${data.thingsOf(shelf).where((t) => t.item.isBook).length}',
                        style: const TextStyle(fontSize: 15, color: Graphite.textFaint),
                      ),
                      const LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
                    ],
                  ),
                  IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: wallOf(shelf.wall),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: ShelfArt(
                            shelf: shelf,
                            things: data.thingsOf(shelf),
                            finished: data.finished,
                            scale: .62 * ShelfArt.sizeFor(context),
                            maxRows: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: QuietButton(label: 'Новая полка', onPressed: () => _create(context)),
        ),
      ],
    ),
  );
}

/// Строки разделов, как в библиотеке Apple Music: значок, название, число и «›»,
/// тонкие линии между строками.
class _Rows extends StatelessWidget {
  const _Rows({required this.rows});

  final List<(String, String, int, VoidCallback)> rows;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Column(
      children: [
        for (final (i, (icon, label, count, onTap)) in rows.indexed)
          Semantics(
            button: true,
            label: '$label, $count',
            excludeSemantics: true,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  border: i == rows.length - 1
                      ? null
                      : const Border(bottom: BorderSide(color: Graphite.line)),
                ),
                child: Row(
                  spacing: 14,
                  children: [
                    LineIcon(icon, size: 22),
                    Expanded(child: Text(label, style: const TextStyle(fontSize: 19))),
                    Text('$count', style: const TextStyle(fontSize: 15, color: Graphite.textFaint)),
                    const LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.focus});

  final TextEditingController controller;
  final FocusNode focus;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 23,
    shadow: false,
    child: SizedBox(
      height: 46,
      child: Row(
        children: [
          const SizedBox(width: 16),
          const LineIcon(Icons24.search, size: 18, color: Graphite.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focus,
              style: const TextStyle(fontSize: 15, color: Graphite.text),
              cursorColor: Graphite.text,
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Название или автор',
                hintStyle: TextStyle(color: Graphite.textMuted),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Очистить',
              onPressed: controller.clear,
              icon: const LineIcon(Icons24.close, size: 16, color: Graphite.textMuted),
            ),
          const SizedBox(width: 6),
        ],
      ),
    ),
  );
}

class _BookGrid extends StatelessWidget {
  const _BookGrid({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Телефон — 3 колонки, планшет — 4–5, компьютер — 6 (макет «Графит»).
        final width = constraints.maxWidth;
        final columns = width >= 900 ? 6 : (width >= 640 ? 5 : (width >= 480 ? 4 : 3));
        return GridView.builder(
          shrinkWrap: true,
          // Без своего отступа: иначе сетка добавляет сверху высоту «чёлки» iPhone.
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 12,
            mainAxisSpacing: 18,
            // Обложка 2:3 и две строки подписи.
            mainAxisExtent: (width - 12 * (columns - 1)) / columns * 1.5 + 62,
          ),
          itemCount: books.length,
          itemBuilder: (context, i) => BookTile(book: books[i]),
        );
      },
    );
  }
}

/// Книга в сетке: обложка, название, автор. Нажатие — текст книги с места чтения;
/// правая кнопка или долгое нажатие — меню книги.
class BookTile extends StatelessWidget {
  const BookTile({super.key, required this.book});

  final Book book;

  void _open(BuildContext context, [BookMode? mode]) =>
      Navigator.of(context).push(bookRoute(book, mode: mode));

  Future<void> _menu(BuildContext context, Offset position) async {
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      color: const Color(0xF2202028),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
      // Значок справа от подписи, как в меню Apple Music (Брэд, 02.12.2026).
      items: [
        _menuItem('read', 'Читать', ReaderIcons.book),
        _menuItem('listen', 'Слушать', 'M7 4.5v15l13-7.5z', filled: true),
        _menuItem('shelf', 'На полку…', Icons24.books),
        _menuItem('look', 'Изменить вид', lookIcon),
        _menuItem('remove', 'Убрать из библиотеки', Icons24.trash),
      ],
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'read':
        _open(context, BookMode.read);
      case 'listen':
        _open(context, BookMode.listen);
      case 'shelf':
        await showToShelf(context, book);
      case 'look':
        await showBookLook(context, book);
      case 'remove':
        await removeBook(context, book);
    }
  }

  static PopupMenuItem<String> _menuItem(
    String value,
    String label,
    String icon, {
    bool filled = false,
  }) => PopupMenuItem(
    value: value,
    child: Row(
      spacing: 24,
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
        LineIcon(icon, size: 18, filled: filled),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
      excludeSemantics: true,
      child: FocusRing(
        radius: 14,
        onActivate: () => _open(context),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _open(context),
          onSecondaryTapUp: (d) => _menu(context, d.globalPosition),
          onLongPressStart: (d) {
            HapticFeedback.mediumImpact();
            _menu(context, d.globalPosition);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FlyingCover(
                book: book,
                child: BookCover(book: book),
              ),
              const SizedBox(height: 6),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, height: 1.2, fontWeight: FontWeight.w600),
              ),
              if (book.author != null)
                Text(
                  book.author!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Graphite.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Спросить и убрать книгу из библиотеки. Вернёт `true`, если убрали.
Future<bool> removeBook(BuildContext context, Book book) async {
  final library = LibraryScope.of(context);
  final ok = await confirm(
    context,
    title: 'Убрать книгу?',
    text: '«${book.title}» пропадёт из библиотеки вместе с главами. Файл книги на диске останется.',
    action: 'Убрать',
  );
  if (!ok) return false;
  await library.store.delete(book.id);
  return true;
}
