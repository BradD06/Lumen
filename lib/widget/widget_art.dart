import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/book_look_art.dart';

/// Картинки для виджета: обложка (своя, из книги или нарисованная) и она же размытая — фоном.
abstract final class WidgetArt {
  static const cover = Size(200, 300);
  static const back = Size(170, 170);

  static Future<(Uint8List cover, Uint8List back)> of(
    Book book,
    BookLooks looks,
    ui.FlutterView view,
  ) async {
    Widget art(double width) => SizedBox(
      width: width,
      child: BookCover(book: book, radius: 0, titleSize: width * .11, done: 0),
    );
    Widget scoped(Widget child) => BookLooksScope(looks: looks, child: child);
    return (
      await paint(scoped(art(cover.width)), cover, view),
      await paint(
        scoped(
          ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16, tileMode: TileMode.clamp),
              child: OverflowBox(
                maxWidth: back.width * 1.3,
                maxHeight: double.infinity,
                child: art(back.width * 1.3),
              ),
            ),
          ),
        ),
        back,
        view,
      ),
    );
  }

  /// Нарисовать [child] в PNG вдвое крупнее [size], не показывая его на экране.
  static Future<Uint8List> paint(Widget child, Size size, ui.FlutterView view) async {
    final boundary = RenderRepaintBoundary();
    final root = RenderView(
      view: view,
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(size),
        physicalConstraints: BoxConstraints.tight(size),
      ),
      child: RenderPositionedBox(child: boundary),
    );
    final pipeline = PipelineOwner()..rootNode = root;
    root.prepareInitialFrame();
    final build = BuildOwner(focusManager: FocusManager());
    final tree = RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: MediaQuery(
        data: MediaQueryData(size: size),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Material(
            type: MaterialType.transparency,
            child: SizedBox.fromSize(size: size, child: child),
          ),
        ),
      ),
    ).attachToRenderTree(build);

    void frame() {
      build
        ..buildScope(tree)
        ..finalizeTree();
      pipeline
        ..flushLayout()
        ..flushCompositingBits()
        ..flushPaint();
    }

    try {
      frame();
      // Файл обложки читается не сразу: ждём его, но не вечно.
      for (var i = 0; i < 60 && _loading(boundary); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        frame();
      }
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    } finally {
      // Пустое дерево: картинки и подписки отпущены.
      RenderObjectToWidgetAdapter<RenderBox>(container: boundary).attachToRenderTree(build, tree);
      frame();
      pipeline.rootNode = null;
    }
  }

  static bool _loading(RenderObject object) {
    if (object is RenderImage && object.image == null) return true;
    var loading = false;
    object.visitChildren((child) => loading = loading || _loading(child));
    return loading;
  }
}
