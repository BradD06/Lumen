import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Закладка, которая торчит из страниц над книгой (Брэд, 26.12.2026, вместо рифлёного стекла).
/// Чем дальше место в книге, тем она правее; у дочитанной книги она золотая, с галочкой. У
/// неначатой закладки нет. Рисуется над книгой и места не занимает.
class Bookmarked extends StatelessWidget {
  const Bookmarked({super.key, required this.done, this.radius = 4, this.tab, required this.child});

  /// Сколько прослушано, 0…1. `null` и ноль — книга не начата.
  final double? done;

  /// Скругление книги: закладка не встаёт над углом.
  final double radius;

  /// Ширина закладки; `null` — по ширине книги.
  final double? tab;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final done = this.done ?? 0;
    return CustomPaint(
      // Поверх: иначе на закладку ложится тень стекла под ней.
      foregroundPainter: done > 0
          ? BookmarkPainter(
              done: math.min(done, 1),
              color: Shade.of(context).accent,
              radius: radius,
              tab: tab,
            )
          : null,
      child: child,
    );
  }
}

class BookmarkPainter extends CustomPainter {
  const BookmarkPainter({required this.done, required this.color, required this.radius, this.tab});

  final double done;

  /// Цвет закладки в книге, которую слушают.
  final Color color;
  final double radius;
  final double? tab;

  static const gold = Color(0xFFF0C35A);
  static const _check = Color(0xFF2A1E05);

  /// Где закладка на книге такого размера: её низ — на верхнем крае книги.
  Rect tabOn(Size size) {
    final finished = done >= 1;
    final base = tab ?? (size.width * .19).clamp(8.0, 20.0);
    // Галочке нужно место.
    final width = math.min(finished ? base * 1.35 : base, size.width);
    final height = finished ? base * 1.1 : base * .85;
    final side = math.min(math.max(radius, 3), (size.width - width) / 2);
    final left = side + (size.width - width - side * 2) * done;
    return Rect.fromLTWH(left, -height, width, height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = tabOn(size);
    final corner = Radius.circular(rect.width * .22);
    final shape = RRect.fromRectAndCorners(rect, topLeft: corner, topRight: corner);
    canvas
      ..save()
      // Ниже края книги ничего: закладка вложена в страницы.
      ..clipRect(Rect.fromLTRB(rect.left - 8, rect.top - 8, rect.right + 8, .5))
      ..drawRRect(
        shape.shift(const Offset(0, 1)),
        Paint()
          ..color = const Color(0x4D000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      )
      ..drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(rect.left, rect.top, rect.right, 1),
          topLeft: corner,
          topRight: corner,
        ),
        Paint()..color = done >= 1 ? gold : color,
      )
      // Цвет закладки — из обложки, на ней самой её держит тёмный контур.
      ..drawRRect(
        shape.inflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x61000000),
      )
      ..restore();
    if (done < 1) return;
    final c = rect.center;
    final u = rect.height * .3;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - u, c.dy + u * .05)
        ..lineTo(c.dx - u * .25, c.dy + u * .75)
        ..lineTo(c.dx + u * 1.05, c.dy - u * .7),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.3, rect.height * .13)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _check,
    );
  }

  @override
  bool shouldRepaint(BookmarkPainter old) =>
      old.done != done || old.color != color || old.radius != radius || old.tab != tab;
}

/// Сколько прослушано в книгах библиотеки: обложки и корешки ниже показывают это закладкой.
/// Единица — дочитана, неначатых книг здесь нет.
class CoverProgress extends InheritedWidget {
  const CoverProgress({super.key, required this.done, required super.child});

  final Map<String, double> done;

  static double? of(BuildContext context, String bookId) =>
      context.dependOnInheritedWidgetOfExactType<CoverProgress>()?.done[bookId];

  @override
  bool updateShouldNotify(CoverProgress old) => !mapEquals(old.done, done);
}
