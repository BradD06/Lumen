import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumen/library/book_cover.dart';
import 'package:lumen/library/bookmark.dart';
import 'package:lumen/library/cover_tint.dart';
import 'package:lumen/theme/glass.dart';
import 'package:lumen/theme/graphite.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const box = Key('box');

  testWidgets('закладка: у начатой цветная, у дочитанной золотая, у неначатой нет', (tester) async {
    BookmarkPainter? mark() => tester
        .widgetList<CustomPaint>(
          find.descendant(of: find.byType(BookCover), matching: find.byType(CustomPaint)),
        )
        .map((p) => p.foregroundPainter)
        .whereType<BookmarkPainter>()
        .firstOrNull;
    Widget cover(Map<String, double> done, {double? own}) => Directionality(
      textDirection: TextDirection.ltr,
      child: CoverProgress(
        done: done,
        child: Center(
          child: SizedBox(
            width: 100,
            child: BookCover(
              book: const Book(id: 'a', title: 'А'),
              done: own,
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(cover(const {}));
    expect(mark(), isNull);
    await tester.pumpWidget(cover(const {'a': .3}));
    expect(mark()!.done, .3);
    await tester.pumpWidget(cover(const {'a': 1}));
    expect(mark()!.done, 1);
    // Большая обложка на экране просит без закладки.
    await tester.pumpWidget(cover(const {'a': .3}, own: 0));
    expect(mark(), isNull);
  });

  test('закладка едет вправо, стоит над книгой и не вылезает за края', () {
    BookmarkPainter mark(double done) =>
        BookmarkPainter(done: done, color: const Color(0xFF00FFFF), radius: 4);
    for (final size in const [Size(100, 150), Size(32, 48), Size(18, 140)]) {
      var last = -1.0;
      for (final done in const [.01, .3, .62, .99]) {
        final rect = mark(done).tabOn(size);
        expect(rect.left, greaterThan(last));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, 0);
        last = rect.left;
      }
      final finished = mark(1).tabOn(size);
      expect(finished.right, lessThanOrEqualTo(size.width));
      expect(finished.width, greaterThan(mark(.5).tabOn(size).width));
    }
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
