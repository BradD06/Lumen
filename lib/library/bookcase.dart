import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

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
/// её сцена.
class LibraryBookcase extends StatefulWidget {
  const LibraryBookcase({super.key});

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
      fromSpine: !data.shelf.items[index].front,
      open: (mode) => openBookFrom(context, book, mode),
      onTurn: () => store.saveShelf(data.shelf.turned(index)),
      onClosed: () {
        if (mounted) setState(() => _lifted = null);
      },
    );
  }

  @override
  Widget build(BuildContext context) => ShelvesBuilder(
    builder: (context, data) => Padding(
      padding: EdgeInsets.symmetric(horizontal: ShelfArt.marginFor(context)),
      child: ShelfArt(
        shelf: data.shelf,
        things: data.thingsOf(data.shelf),
        finished: data.finished,
        scale: ShelfArt.sizeFor(context),
        lifted: _lifted,
        onBook: (book, rect) => _book(data, book, rect),
      ),
    ),
  );
}
