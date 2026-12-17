import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_actions.dart';
import '../library/book_cover.dart';
import '../library/book_infos.dart';
import '../library/book_transitions.dart';
import '../library/bookcase.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../shelves/shelf_screen.dart';
import '../shelves/shelf_sheets.dart';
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
          // Фокус остаётся у окна, иначе ⌘1…⌘4 перестают работать.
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

  /// Дочитанные по месту чтения, поправленные своим статусом книги (Брэд, 16.12.2026).
  Set<String> _withStatus(List<Book> books, Set<String> byPlace) {
    final infos = BookInfosScope.maybeOf(context);
    if (infos == null) return byPlace;
    return {
      for (final b in books)
        if (infos.finished(b.id, byPlace: byPlace.contains(b.id))) b.id,
    };
  }

  /// Дочитанные и дослушанные книги (место чтения в конце последней главы).
  Future<Set<String>> _findFinished(List<Book> books) => _library!.store.finishedBooks();

  /// Вид библиотеки (кнопка справа от заголовка); выбор запоминается, сначала — шкаф.
  LibraryView get _view =>
      LibraryView.parse(NarrationScope.read(context).prefs.getString('library.view'));

  void _setView(LibraryView view) {
    NarrationScope.read(context).prefs.setString('library.view', view.key);
    setState(() {});
  }

  /// Названия над полками в шкафу; выключаются в меню вида.
  bool get _shelfTitles =>
      NarrationScope.read(context).prefs.getString('library.shelfTitles') != 'off';

  Future<void> _pickView(Offset at) async {
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final current = _view;
    final titles = _shelfTitles;
    final choice = await showMenu<Object>(
      context: context,
      color: const Color(0xF2202028),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      position: RelativeRect.fromRect(at & const Size(1, 1), Offset.zero & overlay.size),
      items: [
        for (final v in LibraryView.values)
          PopupMenuItem(
            value: v,
            child: Row(
              spacing: 14,
              children: [
                SizedBox(
                  width: 18,
                  child: v == current ? const LineIcon(Icons24.check, size: 16) : null,
                ),
                Expanded(child: Text(v.label, style: const TextStyle(fontSize: 16))),
                LineIcon(v.icon, size: 18),
              ],
            ),
          ),
        if (current == LibraryView.bookcase) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: 'titles',
            child: Row(
              spacing: 14,
              children: [
                SizedBox(width: 18, child: titles ? const LineIcon(Icons24.check, size: 16) : null),
                const Expanded(child: Text('Названия полок', style: TextStyle(fontSize: 16))),
              ],
            ),
          ),
        ],
      ],
    );
    if (!mounted) return;
    if (choice is LibraryView) _setView(choice);
    if (choice == 'titles') {
      NarrationScope.read(context).prefs.setString('library.shelfTitles', titles ? 'off' : 'on');
      setState(() {});
    }
  }

  void _openShelf(String id) => Navigator.of(context).push(shelfRoute(id));

  Future<void> _newShelf() async {
    final shelf = await showNewShelf(context);
    if (shelf != null && mounted) _openShelf(shelf.id);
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
            builder: (context, _) => _page(books, _withStatus(books, done.data ?? const {})),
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
    final view = _view;
    final searching = query.trim().isNotEmpty;
    return TabPage(
      title: 'Библиотека',
      // «Новая полка» — рядом с кнопкой вида, в шкафу (Брэд, 15.12.2026).
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          if (view == LibraryView.bookcase && !searching)
            GlassIconButton(icon: Icons24.newShelf, label: 'Новая полка', onPressed: _newShelf),
          Builder(
            builder: (button) => GlassIconButton(
              icon: view.icon,
              label: 'Вид библиотеки: ${view.label}',
              onPressed: () {
                final box = button.findRenderObject()! as RenderBox;
                _pickView(box.localToGlobal(box.size.bottomRight(Offset.zero)));
              },
            ),
          ),
        ],
      ),
      children: [
        _SearchField(controller: _search, focus: _searchFocus),
        if (searching) ...[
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
        ] else
          switch (view) {
            LibraryView.bookcase => LibraryBookcase(titles: _shelfTitles, onOpenShelf: _openShelf),
            LibraryView.covers => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 22,
              children: [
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
            ),
            LibraryView.list => _BookList(
              books: [...books]
                ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase())),
            ),
          },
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

/// Книга в сетке: обложка, название, автор. Нажатие — книга вылетает к вам обложкой
/// с кнопками, как на полке (Брэд, 17.12.2026); двойное нажатие на компьютере и
/// «Читать» на сцене открывают текст с места чтения.
class BookTile extends StatefulWidget {
  const BookTile({super.key, required this.book});

  final Book book;

  @override
  State<BookTile> createState() => _BookTileState();
}

class _BookTileState extends State<BookTile> {
  final _cover = GlobalKey();

  /// Книга сейчас на сцене: на её месте пусто.
  var _lifted = false;

  Book get book => widget.book;

  void _open([BookMode? mode]) => Navigator.of(context).push(bookRoute(book, mode: mode));

  Future<void> _stage() async {
    final box = _cover.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _lifted = true);
    await showBookActions(
      context,
      book: book,
      from: rect,
      open: _open,
      onClosed: () {
        if (mounted) setState(() => _lifted = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
      excludeSemantics: true,
      child: FocusRing(
        radius: 14,
        onActivate: _stage,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _stage,
          onSecondaryTap: _stage,
          onLongPress: () {
            HapticFeedback.mediumImpact();
            _stage();
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Opacity(
                opacity: _lifted ? 0 : 1,
                child: FlyingCover(
                  book: book,
                  child: KeyedSubtree(
                    key: _cover,
                    child: BookCover(book: book),
                  ),
                ),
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

/// Меню книги в «Списке» (правая кнопка или долгое нажатие): те же кнопки, что
/// на сцене; «Удалить из библиотеки» отдельно, в самом низу.
Future<void> showBookMenu(BuildContext context, Book book, Offset position) async {
  void open(BookMode mode) => Navigator.of(context).push(bookRoute(book, mode: mode));
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final choice = await showMenu<String>(
    context: context,
    color: const Color(0xF2202028),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    position: RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size),
    // Значок справа от подписи, как в меню Apple Music (Брэд, 02.12.2026).
    items: [
      for (final (id, label, icon) in bookStageActions) _bookMenuItem(id, label, icon),
      const PopupMenuDivider(),
      _bookMenuItem(bookActionDelete.$1, bookActionDelete.$2, bookActionDelete.$3, danger: true),
    ],
  );
  if (!context.mounted) return;
  await runBookAction(context, book, choice, open: open);
}

PopupMenuItem<String> _bookMenuItem(
  String value,
  String label,
  String icon, {
  bool danger = false,
}) => PopupMenuItem(
  value: value,
  child: Row(
    spacing: 24,
    children: [
      Expanded(
        child: Text(label, style: TextStyle(fontSize: 16, color: danger ? Graphite.danger : null)),
      ),
      LineIcon(icon, size: 18, color: danger ? Graphite.danger : Graphite.text),
    ],
  ),
);

/// «Список»: строка на книгу — маленькая обложка, название, автор; как у сетки,
/// нажатие открывает книгу, долгое нажатие — меню.
class _BookList extends StatelessWidget {
  const _BookList({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, book) in books.indexed)
        Semantics(
          button: true,
          label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).push(bookRoute(book)),
            onSecondaryTapUp: (d) => showBookMenu(context, book, d.globalPosition),
            onLongPressStart: (d) {
              HapticFeedback.mediumImpact();
              showBookMenu(context, book, d.globalPosition);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: i == books.length - 1
                    ? null
                    : const Border(bottom: BorderSide(color: Graphite.line)),
              ),
              child: Row(
                spacing: 14,
                children: [
                  // Обложка рисуется в обычном размере и уменьшается целиком, чтобы
                  // надпись нарисованной обложки не ломалась.
                  SizedBox(
                    width: 44,
                    height: 66,
                    child: FittedBox(
                      child: SizedBox(
                        width: 100,
                        height: 150,
                        child: BookCover(book: book, radius: 12),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          book.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                        ),
                        if (book.author != null)
                          Text(
                            book.author!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, color: Graphite.textMuted),
                          ),
                      ],
                    ),
                  ),
                  const LineIcon(Icons24.more, size: 18, color: Graphite.textFaint),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}
