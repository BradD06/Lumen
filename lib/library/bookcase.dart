import 'dart:math';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../shelves/shelf_art.dart';
import '../shelves/shelves_data.dart';
import '../theme/graphite.dart';
import 'book_actions.dart';
import 'widgets.dart';

/// Как показывать библиотеку.
enum LibraryView {
  shelves('shelves', 'Полки'),
  list('list', 'Список'),
  cards('cards', 'Карточки');

  const LibraryView(this.key, this.label);

  final String key;
  final String label;

  static LibraryView parse(String? key) =>
      values.firstWhere((v) => v.key == key, orElse: () => shelves);
}

/// Шкаф: каждая полка целиком (все ряды, группы с табличками),
/// название над ней ведёт на экран полки; внизу книги, которых нет ни на одной полке.
/// Нажатие на книгу — та же сцена, что на экране полки.
class LibraryBookcase extends StatefulWidget {
  const LibraryBookcase({
    super.key,
    required this.onOpenShelf,
    required this.onDecorate,
    this.titles = true,
  });

  final ValueChanged<String> onOpenShelf;

  /// «Украсить полку»: кисточка справа от названия.
  final ValueChanged<String> onDecorate;

  /// Названия над полками; без них шкаф идёт сплошь, а полку открывает долгое
  /// нажатие на неё (Брэд, 14.12.2026).
  final bool titles;

  @override
  State<LibraryBookcase> createState() => _LibraryBookcaseState();
}

class _LibraryBookcaseState extends State<LibraryBookcase> {
  static const _brush = 'M14 4l6 6-8 8H6v-6zM4 21h16';

  String? _lifted;

  /// Книги без полки — на общей полке (её нет в базе, только для показа).
  static Shelf loose(ShelvesData data) {
    final placed = {for (final s in data.shelves) ...s.bookIds};
    return Shelf(
      id: '',
      name: 'Без полки',
      wood: ShelfWood.glass,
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
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          ),
        ),
        Text('$count', style: TextStyle(fontSize: 15, color: Graphite.textFaint)),
        if (real) LineIcon(Icons24.forward, size: 16, color: Graphite.textFaint),
      ],
    );
    final art = things.isEmpty
        ? Padding(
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
        if (real)
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Полка ${shelf.name}',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => widget.onOpenShelf(shelf.id),
                    child: title,
                  ),
                ),
              ),
              GlassIconButton(
                icon: _brush,
                label: 'Украсить полку «${shelf.name}»',
                onPressed: () => widget.onDecorate(shelf.id),
              ),
            ],
          )
        else
          SizedBox(height: 44, child: title),
        art,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) {
      final rest = loose(data);
      // Первой — полка с «Первой в библиотеке», остальные в своём порядке.
      final all = [
        for (final shelf in data.shelves.where((s) => s.onHome)) _shelf(data, shelf, real: true),
        for (final shelf in data.shelves.where((s) => !s.onHome)) _shelf(data, shelf, real: true),
        if (rest.items.isNotEmpty) _shelf(data, rest, real: false),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              // На широком окне полки стоят колонками, как шкафы вдоль стены.
              final columns = constraints.maxWidth >= 960 && all.length > 1
                  ? min(3, all.length)
                  : 1;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 24,
                children: [
                  for (var c = 0; c < columns; c++)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = c; i < all.length; i += columns)
                            Padding(padding: const EdgeInsets.only(bottom: 32), child: all[i]),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
          if (data.books.isEmpty && data.shelves.isEmpty)
            Padding(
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
