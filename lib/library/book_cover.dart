import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import 'book_look_art.dart';
import 'fluted_glass.dart';

/// Обложка книги, 2:3. Свой вид книги (своя картинка или нарисованная), иначе
/// картинка из файла книги в полном цвете, а если её нет — цветная обложка с названием.
class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    this.radius = 14,
    this.titleSize = 12,
    this.look,
    this.sharp = false,
    this.done,
    this.edge = 1.5,
  });

  final Book book;
  final double radius;
  final double titleSize;

  /// Обложка во всю ширину экрана: картинка грузится крупнее.
  final bool sharp;

  /// Сколько прослушано, 0…1: остальное закрывает рифлёное стекло. `null` — как у книги в
  /// [CoverProgress], а без него обложка без стекла.
  final double? done;

  /// Толщина грани стекла: у большой обложки толще.
  final double edge;

  /// Вид для предпросмотра; `null` — сохранённый вид книги.
  final BookLook? look;

  /// Цвет обложки не меняется между запусками.
  static (Color, Color) colorsFor(String id) => coverPalette(id);

  @override
  Widget build(BuildContext context) {
    final looks = BookLooksScope.maybeOf(context);
    final look = this.look ?? looks?.of(book.id) ?? BookLook.none;
    // Нарисованная обложка — картинка: крупный шрифт системы её не меняет.
    final drawn = MediaQuery.withNoTextScaling(
      child: DrawnCover(book: book, look: look, titleSize: titleSize),
    );
    final picture = look.cover == CoverSource.picture ? looks?.picture(look.coverPicture) : null;
    final path = switch (look.cover) {
      CoverSource.drawn => null,
      CoverSource.picture => null,
      CoverSource.file => book.coverPath,
    };
    final Widget art;
    if (picture != null) {
      art = Stack(
        fit: StackFit.expand,
        children: [
          if (look.coverCrop != null)
            CroppedPicture(path: picture, crop: look.coverCrop!, cacheHeight: 1400, fallback: drawn)
          else
            FramedPicture(
              path: picture,
              alignX: look.alignX,
              alignY: look.alignY,
              zoom: look.zoom,
              fallback: drawn,
            ),
          if (look.titleOnPicture)
            MediaQuery.withNoTextScaling(
              child: PictureTitle(book: book, look: look, titleSize: titleSize),
            ),
        ],
      );
    } else if (path != null) {
      art = Image.file(
        File(path),
        fit: BoxFit.cover,
        cacheWidth: sharp ? 1200 : 400,
        errorBuilder: (_, _, _) => drawn,
      );
    } else {
      art = drawn;
    }
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: switch (done ?? CoverProgress.of(context, book.id)) {
          final double done when done < 1 => FlutedGlass(done: done, edge: edge, child: art),
          _ => art,
        },
      ),
    );
  }
}

/// Сколько прослушано в начатых книгах: обложки ниже показывают это стеклом. Неначатая и
/// дослушанная книга — без стекла.
class CoverProgress extends InheritedWidget {
  const CoverProgress({super.key, required this.done, required super.child});

  final Map<String, double> done;

  static double? of(BuildContext context, String bookId) =>
      context.dependOnInheritedWidgetOfExactType<CoverProgress>()?.done[bookId];

  @override
  bool updateShouldNotify(CoverProgress old) => !mapEquals(old.done, done);
}
