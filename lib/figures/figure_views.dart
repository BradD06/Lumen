import 'dart:typed_data';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_figures.dart';

/// На сцене книги, за которую дают фигурку: пока книга не дочитана — что за неё полагается;
/// если полученную фигурку убрали с полки — кнопка «Вернуть».
class FigureBar extends StatelessWidget {
  const FigureBar({super.key, required this.figures, required this.figure, required this.book});

  final BookFigures figures;
  final BookFigure figure;
  final Book book;

  /// Что показать у книги; `null` — фигурки за неё нет или она уже на полке.
  static Widget? of(BookFigures figures, Book book) {
    final figure = figures.of(book);
    if (figure == null || figures.isGiven(figure) && figures.isOnShelf(figure)) return null;
    return FigureBar(figures: figures, figure: figure, book: book);
  }

  @override
  Widget build(BuildContext context) {
    final given = figures.isGiven(figure);
    return Row(
      spacing: 12,
      children: [
        _Picture(bytes: figures.picture(figure), size: 56),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                given ? figure.name : 'За эту книгу есть фигурка',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              Text(
                given
                    ? 'Ваша фигурка, сейчас не на полке'
                    : 'Дочитайте или дослушайте, и она встанет на полку',
                style: TextStyle(fontSize: 13, color: Graphite.textMuted),
              ),
            ],
          ),
        ),
        if (given)
          TextButton(
            onPressed: () async {
              final done = await figures.putBack(figure, book);
              if (!done && context.mounted) {
                showNotice(context, 'Фигурка не скачалась: проверьте интернет');
              }
            },
            style: TextButton.styleFrom(
              foregroundColor: Graphite.text,
              minimumSize: const Size(44, 44),
            ),
            child: const Text('Вернуть'),
          ),
      ],
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.bytes, required this.size});

  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: bytes == null
        ? null
        : Image.memory(
            bytes!,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => const SizedBox(),
          ),
  );
}

/// «Фигурка за книгу»: книга дочитана. Вернёт `true`, если попросили показать полку.
Future<bool> showFigureGift(
  BuildContext context,
  BookFigures figures,
  List<(BookFigure, Book)> given,
) async {
  final one = given.length == 1;
  final show = await showDialog<bool>(
    context: context,
    barrierColor: Graphite.panelBarrier,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Glass(
          radius: 26,
          fill: Graphite.sheetFill,
          padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (figure, _) in given)
                      _Picture(bytes: figures.picture(figure), size: one ? 190 : 92),
                  ],
                ),
                Text(
                  one ? given.single.$1.name : 'Новые фигурки',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                Text(
                  one
                      ? 'Книга «${given.single.$2.title}» пройдена до конца. '
                            'Фигурка стоит на полке рядом с ней.'
                      : 'За книги ${[for (final (_, book) in given) '«${book.title}»'].join(', ')}. '
                            'Они стоят на полке рядом с книгами.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.4, color: Shade.of(context).textMuted),
                ),
                const SizedBox(height: 6),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: Shade.of(context).accent,
                    foregroundColor: Shade.of(context).onAccent,
                    minimumSize: const Size(0, 48),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text('Показать на полке'),
                ),
                OutlineButton(label: 'Закрыть', onPressed: () => Navigator.of(context).pop(false)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return show ?? false;
}
