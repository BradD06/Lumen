import 'package:flutter_svg/flutter_svg.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Предметы для полок — рисунки, как обложки: в спокойных цветах, а не монохромные.
/// Размер — ширина и высота при масштабе 1 (полка 150 pt).
(double, double, String) decorArt(Decor decor) => switch (decor) {
  Decor.plant => (
    56,
    84,
    '<svg viewBox="0 0 56 84"><path d="M28 50 C22 34 10 30 6 18 C18 20 26 30 28 44Z" fill="#5F7F5A"/>'
        '<path d="M28 48 C30 30 40 22 50 14 C50 28 40 38 29 47Z" fill="#6F9168"/>'
        '<path d="M28 50 C26 30 28 16 30 4 C36 16 34 34 29 50Z" fill="#4E6E4A"/>'
        '<path d="M28 52 C20 44 8 44 2 38 C12 34 22 40 28 50Z" fill="#567A51"/>'
        '<path d="M12 52 h32 l-4 30 h-24z" fill="#A9654A"/>'
        '<rect x="10" y="50" width="36" height="6" rx="2" fill="#BC7558"/></svg>',
  ),
  Decor.lamp => (
    58,
    96,
    '<svg viewBox="0 0 58 96"><path d="M14 92 h30" stroke="#2A2B2F" stroke-width="6" '
        'stroke-linecap="round"/><path d="M29 90 L18 52 L34 28" stroke="#4A4B52" stroke-width="4" '
        'fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M24 14 L50 26 L40 42 Z" fill="#D9D9DC"/><circle cx="42" cy="36" r="4" '
        'fill="#FFF1D6"/></svg>',
  ),
  Decor.candle => (
    30,
    60,
    '<svg viewBox="0 0 30 60"><ellipse cx="15" cy="10" rx="5" ry="9" fill="#FFE7B8" '
        'opacity="0.9"/><path d="M15 4 C18 9 17 14 15 16 C13 14 12 9 15 4Z" fill="#FFF7E6"/>'
        '<rect x="14" y="16" width="2" height="5" fill="#2A2B2F"/>'
        '<rect x="6" y="20" width="18" height="34" rx="3" fill="#E9E4DA"/>'
        '<rect x="3" y="53" width="24" height="6" rx="3" fill="#5A5B60"/></svg>',
  ),
  Decor.bookend => (
    26,
    70,
    '<svg viewBox="0 0 26 70"><path d="M2 68 V8 C2 4 6 2 10 4 L22 12 V68Z" fill="#3A3B40"/>'
        '<path d="M2 68 H24" stroke="#55565C" stroke-width="3" stroke-linecap="round"/></svg>',
  ),
  Decor.cat => (
    50,
    62,
    '<svg viewBox="0 0 50 62"><path d="M14 60 C6 60 6 40 12 30 C10 24 11 16 13 8 L19 16 '
        'C22 15 26 15 29 16 L35 8 C37 16 38 24 36 30 C42 40 42 60 34 60Z" fill="#E9E7E2"/>'
        '<path d="M34 58 C44 58 48 50 44 44" stroke="#E9E7E2" stroke-width="5" fill="none" '
        'stroke-linecap="round"/><circle cx="19" cy="24" r="1.8" fill="#2A2B2F"/>'
        '<circle cx="29" cy="24" r="1.8" fill="#2A2B2F"/><path d="M22 29 q2 2 4 0" '
        'stroke="#2A2B2F" stroke-width="1.3" fill="none" stroke-linecap="round"/></svg>',
  ),
  Decor.globe => (
    54,
    78,
    '<svg viewBox="0 0 54 78"><circle cx="27" cy="30" r="22" fill="#3F6E8C"/>'
        '<path d="M14 22 c6 -4 12 2 10 8 c-2 6 6 8 4 14 c-6 2 -14 -4 -16 -10z M32 14 c6 0 12 6 '
        '10 12 c-4 0 -8 -4 -10 -12z" fill="#7FA36B"/><path d="M5 30 a22 22 0 0 0 44 0" '
        'stroke="#B8A27A" stroke-width="2.5" fill="none"/><path d="M27 52 v12" stroke="#B8A27A" '
        'stroke-width="3"/><path d="M15 74 h24 l-3 -10 h-18z" fill="#8C7550"/></svg>',
  ),
  Decor.frame => (
    60,
    76,
    '<svg viewBox="0 0 60 76"><rect x="2" y="2" width="56" height="72" rx="3" fill="#2E2F34" '
        'stroke="#55565C" stroke-width="3"/><rect x="10" y="10" width="40" height="56" '
        'fill="#C9B79A"/><path d="M10 54 L22 40 L30 48 L38 36 L50 50 V66 H10Z" fill="#6E7F6A"/>'
        '<circle cx="38" cy="22" r="5" fill="#F1E6CF"/></svg>',
  ),
  Decor.hourglass => (
    34,
    60,
    '<svg viewBox="0 0 34 60"><rect x="3" y="2" width="28" height="5" rx="2" fill="#8C7550"/>'
        '<rect x="3" y="53" width="28" height="5" rx="2" fill="#8C7550"/>'
        '<path d="M7 7 C7 20 15 24 15 30 C15 36 7 40 7 53 H27 C27 40 19 36 19 30 C19 24 27 20 27 '
        '7Z" fill="#FFFFFF" fill-opacity="0.18" stroke="#D9D9DC" stroke-width="1.5"/>'
        '<path d="M10 53 C12 46 22 46 24 53Z" fill="#D8B98A"/></svg>',
  ),
  Decor.garland => (
    90,
    40,
    '<svg viewBox="0 0 90 40"><path d="M2 6 Q 45 34 88 6" stroke="#55565C" stroke-width="1.5" '
        'fill="none"/><circle cx="12" cy="13" r="4" fill="#FFF1D6"/><circle cx="28" cy="21" r="4" '
        'fill="#FFE2A8"/><circle cx="45" cy="23" r="4" fill="#FFF1D6"/><circle cx="62" cy="21" '
        'r="4" fill="#FFE2A8"/><circle cx="78" cy="13" r="4" fill="#FFF1D6"/></svg>',
  ),
};

/// Рисунок предмета в масштабе [scale].
class DecorPicture extends StatelessWidget {
  const DecorPicture({super.key, required this.decor, this.scale = 1});

  final Decor decor;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final (w, h, svg) = decorArt(decor);
    return Semantics(
      label: decor.title,
      image: true,
      child: SvgPicture.string(svg, width: w * scale, height: h * scale),
    );
  }
}

/// Плашка полки по дереву.
BoxDecoration plankOf(ShelfWood wood) => switch (wood) {
  ShelfWood.walnut => _plank(const Color(0xFF6E4C33), const Color(0xFF4E3423), .12),
  ShelfWood.oak => _plank(const Color(0xFFB08A60), const Color(0xFF87663F), .25),
  ShelfWood.graphite => _plank(const Color(0xFF45464C), const Color(0xFF2E2F34), .14),
  ShelfWood.glass => BoxDecoration(
    borderRadius: BorderRadius.circular(4),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: Graphite.isLight
          ? const [Color(0xFFF7FBFC), Color(0xFFC6D5DC)]
          : const [Color(0xFF8D9CA6), Color(0xFF4C5862)],
    ),
    border: Border.all(color: Graphite.isLight ? Colors.white : const Color(0x4DFFFFFF)),
    boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 10))],
  ),
};

BoxDecoration _plank(Color top, Color bottom, double edge) => BoxDecoration(
  borderRadius: BorderRadius.circular(3),
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color.lerp(top, Colors.white, edge * .5)!, top, bottom],
    stops: const [0, .12, 1],
  ),
  boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 8))],
);

/// Стена за полкой: ровный цвет, как фон приложения.
Color wallOf(ShelfWall wall) => switch (wall) {
  ShelfWall.graphite => Graphite.background,
  ShelfWall.warm => const Color(0xFF2A2724),
  ShelfWall.night => const Color(0xFF161A22),
  ShelfWall.moss => const Color(0xFF1F2420),
  ShelfWall.black => const Color(0xFF0E0E10),
};
