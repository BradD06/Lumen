import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart' show inkOn;
import '../theme/graphite.dart';

/// Во сколько раз табличка крупнее обычной: размер 0…1 → 0.75…1.45.
double _grow(ShelfGroup g) => .75 + .7 * g.size;

/// Высота таблички на полке масштаба [scale].
double plaqueHeight(ShelfGroup g, double scale) => 22 * scale * _grow(g);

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
  const Plaque({super.key, required this.group, this.scale = 1});

  final ShelfGroup group;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final grow = _grow(group);
    final height = plaqueHeight(group, scale);
    final base = group.color == null ? plaqueBase(group.style) : Color(group.color!);
    final font = 10.5 * scale * grow;
    final radius = BorderRadius.circular(
      group.style == PlaqueStyle.paper ? 2 * scale : 4 * scale * grow,
    );
    final (
      BoxDecoration box,
      Color ink,
      String? family,
      List<Shadow>? glow,
    ) = switch (group.style) {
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
        'PT Serif',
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
        'Literata',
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
        'PT Serif',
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
        null,
        [Shadow(color: base, blurRadius: 8 * scale)],
      ),
    };
    final screws = group.style == PlaqueStyle.brass;
    return MediaQuery.withNoTextScaling(
      child: Container(
        height: height,
        constraints: BoxConstraints(minWidth: 40 * scale * grow),
        padding: EdgeInsets.symmetric(horizontal: (screws ? 14 : 9) * scale * grow),
        decoration: box,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (screws)
              for (final side in [-1.0, 1.0])
                Positioned(
                  left: side < 0 ? -9 * scale * grow : null,
                  right: side > 0 ? -9 * scale * grow : null,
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: family,
                fontSize: font,
                height: 1,
                letterSpacing: group.style == PlaqueStyle.brass ? .6 * scale : 0,
                fontWeight: FontWeight.w600,
                fontVariations: const [FontVariation('wght', 600)],
                color: ink,
                shadows: glow,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
