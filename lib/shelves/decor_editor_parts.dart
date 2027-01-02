import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_sheet.dart' show Swatches;
import '../library/widgets.dart';
import '../theme/graphite.dart';
import 'hang_art.dart' show hangColors;

// Кусочки редактора украшения: шаги назад и вперёд, ползунок с числом, выбор цвета, рисунок
// полки и кружков на картинке.

const undoIcon = 'M9 14L4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3';
const redoIcon = 'M15 14l5-5-5-5M20 9H10a6 6 0 0 0 0 12h3';
const sunIcon =
    'M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2'
    'M7 17l-2 2';
const moonIcon = 'M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z';

/// Контур: наклейка, тушь и цвета света.
const outlineColors = [0xFFFFFFFF, 0xFF15161A, ...hangColors];

/// Шаги правки. Пока тянут один ползунок ([set] с тем же `knob`), это один шаг.
final class EditSteps<T> {
  EditSteps(this._now);

  static const _most = 200;
  static const _pause = Duration(milliseconds: 900);

  T _now;
  final _past = <T>[], _next = <T>[];
  String? _knob;
  var _held = false;
  DateTime _last = DateTime(0);

  T get now => _now;
  bool get canUndo => _past.isNotEmpty;
  bool get canRedo => _next.isNotEmpty;

  void set(T value, [String? knob]) {
    final time = DateTime.now();
    final same = knob != null && knob == _knob && (_held || time.difference(_last) < _pause);
    _knob = knob;
    _last = time;
    if (value == _now) return;
    if (!same) {
      _past.add(_now);
      if (_past.length > _most) _past.removeAt(0);
    }
    _next.clear();
    _now = value;
  }

  /// Палец на картинке: всё до [end] — один шаг, сколько бы его ни держали.
  void begin() {
    _knob = null;
    _held = true;
  }

  /// Следующая правка — новый шаг, даже если ползунок тот же.
  void end() {
    _knob = null;
    _held = false;
  }

  void undo() {
    if (_past.isEmpty) return;
    _next.add(_now);
    _now = _past.removeLast();
    _knob = null;
  }

  void redo() {
    if (_next.isEmpty) return;
    _past.add(_now);
    _now = _next.removeLast();
    _knob = null;
  }
}

class KnobCaption extends StatelessWidget {
  const KnobCaption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
  );
}

class Hint extends StatelessWidget {
  const Hint(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 14),
    child: Text(text, style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted)),
  );
}

/// Ползунок с подписью и числом; [onReset] — «Сбросить» рядом с числом.
class Knob extends StatelessWidget {
  const Knob({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.text,
    this.onReset,
  });

  final String label;
  final double value;

  /// `null` — проценты.
  final String? text;
  final ValueChanged<double> onChanged;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Text(label, style: muted.copyWith(color: Graphite.text)),
                ),
              ),
              if (onReset != null)
                Semantics(
                  button: true,
                  label: 'Сбросить: $label',
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onReset,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Text('Сбросить', style: muted),
                    ),
                  ),
                ),
              ExcludeSemantics(
                child: Text(
                  text ?? '${(value * 100).round()} %',
                  style: muted.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
            ],
          ),
          ThickSlider(value: value.clamp(0.0, 1.0), label: label, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Цвет: готовые кружки, полоса всех оттенков и насыщенность. `onChanged` получает и имя
/// ползунка, если его тянут.
class ColorChoice extends StatelessWidget {
  const ColorChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.colors = hangColors,
  });

  final int value;
  final List<int> colors;
  final void Function(int color, String? knob) onChanged;

  @override
  Widget build(BuildContext context) {
    final hsv = HSVColor.fromColor(Color(value));
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Swatches(
            value: value,
            colors: [...colors, if (!colors.contains(value)) value],
            onChanged: (c) => onChanged(c!, null),
          ),
          HueBar(
            hue: hsv.hue,
            onChanged: (h) => onChanged(
              // Белому и чёрному оттенок сам по себе не виден.
              HSVColor.fromAHSV(
                1,
                h,
                math.max(.55, hsv.saturation),
                math.max(.6, hsv.value),
              ).toColor().toARGB32(),
              'hue',
            ),
          ),
          Knob(
            label: 'Сочность цвета',
            value: hsv.saturation,
            onChanged: (v) =>
                onChanged(hsv.withSaturation(math.max(.02, v)).toColor().toARGB32(), 'saturation'),
          ),
        ],
      ),
    );
  }
}

/// Полоса всех оттенков.
class HueBar extends StatelessWidget {
  const HueBar({super.key, required this.hue, required this.onChanged});

  final double hue;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: 'Любой цвет',
    value: '${hue.round()}°',
    increasedValue: '${((hue + 15) % 360).round()}°',
    decreasedValue: '${((hue - 15) % 360).round()}°',
    onIncrease: () => onChanged((hue + 15) % 360),
    onDecrease: () => onChanged((hue - 15) % 360),
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        void at(Offset p) => onChanged((p.dx / width).clamp(0.0, .999) * 360);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => at(d.localPosition),
          onHorizontalDragStart: (d) => at(d.localPosition),
          onHorizontalDragUpdate: (d) => at(d.localPosition),
          child: SizedBox(
            height: 34,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  top: 9,
                  bottom: 9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: LinearGradient(
                        colors: [
                          for (var h = 0; h <= 360; h += 30)
                            HSVColor.fromAHSV(1, h % 360, .75, 1).toColor(),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (hue / 360 * width - 11).clamp(0, math.max(0, width - 22)),
                  top: 6,
                  width: 22,
                  height: 22,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: HSVColor.fromAHSV(1, hue, .75, 1).toColor(),
                      border: Border.all(color: const Color(0xFFFFFFFF), width: 2.5),
                      boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 4)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Кнопка-таблетка света со своим цветом.
class GlowChip extends StatelessWidget {
  const GlowChip({
    super.key,
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
        decoration: BoxDecoration(
          color: selected ? Graphite.text : Graphite.glassFillStrong,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: color, blurRadius: 7)],
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? Graphite.background : Graphite.text,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Готовые перекраски: фигурка как из другого материала.
enum Coating {
  none('Как есть'),
  gold('Золото', 0xFFE8B84A),
  bronze('Бронза', 0xFFB87A4B),
  silver('Серебро', 0xFFC3CBD6),
  marble('Мрамор', 0xFFF1ECE2),
  own('Свой цвет', 0xFF7FB2FF);

  const Coating(this.title, [this.color]);

  final String title;
  final int? color;

  static Coating of(FigureLook look) =>
      look.tint == null ? none : values.firstWhere((c) => c.color == look.tint, orElse: () => own);

  FigureLook on(FigureLook look) =>
      color == null ? look.copyWith(clearTint: true) : look.copyWith(tint: color);
}

/// Кружок кисти под пальцем или мышью: виден на светлом и на тёмном.
class BrushRing extends StatelessWidget {
  const BrushRing({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.fromBorderSide(BorderSide(color: Color(0xB3000000), width: 3)),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.fromBorderSide(BorderSide(color: Color(0xFFFFFFFF), width: 1.5)),
      ),
    ),
  );
}

/// Кусочек полки с двумя корешками обычного роста слева от украшения.
class ShelfPiecePainter extends CustomPainter {
  const ShelfPiecePainter({
    required this.floor,
    required this.row,
    required this.left,
    required this.book,
    required this.board,
  });

  final double floor;
  final double row;

  /// Левый край украшения.
  final double left;
  final Color book;
  final Color board;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromLTRBR(18, floor, size.width - 18, floor + 7, const Radius.circular(3)),
      Paint()..color = board,
    );
    final paint = Paint()..color = book.withValues(alpha: book.a * .55);
    for (final (x, w, h) in const [(.19, .15, .84), (.37, .16, .8)]) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          left - x * row,
          floor - h * row,
          left - (x - w) * row,
          floor,
          const Radius.circular(3),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(ShelfPiecePainter old) =>
      old.floor != floor ||
      old.row != row ||
      old.left != left ||
      old.book != book ||
      old.board != board;
}

/// Рамка вокруг украшения и кружки: размер в углу, наклон сверху.
class HandlesPainter extends CustomPainter {
  const HandlesPainter({
    required this.rect,
    required this.tilt,
    required this.sizeDot,
    required this.turnDot,
    required this.color,
    required this.ring,
  });

  final Rect rect;
  final double tilt;
  final Offset sizeDot;
  final Offset? turnDot;
  final Color color;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(tilt * math.pi / 180);
    final box = Rect.fromCenter(center: Offset.zero, width: rect.width, height: rect.height);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), line);
    if (turnDot != null) canvas.drawLine(box.topCenter, box.topCenter - const Offset(0, 24), line);
    canvas.restore();
    for (final dot in [sizeDot, ?turnDot]) {
      canvas.drawCircle(dot, 10, Paint()..color = ring);
      canvas.drawCircle(dot, 7.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(HandlesPainter old) =>
      old.rect != rect ||
      old.tilt != tilt ||
      old.sizeDot != sizeDot ||
      old.turnDot != turnDot ||
      old.color != color;
}
