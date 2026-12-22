import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../shelves/shelf_art.dart';
import '../shelves/shelves_data.dart';
import '../theme/graphite.dart';
import 'book_actions.dart';
import 'widgets.dart';

/// Как показывать раздел «Книги» (кнопка справа от заголовка).
enum LibraryView {
  /// Обложки сеткой.
  covers('books', 'Обложки', 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z'),

  /// Список: строки с маленькой обложкой.
  list('list', 'Список', 'M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01');

  const LibraryView(this.key, this.label, this.icon);

  final String key;
  final String label;
  final String icon;

  /// Прежний «Шкаф» — теперь сама главная, «Книги» открываются обложками.
  static LibraryView parse(String? key) => key == list.key ? list : covers;
}

/// Шкаф на главной: каждая полка целиком (все ряды, группы с табличками),
/// название над ней ведёт на экран полки; внизу книги, которых нет ни на одной полке.
/// Нажатие на книгу — та же сцена, что на экране полки.
class LibraryBookcase extends StatefulWidget {
  const LibraryBookcase({
    super.key,
    required this.onOpenShelf,
    this.titles = true,
    this.afterFirst,
  });

  final ValueChanged<String> onOpenShelf;

  /// Названия над полками; без них шкаф идёт сплошь, а полку открывает долгое
  /// нажатие на неё (Брэд, 14.12.2026).
  final bool titles;

  /// Что стоит после первой своей полки («Читаю»); пустое место занимать не должно.
  final Widget? afterFirst;

  @override
  State<LibraryBookcase> createState() => _LibraryBookcaseState();
}

class _LibraryBookcaseState extends State<LibraryBookcase> {
  String? _lifted;

  /// Книги без полки — на общей полке (её нет в базе, только для показа).
  static Shelf loose(ShelvesData data) {
    final placed = {for (final s in data.shelves) ...s.bookIds};
    return Shelf(
      id: '',
      name: 'Без полки',
      items: [
        for (final id in data.books.keys)
          if (!placed.contains(id)) ShelfItem.book(id),
      ],
    );
  }

  Future<void> _book(Book book, Rect rect, bool front) async {
    setState(() => _lifted = book.id);
    await showBookActions(
      context,
      book: book,
      from: rect,
      fromSpine: !front,
      open: (mode) => openBookFrom(context, book, mode),
      onClosed: () {
        if (mounted) setState(() => _lifted = null);
      },
    );
  }

  Widget _shelf(ShelvesData data, Shelf shelf, {required bool real}) {
    final things = shelf.id.isEmpty
        ? [
            for (final (i, item) in shelf.items.indexed)
              ShelfThing(index: i, item: item, book: data.books[item.bookId]),
          ]
        : data.thingsOf(shelf);
    final count = things.where((t) => t.item.isBook).length;
    final title = Row(
      spacing: 8,
      children: [
        Flexible(
          child: Text(
            shelf.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3),
          ),
        ),
        Text('$count', style: const TextStyle(fontSize: 15, color: Graphite.textFaint)),
        if (real) const LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
      ],
    );
    final art = things.isEmpty
        ? const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Полка пока пустая', style: TextStyle(color: Graphite.textMuted)),
          )
        : ShelfArt(
            shelf: shelf,
            things: things,
            finished: data.finished,
            scale: ShelfArt.sizeFor(context),
            lifted: _lifted,
            onBook: (book, rect) =>
                _book(book, rect, things.firstWhere((t) => t.book?.id == book.id).item.front),
          );
    if (!widget.titles) {
      if (!real) return art;
      return Semantics(
        container: true,
        label: 'Полка ${shelf.name}',
        onLongPress: () => widget.onOpenShelf(shelf.id),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => widget.onOpenShelf(shelf.id),
          child: art,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        real
            ? Semantics(
                button: true,
                label: 'Полка ${shelf.name}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onOpenShelf(shelf.id),
                  child: title,
                ),
              )
            : title,
        art,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final rest = loose(data);
      // Первой — полка с «Первой на главной», остальные в своём порядке.
      final shelves = [
        ...data.shelves.where((s) => s.onHome),
        ...data.shelves.where((s) => !s.onHome),
      ];
      final all = [
        for (final (i, shelf) in shelves.indexed) ...[
          _shelf(data, shelf, real: true),
          if (i == 0) ?widget.afterFirst,
        ],
        if (shelves.isEmpty) ?widget.afterFirst,
        if (rest.items.isNotEmpty) _shelf(data, rest, real: false),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final part in all)
            identical(part, widget.afterFirst)
                ? part
                : Padding(padding: const EdgeInsets.only(bottom: 32), child: part),
          if (data.books.isEmpty && data.shelves.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Добавьте первую книгу во вкладке «Добавить» — она встанет сюда, на полку.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Graphite.textMuted, height: 1.4),
              ),
            ),
        ],
      );
    },
  );
}
