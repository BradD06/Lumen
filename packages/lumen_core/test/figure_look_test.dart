import 'dart:convert';

import 'package:lumen_core/lumen_core.dart';
import 'package:test/test.dart';

void main() {
  const eye = GlowMark(
    pen: GlowPen.area,
    lines: [
      [1000, 2000, 1400, 2000, 1400, 2400],
    ],
  );
  const look = FigureLook(
    light: .2,
    hue: -.5,
    tint: 0xFFE8B84A,
    opacity: .8,
    shadow: 0,
    outline: .3,
    outlineColor: 0xFF000000,
    glows: [
      FigureGlow(marks: [eye], motion: GlowMotion.flicker),
      FigureGlow.whole(color: 0xFF9FD8FF),
    ],
  );

  test('вид фигурки сохраняется и читается', () {
    const figure = Figure(picture: 'a.png', aspect: .8, stretch: 1.5, look: look);
    final back = Figure.fromJson(jsonDecode(jsonEncode(figure.toJson())));
    expect(back, figure);
    expect(back!.look.glows.first.marks, [eye]);
    expect(back.look.glows.last.whole, isTrue);
    expect(back.widthFor(100), closeTo(120, 1e-9));
  });

  test('обычная фигурка пишется как раньше, испорченный вид её не ломает', () {
    const plain = Figure(picture: 'a.png');
    expect(plain.toJson().keys, ['pic', 'aspect', 'size']);
    final odd = Figure.fromJson({
      'pic': 'a.png',
      'stretch': 99,
      'look': {
        'light': 7,
        'opacity': 0,
        'glows': [
          3,
          {
            'marks': [
              {
                'pen': 'area',
                'at': [
                  [1],
                ],
              },
              {'pen': 'нет'},
            ],
            'strength': 'много',
          },
        ],
      },
    })!;
    expect(odd.stretch, Figure.stretchMax);
    expect(odd.look.light, 1);
    expect(odd.look.opacity, FigureLook.opacityMin);
    expect(odd.look.glows.single.marks, isEmpty);
    expect(odd.look.glows.single.strength, .7);
  });

  test('срезали края картинки — отметки на тех же местах', () {
    final cut = look.inside(.25, .5, .5, .5);
    expect(cut.glows.first.marks!.single.lines.single, [0, 0, 800, 0, 800, 800]);
    expect(cut.glows.last, look.glows.last);
    expect(look.withoutParts.glows.single.whole, isTrue);
  });

  test('цвет: без настроек не меняется, серое остаётся серым', () {
    List<double> shown(FigureLook l, List<double> rgb) {
      final m = l.colorMatrix;
      return [
        for (var i = 0; i < 3; i++)
          m[i * 5] * rgb[0] + m[i * 5 + 1] * rgb[1] + m[i * 5 + 2] * rgb[2] + m[i * 5 + 4],
      ];
    }

    expect(shown(FigureLook.plain, [10, 200, 90]), [10, 200, 90]);
    for (final v in shown(const FigureLook(hue: .6, saturation: .8), [120, 120, 120])) {
      expect(v, closeTo(120, .5));
    }
    final [r, g, b] = shown(const FigureLook(saturation: -1), [200, 40, 90]);
    expect((r - g).abs() + (g - b).abs(), lessThan(.01));
    expect(shown(const FigureLook(light: .5), [100, 100, 100]).first, greaterThan(120));
  });
}
