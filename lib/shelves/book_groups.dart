import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_editor_parts.dart';
import '../library/book_editor_world.dart' show showWorldSheet;
import '../library/book_infos.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'shelf_sheets.dart' show CheckRow;

// Циклы, жанры и подборки сразу для многих книг (Брэд, 29.12.2026).

/// Значок подборки: закладка.
const collectionIcon = 'M7 4h10v16l-5-4-5 4z';

/// Значок цикла: книги стопкой.
const seriesIcon = 'M4 6h16v4H4zM6 10h12v4H6zM4 14h16v5H4z';

/// Значок жанра: ярлык.
const genreIcon = 'M4 4h8l8 8-8 8-8-8zM8.5 8.5h.01';

/// Значок мира: планета с кольцом.
const worldIcon =
    'M12 6a6 6 0 1 0 0 12 6 6 0 0 0 0-12zM6.5 14.5C3.5 16.3 2 18 2.6 18.9c.9 1.4 6-.4 11.4-3.9'
    's9-7.4 8.1-8.8c-.5-.9-2.6-.5-5.4.6';

/// Окно «весь цикл», «жанр» или «подборка»: название и какие книги в ней, у цикла — ещё и
/// номера; у мира своё — циклы и книги по порядку. [name] — название (у мира id), `null` — новая.
/// Сохраняет само и вернёт `(название или id мира,)`; `(null,)` — убрали,
/// `null` — закрыли без изменений.
Future<(String?,)?> showGroupSheet(BuildContext context, BookGroupKind kind, {String? name}) async {
  final store = LibraryScope.of(context).store;
  final library = await store.watchBooks().first;
  final infos = await store.watchInfos().first;
  if (kind == BookGroupKind.world) {
    final worlds = await store.watchWorlds().first;
    if (!context.mounted) return null;
    return showWorldSheet(
      context,
      store: store,
      world: worlds.where((w) => w.id == name).firstOrNull,
      titles: {for (final b in library) b.id: b.title},
      infos: infos,
    );
  }
  if (!context.mounted) return null;
  return showGlassDialog<(String?,)>(
    context,
    maxWidth: 520,
    maxHeight: 780,
    builder: (_) =>
        _GroupSheet(store: store, kind: kind, name: name, library: library, infos: infos),
  );
}

class _GroupSheet extends StatefulWidget {
  const _GroupSheet({
    required this.store,
    required this.kind,
    required this.name,
    required this.library,
    required this.infos,
  });

  final BookStore store;
  final BookGroupKind kind;
  final String? name;
  final List<Book> library;
  final Map<String, BookInfo> infos;

  @override
  State<_GroupSheet> createState() => _GroupSheetState();
}

class _GroupSheetState extends State<_GroupSheet> {
  /// Свой тег показываем без решётки, она вернётся при сохранении.
  late final _tag = widget.kind == BookGroupKind.genre && (widget.name?.startsWith('#') ?? false);
  late final _name = TextEditingController(
    text: _tag ? widget.name!.substring(1).trim() : widget.name ?? '',
  );
  final _find = TextEditingController();
  final _numbers = <String, TextEditingController>{};
  late final Set<String> _picked;

  /// Сначала книги группы, потом остальные по названию; порядок не прыгает от галочек.
  late final List<Book> _books;

  bool get _series => widget.kind == BookGroupKind.series;

  /// Готовый жанр не переименовать: можно только выбрать книги.
  bool get _fixed => widget.kind == BookGroupKind.genre && genres.contains(widget.name);

  @override
  void initState() {
    super.initState();
    final key = widget.name == null ? null : labelKey(widget.name!);
    final mine = [
      for (final g in bookGroups(widget.kind, widget.library, widget.infos))
        if (labelKey(g.name) == key) ...g.books,
    ];
    _picked = mine.toSet();
    final byId = {for (final b in widget.library) b.id: b};
    _books = [
      for (final id in mine) byId[id]!,
      ...widget.library.where((b) => !_picked.contains(b.id)).toList()
        ..sort((a, b) => labelKey(a.title).compareTo(labelKey(b.title))),
    ];
    for (final id in mine) {
      _numbers[id] = TextEditingController(text: widget.infos[id]?.seriesNumberText ?? '');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _find.dispose();
    for (final c in _numbers.values) {
      c.dispose();
    }
    super.dispose();
  }

  double? _numberOf(String id) =>
      double.tryParse((_numbers[id]?.text ?? '').trim().replaceAll(',', '.'));

  void _toggle(String id) => setState(() {
    if (_picked.remove(id)) return;
    if (_series && _numbers[id] == null) {
      // Новая книга цикла — следующая по номеру.
      final last = _picked.map(_numberOf).nonNulls.fold(0.0, (m, n) => n > m ? n : m);
      _numbers[id] = TextEditingController(text: '${last.floor() + 1}');
    }
    _picked.add(id);
  });

  Future<void> _save() async {
    var name = _fixed ? widget.name! : _name.text.trim();
    if (_tag && !name.startsWith('#')) name = '# $name';
    await _write(name);
  }

  Future<void> _write(String? to) async {
    final changed = regroup(
      widget.kind,
      await widget.store.watchInfos().first,
      from: widget.name,
      to: to,
      books: to == null ? const {} : _picked,
      numbers: _series ? {for (final id in _picked) id: _numberOf(id)} : const {},
    );
    final from = widget.name;
    if (_series && from != null && (to == null || labelKey(to) != labelKey(from))) {
      for (final w in renameInWorlds(await widget.store.watchWorlds().first, from, to)) {
        await (w.parts.isEmpty ? widget.store.deleteWorld(w.id) : widget.store.saveWorld(w));
      }
    }
    for (final MapEntry(key: id, value: info) in changed.entries) {
      await widget.store.saveInfo(id, info);
    }
    if (mounted) Navigator.of(context).pop((to,));
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: switch (widget.kind) {
        BookGroupKind.series => 'Убрать цикл?',
        BookGroupKind.genre => _tag ? 'Убрать тег?' : 'Убрать жанр?',
        BookGroupKind.collection || BookGroupKind.world => 'Удалить подборку?',
      },
      text: _series
          ? 'Книги останутся в библиотеке, но уже без цикла и номеров.'
          : 'Книги останутся в библиотеке.',
      action: widget.kind == BookGroupKind.collection ? 'Удалить' : 'Убрать',
    );
    if (ok) await _write(null);
  }

  (String, String, String) get _words => switch (widget.kind) {
    BookGroupKind.series => ('Новый цикл', 'Весь цикл', 'например, Дюна'),
    BookGroupKind.genre => ('Новый жанр', _tag ? 'Тег' : 'Жанр', 'например, Космоопера'),
    BookGroupKind.collection ||
    BookGroupKind.world => ('Новая подборка', 'Подборка', 'например, На отпуск'),
  };

  String? get _note => switch (widget.kind) {
    BookGroupKind.series => 'Название и номера поменяются сразу у всех его книг',
    BookGroupKind.genre => 'Отметьте книги этого ${_tag ? 'тега' : 'жанра'}',
    BookGroupKind.collection ||
    BookGroupKind.world => 'Книги с полки никуда не уходят, одна книга может быть в разных',
  };

  @override
  Widget build(BuildContext context) {
    final (fresh, old, hint) = _words;
    final query = _find.text;
    final shown = [
      for (final b in _books)
        if (bookMatches(b, null, query)) b,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SheetTitle(
            widget.name == null
                ? fresh
                : _fixed
                ? widget.name!
                : old,
            note: _note,
          ),
          if (!_fixed) EditField(label: 'Название', controller: _name, hint: hint),
          if (_books.length > 10)
            TextField(
              controller: _find,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 16),
              cursorColor: Graphite.text,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Найти книгу',
                hintStyle: TextStyle(color: Graphite.textFaint),
                prefixIcon: Padding(
                  padding: const EdgeInsets.all(12),
                  child: LineIcon(Icons24.search, size: 18, color: Graphite.textFaint),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Graphite.glassBorder),
                ),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Graphite.text)),
              ),
            ),
          Flexible(
            child: Material(
              type: MaterialType.transparency,
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: shown.length,
                itemBuilder: (_, i) => _row(shown[i]),
              ),
            ),
          ),
          Row(
            spacing: 10,
            children: [
              if (widget.name != null)
                Expanded(
                  child: QuietButton(
                    label: widget.kind == BookGroupKind.collection ? 'Удалить' : 'Убрать',
                    onPressed: _delete,
                  ),
                ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _name,
                  builder: (_, _) {
                    final named = _fixed || _name.text.trim().isNotEmpty;
                    return AccentButton(
                      label: _picked.isEmpty ? 'Выберите книги' : 'Готово · ${_picked.length}',
                      onPressed: named && _picked.isNotEmpty ? _save : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(Book book) {
    final inside = _picked.contains(book.id);
    final other = widget.infos[book.id]?.series.trim() ?? '';
    // Книга из другого цикла перейдёт сюда: предупреждаем.
    final from =
        _series &&
            other.isNotEmpty &&
            (widget.name == null || labelKey(other) != labelKey(widget.name!))
        ? 'Сейчас в цикле «$other»'
        : null;
    return Semantics(
      key: ValueKey(book.id),
      container: true,
      checked: inside,
      child: InkWell(
        onTap: () => _toggle(book.id),
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            spacing: 12,
            children: [
              Container(
                width: 24,
                height: 24,
                margin: const EdgeInsets.only(left: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: inside ? Graphite.accent : null,
                  border: inside ? null : Border.all(color: Graphite.textFaint, width: 1.5),
                ),
                child: inside
                    ? Center(child: LineIcon(Icons24.check, size: 14, color: Graphite.onAccent))
                    : null,
              ),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                    if (from ?? book.author case final note?)
                      Text(
                        note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: Graphite.textFaint),
                      ),
                  ],
                ),
              ),
              if (_series && inside)
                SizedBox(
                  width: 58,
                  child: TextField(
                    controller: _numbers[book.id],
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    cursorColor: Graphite.text,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: '№',
                      hintStyle: TextStyle(color: Graphite.textFaint),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      filled: true,
                      fillColor: Graphite.hairlineFill,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Подборки одной книги; вернёт новый список или `null` (отмена). [used] — все подборки.
Future<List<String>?> pickCollections(
  BuildContext context,
  List<String> current,
  List<String> used,
) => showGlassDialog<List<String>>(
  context,
  maxWidth: 440,
  maxHeight: 640,
  builder: (_) => _CollectionsSheet(current: current, used: used),
);

class _CollectionsSheet extends StatefulWidget {
  const _CollectionsSheet({required this.current, required this.used});

  final List<String> current;
  final List<String> used;

  @override
  State<_CollectionsSheet> createState() => _CollectionsSheetState();
}

class _CollectionsSheetState extends State<_CollectionsSheet> {
  late final _picked = [...widget.current];
  late final _all = [
    ...widget.used,
    for (final c in widget.current)
      if (!widget.used.contains(c)) c,
  ];
  final _fresh = TextEditingController();

  @override
  void dispose() {
    _fresh.dispose();
    super.dispose();
  }

  void _add() {
    final name = _fresh.text.trim();
    if (name.isEmpty) return;
    final known = _all.where((c) => labelKey(c) == labelKey(name)).firstOrNull ?? name;
    if (!_all.contains(known)) _all.add(known);
    if (!_picked.contains(known)) _picked.add(known);
    _fresh.clear();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const SheetTitle('Подборки', note: 'Книга может быть сразу в нескольких'),
        if (_all.isNotEmpty)
          Flexible(
            child: Material(
              type: MaterialType.transparency,
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final c in _all)
                    CheckRow(
                      label: c,
                      checked: _picked.contains(c),
                      onTap: () => setState(() {
                        if (!_picked.remove(c)) _picked.add(c);
                      }),
                    ),
                ],
              ),
            ),
          ),
        EditField(label: 'Новая подборка', controller: _fresh, hint: 'например, На отпуск'),
        AccentButton(
          label: 'Готово',
          onPressed: () {
            // Название в поле — тоже подборка: отдельная кнопка «Создать» не нужна.
            _add();
            Navigator.of(context).pop(_picked);
          },
        ),
      ],
    ),
  );
}

/// Подборки, жанры и циклы кнопками в ряд: быстрый переход из библиотеки и из поиска.
class GroupChips extends StatelessWidget {
  const GroupChips({super.key, required this.groups, required this.onTap, this.wrap = false});

  final List<BookGroup> groups;
  final ValueChanged<BookGroup> onTap;

  /// В несколько строк, а не одной строкой с прокруткой.
  final bool wrap;

  static String iconOf(BookGroupKind kind) => switch (kind) {
    BookGroupKind.series => seriesIcon,
    BookGroupKind.genre => genreIcon,
    BookGroupKind.world => worldIcon,
    BookGroupKind.collection => collectionIcon,
  };

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final g in groups)
        ChoiceChipButton(
          label: '${g.name} · ${g.books.length}',
          icon: iconOf(g.kind),
          selected: false,
          onTap: () => onTap(g),
        ),
    ];
    if (wrap) return Wrap(spacing: 8, runSpacing: 8, children: chips);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(spacing: 8, children: chips),
    );
  }
}

/// Все группы вида [kind] для книг [library], по сведениям из [BookInfosScope].
List<BookGroup> groupsOf(BuildContext context, BookGroupKind kind, List<Book> library) {
  final infos = BookInfosScope.maybeOf(context);
  return bookGroups(kind, library, infos?.all ?? const {}, worlds: infos?.worlds ?? const []);
}
