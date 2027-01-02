import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumen/shelves/decor_editor.dart';
import 'package:lumen/shelves/figure_light.dart';
import 'package:lumen/shelves/figure_region.dart';
import 'package:lumen/shelves/toy_art.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Серая фигурка с жёлтым глазом слева вверху; вокруг прозрачно.
img.Image _picture() {
  final p = img.Image(width: 200, height: 250, numChannels: 4);
  img.fillRect(p, x1: 20, y1: 20, x2: 179, y2: 229, color: img.ColorRgba8(90, 90, 100, 255));
  img.fillCircle(p, x: 70, y: 80, radius: 15, color: img.ColorRgba8(250, 220, 60, 255));
  return p;
}

class _Store implements BookStore {
  _Store(this.file);

  final File file;

  @override
  String? picturePath(String name) => file.path;

  @override
  Future<List<int>?> readPicture(String name) async => file.readAsBytesSync();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late _Store store;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('decor');
    final file = File('${dir.path}/a.png')..writeAsBytesSync(img.encodePng(_picture()));
    store = _Store(file);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const toy = ShelfToy(
    id: 't',
    figure: Figure(picture: 'a.png', aspect: .8),
  );

  DecorDraft? result;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(393, 852),
    ShelfToy? start,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    result = null;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await showDecorEditor(context, (toy: start ?? toy, free: true), store),
            child: const Text('Открыть'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Открыть'));
    await tester.pumpAndSettle();
  }

  /// Дать картинке открыться: это настоящая работа, не поддельные часы.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pumpAndSettle();
    }
  }

  ShelfToy shown(WidgetTester tester) => tester.widget<ToyArt>(find.byType(ToyArt)).toy;
  List<FigureGlow> glows(WidgetTester tester) => shown(tester).figure.look.glows;

  Future<void> press(WidgetTester tester, String label) async {
    // Длинный список строится по мере прокрутки.
    if (find.text(label).evaluate().isEmpty) {
      await tester.dragUntilVisible(find.text(label), find.byType(ListView), const Offset(0, -80));
    }
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// Точка картинки (доли) на экране.
  Offset spot(WidgetTester tester, double x, double y) {
    final box = tester.renderObject<RenderBox>(find.byType(FigureLight));
    return box.localToGlobal(Offset(box.size.width * x, box.size.height * y));
  }

  test('деталь под пальцем: глаз отдельно от фигурки, мимо — ничего', () {
    final p = _picture();
    final picture = (rgba: p.getBytes(order: img.ChannelOrder.rgba), width: 200, height: 250);
    final eye = findRegion(picture, .35, .32, .3)!;
    final xs = [for (var i = 0; i < eye.lines.first.length; i += 2) eye.lines.first[i]];
    xs.sort();
    // Круг радиусом 15 точек вокруг 70 из 200.
    expect(xs.first / GlowMark.unit * 200, closeTo(54, 2));
    expect(xs.last / GlowMark.unit * 200, closeTo(87, 2));
    expect(eye.lines, hasLength(1));
    // У тела дырка там, где глаз.
    expect(findRegion(picture, .7, .7, .3)!.lines, hasLength(2));
    expect(findRegion(picture, .01, .01, .3), isNull);
    expect(findRegion(picture, 1.5, .5, .3), isNull);
  });

  testWidgets('глаз светится по нажатию, «Захват» меняет деталь, отмена и повтор', (tester) async {
    await open(tester);
    await settle(tester);
    await press(tester, 'Свет');
    await press(tester, '+ Часть');
    await settle(tester);
    await tester.tapAt(spot(tester, .35, .32));
    for (var i = 0; i < 10 && glows(tester).single.marks!.isEmpty; i++) {
      await settle(tester);
    }
    final eye = glows(tester).single.marks!.single;
    expect(eye.pen, GlowPen.area);
    final xs = [for (var i = 0; i < eye.lines.first.length; i += 2) eye.lines.first[i]];
    expect(xs.every((x) => x > 1000 && x < 1800), isTrue);

    await press(tester, 'Мерцает');
    expect(glows(tester).single.motion, GlowMotion.flicker);
    await tester.tap(find.bySemanticsLabel('Отменить'));
    await tester.tap(find.bySemanticsLabel('Отменить'));
    await tester.pumpAndSettle();
    expect(glows(tester).single.marks, isEmpty);
    await tester.tap(find.bySemanticsLabel('Повторить'));
    await tester.pumpAndSettle();
    expect(glows(tester).single.marks, [eye]);

    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(result!.toy.figure.look.glows.single.marks, [eye]);
  });

  testWidgets('кисть красит там, где палец, и у наклонённого отражённого украшения', (
    tester,
  ) async {
    await open(tester, start: toy.copyWith(tilt: 90, flip: true));
    await settle(tester);
    await press(tester, 'Свет');
    await press(tester, '+ Часть');
    await press(tester, 'Кисть');
    final from = spot(tester, .3, .3), to = spot(tester, .6, .3);
    await tester.timedDragFrom(from, to - from, const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    final line = glows(tester).single.marks!.single.lines.single;
    expect(line[0], closeTo(1200, 60));
    expect(line[1], closeTo(1200, 60));
    expect(line[line.length - 2], closeTo(2400, 60));
    expect(line.last, closeTo(1200, 60));
    expect(line.length, lessThan(20), reason: 'ровный мазок хранится без лишних точек');

    // Двумя пальцами — приближение: мазок не остаётся.
    final a = await tester.startGesture(from);
    final b = await tester.startGesture(to, pointer: 7);
    await b.moveBy(const Offset(40, 40));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(glows(tester).single.marks, hasLength(1));
  });

  testWidgets('размер и наклон двумя пальцами — один шаг отмены', (tester) async {
    await open(tester);
    await settle(tester);
    final c = tester.getCenter(find.byType(ToyArt));
    final a = await tester.startGesture(c - const Offset(40, 0));
    final b = await tester.startGesture(c + const Offset(40, 0), pointer: 7);
    await b.moveBy(const Offset(0, 40));
    await b.moveBy(const Offset(0, 40));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(shown(tester).tilt, closeTo(45, 1));
    expect(shown(tester).size, closeTo(.7 * 1.414, .02));
    await tester.tap(find.bySemanticsLabel('Отменить'));
    await tester.pumpAndSettle();
    expect(shown(tester), toy);
  });

  testWidgets('компьютер: настройки сбоку, колесо и клавиши', (tester) async {
    await open(tester, size: const Size(1280, 800));
    await settle(tester);
    final canvas = tester.getRect(find.byKey(const ValueKey('decor-canvas')));
    expect(tester.getTopLeft(find.text('Форма')).dx, greaterThan(canvas.right));

    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(canvas.center);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -80)));
    await tester.pumpAndSettle();
    expect(shown(tester).size, greaterThan(.7));

    // В другой раскладке на месте Z стоит не «z».
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyW, physicalKey: PhysicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(shown(tester).size, .7);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('выход с правками спрашивает, без правок — нет', (tester) async {
    await open(tester);
    await settle(tester);
    await press(tester, 'Отразить');
    await tester.tap(find.bySemanticsLabel('Закрыть'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(shown(tester).flip, isTrue);
    await tester.tap(find.bySemanticsLabel('Отменить'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Закрыть'));
    await tester.pumpAndSettle();
    expect(find.byType(DecorEditor), findsNothing);
    expect(result, isNull);
  });

  testWidgets('все настройки открываются в обеих раскладках', (tester) async {
    for (final size in const [Size(360, 640), Size(740, 360), Size(1280, 800)]) {
      await open(
        tester,
        size: size,
        start: toy.copyWith(
          figure: toy.figure.copyWith(
            look: const FigureLook(
              tint: 0xFF123456,
              outline: .5,
              glows: [
                FigureGlow(marks: []),
                FigureGlow.whole(),
              ],
            ),
            frame: const FigureFrame(style: FrameStyle.own),
          ),
        ),
      );
      for (final tab in ['Свет', 'Цвет', 'Края', 'Фото', 'Форма']) {
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$tab $size');
      }
      await tester.tap(find.text('Готово'));
      await tester.pumpAndSettle();
    }
  });
}
