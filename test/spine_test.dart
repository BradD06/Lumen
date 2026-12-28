import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/library/book_look_art.dart';
import 'package:lumen/library/spine_art.dart';
import 'package:lumen/shelves/hang_art.dart';
import 'package:lumen/shelves/plaque_art.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

/// Картинка 200×300: слева пёстрые полосы, справа ровный синий край.
img.Image cover() {
  final picture = img.Image(width: 200, height: 300, numChannels: 4);
  img.fill(picture, color: img.ColorRgba8(20, 60, 160, 255));
  for (var y = 0; y < 300; y += 8) {
    img.fillRect(picture, x1: 0, y1: y, x2: 60, y2: y + 3, color: img.ColorRgba8(250, 220, 0, 255));
  }
  return picture;
}

void main() {
  test('корешок берёт спокойный край обложки и его цвет', () {
    final rgba = Uint8List.fromList(cover().getBytes(order: img.ChannelOrder.rgba));
    final (part, color) = SpineEdge.calmEdge(rgba, 200, const Rect.fromLTWH(0, 0, 200, 300));
    expect(part.right, 200);
    expect(color, const Color(0xFF143CA0));
  });

  test('край считается от того, что видно на обложке: кадр, увеличение, широкая картинка', () {
    // Широкая картинка: на обложке видна середина 2:3.
    expect(const SpineSource('a').frame(600, 300), const Rect.fromLTWH(200, 0, 200, 300));
    expect(
      const SpineSource('a', zoom: 2, alignX: 1, alignY: 1).frame(200, 300),
      const Rect.fromLTWH(100, 150, 100, 150),
    );
    expect(
      const SpineSource('a', crop: [.5, 0, 1, .5]).frame(200, 300),
      const Rect.fromLTRB(100, 0, 200, 150),
    );
  });

  testWidgets('корешок с обложкой — полоса обложки; битая картинка — ткань', (tester) async {
    await tester.runAsync(() async {
      final folder = await Directory.systemTemp.createTemp('spine');
      addTearDown(() => folder.delete(recursive: true));
      final good = File('${folder.path}/a.png')..writeAsBytesSync(img.encodePng(cover()));
      final bad = File('${folder.path}/b.png')..writeAsStringSync('не картинка');
      final edge = await SpineEdge.of(SpineSource(good.path));
      expect(edge!.color, const Color(0xFF143CA0));
      expect(await SpineEdge.of(SpineSource(bad.path)), isNull);
      // Ошибка одной картинки не останавливает остальные.
      expect(await SpineEdge.of(SpineSource(good.path, zoom: 1.5)), isNotNull);

      Widget spine(String path) => MaterialApp(
        home: Center(
          child: BookSpine(
            book: Book(id: 'b1', title: 'Вий', coverPath: path, chapters: const []),
            id: 'b1',
            look: BookLook.none,
            height: 140,
            width: 30,
          ),
        ),
      );
      await tester.pumpWidget(spine(good.path));
      expect(find.byType(RawImage), findsOneWidget);
      await tester.pumpWidget(spine(bad.path));
      expect(find.byType(RawImage), findsNothing);
      expect(find.text('Вий'), findsOneWidget);
    });
  });

  test('название на корешке уменьшается, пока не поместится целиком', () {
    const room = Size(110, 24);
    const style = TextStyle(height: 1);
    final short = SpineTitle.sizeFor('Вий', room, 1, style);
    final long = SpineTitle.sizeFor('Восемнадцатый год', room, 1, style);
    expect(short, 14.5);
    expect(long, inInclusiveRange(7, 13));
  });

  test('книги почти одного роста; свой рост читателя сохраняется', () {
    for (var i = 0; i < 60; i++) {
      final (_, height) = spineSize('книга-$i', BookLook.none);
      expect(height, inInclusiveRange(.88, .96));
    }
    expect(spineSize('b', const BookLook(spineHeight: .15)).$2, closeTo(.745, .001));
  });

  test('украшения на краю доски помещаются в воздух над книгами', () {
    for (final kind in HangKind.values.where((k) => k.span)) {
      final hang = ShelfHang(id: 'h', kind: kind, row: 0, x: 0, length: 1, sag: 1);
      // Между досками 40 и ещё 6 до самой высокой книги.
      expect(hangRect(hang, 300, 1).bottom, lessThanOrEqualTo(46), reason: kind.name);
    }
  });

  testWidgets('надпись на табличке видна целиком', (tester) async {
    for (final name in ['Миргород', 'Хождение по мукам']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Plaque(
                group: ShelfGroup(id: 'g', name: name),
                fit: 400,
              ),
            ),
          ),
        ),
      );
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(name), matching: find.byType(RichText)),
      );
      expect(text.didExceedMaxLines, isFalse);
      expect(text.size.height, lessThan(12), reason: 'одна строка');
    }
  });
}
