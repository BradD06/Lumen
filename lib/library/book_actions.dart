import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_scope.dart';
import '../narration/preparing_bar.dart';
import '../reading/reader_controls.dart' show ReaderIcons;
import '../screens/book_screen.dart' show BookMode;
import '../shelves/book_stage.dart';
import 'book_editor.dart';
import 'book_stats.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// Кнопки книги, одинаковые везде (полка, шкаф, «Обложки», Главная), Брэд, 17.12.2026:
/// Читать и Слушать крупно, потом Изменить книгу, Статистика книги.
const bookActionRead = ('read', 'Читать', ReaderIcons.book);
const bookActionListen = ('listen', 'Слушать', ReaderIcons.listen);
const bookActionEdit = ('look', 'Изменить книгу', editIcon);
const bookActionStats = ('stats', 'Статистика книги', statsIcon);

/// «Удалить из библиотеки» — всегда отдельно, в самом низу. Рядом «Очистить озвучку»
/// (Брэд, 21.12.2026): озвученные фразы книги хранятся на устройстве, не на сервере.
const bookActionClearVoice = (
  'clearVoice',
  'Очистить озвучку',
  'M3 10v4M7 7v10M11 9v6M15 9l6 6M21 9l-6 6',
);
const bookActionDelete = ('delete', 'Удалить из библиотеки', Icons24.trash);

/// Нижняя группа кнопок книги: всё, что стирает.
const bookBottomActions = <StageAction>[bookActionClearVoice, bookActionDelete];

const bookStageActions = <StageAction>[
  bookActionRead,
  bookActionListen,
  bookActionEdit,
  bookActionStats,
];

/// Книга вылетает к пользователю обложкой (с полки — разворачиваясь с корешка),
/// под ней все её кнопки. [open] открывает книгу на нужном режиме; [onClosed] —
/// сцена закрылась (книга вернулась на место), до выбранного действия. С [onTurn] есть ещё
/// «Повернуть обложкой / корешком» (книга на полке).
Future<void> showBookActions(
  BuildContext context, {
  required Book book,
  required Rect from,
  required void Function(BookMode mode) open,
  bool fromSpine = false,
  VoidCallback? onClosed,
  VoidCallback? onTurn,
}) async {
  final n = NarrationScope.read(context);
  final choice = await showBookStage(
    context,
    book: book,
    from: from,
    fromSpine: fromSpine,
    actions: [
      for (final action in bookStageActions) ...[
        action,
        if (action == bookActionEdit && onTurn != null)
          (
            'turn',
            fromSpine ? 'Повернуть обложкой' : 'Поставить корешком',
            'M4 12a8 8 0 0 1 14-5.3M20 4v5h-5M20 12a8 8 0 0 1-14 5.3M4 20v-5h5',
          ),
      ],
    ],
    bottom: bookBottomActions,
    state: StageState(
      changes: n,
      status: (_) => n.preparing(book.id) ? PreparingBar(cast: n.castOf(book.id)) : null,
    ),
  );
  onClosed?.call();
  if (choice == 'turn') return onTurn?.call();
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
      // Героев книги готовят отсюда, а не при открытии окна (Брэд, 22.12.2026).
      unawaited(NarrationScope.read(context).prepareBook(book));
      open(BookMode.listen);
    case 'look':
      await showBookEditor(context, book);
    case 'stats':
      await showBookStats(context, book);
    case 'clearVoice':
      await clearBookVoice(context, book);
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
  final narration = NarrationScope.read(context);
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
  await narration.clearBookVoice(book.id);
  return true;
}

/// Спросить и стереть озвученные фразы книги на этом устройстве.
Future<void> clearBookVoice(BuildContext context, Book book) async {
  final narration = NarrationScope.read(context);
  final bytes = await narration.bookVoiceSize(book.id);
  if (!context.mounted) return;
  final size = bytes < 1024 * 1024 ? 'меньше 1 МБ' : '${(bytes / (1024 * 1024)).round()} МБ';
  final ok = await confirm(
    context,
    title: 'Очистить озвучку?',
    text:
        'Озвученные фразы «${book.title}» на этом устройстве ($size) сотрутся. Книга, место '
        'и статистика останутся, а при прослушивании сервер озвучит её заново.',
    action: 'Очистить',
  );
  if (!ok) return;
  await narration.clearBookVoice(book.id);
}
