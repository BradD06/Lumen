import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/library/cover_tint.dart';
import 'package:lumen/library/fluted_glass.dart';
import 'package:lumen/theme/glass.dart';
import 'package:lumen/theme/graphite.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

/// Слева красное, справа синее, граница на 60 %.
class _Halves extends CustomPainter {
  const _Halves(this.left);

  final Color left;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0000FF))
      ..drawRect(Rect.fromLTWH(0, 0, size.width * .6, size.height), Paint()..color = left);
  }

  @override
  bool shouldRepaint(_Halves old) => old.left != left;
}

void main() {
  const box = Key('box');

  Future<Color> pixel(WidgetTester tester, double x) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(box));
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final at = (50 * image.width + x.round()) * 4;
      return Color.fromARGB(
        255,
        bytes.getUint8(at),
        bytes.getUint8(at + 1),
        bytes.getUint8(at + 2),
      );
    }))!;
  }

  Widget glass(double done, Color left) => Center(
    child: RepaintBoundary(
      key: box,
      child: SizedBox(
        width: 130,
        height: 100,
        child: FlutedGlass(
          done: done,
          child: CustomPaint(painter: _Halves(left)),
        ),
      ),
    ),
  );

  testWidgets('до грани обложка как есть, дальше — сквозь стекло, грань едет', (tester) async {
    const red = Color(0xFFFF0000);
    await tester.pumpWidget(glass(.4, red));
    expect(await pixel(tester, 10), red);
    // Стекло меняет картинку: ровного красного за гранью нет.
    expect(await pixel(tester, 61), isNot(red));
    await tester.pumpWidget(glass(.55, red));
    expect(await pixel(tester, 61), red);
    // Картинка под стеклом сменилась — снимок обновился.
    await tester.pumpWidget(glass(.55, const Color(0xFF00FF00)));
    expect(await pixel(tester, 10), const Color(0xFF00FF00));
  });

  testWidgets('стекло только на начатых книгах', (tester) async {
    Widget cover(Map<String, double> done) => Directionality(
      textDirection: TextDirection.ltr,
      child: CoverProgress(
        done: done,
        child: const Center(
          child: SizedBox(
            width: 100,
            child: BookCover(
              book: Book(id: 'a', title: 'А'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(cover(const {}));
    expect(find.byType(FlutedGlass), findsNothing);
    await tester.pumpWidget(cover(const {'a': .3}));
    expect(find.byType(FlutedGlass), findsOneWidget);
    await tester.pumpWidget(cover(const {'a': 1}));
    expect(find.byType(FlutedGlass), findsNothing);
  });

  test('цвет обложки: краска важнее тёмного фона, у серой цвета нет', () {
    List<int> dots(List<(Color, int)> of) => [
      for (final (c, n) in of)
        for (var i = 0; i < n; i++) ...[
          (c.r * 255).round(),
          (c.g * 255).round(),
          (c.b * 255).round(),
          255,
        ],
    ];
    final teal = CoverTint.main(
      dots([(const Color(0xFF101418), 80), (const Color(0xFF20B0A0), 20)]),
    );
    expect(HSLColor.fromColor(teal).hue, closeTo(173, 12));
    final grey = CoverTint.main(dots([(const Color(0xFF777777), 50)]));
    expect(HSLColor.fromColor(grey).saturation, lessThan(.05));
  });

  test('акцент из любой обложки читается в обоих стилях', () {
    for (var hue = 0.0; hue < 360; hue += 15) {
      for (final (s, l) in [(1.0, .5), (.6, .2), (.05, .9)]) {
        final seed = HSLColor.fromAHSL(1, hue, s, l).toColor();
        for (final base in [Palette.dark, Palette.light]) {
          final c = base.tinted(seed);
          expect(contrastOf(c.accent, c.background), greaterThan(4.5), reason: '$hue $s $l');
          expect(contrastOf(c.accent, c.onAccent), greaterThan(4.5), reason: '$hue $s $l');
        }
      }
    }
  });

  testWidgets('тень стекла: внутри чисто, под нижним краем нет второго контура', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: RepaintBoundary(
          key: box,
          child: ColoredBox(
            color: Color(0xFFFFFFFF),
            child: Padding(
              padding: EdgeInsets.all(60),
              child: CustomPaint(
                size: Size(80, 80),
                painter: GlassShadow(color: Color(0x80000000), radius: 40),
              ),
            ),
          ),
        ),
      ),
    );
    final pixels = await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(box)).toImage();
      return (await image.toByteData())!;
    });
    int red(int y) => pixels!.getUint8((y * 200 + 100) * 4);
    expect(red(136), 255);
    // Сразу под краем темнее всего, дальше только светлеет.
    expect(red(143), lessThan(240));
    for (var y = 143; y < 185; y++) {
      expect(red(y + 1), greaterThanOrEqualTo(red(y) - 1), reason: 'строка $y');
    }
  });
}
