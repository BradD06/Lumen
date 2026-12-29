import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../shelves/book_groups.dart';
import '../shelves/shelf_art.dart';
import '../shelves/shelves_data.dart';
import 'book_actions.dart';
import 'library_scope.dart';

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

/// Полки библиотеки (Брэд, 27.12.2026): все книги стоят подряд и переходят на следующую
/// доску, когда место кончается. Без отдельных полок, названий и групп. Нажатие на книгу —
/// её сцена, долгое — книгу или весь цикл можно переставить. На широком экране — стеллаж
/// с ячейками (29.12.2026); его стенки двигают только в «Украсить».
class LibraryBookcase extends StatefulWidget {
  const LibraryBookcase({super.key, this.only});

  /// Показать только эти книги (поиск, подборка, жанр, цикл): без предметов и украшений,
  /// переставлять нельзя. `null` — вся полка.
  final Set<String>? only;

  @override
  State<LibraryBookcase> createState() => _LibraryBookcaseState();
}

class _LibraryBookcaseState extends State<LibraryBookcase> {
  String? _lifted;

  Future<void> _book(ShelvesData data, Book book, Rect rect) async {
    final index = data.shelf.items.indexWhere((i) => i.bookId == book.id);
    final store = LibraryScope.of(context).store;
    setState(() => _lifted = book.id);
    await showBookActions(
      context,
      book: book,
      from: rect,
      pose: data.shelf.items[index].pose,
      open: (mode) => openBookFrom(context, book, mode),
      onPose: (pose) => store.saveShelf(data.shelf.posed(index, pose).withoutGroups()),
      onClosed: () {
        if (mounted) setState(() => _lifted = null);
      },
    );
  }

  /// Книгу или цикл переставили зажатием, без «Украсить» (Брэд, 28.12.2026).
  void _move(ShelvesData data, Set<int> what, int to) =>
      data.move(LibraryScope.of(context).store, data.shelf, what, to);

  /// Табличка цикла: название, номера и книги всего цикла (Брэд, 29.12.2026).
  void _cycle(ShelfGroup group) => showGroupSheet(context, BookGroupKind.series, name: group.name);

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) => Padding(
      padding: EdgeInsets.symmetric(horizontal: ShelfArt.marginFor(context)),
      child: ShelfArt(
        bookcase: ShelfArt.caseFor(context),
        shelf: widget.only == null
            ? data.shelf
            : data.shelf.copyWith(hangs: const [], clearPlan: true),
        things: [
          for (final t in data.thingsOf(data.shelf))
            if (widget.only?.contains(t.item.bookId) ?? true) t,
        ],
        finished: data.finished,
        scale: ShelfArt.sizeFor(context),
        lifted: _lifted,
        onBook: (book, rect) => _book(data, book, rect),
        onMove: widget.only != null ? null : (what, to) => _move(data, what, to),
        onPlace: widget.only != null
            ? null
            : (shelf, what, to, cell) =>
                  data.move(LibraryScope.of(context).store, shelf, what, to, cell: cell),
        onGroup: _cycle,
      ),
    ),
  );
}
