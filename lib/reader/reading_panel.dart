import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Полоса прогресса: янтарь по серой дорожке (DESIGN.md: янтарь — только слово
/// под голосом и прогресс). Нажатие или перетаскивание переносит на это место.
/// Стоит в шторке плеера.
class ReadingProgressBar extends StatelessWidget {
  const ReadingProgressBar({super.key, required this.value, this.onSeek, this.label});

  /// От 0 до 1.
  final double value;

  /// Куда перейти (0…1); `null` — полоса только показывает.
  final ValueChanged<double>? onSeek;

  /// Для чтения с экрана: «Прочитано 45 %».
  final String? label;

  static const height = 4.0;

  void _seekAt(BuildContext context, Offset local) {
    final width = (context.findRenderObject()! as RenderBox).size.width;
    if (width > 0) onSeek!((local.dx / width).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    final bar = SizedBox(
      // Высокая зона нажатия, тонкая полоса.
      height: 20,
      child: Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: Shade.of(context).track),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: v,
                  child: ColoredBox(color: Shade.of(context).amber),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      label: label,
      value: '${(v * 100).round()} %',
      slider: onSeek != null,
      child: onSeek == null
          ? bar
          : MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Builder(
                builder: (context) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onTapDown: (d) => _seekAt(context, d.localPosition),
                  onHorizontalDragUpdate: (d) => _seekAt(context, d.localPosition),
                  child: bar,
                ),
              ),
            ),
    );
  }
}
