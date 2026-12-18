import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_scope.dart';
import '../narration/preparing_bar.dart';
import '../reading/reader_controls.dart' show ReaderIcons;
import '../screens/book_screen.dart' show BookMode;
import '../shelves/book_stage.dart';
import '../shelves/shelf_sheets.dart' show showToShelf;
import 'book_editor.dart';
import 'book_stats.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// Кнопки книги, одинаковые везде (полка, шкаф, «Обложки», Главная), Брэд, 17.12.2026:
/// Читать и Слушать крупно, потом Изменить книгу, На полку, Статистика книги.
const bookActionRead = ('read', 'Читать', ReaderIcons.book);
const bookActionListen = ('listen', 'Слушать', ReaderIcons.listen);
const bookActionEdit = ('look', 'Изменить книгу', editIcon);
const bookActionShelf = ('shelf', 'На полку…', Icons24.books);
const bookActionStats = ('stats', 'Статистика книги', statsIcon);

/// «Удалить из библиотеки» — всегда отдельно, в самом низу.
const bookActionDelete = ('delete', 'Удалить из библиотеки', Icons24.trash);

const bookStageActions = <StageAction>[
  bookActionRead,
  bookActionListen,
  bookActionEdit,
  bookActionShelf,
  bookActionStats,
];

/// Книга вылетает к пользователю обложкой (с полки — разворачиваясь с корешка),
/// под ней все её кнопки. [open] открывает книгу на нужном режиме; [onClosed] —
/// сцена закрылась (книга вернулась на место), до выбранного действия.
Future<void> showBookActions(
  BuildContext context, {
  required Book book,
  required Rect from,
  required void Function(BookMode mode) open,
  bool fromSpine = false,
  VoidCallback? onClosed,
}) async {
  // Первое открытие книги: сервер знакомится с героями, пока не готово — слушать нельзя.
  final n = NarrationScope.read(context);
  unawaited(n.prepareBook(book));
  final choice = await showBookStage(
    context,
    book: book,
    from: from,
    fromSpine: fromSpine,
    actions: bookStageActions,
    bottom: const [bookActionDelete],
    state: StageState(
      changes: n,
      enabled: (id) => id != bookActionListen.$1 || !n.preparing(book.id),
      status: (_) => n.preparing(book.id) ? PreparingBar(cast: n.castOf(book.id)!) : null,
    ),
  );
  onClosed?.call();
  if (!context.mounted) return;
  await runBookAction(context, book, choice, open: open);
}

/// Выполнить общую кнопку книги. Вернёт `false`, если [choice] не из общих.
Future<bool> runBookAction(
  BuildContext context,
  Book book,
  String? choice, {
  required void Function(BookMode mode) open,
}) async {
  switch (choice) {
    case 'read':
      open(BookMode.read);
    case 'listen':
      open(BookMode.listen);
    case 'look':
      await showBookEditor(context, book);
    case 'shelf':
      await showToShelf(context, book);
    case 'stats':
      await showBookStats(context, book);
    case 'delete':
      await removeBook(context, book);
    default:
      return false;
  }
  return true;
}

/// Спросить и убрать книгу из библиотеки. Вернёт `true`, если убрали.
Future<bool> removeBook(BuildContext context, Book book) async {
  final library = LibraryScope.of(context);
  final ok = await confirm(
    context,
    title: 'Удалить книгу?',
    text:
        '«${book.title}» пропадёт из библиотеки вместе с главами, местом чтения '
        'и статистикой. Файл книги на диске останется.',
    action: 'Удалить',
  );
  if (!ok) return false;
  await library.store.delete(book.id);
  return true;
}
