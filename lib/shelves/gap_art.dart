import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'shelf_move.dart';

// Пустое место на полке (Брэд, 29.12.2026): невидимая «книга», ширину которой меняют.

/// Высота пустого места — доля ряда, как у книг.
const gapHeight = .9;

/// Пустое место, когда его надо видеть: в «Украсить», под пальцем и на плитке.
class GapFrame extends StatelessWidget {
  const GapFrame({super.key, required this.width, required this.height, this.selected = false});

  final double width;
  final double height;
  final bool selected;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, height),
    painter: _GapPainter(
      line: selected ? Graphite.accent : Graphite.textMuted,
      fill: Graphite.text.withValues(alpha: selected ? .1 : .05),
      thick: selected ? 2 : 1.5,
    ),
  );
}

class _GapPainter extends CustomPainter {
  const _GapPainter({required this.line, required this.fill, required this.thick});

  final Color line;
  final Color fill;
  final double thick;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(thick / 2),
      Radius.circular(math.min(8, size.width / 3)),
    );
    canvas.drawRRect(box, Paint()..color = fill);
    final pen = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = thick;
    for (final m in (Path()..addRRect(box)).computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), pen);
      }
    }
  }

  // Нажимается всё место, а не только пунктир.
  @override
  bool hitTest(Offset position) => true;

  @override
  bool shouldRepaint(_GapPainter old) => old.line != line || old.fill != fill || old.thick != thick;
}

/// Плитка «Пустое место» в шторке «Украсить»: нажать или перетащить на полку.
class GapTile extends StatelessWidget {
  const GapTile({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Пустое место',
    excludeSemantics: true,
    child: ShelfItemDraggable(
      item: const ShelfItem.gap(ShelfItem.gapNew),
      size: const Size(52, 135),
      picture: const GapFrame(width: 52, height: 135),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 92,
          height: 112,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Graphite.glassFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Graphite.glassBorder),
          ),
          child: Column(
            spacing: 6,
            children: [
              const Expanded(child: Center(child: GapFrame(width: 34, height: 62))),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Пустое место',
                  maxLines: 1,
                  style: TextStyle(fontSize: 12, color: Graphite.text),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Настройка пустого места: ширина меняется сразу на полке над шторкой.
class GapPanel extends StatelessWidget {
  const GapPanel({
    super.key,
    required this.width,
    required this.widest,
    required this.onChanged,
    required this.onRemove,
    required this.onDone,
  });

  /// Ширина в высотах ряда (`ShelfItem.gap`) и самая большая — во всю доску.
  final double width;
  final double widest;
  final ValueChanged<double> onChanged;
  final VoidCallback onRemove;
  final VoidCallback onDone;

  // Ползунок по квадрату: узкие места, в книгу-две, подбирают точнее.
  double get _value =>
      math.sqrt(((width - ShelfItem.gapMin) / (widest - ShelfItem.gapMin)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Пустое место',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          SizedBox(
            height: 36,
            child: QuietButton(label: 'Готово', onPressed: onDone),
          ),
        ],
      ),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.only(top: 10),
          children: [
            Text(
              'Тяните за кружок на полке или двигайте ползунок. '
              'Зажмите место, чтобы переставить.',
              style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
            ),
            const SizedBox(height: 14),
            ThickSlider(
              value: _value,
              label: 'Ширина',
              onChanged: (v) => onChanged(ShelfItem.gapMin + (widest - ShelfItem.gapMin) * v * v),
            ),
            const SizedBox(height: 14),
            OutlineButton(label: 'Убрать', onPressed: onRemove),
          ],
        ),
      ),
    ],
  );
}
