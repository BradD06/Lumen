import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'figure.dart';

// Свои украшения поверх полки (Брэд, 02.01.2027): стоят где угодно, не глядя на доски.

/// Украшение высотой [height]: картинка, наклон, отражение и тень на том, что за ним.
class ToyArt extends StatelessWidget {
  const ToyArt({super.key, required this.toy, required this.height, this.path, this.framePath});

  final ShelfToy toy;
  final double height;

  /// Файлы картинки и своей рамки; `null` — из хранилища.
  final String? path;
  final String? framePath;

  @override
  Widget build(BuildContext context) {
    // Тень по силуэту: предмет сидит перед книгами, а не нарисован на них. Падает она всегда
    // вниз и вправо, как бы ни повернули украшение.
    final a = toy.tilt * math.pi / 180, c = math.cos(a), s = math.sin(a);
    const fall = Offset(.02, .03);
    final shadow = Offset(
      (fall.dx * c + fall.dy * s) * (toy.flip ? -1 : 1),
      fall.dy * c - fall.dx * s,
    );
    return RepaintBoundary(
      child: Transform.rotate(
        angle: toy.tilt * math.pi / 180,
        child: Transform.flip(
          flipX: toy.flip,
          child: FigureArt(
            figure: toy.figure,
            height: height,
            path: path,
            framePath: framePath,
            standing: false,
            shadow: shadow,
          ),
        ),
      ),
    );
  }
}

/// Место украшения с наклоном [tilt] (градусы): сколько занимает прямоугольник [rect].
Rect tiltedBounds(Rect rect, double tilt) {
  final a = tilt * math.pi / 180;
  final c = math.cos(a).abs(), s = math.sin(a).abs();
  return Rect.fromCenter(
    center: rect.center,
    width: rect.width * c + rect.height * s,
    height: rect.width * s + rect.height * c,
  );
}

/// Настройка украшения: меняется сразу на полке над шторкой. Место — пальцем на полке.
class ToyPanel extends StatelessWidget {
  const ToyPanel({
    super.key,
    required this.toy,
    required this.last,
    required this.onChanged,
    required this.onEdit,
    required this.onCopy,
    required this.onBetween,
    required this.onTop,
    required this.onRemove,
    required this.onDone,
  });

  final ShelfToy toy;

  /// Уже поверх остальных.
  final bool last;
  final ValueChanged<ShelfToy> onChanged;

  /// Открыть редактор: свет, цвет, контур, фон.
  final VoidCallback onEdit;

  /// Поставить рядом такое же.
  final VoidCallback onCopy;

  /// Поставить на доску между книгами.
  final VoidCallback onBetween;
  final VoidCallback onTop;
  final VoidCallback onRemove;
  final VoidCallback onDone;

  static final _span = math.log(ShelfToy.sizeMax / ShelfToy.sizeMin);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Своё украшение',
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
          padding: EdgeInsets.zero,
          children: [
            Text(
              'Тащите куда угодно: на край доски, на стопку книг, поверх обложек. Кружок в углу '
              'меняет размер.',
              style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
            ),
            const SizedBox(height: 12),
            AccentButton(label: 'Свет, цвет и форма', onPressed: onEdit),
            const SizedBox(height: 12),
            _caption('Размер'),
            ThickSlider(
              value: (math.log(toy.size / ShelfToy.sizeMin) / _span).clamp(0.0, 1.0),
              label: 'Размер',
              onChanged: (v) =>
                  onChanged(toy.copyWith(size: ShelfToy.sizeMin * math.exp(_span * v))),
            ),
            const SizedBox(height: 12),
            _caption('Наклон'),
            ThickSlider(
              value: (toy.tilt / ShelfToy.tiltMax + 1) / 2,
              label: 'Наклон',
              onChanged: (v) {
                final tilt = (v * 2 - 1) * ShelfToy.tiltMax;
                // Около середины встаёт ровно.
                onChanged(toy.copyWith(tilt: tilt.abs() < 3 ? 0 : tilt));
              },
            ),
            const SizedBox(height: 14),
            _pair(
              QuietButton(
                label: 'Отразить',
                onPressed: () => onChanged(toy.copyWith(flip: !toy.flip)),
              ),
              QuietButton(label: 'Ещё такое же', onPressed: onCopy),
            ),
            const SizedBox(height: 10),
            _pair(
              QuietButton(label: 'Между книгами', onPressed: onBetween),
              last ? null : QuietButton(label: 'Выше всех', onPressed: onTop),
            ),
            const SizedBox(height: 10),
            OutlineButton(label: 'Убрать', onPressed: onRemove),
          ],
        ),
      ),
    ],
  );

  Widget _caption(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ExcludeSemantics(
      child: Text(text, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
    ),
  );

  Widget _pair(Widget a, Widget? b) => Row(
    spacing: 10,
    children: [
      Expanded(child: a),
      if (b != null) Expanded(child: b),
    ],
  );
}
