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
    '<svg viewBox="0 0 56 84"><defs><linearGradient id="p" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#7E4632"/><stop offset=".32" stop-color="#C98362"/>'
        '<stop offset="1" stop-color="#6B3A29"/></linearGradient>'
        '<linearGradient id="l" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#7FA277"/><stop offset=".5" stop-color="#5C8156"/>'
        '<stop offset=".52" stop-color="#486B45"/><stop offset="1" stop-color="#3B5A3A"/>'
        '</linearGradient></defs>'
        '<path d="M28 52 C24 34 12 32 4 20 C18 18 28 30 30 48Z" fill="url(#l)"/>'
        '<path d="M27 52 C30 32 40 24 53 17 C52 32 42 42 30 51Z" fill="url(#l)"/>'
        '<path d="M27 54 C18 46 8 47 0 41 C11 35 23 40 30 51Z" fill="url(#l)"/>'
        '<path d="M28 54 C36 43 46 44 55 40 C49 51 38 52 30 55Z" fill="url(#l)"/>'
        '<path d="M26 52 C22 30 26 14 30 2 C38 16 37 36 30 52Z" fill="url(#l)"/>'
        '<ellipse cx="28" cy="53" rx="16" ry="3" fill="#33241B"/>'
        '<path d="M12 54 h32 l-4.5 27 q-.5 2.5 -3 2.5 h-17 q-2.5 0 -3 -2.5z" '
        'fill="url(#p)"/>'
        '<path d="M12.2 58 h31.6 l-.6 3.5 h-30.4z" fill="#000" opacity=".22"/>'
        '<rect x="9.5" y="51" width="37" height="7" rx="2.5" fill="url(#p)"/>'
        '<rect x="9.5" y="51" width="37" height="1.5" rx=".7" fill="#fff" opacity=".22"/>'
        '</svg>',
  ),
  Decor.lamp => (
    58,
    96,
    '<svg viewBox="0 0 58 96"><defs><linearGradient id="m" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#2B2C31"/><stop offset=".35" stop-color="#8A8D96"/>'
        '<stop offset="1" stop-color="#25262A"/></linearGradient>'
        '<linearGradient id="s" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#8E3F2E"/><stop offset=".4" stop-color="#D9795B"/>'
        '<stop offset="1" stop-color="#7A3325"/></linearGradient>'
        '<radialGradient id="g" cx=".5" cy=".5" r=".5">'
        '<stop offset="0" stop-color="#FFE3A3" stop-opacity=".75"/>'
        '<stop offset="1" stop-color="#FFC766" stop-opacity="0"/></radialGradient></defs>'
        '<circle cx="43" cy="39" r="15" fill="url(#g)"/>'
        '<path d="M28 88 L18 54 L31 29" stroke="#4A4C54" stroke-width="3.6" fill="none" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M27.2 88 L17.2 54 L30.2 29" stroke="#A6A9B2" stroke-width="1" fill="none" '
        'stroke-linecap="round" stroke-linejoin="round"/>'
        '<circle cx="18" cy="54" r="3.6" fill="url(#m)"/>'
        '<circle cx="43" cy="36" r="5" fill="#FFF1D0"/>'
        '<path d="M27 23 C31 13 42 13 52 26 L37 44 C27 40 24 31 27 23Z" fill="url(#s)"/>'
        '<path d="M52 26 L37 44 C38 36 44 28 52 26Z" fill="#FFE9BD"/>'
        '<circle cx="31" cy="27" r="3" fill="url(#m)"/>'
        '<path d="M10 92 C10 86 20 85 28 85 C36 85 46 86 46 92 V94 H10Z" fill="url(#m)"/>'
        '<path d="M12 91 C15 87.5 22 86.5 27 86.5" stroke="#fff" stroke-width=".9" '
        'opacity=".35" fill="none" stroke-linecap="round"/></svg>',
  ),
  Decor.candle => (
    30,
    60,
    '<svg viewBox="0 0 30 60"><defs><linearGradient id="w" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#C9B697"/><stop offset=".35" stop-color="#FFF6E2"/>'
        '<stop offset="1" stop-color="#B39F80"/></linearGradient>'
        '<linearGradient id="t" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#FFC266" stop-opacity=".95"/>'
        '<stop offset=".5" stop-color="#FFC266" stop-opacity="0"/></linearGradient>'
        '<linearGradient id="b" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#6E5528"/><stop offset=".35" stop-color="#E2C27A"/>'
        '<stop offset="1" stop-color="#5E471F"/></linearGradient></defs>'
        '<rect x="14.4" y="15" width="1.2" height="6" fill="#33241B"/>'
        '<path d="M15 1 C20.5 9 19.5 17 15 17.5 C10.5 17 9.5 9 15 1Z" fill="#FFB648"/>'
        '<path d="M15 6.5 C18 11 17.5 16.5 15 16.8 C12.5 16.5 12 11 15 6.5Z" '
        'fill="#FFF6DC"/><rect x="6" y="20" width="18" height="35" rx="2.5" fill="url(#w)"/>'
        '<rect x="6" y="20" width="18" height="35" rx="2.5" fill="url(#t)"/>'
        '<ellipse cx="15" cy="21" rx="8.6" ry="1.7" fill="#FFE2A6"/>'
        '<path d="M8 21 v9 q0 2 1.4 2 t1.4 -2 v-8z" fill="#FFF6E2"/>'
        '<rect x="1.5" y="54" width="27" height="5.5" rx="2.7" fill="url(#b)"/></svg>',
  ),
  Decor.bookend => (
    26,
    70,
    '<svg viewBox="0 0 26 70"><defs><linearGradient id="f" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#2F3036"/><stop offset=".3" stop-color="#7C7F89"/>'
        '<stop offset=".6" stop-color="#50525A"/><stop offset="1" stop-color="#2A2B30"/>'
        '</linearGradient><linearGradient id="d" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#fff" stop-opacity=".16"/>'
        '<stop offset="1" stop-color="#000" stop-opacity=".3"/></linearGradient></defs>'
        '<path d="M2 66 V9 C2 4 6 2 10 4 L20 11 C22 12.5 22 14 22 16 V66Z" fill="url(#f)"/>'
        '<path d="M2 66 V9 C2 4 6 2 10 4 L20 11 C22 12.5 22 14 22 16 V66Z" fill="url(#d)"/>'
        '<circle cx="12" cy="28" r="5" fill="none" stroke="#D9B35B" stroke-width="1.3"/>'
        '<path d="M12 24.5 V31.5 M8.5 28 H15.5" stroke="#D9B35B" stroke-width=".9"/>'
        '<path d="M3.2 62 V10" stroke="#fff" stroke-width=".8" opacity=".3"/>'
        '<rect x="0" y="65" width="26" height="4.5" rx="1.5" fill="url(#f)"/>'
        '<rect x="0" y="65" width="26" height="1" rx=".5" fill="#fff" opacity=".25"/></svg>',
  ),
  Decor.cat => (
    50,
    62,
    '<svg viewBox="0 0 50 62"><defs><linearGradient id="c" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#8E8279"/><stop offset=".35" stop-color="#EDE3D8"/>'
        '<stop offset="1" stop-color="#8A7D73"/></linearGradient>'
        '<linearGradient id="k" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset=".6" stop-color="#4A3C33" stop-opacity="0"/>'
        '<stop offset="1" stop-color="#4A3C33" stop-opacity=".5"/></linearGradient></defs>'
        '<path d="M33 57 C46 58 49 49 43.5 42" stroke="#A3968B" stroke-width="5.5" '
        'fill="none" stroke-linecap="round"/>'
        '<path d="M13 61 C4 60 6 42 13 33 C9 27 10 18 12 7 L19.5 14.5 C22 13.8 26 13.8 28.5 '
        '14.5 L36 7 C38 18 39 27 35 33 C42 42 44 60 35 61Z" fill="url(#c)"/>'
        '<path d="M13 61 C4 60 6 42 13 33 C9 27 10 18 12 7 L19.5 14.5 C22 13.8 26 13.8 28.5 '
        '14.5 L36 7 C38 18 39 27 35 33 C42 42 44 60 35 61Z" fill="url(#k)"/>'
        '<path d="M14 12 L17.5 16 L13.8 19Z M34 12 L30.5 16 L34.2 19Z" fill="#C99A8C"/>'
        '<path d="M16.5 24.5 q2 -2 4 0 M27.5 24.5 q2 -2 4 0" stroke="#3A302A" '
        'stroke-width="1.4" fill="none" stroke-linecap="round"/>'
        '<path d="M22.8 28 h2.4 l-1.2 1.4z" fill="#8E5B4E"/>'
        '<path d="M24 29.4 q-1.5 2 -3 .8 M24 29.4 q1.5 2 3 .8" stroke="#3A302A" '
        'stroke-width="1" fill="none" stroke-linecap="round"/>'
        '<path d="M20 60 v-9 M28 60 v-9" stroke="#6B5E55" stroke-width="1" opacity=".5"/>'
        '</svg>',
  ),
  Decor.globe => (
    54,
    78,
    '<svg viewBox="0 0 54 78"><defs><radialGradient id="o" cx=".36" cy=".3" r=".78">'
        '<stop offset="0" stop-color="#8FC0D6"/><stop offset=".45" stop-color="#3F7593"/>'
        '<stop offset="1" stop-color="#16303F"/></radialGradient>'
        '<linearGradient id="b" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#6E5528"/><stop offset=".35" stop-color="#E2C27A"/>'
        '<stop offset="1" stop-color="#5E471F"/></linearGradient>'
        '<radialGradient id="h" cx=".36" cy=".3" r=".78">'
        '<stop offset="0" stop-color="#fff" stop-opacity=".22"/>'
        '<stop offset=".5" stop-color="#000" stop-opacity="0"/>'
        '<stop offset="1" stop-color="#000" stop-opacity=".45"/></radialGradient></defs>'
        '<path d="M27 54 V68" stroke="url(#b)" stroke-width="4"/>'
        '<rect x="24.8" y="54" width="4.4" height="14" fill="url(#b)"/>'
        '<circle cx="27" cy="30" r="21" fill="url(#o)"/>'
        '<path d="M14 21 c6 -5 12 1 10 7 c-2 6 6 8 4 15 c-6 3 -13 -4 -15 -11z M31 13 c7 -1 '
        '13 6 11 13 c-4 1 -9 -4 -11 -13z M35 35 c5 -1 8 2 6 7 c-4 2 -7 -3 -6 -7z" '
        'fill="#8FAE74"/><circle cx="27" cy="30" r="21" fill="url(#h)"/>'
        '<path d="M39.3 8.8 A24.5 24.5 0 1 1 8.2 45.7" stroke="#C6A765" stroke-width="2.6" '
        'fill="none" stroke-linecap="round"/>'
        '<path d="M39.8 8.2 A25.3 25.3 0 0 1 52.3 30" stroke="#FFF0C4" stroke-width=".7" '
        'fill="none" opacity=".7"/>'
        '<path d="M13 74 C14 69 21 67 27 67 C33 67 40 69 41 74 V77 H13Z" fill="url(#b)"/>'
        '</svg>',
  ),
  Decor.frame => (
    60,
    76,
    '<svg viewBox="0 0 60 76"><defs><linearGradient id="w" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#8A6037"/><stop offset=".5" stop-color="#6E4A2A"/>'
        '<stop offset="1" stop-color="#4A301A"/></linearGradient>'
        '<linearGradient id="k" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0" stop-color="#EBCFA4"/><stop offset=".6" stop-color="#E9B98A"/>'
        '<stop offset="1" stop-color="#C98F6A"/></linearGradient>'
        '<linearGradient id="g" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#fff" stop-opacity=".28"/>'
        '<stop offset=".45" stop-color="#fff" stop-opacity=".04"/>'
        '<stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>'
        '<rect x="1" y="1" width="58" height="74" rx="2" fill="url(#w)"/>'
        '<path d="M1.5 74 V1.5 H58.5" stroke="#D2A36F" stroke-width="1" fill="none" '
        'opacity=".7"/><rect x="6.5" y="6.5" width="47" height="63" fill="#2C1C0F"/>'
        '<rect x="7.5" y="7.5" width="46" height="62" fill="#F2EADB"/>'
        '<rect x="13" y="13" width="34" height="50" fill="url(#k)"/>'
        '<circle cx="37" cy="26" r="4.5" fill="#FFF4DA"/>'
        '<path d="M13 46 L22 35 L29 42 L36 32 L47 45 V63 H13Z" fill="#7C8F86"/>'
        '<path d="M13 53 L24 45 L34 52 L47 47 V63 H13Z" fill="#4E6656"/>'
        '<path d="M13 63 V13 H47" stroke="#000" stroke-width="1.2" opacity=".22" '
        'fill="none"/><path d="M7.5 7.5 H42 L18 69.5 H7.5Z" fill="url(#g)"/></svg>',
  ),
  Decor.hourglass => (
    34,
    60,
    '<svg viewBox="0 0 34 60"><defs><linearGradient id="w" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#5B3F22"/><stop offset=".35" stop-color="#C39A62"/>'
        '<stop offset="1" stop-color="#4C331B"/></linearGradient>'
        '<linearGradient id="g" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#fff" stop-opacity=".38"/>'
        '<stop offset=".3" stop-color="#CFE3EA" stop-opacity=".14"/>'
        '<stop offset=".75" stop-color="#CFE3EA" stop-opacity=".1"/>'
        '<stop offset="1" stop-color="#fff" stop-opacity=".32"/></linearGradient>'
        '<linearGradient id="s" x1="0" y1="0" x2="1" y2="0">'
        '<stop offset="0" stop-color="#B98B4E"/><stop offset=".4" stop-color="#F0CF94"/>'
        '<stop offset="1" stop-color="#A67A41"/></linearGradient></defs>'
        '<rect x="4.5" y="6" width="2.2" height="48" fill="url(#w)"/>'
        '<rect x="27.3" y="6" width="2.2" height="48" fill="url(#w)"/>'
        '<path d="M11.5 17 H22.5 C21.5 23 18.5 25.5 17.5 29 H16.5 C15.5 25.5 12.5 23 11.5 '
        '17Z" fill="url(#s)"/><rect x="16.6" y="28" width=".8" height="20" fill="#E9C68A"/>'
        '<path d="M9 53 C11 45 15 43.5 17 43.5 C19 43.5 23 45 25 53Z" fill="url(#s)"/>'
        '<path d="M8.5 7 C8.5 20 15.5 24 15.5 30 C15.5 36 8.5 40 8.5 53 H25.5 C25.5 40 18.5 '
        '36 18.5 30 C18.5 24 25.5 20 25.5 7Z" fill="url(#g)" stroke="#DCE9EE" '
        'stroke-opacity=".6" stroke-width=".9"/>'
        '<path d="M11 10 C11.3 17 13.5 20 15 23" stroke="#fff" stroke-width="1.2" '
        'opacity=".7" fill="none" stroke-linecap="round"/>'
        '<rect x="2" y="2" width="30" height="5.5" rx="1.8" fill="url(#w)"/>'
        '<rect x="2" y="2" width="30" height="1.2" rx=".6" fill="#fff" opacity=".25"/>'
        '<rect x="2" y="53" width="30" height="6" rx="1.8" fill="url(#w)"/>'
        '<rect x="2" y="53" width="30" height="1.2" rx=".6" fill="#fff" opacity=".25"/></svg>',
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

/// Рисунок предмета в масштабе [scale]. [standing] — стоит на полке: под ним тень, а свеча
/// светит на соседние книги.
class DecorPicture extends StatelessWidget {
  const DecorPicture({super.key, required this.decor, this.scale = 1, this.standing = false});

  final Decor decor;
  final double scale;
  final bool standing;

  @override
  Widget build(BuildContext context) {
    final (w, h, svg) = decorArt(decor);
    final art = SvgPicture.string(svg, width: w * scale, height: h * scale);
    return Semantics(
      label: decor.title,
      image: true,
      child: !standing
          ? art
          : Stack(
              clipBehavior: Clip.none,
              children: [
                if (decor == Decor.candle)
                  Positioned(
                    left: (w / 2 - 85) * scale,
                    top: (11 - 85) * scale,
                    width: 170 * scale,
                    height: 170 * scale,
                    child: const IgnorePointer(child: _CandleLight()),
                  ),
                Positioned(
                  left: w * .08 * scale,
                  right: w * .02 * scale,
                  bottom: -1.5 * scale,
                  height: 4 * scale,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: [BoxShadow(color: const Color(0x80000000), blurRadius: 4 * scale)],
                    ),
                  ),
                ),
                art,
              ],
            ),
    );
  }
}

/// Тёплый свет вокруг пламени свечи.
class _CandleLight extends StatelessWidget {
  const _CandleLight();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        colors: [
          Color(Graphite.isLight ? 0x8CFFC670 : 0x6BFFB85C),
          Color(Graphite.isLight ? 0x33FFD08A : 0x26FFB45A),
          const Color(0x00FFB45A),
        ],
        stops: const [0, .4, 1],
      ),
    ),
  );
}

/// Стена за полкой: ровный цвет, как фон приложения.
Color wallOf(ShelfWall wall) => switch (wall) {
  ShelfWall.graphite => Graphite.background,
  ShelfWall.warm => const Color(0xFF2A2724),
  ShelfWall.night => const Color(0xFF161A22),
  ShelfWall.moss => const Color(0xFF1F2420),
  ShelfWall.black => const Color(0xFF0E0E10),
};
