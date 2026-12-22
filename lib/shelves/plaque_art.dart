import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart' show inkOn;
import '../theme/graphite.dart';

/// Во сколько раз табличка крупнее обычной: размер 0…1 → 0.75…1.45.
double _grow(ShelfGroup g) => .75 + .7 * g.size;

/// Высота таблички на полке масштаба [scale].
double plaqueHeight(ShelfGroup g, double scale) => 18 * scale * _grow(g);

/// Больше строк надпись не занимает: дальше — многоточие.
const _maxLines = 3;

/// Высота строки надписи к размеру шрифта.
const _lineHeight = 1.1;

double _font(ShelfGroup g, double scale) => 8.8 * scale * _grow(g);

/// Отступ надписи от края таблички (у латуни — место под винты).
double _pad(ShelfGroup g, double scale) =>
    (g.style == PlaqueStyle.brass ? 12 : 8) * scale * _grow(g);

String? _family(PlaqueStyle style) => switch (style) {
  PlaqueStyle.brass || PlaqueStyle.paper => 'PT Serif',
  PlaqueStyle.wood => 'Literata',
  PlaqueStyle.chalk || PlaqueStyle.glow => null,
};

TextStyle _textStyle(ShelfGroup g, double scale, {Color? color, List<Shadow>? shadows}) =>
    TextStyle(
      fontFamily: _family(g.style),
      fontSize: _font(g, scale),
      height: _lineHeight,
      letterSpacing: g.style == PlaqueStyle.brass ? .6 * scale : 0,
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation('wght', 600)],
      color: color,
      shadows: shadows,
    );

/// Размер таблички (Брэд, 15.12.2026). Без [fit] — надпись в одну строку. С [fit]
/// (ширина книг группы) табличка не шире книг: слова переносятся на новые строки и стоят
/// по центру; шире книг — только если одно слово само не влезает. Не шире [limit] (полки).
Size plaqueSize(ShelfGroup g, double scale, {double? fit, double limit = double.infinity}) {
  final pad = 2 * _pad(g, scale);
  final style = _textStyle(g, scale);
  double widthOf(String text) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      textScaler: TextScaler.noScaling,
    )..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  final natural = widthOf(g.name) + pad;
  final one = plaqueHeight(g, scale);
  if (fit == null) return Size(natural, one);
  if (natural <= fit) return Size(natural.clamp(0.0, limit), one);
  var word = 0.0;
  for (final w in g.name.split(RegExp(r'\s+'))) {
    if (w.isNotEmpty) word = math.max(word, widthOf(w));
  }
  final width = math.min(math.max(fit, word + pad + 1), math.min(natural, limit));
  final p = TextPainter(
    text: TextSpan(text: g.name, style: style),
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    maxLines: _maxLines,
    ellipsis: '…',
    textScaler: TextScaler.noScaling,
  )..layout(maxWidth: math.max(1, width - pad));
  final lines = p.computeLineMetrics().length.clamp(1, _maxLines);
  p.dispose();
  return Size(width, one + (lines - 1) * _font(g, scale) * _lineHeight);
}

/// Цвет таблички по умолчанию для её вида.
Color plaqueBase(PlaqueStyle style) => switch (style) {
  PlaqueStyle.brass => const Color(0xFFC9A55A),
  PlaqueStyle.wood => const Color(0xFF6E4C33),
  PlaqueStyle.chalk => const Color(0xFF2E3532),
  PlaqueStyle.paper => const Color(0xFFEDE4CF),
  PlaqueStyle.glow => Graphite.amber,
};

/// Табличка с названием группы книг: латунь, дерево, мел, бумажный ярлык или подсветка.
class Plaque extends StatelessWidget {
  const Plaque({super.key, required this.group, this.scale = 1, this.fit, this.limit, this.height});

  final ShelfGroup group;
  final double scale;

  /// Ширина книг группы: табличка не шире её, надпись переносится ([plaqueSize]).
  final double? fit;

  /// Высота, общая для табличек ряда; `null` — по своей надписи.
  final double? height;

  /// Ширина полки: шире табличка не бывает.
  final double? limit;

  @override
  Widget build(BuildContext context) {
    final grow = _grow(group);
    final size = plaqueSize(group, scale, fit: fit, limit: limit ?? double.infinity);
    final base = group.color == null ? plaqueBase(group.style) : Color(group.color!);
    final radius = BorderRadius.circular(
      group.style == PlaqueStyle.paper ? 2 * scale : 4 * scale * grow,
    );
    final (BoxDecoration box, Color ink, List<Shadow>? glow) = switch (group.style) {
      PlaqueStyle.brass => (
        BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(base, Colors.white, .35)!,
              base,
              Color.lerp(base, Colors.black, .3)!,
            ],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 2)),
          ],
        ),
        Color.lerp(base, Colors.black, .72)!,
        null,
      ),
      PlaqueStyle.wood => (
        BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(base, Colors.white, .12)!, Color.lerp(base, Colors.black, .2)!],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 2)),
          ],
        ),
        Color.lerp(base, Colors.white, .75)!,
        null,
      ),
      PlaqueStyle.chalk => (
        BoxDecoration(
          color: base,
          borderRadius: radius,
          border: Border.all(color: const Color(0xFF7A5A3E), width: 2 * scale),
          boxShadow: const [
            BoxShadow(color: Color(0x59000000), blurRadius: 4, offset: Offset(0, 2)),
          ],
        ),
        const Color(0xE6FFFFFF),
        null,
      ),
      PlaqueStyle.paper => (
        BoxDecoration(
          color: base,
          borderRadius: radius,
          boxShadow: const [
            BoxShadow(color: Color(0x4D000000), blurRadius: 3, offset: Offset(0, 1.5)),
          ],
        ),
        inkOn(base),
        null,
      ),
      PlaqueStyle.glow => (
        BoxDecoration(
          color: const Color(0xCC141418),
          borderRadius: radius,
          border: Border.all(color: base.withValues(alpha: .45)),
          boxShadow: [BoxShadow(color: base.withValues(alpha: .35), blurRadius: 12 * scale)],
        ),
        base,
        [Shadow(color: base, blurRadius: 8 * scale)],
      ),
    };
    final screws = group.style == PlaqueStyle.brass;
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: fit == null ? null : size.width,
        height: height ?? size.height,
        constraints: fit == null ? BoxConstraints(minWidth: 40 * scale * grow) : null,
        padding: EdgeInsets.symmetric(horizontal: _pad(group, scale)),
        decoration: box,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (screws)
              for (final side in [-1.0, 1.0])
                Positioned(
                  left: side < 0 ? -8 * scale * grow : null,
                  right: side > 0 ? -8 * scale * grow : null,
                  child: Container(
                    width: 3.5 * scale * grow,
                    height: 3.5 * scale * grow,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color.lerp(base, Colors.black, .45),
                    ),
                  ),
                ),
            if (group.style == PlaqueStyle.paper)
              Positioned(
                left: -5 * scale * grow,
                child: Container(
                  width: 3 * scale * grow,
                  height: 3 * scale * grow,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x59000000)),
                ),
              ),
            Text(
              group.name,
              maxLines: fit == null ? 1 : _maxLines,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: _textStyle(group, scale, color: ink, shadows: glow),
            ),
          ],
        ),
      ),
    );
  }
}
