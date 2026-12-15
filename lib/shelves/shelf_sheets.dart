import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'decor_art.dart';

/// Новая полка: название, дерево, «собирать дочитанные самой» и книги.
/// [withBook] уже отмечена (полку создают из «На полку…»).
Future<Shelf?> showNewShelf(BuildContext context, {String? withBook}) async {
  final store = LibraryScope.of(context).store;
  final books = await store.watchBooks().first;
  final shelves = await store.watchShelves().first;
  if (!context.mounted) return null;
  final shelf = await showGlassDialog<Shelf>(
    context,
    maxWidth: 520,
    maxHeight: 680,
    builder: (_) => _NewShelf(books: books, position: shelves.length, withBook: withBook),
  );
  if (shelf != null) await store.saveShelf(shelf);
  return shelf;
}

class _NewShelf extends StatefulWidget {
  const _NewShelf({required this.books, required this.position, this.withBook});

  final List<Book> books;
  final int position;
  final String? withBook;

  @override
  State<_NewShelf> createState() => _NewShelfState();
}

class _NewShelfState extends State<_NewShelf> {
  final _name = TextEditingController();
  var _wood = ShelfWood.walnut;
  var _finished = false;
  late final _picked = <String>{?widget.withBook};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    Navigator.of(context).pop(
      Shelf(
        id: newBookId(),
        name: name.isEmpty ? (_finished ? 'Прочитано' : 'Новая полка') : name,
        wood: _wood,
        wall: ShelfWall.graphite,
        rule: _finished ? ShelfRule.finished : null,
        position: widget.position,
        createdAt: DateTime.now(),
        items: [
          if (!_finished)
            for (final b in widget.books)
              if (_picked.contains(b.id)) ShelfItem.book(b.id),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const Text('Новая полка', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        NameField(controller: _name, hint: 'Например, «Летом на даче»', onDone: _create),
        Segments<ShelfWood>(
          values: [for (final w in ShelfWood.values) (w, w.title)],
          value: _wood,
          onChanged: (w) => setState(() => _wood = w),
        ),
        Container(height: 12, decoration: plankOf(_wood)),
        SwitchRow(
          label: 'Собирать сама: дочитанные',
          hint: 'Книга встаёт сюда, когда вы её дочитали или дослушали',
          value: _finished,
          onChanged: (v) => setState(() => _finished = v),
        ),
        if (!_finished)
          Flexible(
            child: BookChecks(
              books: widget.books,
              picked: _picked,
              onToggle: (id) =>
                  setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id)),
            ),
          ),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
            ),
            Expanded(
              child: AccentButton(label: 'Создать', onPressed: _create),
            ),
          ],
        ),
      ],
    ),
  );
}

/// «На полку…» из меню книги: отметить полки, где она стоит; внизу — «Новая полка».
Future<void> showToShelf(BuildContext context, Book book) async {
  final store = LibraryScope.of(context).store;
  final shelves = [
    for (final s in await store.watchShelves().first)
      if (s.rule == null) s,
  ];
  if (!context.mounted) return;
  final result = await showGlassDialog<Object>(
    context,
    builder: (_) => _ToShelf(book: book, shelves: shelves),
  );
  if (!context.mounted) return;
  if (result == _ToShelf.newShelf) {
    final made = await showNewShelf(context, withBook: book.id);
    if (made != null && context.mounted) showNotice(context, 'Книга на полке «${made.name}»');
    return;
  }
  if (result is! Set<String>) return;
  for (final s in shelves) {
    final want = result.contains(s.id);
    if (want == s.contains(book.id)) continue;
    await store.saveShelf(want ? s.withBook(book.id) : s.withoutBook(book.id));
  }
}

class _ToShelf extends StatefulWidget {
  const _ToShelf({required this.book, required this.shelves});

  static const newShelf = 'new';

  final Book book;
  final List<Shelf> shelves;

  @override
  State<_ToShelf> createState() => _ToShelfState();
}

class _ToShelfState extends State<_ToShelf> {
  late final _on = {
    for (final s in widget.shelves)
      if (s.contains(widget.book.id)) s.id,
  };

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        const Text('На полку', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Text(
          '«${widget.book.title}» может стоять на нескольких полках сразу.',
          style: const TextStyle(fontSize: 14, color: Graphite.textMuted),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final s in widget.shelves)
                CheckRow(
                  label: s.name,
                  note: '${s.bookIds.length} ${books(s.bookIds.length)}',
                  leading: Container(width: 28, height: 8, decoration: plankOf(s.wood)),
                  checked: _on.contains(s.id),
                  onTap: () =>
                      setState(() => _on.contains(s.id) ? _on.remove(s.id) : _on.add(s.id)),
                ),
              CheckRow(
                label: 'Новая полка',
                leading: const LineIcon('M12 5v14M5 12h14', size: 20),
                onTap: () => Navigator.of(context).pop(_ToShelf.newShelf),
              ),
            ],
          ),
        ),
        AccentButton(label: 'Готово', onPressed: () => Navigator.of(context).pop(_on)),
      ],
    ),
  );
}

/// Выбрать книги для полки: обложки с галочками.
Future<Set<String>?> pickBooks(
  BuildContext context,
  List<Book> books,
  Set<String> picked, {
  String title = 'Книги на полке',
}) => showGlassDialog<Set<String>>(
  context,
  maxWidth: 560,
  maxHeight: 680,
  builder: (_) => _PickBooks(books: books, picked: {...picked}, title: title),
);

class _PickBooks extends StatefulWidget {
  const _PickBooks({required this.books, required this.picked, required this.title});

  final List<Book> books;
  final Set<String> picked;
  final String title;

  @override
  State<_PickBooks> createState() => _PickBooksState();
}

class _PickBooksState extends State<_PickBooks> {
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(widget.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        Flexible(
          child: BookChecks(
            books: widget.books,
            picked: widget.picked,
            onToggle: (id) => setState(
              () => widget.picked.contains(id) ? widget.picked.remove(id) : widget.picked.add(id),
            ),
          ),
        ),
        AccentButton(label: 'Готово', onPressed: () => Navigator.of(context).pop(widget.picked)),
      ],
    ),
  );
}

/// Переименовать полку.
Future<String?> askShelfName(BuildContext context, String name) async {
  final controller = TextEditingController(text: name);
  final result = await showGlassDialog<String>(
    context,
    builder: (context) {
      void done() => Navigator.of(context).pop(controller.text.trim());
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            const Text(
              'Название полки',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            NameField(controller: controller, hint: 'Название', onDone: done, autofocus: true),
            AccentButton(label: 'Сохранить', onPressed: done),
          ],
        ),
      );
    },
  );
  controller.dispose();
  return result == null || result.isEmpty ? null : result;
}

/// «книга / книги / книг» по числу.
String books(int n) {
  final ten = n % 100;
  if (ten >= 11 && ten <= 14) return 'книг';
  return switch (n % 10) {
    1 => 'книга',
    2 || 3 || 4 => 'книги',
    _ => 'книг',
  };
}

/// Поле названия в стекле.
class NameField extends StatelessWidget {
  const NameField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onDone,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onDone;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 14,
    shadow: false,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => onDone(),
      style: const TextStyle(fontSize: 16, color: Graphite.text),
      cursorColor: Graphite.text,
      decoration: InputDecoration(
        isCollapsed: true,
        border: InputBorder.none,
        hintText: hint,
        hintStyle: const TextStyle(color: Graphite.textMuted),
      ),
    ),
  );
}

/// Строка с переключателем и пояснением.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label, style: const TextStyle(fontSize: 16)),
            if (hint != null)
              Text(hint!, style: const TextStyle(fontSize: 12, color: Graphite.textMuted)),
          ],
        ),
      ),
      Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Graphite.onAccent,
        activeTrackColor: Graphite.accent,
      ),
    ],
  );
}

/// Строка списка с галочкой справа.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    this.note,
    this.leading,
    this.checked,
    required this.onTap,
  });

  final String label;
  final String? note;
  final Widget? leading;

  /// `null` — без галочки (строка-действие).
  final bool? checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    checked: checked,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 52,
        child: Row(
          spacing: 14,
          children: [
            if (leading != null) SizedBox(width: 28, child: Center(child: leading)),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
            if (note != null)
              Text(note!, style: const TextStyle(fontSize: 13, color: Graphite.textFaint)),
            if (checked != null)
              AnimatedOpacity(
                opacity: checked! ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: const LineIcon('M5 12l5 5 9-10', size: 20),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Сетка обложек с галочками.
class BookChecks extends StatelessWidget {
  const BookChecks({super.key, required this.books, required this.picked, required this.onToggle});

  final List<Book> books;
  final Set<String> picked;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    if (books.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'В библиотеке пока нет книг',
          textAlign: TextAlign.center,
          style: TextStyle(color: Graphite.textMuted),
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 110,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
        childAspectRatio: 2 / 3.6,
      ),
      itemCount: books.length,
      itemBuilder: (context, i) {
        final book = books[i];
        final on = picked.contains(book.id);
        return Semantics(
          button: true,
          checked: on,
          label: book.title,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onToggle(book.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedOpacity(
                        opacity: on ? 1 : .55,
                        duration: const Duration(milliseconds: 120),
                        child: BookCover(book: book, radius: 8, titleSize: 10),
                      ),
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: on ? Graphite.accent : const Color(0x66000000),
                            border: Border.all(color: Graphite.accent, width: 1.5),
                          ),
                          child: on
                              ? const Center(
                                  child: LineIcon(
                                    'M5 12l5 5 9-10',
                                    size: 14,
                                    color: Graphite.onAccent,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
