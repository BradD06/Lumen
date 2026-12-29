import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart' show ReadShare;
import 'package:material_ui/material_ui.dart';

import '../library/book_actions.dart';
import '../library/book_cover.dart';
import '../library/book_editor.dart' show editIcon;
import '../library/book_editor_parts.dart' show plusIcon;
import '../library/book_editor_world.dart' show removeWorld;
import '../library/bookmark.dart';
import '../library/book_infos.dart';
import '../library/book_transitions.dart';
import '../library/bookcase.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../reading/reader_controls.dart' show Segments;
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../shelves/book_groups.dart';
import '../shelves/decorate_screen.dart';
import '../theme/graphite.dart';
import 'book_screen.dart';
import 'catalog_screen.dart' show SearchPill;
import 'home_screen.dart' show leftLabel;
import 'tab_page.dart';

/// Переход к «Украсить полку»: экран проявляется.
Route<void> decorateRoute() => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 320),
  reverseTransitionDuration: const Duration(milliseconds: 240),
  pageBuilder: (_, _, _) => const DecorateScreen(),
  transitionsBuilder: (_, animation, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: child,
  ),
);

/// Кружок «Поиск» в шапке: открыть поиск с полем в фокусе.
final librarySearchRequests = ValueNotifier<int>(0);

/// Открыта сама библиотека, а не её раздел: тогда в углу есть «Поиск».
final libraryAtRoot = ValueNotifier<bool>(true);

/// Что показывает библиотека: свои книги, поиск, авторы, книги автора, дочитанные; подборки,
/// жанры, циклы или миры списком ([groups]) и книги одной группы ([group]).
enum _Section { root, search, authors, author, finished, groups, group }

/// Открытый раздел; [name] — автор, название группы или id мира, [kind] — вид группы.
typedef _Place = ({_Section section, String? name, BookGroupKind? kind});

extension on BookGroupKind {
  String get title => switch (this) {
    BookGroupKind.series => 'Циклы',
    BookGroupKind.world => 'Миры',
    BookGroupKind.genre => 'Жанры и теги',
    BookGroupKind.collection => 'Подборки',
  };
}

/// Вкладка «Библиотека» (Брэд, 23.12.2026): то, что добавил читатель. Все книги подряд
/// на полках с украшениями, список или карточки. Раздел («Авторы», поиск) открывается на том же месте, сверху
/// «‹ Библиотека» — назад.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Stream<List<Book>>? _books;
  Library? _library;

  /// Открытые разделы друг за другом; пусто — сама библиотека.
  final _path = <_Place>[];

  /// Дослушанные книги (по месту чтения), считаются при смене списка книг.
  Future<Set<String>>? _finished;
  List<Book>? _finishedFor;

  /// Сколько прочитано в начатых книгах.
  Future<Map<String, ReadShare>>? _shares;

  @override
  void initState() {
    super.initState();
    libraryAtRoot.value = true;
    librarySearchRequests.addListener(_openSearch);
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
    librarySearchRequests.removeListener(_openSearch);
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _openSearch() {
    if (!mounted) return;
    _search.clear();
    _path.clear();
    _open(_Section.search);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _open(_Section section, {String? name, BookGroupKind? kind}) {
    setState(() => _path.add((section: section, name: name, kind: kind)));
    libraryAtRoot.value = false;
  }

  void _openGroup(BookGroup group) =>
      _open(_Section.group, name: group.id ?? group.name, kind: group.kind);

  void _back() {
    if (_path.isEmpty) return;
    setState(_path.removeLast);
    libraryAtRoot.value = _path.isEmpty;
  }

  /// Раздел, куда ведёт «‹», для подписи над заголовком.
  String get _backLabel => switch (_path.length < 2 ? null : _path[_path.length - 2]) {
    null => '‹ Библиотека',
    (section: _Section.search, name: _, kind: _) => '‹ Поиск',
    (section: _Section.authors, name: _, kind: _) => '‹ Авторы',
    (section: _, name: _, :final kind) => '‹ ${kind?.title ?? 'Библиотека'}',
  };

  /// Изменить открытую группу у всех её книг; переименовали — страница идёт за названием.
  Future<void> _editGroup(BookGroup group) async {
    final done = await showGroupSheet(context, group.kind, name: group.id ?? group.name);
    if (done == null || !mounted) return;
    final (name,) = done;
    if (name == null) return _back();
    setState(() => _path.last = (section: _Section.group, name: name, kind: group.kind));
  }

  Future<void> _newGroup(BookGroupKind kind) async {
    final done = await showGroupSheet(context, kind);
    if (done case (final String name,) when mounted) {
      _open(_Section.group, name: name, kind: kind);
    }
  }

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

  /// Полки, список или карточки; выбор запоминается.
  LibraryView get _view =>
      LibraryView.parse(NarrationScope.read(context).prefs.getString('library.view'));

  void _setView(LibraryView view) {
    NarrationScope.read(context).prefs.setString('library.view', view.key);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Book>>(
      stream: _books,
      builder: (context, snapshot) {
        final books = snapshot.data;
        if (books == null) return const SizedBox.shrink();
        if (!identical(_finishedFor, books)) {
          _finishedFor = books;
          _finished = _findFinished(books);
          _shares = _library!.store.readShares();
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

  /// Библиотека остаётся под открытым разделом: по «‹ Библиотека» она на том же месте
  /// прокрутки, и полки не загружаются заново.
  Widget _page(List<Book> books, Set<String> finished) {
    final root = _path.isEmpty;
    return FutureBuilder<Map<String, ReadShare>>(
      future: _shares,
      builder: (context, shares) => _ReadScope(
        shares: shares.data ?? const {},
        finished: finished,
        child: CoverProgress(
          done: {
            for (final MapEntry(:key, :value)
                in (shares.data ?? const <String, ReadShare>{}).entries)
              if (value.done > 0) key: math.min(value.done, .99),
            for (final id in finished) id: 1,
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: !root,
                child: HeroMode(
                  enabled: root,
                  child: TickerMode(enabled: root, child: _root(books, finished)),
                ),
              ),
              if (!root) _sectionPage(books, finished),
            ],
          ),
        ),
      ),
    );
  }

  Widget _root(List<Book> books, Set<String> finished) {
    final view = _view;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final views = Segments<LibraryView>(
      big: true,
      values: [for (final v in LibraryView.values) (v, v.label)],
      value: view,
      onChanged: _setView,
    );
    final sorted = [...books]
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    final groups = {for (final k in BookGroupKind.values) k: groupsOf(context, k, books)};
    final chips = [
      ...groups[BookGroupKind.collection]!,
      ...groups[BookGroupKind.world]!.where((g) => g.books.isNotEmpty),
      ...groups[BookGroupKind.genre]!,
    ];
    return TabPage(
      key: const PageStorageKey('library'),
      title: 'Библиотека',
      trailing: Row(
        spacing: 12,
        children: [
          if (wide) SizedBox(width: 380, child: views),
          if (books.isNotEmpty && view == LibraryView.shelves)
            GlassIconButton(
              icon: _brush,
              label: 'Украсить полку',
              onPressed: () => Navigator.of(context).push(decorateRoute()),
            ),
        ],
      ),
      children: [
        if (!wide) views,
        if (chips.isNotEmpty) GroupChips(groups: chips, onTap: _openGroup),
        if (books.isEmpty)
          EmptyCard(
            iconPath: Icons24.books,
            title: 'Здесь будут ваши книги',
            text: 'Добавьте файл книги или возьмите готовую в каталоге.',
            action: 'Добавить книгу',
            onAction: () => TabSwitcher.of(context)(AppTab.add),
          )
        else
          switch (view) {
            LibraryView.shelves => const FullWidth(child: LibraryBookcase()),
            LibraryView.list => _BookList(books: sorted),
            LibraryView.cards => _BookGrid(books: sorted),
          },
        if (books.isNotEmpty)
          _Rows(
            rows: [
              (Icons24.person, 'Авторы', _authorsOf(books).length, () => _open(_Section.authors)),
              for (final kind in const [
                BookGroupKind.collection,
                BookGroupKind.genre,
                BookGroupKind.series,
                BookGroupKind.world,
              ])
                (
                  GroupChips.iconOf(kind),
                  kind.title,
                  groups[kind]!.length,
                  () => _open(_Section.groups, kind: kind),
                ),
              (Icons24.check, 'Дочитаны', finished.length, () => _open(_Section.finished)),
            ],
          ),
      ],
    );
  }

  static const _brush = 'M14 4l6 6-8 8H6v-6zM4 21h16';

  Widget _sectionPage(List<Book> books, Set<String> finished) {
    final (:section, :name, :kind) = _path.last;
    final authors = _authorsOf(books);
    switch (section) {
      case _Section.authors:
        return TabPage(
          key: const PageStorageKey('authors'),
          title: 'Авторы',
          overline: '‹ Библиотека',
          onOverline: _back,
          children: [
            SettingsGroup(
              rows: [
                for (final (i, (name, count)) in authors.indexed)
                  SettingsRow(
                    label: name,
                    value: '$count',
                    last: i == authors.length - 1,
                    onTap: () => _open(_Section.author, name: name),
                  ),
              ],
            ),
          ],
        );
      case _Section.author:
        return TabPage(
          key: PageStorageKey('author-$name'),
          title: name ?? '',
          overline: _backLabel,
          onOverline: _back,
          children: [
            _BookGrid(
              books: [
                for (final b in books)
                  if (_authorOf(b) == name) b,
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
          key: const PageStorageKey('finished'),
          title: 'Дочитаны',
          overline: '‹ Библиотека',
          onOverline: _back,
          children: [
            if (done.isEmpty)
              Padding(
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
      case _Section.search:
        final infos = BookInfosScope.maybeOf(context);
        final query = _search.text;
        final found = [
          for (final b in books)
            if (bookMatches(b, infos?.of(b.id), query, worlds: infos?.worlds ?? const [])) b,
        ];
        final groups = [
          for (final k in BookGroupKind.values)
            for (final g in groupsOf(context, k, books))
              if (query.trim().isNotEmpty && labelKey(g.name).contains(labelKey(query))) g,
        ];
        return TabPage(
          key: const PageStorageKey('search'),
          title: 'Поиск',
          overline: _backLabel,
          onOverline: _back,
          children: [
            SearchPill(
              controller: _search,
              focus: _searchFocus,
              hint: 'Название, автор, цикл, мир, жанр',
            ),
            if (groups.isNotEmpty)
              GroupChips(groups: groups.take(8).toList(), onTap: _openGroup, wrap: true),
            if (found.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'Ничего не нашлось',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Graphite.textMuted),
                ),
              )
            else
              _asChosen(found),
          ],
        );
      case _Section.groups:
        final groups = groupsOf(context, kind!, books);
        return TabPage(
          key: PageStorageKey('groups-${kind.name}'),
          title: kind.title,
          overline: _backLabel,
          onOverline: _back,
          trailing: GlassIconButton(
            icon: plusIcon,
            label: switch (kind) {
              BookGroupKind.series => 'Новый цикл',
              BookGroupKind.world => 'Новый мир',
              BookGroupKind.genre => 'Новый жанр',
              BookGroupKind.collection => 'Новая подборка',
            },
            onPressed: () => _newGroup(kind),
          ),
          children: [
            if (groups.isEmpty)
              EmptyCard(
                iconPath: GroupChips.iconOf(kind),
                title: switch (kind) {
                  BookGroupKind.series => 'Циклов пока нет',
                  BookGroupKind.world => 'Миров пока нет',
                  BookGroupKind.genre => 'Жанров пока нет',
                  BookGroupKind.collection => 'Подборок пока нет',
                },
                text: switch (kind) {
                  BookGroupKind.series =>
                    'Соберите книги одного цикла: на полке они встанут рядом, по номерам.',
                  BookGroupKind.world => 'Соедините циклы и книги об одном мире: на полке они встанут рядом, в вашем порядке.',
                  BookGroupKind.genre => 'Придумайте свой жанр и отметьте его книги.',
                  BookGroupKind.collection =>
                    'Соберите книги по любому поводу: на отпуск, для детей, перечитать.',
                },
                action: 'Создать',
                onAction: () => _newGroup(kind),
              )
            else
              SettingsGroup(
                rows: [
                  for (final (i, g) in groups.indexed)
                    SettingsRow(
                      label: g.name,
                      value: '${g.books.length}',
                      last: i == groups.length - 1,
                      onTap: () => _openGroup(g),
                      onDelete: g.id == null
                          ? null
                          : () => removeWorld(context, _library!.store, id: g.id!, title: g.name),
                    ),
                ],
              ),
          ],
        );
      case _Section.group:
        final group = groupsOf(context, kind!, books).firstWhere(
          (g) => g.key == (g.id == null ? labelKey(name!) : name),
          orElse: () => BookGroup(kind, kind == BookGroupKind.world ? 'Мир' : name!, const []),
        );
        final byId = {for (final b in books) b.id: b};
        return TabPage(
          key: PageStorageKey('group-${kind.name}-$name'),
          title: group.name,
          overline: _backLabel,
          onOverline: _back,
          trailing: GlassIconButton(
            icon: editIcon,
            label: switch (kind) {
              BookGroupKind.series => 'Изменить весь цикл',
              BookGroupKind.world => 'Изменить мир',
              BookGroupKind.genre => 'Изменить жанр',
              BookGroupKind.collection => 'Изменить подборку',
            },
            onPressed: () => _editGroup(group),
          ),
          children: [
            if (group.books.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'Здесь больше нет книг',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Graphite.textMuted),
                ),
              )
            else
              _asChosen([for (final id in group.books) byId[id]!]),
          ],
        );
      case _Section.root:
        return const SizedBox.shrink();
    }
  }

  /// Книги тем видом, который выбран в библиотеке: полкой, списком или карточками.
  Widget _asChosen(List<Book> books) => switch (_view) {
    LibraryView.shelves => FullWidth(child: LibraryBookcase(only: {for (final b in books) b.id})),
    LibraryView.list => _BookList(books: books),
    LibraryView.cards => _BookGrid(books: books),
  };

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
                height: 56,
                decoration: BoxDecoration(
                  border: i == rows.length - 1
                      ? null
                      : Border(bottom: BorderSide(color: Graphite.line)),
                ),
                child: Row(
                  spacing: 16,
                  children: [
                    LineIcon(icon, size: 22),
                    Expanded(child: Text(label, style: const TextStyle(fontSize: 19))),
                    Text('$count', style: TextStyle(fontSize: 15, color: Graphite.textFaint)),
                    LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
                  ],
                ),
              ),
            ),
          ),
      ],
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
        // Телефон — 2 колонки, планшет — 4, компьютер — 8 (макет «Экран»), шире — больше.
        final width = constraints.maxWidth;
        final columns = width >= 960
            ? math.max(8, width ~/ 170)
            : (width >= 700 ? 6 : (width >= 500 ? 4 : 2));
        const gap = 14.0;
        return GridView.builder(
          shrinkWrap: true,
          // Без своего отступа: иначе сетка добавляет сверху высоту «чёлки» iPhone.
          // Сверху место закладкам первого ряда.
          padding: const EdgeInsets.only(top: 14),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: gap,
            mainAxisSpacing: 26,
            // Обложка 2:3, две строки названия, статус и полоса.
            mainAxisExtent:
                (width - gap * (columns - 1)) / columns * 1.5 +
                26 +
                MediaQuery.textScalerOf(context).scale(56),
          ),
          itemCount: books.length,
          itemBuilder: (context, i) => BookTile(book: books[i]),
        );
      },
    );
  }
}

/// Книга в сетке: обложка, название, сколько осталось. Нажатие — книга вылетает к вам обложкой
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
              const SizedBox(height: 9),
              Text(
                book.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, height: 1.2, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              _ReadStatusLine(book: book, size: 13),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Список»: строка на книгу — маленькая обложка, название, сколько осталось. Нажатие —
/// та же сцена книги, что в «Обложках» и на полке (Брэд, 17.12.2026).
class _BookList extends StatelessWidget {
  const _BookList({required this.books});

  final List<Book> books;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, book) in books.indexed)
        _BookListRow(key: ValueKey(book.id), book: book, last: i == books.length - 1),
    ],
  );
}

class _BookListRow extends StatefulWidget {
  const _BookListRow({super.key, required this.book, required this.last});

  final Book book;
  final bool last;

  @override
  State<_BookListRow> createState() => _BookListRowState();
}

class _BookListRowState extends State<_BookListRow> {
  final _cover = GlobalKey();
  var _lifted = false;

  Book get book => widget.book;

  Future<void> _stage() async {
    final box = _cover.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    setState(() => _lifted = true);
    await showBookActions(
      context,
      book: book,
      from: box.localToGlobal(Offset.zero) & box.size,
      open: (mode) => Navigator.of(context).push(bookRoute(book, mode: mode)),
      onClosed: () {
        if (mounted) setState(() => _lifted = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _stage,
      onSecondaryTap: _stage,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        _stage();
      },
      child: Container(
        // Сверху больше: там закладка.
        padding: const EdgeInsets.only(top: 16, bottom: 10),
        decoration: BoxDecoration(
          border: widget.last ? null : Border(bottom: BorderSide(color: Graphite.line)),
        ),
        child: Row(
          spacing: 14,
          children: [
            // Обложка рисуется в обычном размере и уменьшается целиком, чтобы
            // надпись нарисованной обложки не ломалась.
            Opacity(
              opacity: _lifted ? 0 : 1,
              child: Bookmarked(
                done: CoverProgress.of(context, book.id),
                child: SizedBox(
                  key: _cover,
                  width: 52,
                  height: 78,
                  child: FittedBox(
                    child: SizedBox(
                      width: 100,
                      height: 150,
                      child: BookCover(book: book, radius: 11, done: 0),
                    ),
                  ),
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
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  _ReadStatusLine(book: book, size: 14),
                ],
              ),
            ),
            LineIcon(Icons24.more, size: 18, color: Graphite.textMuted),
          ],
        ),
      ),
    ),
  );
}

/// Что прочитано: общие для списка и карточек сведения.
class _ReadScope extends InheritedWidget {
  const _ReadScope({required this.shares, required this.finished, required super.child});

  final Map<String, ReadShare> shares;
  final Set<String> finished;

  static _ReadScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ReadScope>()!;

  @override
  bool updateShouldNotify(_ReadScope old) => shares != old.shares || finished != old.finished;
}

/// «Осталось 52 минуты»; у дочитанной книги — «Дочитана».
class _ReadStatusLine extends StatelessWidget {
  const _ReadStatusLine({required this.book, required this.size});

  final Book book;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scope = _ReadScope.of(context);
    final finished = scope.finished.contains(book.id);
    final share = finished ? null : scope.shares[book.id];
    final status = finished
        ? 'Дочитана'
        : share == null
        ? book.author ?? 'Не начата'
        : leftLabel(Duration(minutes: (share.total * (1 - share.done) / 900).ceil()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          status,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: size, color: Graphite.textMuted),
        ),
      ],
    );
  }
}
