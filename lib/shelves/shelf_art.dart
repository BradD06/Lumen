import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/widgets.dart';
import '../theme/graphite.dart';
import 'decor_art.dart';

/// Вещь на полке, как её рисовать: книга (если она есть в библиотеке) или предмет.
final class ShelfThing {
  const ShelfThing({required this.index, required this.item, this.book});

  /// Номер в `Shelf.items` (для перестановки и удаления).
  final int index;
  final ShelfItem item;
  final Book? book;
}

/// Полка как настоящая: корешки (название снизу вверх), книги обложкой, предметы,
/// под каждым рядом — плашка дерева; длинная полка переносится на следующий ряд.
///
/// [scale] 1 — ряд высотой 150 pt (экран полки), меньше — список полок и главная.
/// В [editing] вещи можно тащить (долгое нажатие), крестик убирает, нажатие на книгу
/// поворачивает её обложкой или корешком.
class ShelfArt extends StatelessWidget {
  const ShelfArt({
    super.key,
    required this.shelf,
    required this.things,
    this.finished = const {},
    this.scale = 1,
    this.maxRows,
    this.editing = false,
    this.onBook,
    this.onRemove,
    this.onTurn,
    this.onMove,
    this.onDropDecor,
    this.lifted,
  });

  final Shelf shelf;
  final List<ShelfThing> things;

  /// Дочитанные книги: корешок чуть потёртый.
  final Set<String> finished;
  final double scale;

  /// Не больше стольких рядов (превью); `null` — все.
  final int? maxRows;
  final bool editing;
  final void Function(Book book, Rect rect)? onBook;
  final ValueChanged<int>? onRemove;
  final ValueChanged<int>? onTurn;

  /// Переставить вещь `from` перед вещью `to` (`to` = длина — в конец).
  final void Function(int from, int to)? onMove;

  /// Предмет из шторки бросили перед вещью `at`.
  final void Function(Decor decor, int at)? onDropDecor;

  /// Книга, выдвинутая из ряда (открыто её меню).
  final String? lifted;

  double get _row => 150 * scale;
  double get _plank => 12 * scale;
  double get _gap => 3 * scale;

  /// Ширина корешка и его высота (доля ряда) — от id книги, одни и те же между запусками.
  static (double, double) spineOf(String id) {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return (24 + (hash % 13).toDouble(), .76 + (hash ~/ 13 % 20) / 100);
  }

  double _widthOf(ShelfThing t) {
    final item = t.item;
    if (item.decor != null) return decorArt(item.decor!).$1 * scale * _decorScale;
    final bookId = item.bookId!;
    if (item.front) return _row * .8 / 1.5;
    return spineOf(bookId).$1 * scale;
  }

  /// Предметы чуть крупнее на большой полке.
  static const _decorScale = 1.05;

  List<List<ShelfThing>> _rows(double width) {
    final inner = width - 28 * scale;
    final rows = <List<ShelfThing>>[];
    var row = <ShelfThing>[];
    var used = 0.0;
    for (final t in things) {
      final w = _widthOf(t) + _gap + (editing ? 10 : 0);
      if (row.isNotEmpty && used + w > inner) {
        rows.add(row);
        row = [];
        used = 0;
      }
      row.add(t);
      used += w;
    }
    rows.add(row);
    return rows;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      var rows = _rows(constraints.maxWidth);
      if (maxRows != null && rows.length > maxRows!) rows = rows.take(maxRows!).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 30 * scale,
        children: [
          for (final (i, row) in rows.indexed) _rowOf(context, row, last: i == rows.length - 1),
        ],
      );
    },
  );

  Widget _rowOf(BuildContext context, List<ShelfThing> row, {required bool last}) {
    final endIndex = row.isEmpty ? shelf.items.length : row.last.index + 1;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (shelf.lit)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment.topCenter,
                    radius: 1.1,
                    colors: [
                      const Color(0xFFFFF0D7).withValues(alpha: .09),
                      const Color(0x00FFF0D7),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _row,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 14 * scale),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: _gap,
                  children: [
                    for (final t in row) _thing(context, t),
                    if (editing && last)
                      Expanded(
                        child: _EndTarget(onMove: onMove, onDecor: onDropDecor, at: endIndex),
                      ),
                  ],
                ),
              ),
            ),
            Container(height: _plank, decoration: plankOf(shelf.wood)),
          ],
        ),
      ],
    );
  }

  Widget _thing(BuildContext context, ShelfThing t) {
    Widget art = switch (t.item) {
      ShelfItem(decor: final Decor decor) => DecorPicture(decor: decor, scale: scale * _decorScale),
      ShelfItem(front: true) when t.book != null => SizedBox(
        width: _row * .8 / 1.5,
        child: BookCover(book: t.book!, radius: 4 * scale, titleSize: 11 * scale),
      ),
      _ => _Spine(
        book: t.book,
        id: t.item.bookId!,
        height: _row * spineOf(t.item.bookId!).$2,
        width: spineOf(t.item.bookId!).$1 * scale,
        scale: scale,
        worn: finished.contains(t.item.bookId),
      ),
    };
    final book = t.book;
    if (!editing) {
      if (book == null || onBook == null) return art;
      final up = lifted == book.id;
      return Semantics(
        button: true,
        label: '${book.title}${book.author == null ? '' : ', ${book.author}'}',
        excludeSemantics: true,
        child: Builder(
          builder: (context) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final box = context.findRenderObject()! as RenderBox;
              onBook!(book, box.localToGlobal(Offset.zero) & box.size);
            },
            child: AnimatedSlide(
              offset: up ? const Offset(0, -.14) : Offset.zero,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              child: art,
            ),
          ),
        ),
      );
    }
    // Украшение: рамка, крестик, перетаскивание.
    final framed = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0x73FFFFFF), width: 1.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: art,
    );
    final removable = Stack(
      clipBehavior: Clip.none,
      children: [
        framed,
        Positioned(
          top: -9,
          right: -9,
          child: Semantics(
            button: true,
            label: 'Убрать ${book?.title ?? t.item.decor!.title}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => onRemove?.call(t.index),
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(color: Graphite.accent, shape: BoxShape.circle),
                child: const Center(
                  child: LineIcon(Icons24.close, size: 12, color: Graphite.onAccent),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final draggable = LongPressDraggable<_Drag>(
      data: _Drag.item(t.index),
      delay: const Duration(milliseconds: 180),
      hapticFeedbackOnStart: true,
      feedback: Material(
        type: MaterialType.transparency,
        child: Transform.rotate(angle: -.06, child: Opacity(opacity: .92, child: art)),
      ),
      childWhenDragging: Opacity(opacity: .25, child: framed),
      child: GestureDetector(
        onTap: t.item.isBook && t.book != null
            ? () {
                HapticFeedback.selectionClick();
                onTurn?.call(t.index);
              }
            : null,
        child: removable,
      ),
    );
    return DragTarget<_Drag>(
      onWillAcceptWithDetails: (d) => d.data.from != t.index,
      onAcceptWithDetails: (d) => d.data.decor != null
          ? onDropDecor?.call(d.data.decor!, t.index)
          : onMove?.call(d.data.from!, t.index),
      builder: (context, candidates, _) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Куда встанет вещь: белая черта перед этой.
          AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: candidates.isEmpty ? 0 : 6,
            height: _row * .7,
            margin: EdgeInsets.only(right: candidates.isEmpty ? 0 : 4),
            decoration: BoxDecoration(
              color: Graphite.accent,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          draggable,
        ],
      ),
    );
  }
}

/// Что тащат по полке: вещь с места `from` или новый предмет из шторки.
final class _Drag {
  const _Drag.item(int this.from) : decor = null;

  final int? from;
  final Decor? decor;
}

/// Новый предмет из шторки «Украсить»: тянуть на полку.
class DecorDraggable extends StatelessWidget {
  const DecorDraggable({super.key, required this.decor, required this.child});

  final Decor decor;
  final Widget child;

  @override
  Widget build(BuildContext context) => LongPressDraggable<_Drag>(
    data: _DragDecor(decor),
    delay: const Duration(milliseconds: 150),
    feedback: Material(
      type: MaterialType.transparency,
      child: DecorPicture(decor: decor, scale: 1.05),
    ),
    child: child,
  );
}

final class _DragDecor implements _Drag {
  const _DragDecor(this.decor);

  @override
  final Decor decor;

  @override
  int? get from => null;
}

/// Пустое место в конце последнего ряда: сюда — в конец полки.
class _EndTarget extends StatelessWidget {
  const _EndTarget({required this.onMove, required this.onDecor, required this.at});

  final void Function(int from, int to)? onMove;
  final void Function(Decor decor, int at)? onDecor;
  final int at;

  @override
  Widget build(BuildContext context) => DragTarget<_Drag>(
    onAcceptWithDetails: (d) =>
        d.data.decor != null ? onDecor?.call(d.data.decor!, at) : onMove?.call(d.data.from!, at),
    builder: (context, candidates, _) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: candidates.isEmpty ? Colors.transparent : const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(10),
      ),
    ),
  );
}

/// Корешок: цвет обложки, название снизу вверх, две полоски тиснения.
class _Spine extends StatelessWidget {
  const _Spine({
    required this.book,
    required this.id,
    required this.height,
    required this.width,
    required this.scale,
    required this.worn,
  });

  final Book? book;
  final String id;
  final double height;
  final double width;
  final double scale;
  final bool worn;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = BookCover.colorsFor(id);
    final color = worn ? Color.lerp(bg, const Color(0xFF6B6B70), .25)! : bg;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(3 * scale),
          bottom: Radius.circular(2 * scale),
        ),
        gradient: LinearGradient(
          colors: [
            Color.lerp(color, Colors.white, .06)!,
            color,
            Color.lerp(color, Colors.black, .22)!,
          ],
          stops: const [0, .3, 1],
        ),
      ),
      child: Stack(
        children: [
          for (final top in [true, false])
            Positioned(
              left: 0,
              right: 0,
              top: top ? 10 * scale : null,
              bottom: top ? null : 10 * scale,
              child: Container(height: 2 * scale, color: fg.withValues(alpha: .35)),
            ),
          if (book != null && scale >= .5)
            Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 18 * scale),
                child: RotatedBox(
                  quarterTurns: 3,
                  child: Text(
                    book!.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Literata',
                      fontSize: 11 * scale,
                      color: fg,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
