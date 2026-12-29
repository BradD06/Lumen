import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

/// Цвета стеллажа: торцы досок и стенок ([face], свет на ребре [lip], тень [edge]) и ячейка
/// внутри — задняя стенка, потолок, бока, пол.
typedef _Wood = ({
  Color face,
  Color lip,
  Color edge,
  Color back,
  Color top,
  Color side,
  Color floor,
});

_Wood _woodOf(ShelfWood wood, bool light) => switch (wood) {
  ShelfWood.walnut => (
    face: const Color(0xFF6B4930),
    lip: const Color(0xFF8A6143),
    edge: const Color(0xFF4B3221),
    back: const Color(0xFF2B1D14),
    top: const Color(0xFF1B120C),
    side: const Color(0xFF3F2A1C),
    floor: const Color(0xFF5D3F2A),
  ),
  ShelfWood.oak => (
    face: const Color(0xFFB48D60),
    lip: const Color(0xFFD6B383),
    edge: const Color(0xFF8E6B44),
    back: const Color(0xFF6D5233),
    top: const Color(0xFF4B3821),
    side: const Color(0xFF8A6942),
    floor: const Color(0xFFA98256),
  ),
  ShelfWood.graphite => (
    face: const Color(0xFF484A51),
    lip: const Color(0xFF62656E),
    edge: const Color(0xFF303238),
    back: const Color(0xFF1D1E22),
    top: const Color(0xFF131417),
    side: const Color(0xFF2B2D32),
    floor: const Color(0xFF3C3E45),
  ),
  ShelfWood.glass when light => (
    face: const Color(0xFFCFDEE5),
    lip: const Color(0xFFFAFDFE),
    edge: const Color(0xFFA9C0CA),
    back: const Color(0xFFDDE7EC),
    top: const Color(0xFFB9CAD2),
    side: const Color(0xFFC6D5DC),
    floor: const Color(0xFFEEF5F8),
  ),
  ShelfWood.glass => (
    face: const Color(0xFF75868F),
    lip: const Color(0xFF9CB0BA),
    edge: const Color(0xFF4B5A64),
    back: const Color(0xFF2B333A),
    top: const Color(0xFF20262C),
    side: const Color(0xFF38434B),
    floor: const Color(0xFF4D5B65),
  ),
};

/// Корпус стеллажа с ячейками [cells]: стенки и доски — то, что между ними.
class CasePainter extends CustomPainter {
  const CasePainter({
    required this.cells,
    required this.wood,
    required this.light,
    required this.lit,
  });

  final List<Rect> cells;
  final ShelfWood wood;
  final bool light;

  /// Свет с потолка каждой ячейки.
  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    final c = _woodOf(wood, light);
    final body = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(5));
    canvas
      ..drawRRect(
        body.shift(const Offset(0, 16)),
        Paint()
          ..color = Color(light ? 0x401D2A33 : 0x73000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
      )
      ..drawRRect(body, Paint()..color = c.face);
    if (wood == ShelfWood.walnut || wood == ShelfWood.oak) _grain(canvas, body);
    for (final cell in cells) {
      if (cell.width < 1) continue;
      // Рёбра вокруг ячейки: сверху и слева тень, снизу и справа свет.
      canvas
        ..drawRect(
          Rect.fromLTRB(cell.left - 2, cell.top - 2.5, cell.right + 2, cell.top),
          Paint()..color = c.edge,
        )
        ..drawRect(
          Rect.fromLTRB(cell.left - 2, cell.top - 2.5, cell.left, cell.bottom),
          Paint()..color = c.edge,
        )
        ..drawRect(
          Rect.fromLTRB(cell.right, cell.top, cell.right + 1.5, cell.bottom),
          Paint()..color = c.lip,
        );
      _cell(canvas, cell, c);
      canvas.drawRect(
        Rect.fromLTRB(cell.left, cell.bottom, cell.right, cell.bottom + 1.5),
        Paint()..color = c.lip,
      );
    }
  }

  void _cell(Canvas canvas, Rect cell, _Wood c) {
    final side = math.min(11.0, cell.width / 6);
    final back = Rect.fromLTRB(cell.left + side, cell.top + 9, cell.right - side, cell.bottom - 13);
    void plane(List<Offset> points, Color color) =>
        canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = color);
    canvas
      ..save()
      ..clipRect(cell)
      ..drawRect(cell, Paint()..color = c.back);
    plane([cell.topLeft, cell.topRight, back.topRight, back.topLeft], c.top);
    plane([cell.topLeft, back.topLeft, back.bottomLeft, cell.bottomLeft], c.side);
    plane([cell.topRight, back.topRight, back.bottomRight, cell.bottomRight], c.side);
    plane([cell.bottomLeft, back.bottomLeft, back.bottomRight, cell.bottomRight], c.floor);
    if (lit) {
      final r = cell.width * .75;
      canvas
        ..save()
        ..translate(cell.center.dx, cell.top)
        ..scale(1, cell.height * .8 / r)
        ..drawCircle(
          Offset.zero,
          r,
          Paint()
            ..shader = ui.Gradient.radial(Offset.zero, r, [
              const Color(0x2EFFF0D7),
              const Color(0x00FFF0D7),
            ]),
        )
        ..restore();
    }
    // Тень от доски над ячейкой.
    final shade = Rect.fromLTWH(cell.left, cell.top, cell.width, 30);
    canvas
      ..drawRect(
        shade,
        Paint()
          ..shader = ui.Gradient.linear(shade.topCenter, shade.bottomCenter, [
            Color(light && wood == ShelfWood.glass ? 0x331D2A33 : 0x59000000),
            const Color(0x00000000),
          ]),
      )
      ..restore();
  }

  /// Волокна дерева на торцах, одни и те же при каждой отрисовке.
  void _grain(Canvas canvas, RRect body) {
    final rnd = math.Random(5);
    canvas
      ..save()
      ..clipRRect(body);
    for (var y = 2.0; y < body.height; y += 2 + 5 * rnd.nextDouble()) {
      final x = rnd.nextDouble() * body.width - 100;
      canvas.drawLine(
        Offset(x, y),
        Offset(x + 120 + 500 * rnd.nextDouble(), y + 2 * rnd.nextDouble()),
        Paint()
          ..strokeWidth = .5 + .8 * rnd.nextDouble()
          ..color = (rnd.nextInt(3) == 0 ? Colors.white : const Color(0xFF2A1708)).withValues(
            alpha: .06 + .14 * rnd.nextDouble(),
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CasePainter old) =>
      old.wood != wood || old.light != light || old.lit != lit || !listEquals(old.cells, cells);
}
