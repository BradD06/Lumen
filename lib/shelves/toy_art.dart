import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'figure.dart';

// Свои украшения поверх полки (Брэд, 02.01.2027): стоят где угодно, не глядя на доски.

/// Украшение высотой [height]: картинка, наклон, отражение и тень на том, что за ним.
class ToyArt extends StatelessWidget {
  const ToyArt({super.key, required this.toy, required this.height});

  final ShelfToy toy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final picture = FigureArt(figure: toy.figure, height: height, standing: false);
    final soft = height * .02;
    return RepaintBoundary(
      child: Transform.rotate(
        angle: toy.tilt * math.pi / 180,
        child: Transform.flip(
          flipX: toy.flip,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Тень по силуэту: предмет сидит перед книгами, а не нарисован на них.
              Transform.translate(
                offset: Offset(toy.flip ? -soft : soft, soft * 1.5),
                child: ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft),
                  child: ColorFiltered(
                    colorFilter: const ColorFilter.mode(Color(0x73000000), BlendMode.srcIn),
                    child: picture,
                  ),
                ),
              ),
              picture,
            ],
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
    required this.onPicture,
    required this.onBetween,
    required this.onTop,
    required this.onRemove,
    required this.onDone,
  });

  final ShelfToy toy;

  /// Уже поверх остальных.
  final bool last;
  final ValueChanged<ShelfToy> onChanged;

  /// Фон, обрезка, рамка, другая картинка.
  final VoidCallback onPicture;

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
              'Тащите пальцем куда угодно: на край доски, на стопку книг, поверх обложек. '
              'Кружок в углу меняет размер.',
              style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
            ),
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
              QuietButton(label: 'Фон и рамка', onPressed: onPicture),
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
