import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../figures/figure_views.dart';
import '../narration/cloud_voice_bar.dart';
import '../narration/narration_scope.dart';
import '../narration/preparing_bar.dart';
import '../narration/voicing_bar.dart';
import '../reading/reader_controls.dart' show ReaderIcons;
import '../screens/book_screen.dart' show BookMode;
import '../shelves/book_stage.dart';
import 'book_editor.dart';
import 'book_stats.dart';
import 'library_scope.dart';
import 'voice_ahead.dart';
import 'widgets.dart';

/// Кнопки книги, одинаковые везде (полка, шкаф, «Обложки», Главная), Брэд, 17.12.2026:
/// Читать и Слушать крупно, потом Озвучить заранее, Изменить книгу, Статистика книги.
const bookActionRead = ('read', 'Читать', ReaderIcons.book);
const bookActionListen = ('listen', 'Слушать', ReaderIcons.listen);
const bookActionVoice = ('voice', 'Озвучить заранее', 'M12 4v11M7 10l5 5 5-5M5 20h14');

/// Книгу озвучили на другом устройстве (Брэд, 28.12.2026): появляется, пока её здесь нет.
const bookActionDownload = (
  'downloadVoice',
  'Скачать озвучку',
  'M7 18a4.5 4.5 0 0 1-.5-9A6 6 0 0 1 18 10.5a3.8 3.8 0 0 1 0 7.5M12 11v9M9 17l3 3 3-3',
);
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
  bookActionVoice,
  bookActionEdit,
  bookActionStats,
];

/// Книга вылетает к пользователю обложкой (с полки — разворачиваясь с корешка),
/// под ней все её кнопки. [open] открывает книгу на нужном режиме; [onClosed] —
/// сцена закрылась (книга вернулась на место), до выбранного действия. У книги на полке
/// ([pose] — как она стоит) есть ещё два других положения: корешком, обложкой, на боку.
Future<void> showBookActions(
  BuildContext context, {
  required Book book,
  required Rect from,
  required void Function(BookMode mode) open,
  BookPose? pose,
  VoidCallback? onClosed,
  ValueChanged<BookPose>? onPose,
}) async {
  final n = NarrationScope.read(context);
  final choice = await showBookStage(
    context,
    book: book,
    from: from,
    fromSpine: pose == BookPose.spine || pose == BookPose.lying,
    actions: [
      for (final action in bookStageActions) ...[
        // Книга из каталога уже озвучена.
        if (action != bookActionVoice || book.catalog == null) action,
        if (action == bookActionVoice &&
            n.cloudVoice.toDownload(book.id).isNotEmpty &&
            !n.cloudVoice.following(book.id))
          bookActionDownload,
        if (action == bookActionEdit && pose != null)
          for (final other in BookPose.values)
            if (other != pose) ('pose-${other.name}', other.action, _poseIcon(other)),
      ],
    ],
    bottom: bookBottomActions,
    state: StageState(
      changes: Listenable.merge([n, n.voicing, n.cloudVoice, n.figures]),
      figure: (_) => FigureBar.of(n.figures, book),
      status: (_) {
        if (n.preparation(book.id) case final p?) {
          return PreparingBar(preparation: p, waiting: n.waitsForBook(book.id));
        }
        final voicing = n.voicing.openOf(book.id);
        if (voicing.isNotEmpty) return VoicingBar(jobs: voicing);
        return CloudVoiceBar.shows(n.cloudVoice, book.id)
            ? CloudVoiceBar(cloud: n.cloudVoice, book: book.id)
            : null;
      },
    ),
  );
  onClosed?.call();
  for (final other in BookPose.values) {
    if (choice == 'pose-${other.name}') return onPose?.call(other);
  }
  if (!context.mounted) return;
  await runBookAction(context, book, choice, open: open);
}

String _poseIcon(BookPose pose) => switch (pose) {
  BookPose.spine => 'M9 3h6v18H9zM9 7h6M9 17h6',
  BookPose.front => 'M5 3h14v18H5zM8.5 3v18',
  BookPose.lying => 'M3 9h18v6H3zM7 9v6M17 9v6',
};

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
    case 'voice':
      await showVoiceAhead(context, book);
    case 'downloadVoice':
      NarrationScope.read(context).downloadVoiced(book.id);
      await showVoiceAhead(context, book);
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
