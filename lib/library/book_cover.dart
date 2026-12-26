import 'dart:io';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import 'book_look_art.dart';
import 'bookmark.dart';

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
  });

  final Book book;
  final double radius;
  final double titleSize;

  /// Обложка во всю ширину экрана: картинка грузится крупнее.
  final bool sharp;

  /// Сколько прослушано, 0…1: место в книге показывает закладка ([Bookmarked]). `null` — как у
  /// книги в [CoverProgress], ноль — без закладки.
  final double? done;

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
      child: Bookmarked(
        done: done ?? CoverProgress.of(context, book.id),
        radius: radius,
        child: ClipRRect(borderRadius: BorderRadius.circular(radius), child: art),
      ),
    );
  }
}
