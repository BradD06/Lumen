import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Доска полки (Брэд, 28.12.2026): видна её плоскость сверху, на которой стоят книги, и торец
/// спереди; под доской мягкая тень.
class ShelfPlank extends StatelessWidget {
  const ShelfPlank({super.key, required this.wood, required this.height, this.scale = 1});

  final ShelfWood wood;

  /// Вся высота: плоскость и торец.
  final double height;
  final double scale;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _PlankPainter(wood, scale, Graphite.isLight)),
    ),
  );
}

/// Цвета доски: дальний и ближний край плоскости, верх и низ торца.
({Color back, Color lip, Color front, Color base}) _colors(ShelfWood wood, bool light) =>
    switch (wood) {
      ShelfWood.walnut => (
        back: const Color(0xFF4E3524),
        lip: const Color(0xFF80593C),
        front: const Color(0xFF6B4930),
        base: const Color(0xFF4B3221),
      ),
      ShelfWood.oak => (
        back: const Color(0xFF9A7950),
        lip: const Color(0xFFCDA878),
        front: const Color(0xFFB48D60),
        base: const Color(0xFF8E6B44),
      ),
      ShelfWood.graphite => (
        back: const Color(0xFF34363C),
        lip: const Color(0xFF5C5F67),
        front: const Color(0xFF484A51),
        base: const Color(0xFF303238),
      ),
      ShelfWood.glass when light => (
        back: const Color(0xFFD3E0E6),
        lip: const Color(0xFFF6FBFD),
        front: const Color(0xFFDDEAEF),
        base: const Color(0xFFA9C0CA),
      ),
      ShelfWood.glass => (
        back: const Color(0xFF3E4A53),
        lip: const Color(0xFF74858F),
        front: const Color(0xFF8FA3AE),
        base: const Color(0xFF54656F),
      ),
    };

class _PlankPainter extends CustomPainter {
  const _PlankPainter(this.wood, this.scale, this.light);

  final ShelfWood wood;
  final double scale;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final s = scale;
    final w = size.width;
    final edge = size.height * .53;
    final inset = math.min(11 * s, w / 8);
    final c = _colors(wood, light);
    final glass = wood == ShelfWood.glass;
    final top = Path()
      ..moveTo(inset, 0)
      ..lineTo(w - inset, 0)
      ..lineTo(w, edge)
      ..lineTo(0, edge)
      ..close();
    final corner = Radius.circular(1.5 * s);
    final front = RRect.fromLTRBAndCorners(
      0,
      edge,
      w,
      size.height,
      bottomLeft: corner,
      bottomRight: corner,
    );
    canvas
      ..drawRRect(
        front.shift(Offset(0, 7 * s)),
        Paint()
          ..color = Color(light ? 0x331D2A33 : 0x73000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * s),
      )
      ..drawPath(
        top,
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, edge), [c.back, c.lip]),
      )
      ..drawRRect(
        front,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, edge), Offset(0, size.height), [c.front, c.base]),
      );
    if (wood == ShelfWood.walnut || wood == ShelfWood.oak) {
      final rnd = math.Random(5);
      final fibres = (w / s / 9).round();
      _grain(canvas, rnd, top, w, 0, edge, fibres);
      _grain(canvas, rnd, Path()..addRRect(front), w, edge, size.height, fibres);
    }
    canvas
      // Свет на ребре.
      ..drawRect(
        Rect.fromLTWH(0, edge - .4 * s, w, .9 * s),
        Paint()..color = Colors.white.withValues(alpha: glass ? .75 : .22),
      )
      // Тень книг на плоскости.
      ..drawPath(
        top,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, edge), [
            Color(light ? (glass ? 0x401D2A33 : 0x4D2A1708) : 0x80000000),
            const Color(0x00000000),
          ]),
      );
  }

  /// Волокна дерева вдоль доски, одни и те же при каждой отрисовке.
  void _grain(Canvas canvas, math.Random rnd, Path clip, double w, double y0, double y1, int n) {
    final s = scale;
    canvas
      ..save()
      ..clipPath(clip);
    double wave() => (rnd.nextDouble() - .5) * 3 * s;
    for (var i = 0; i < n; i++) {
      final y = y0 + (y1 - y0) * rnd.nextDouble();
      final x = rnd.nextDouble() * w - 60 * s;
      final len = (60 + 260 * rnd.nextDouble()) * s;
      canvas.drawPath(
        Path()
          ..moveTo(x, y)
          ..cubicTo(x + len * .3, y + wave(), x + len * .7, y + wave(), x + len, y),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = (.3 + .7 * rnd.nextDouble()) * s
          ..color = (rnd.nextInt(3) == 0 ? Colors.white : const Color(0xFF2A1708)).withValues(
            alpha: .06 + .14 * rnd.nextDouble(),
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PlankPainter old) =>
      old.wood != wood || old.scale != scale || old.light != light;
}
