import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Рифлёное стекло поверх обложки (дизайн «Стекло», Брэд, 26.12.2026): прослушанная часть
/// видна как есть, остальное — сквозь вертикальные рёбра стекла. Светлая грань между ними и
/// есть место в книге, отдельная полоса прогресса не нужна.
class FlutedGlass extends SingleChildRenderObjectWidget {
  const FlutedGlass({
    super.key,
    required this.done,
    this.edge = 1.5,
    this.ribs = 13,
    required Widget super.child,
  });

  /// Доля слева без стекла, 0…1. Ноль — стекло целиком, единица — его нет.
  final double done;

  /// Толщина светлой грани; ноль — без неё.
  final double edge;

  /// Сколько рёбер по ширине.
  final int ribs;

  @override
  RenderFlutedGlass createRenderObject(BuildContext context) => RenderFlutedGlass(
    done: done,
    edge: edge,
    ribs: ribs,
    density: MediaQuery.devicePixelRatioOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderFlutedGlass renderObject) => renderObject
    ..done = done
    ..edge = edge
    ..ribs = ribs
    ..density = MediaQuery.devicePixelRatioOf(context);
}

/// Снимает картинку под стеклом один раз и преломляет её сеткой точек: это одна отрисовка на
/// обложку, без шейдеров, одинаково на всех системах. Пока двигается только грань, картинка
/// заново не снимается.
class RenderFlutedGlass extends RenderProxyBox {
  RenderFlutedGlass({
    required this._done,
    required this._edge,
    required this._ribs,
    required this._density,
  });

  double _done;
  set done(double value) {
    if (value == _done) return;
    _done = value;
    super.markNeedsPaint();
  }

  double _edge;
  set edge(double value) {
    if (value == _edge) return;
    _edge = value;
    super.markNeedsPaint();
  }

  int _ribs;
  set ribs(int value) {
    if (value == _ribs) return;
    _ribs = value;
    super.markNeedsPaint();
  }

  double _density;
  set density(double value) {
    if (value == _density) return;
    _density = value;
    markNeedsPaint();
  }

  ui.Image? _clear;
  ui.Image? _soft;
  Size _taken = Size.zero;

  void _drop() {
    _clear?.dispose();
    _soft?.dispose();
    _clear = _soft = null;
  }

  /// Перерисоваться попросила сама картинка (загрузилась обложка): снимок устарел.
  @override
  void markNeedsPaint() {
    _drop();
    super.markNeedsPaint();
  }

  @override
  bool get isRepaintBoundary => true;

  /// Android может забрать картинки видеокарты, пока приложение свёрнуто: вернулись — снимаем
  /// обложку заново.
  AppLifecycleListener? _resume;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _resume = AppLifecycleListener(onResume: markNeedsPaint);
  }

  @override
  void detach() {
    _resume?.dispose();
    _resume = null;
    _drop();
    super.detach();
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  /// Точек на ребро: столько отрезков хватает, чтобы изгиб был гладким.
  static const _steps = 8;

  @override
  void paint(PaintingContext context, Offset offset) {
    final done = _done.clamp(0.0, 1.0);
    if (done >= 1 || size.isEmpty) return super.paint(context, offset);
    if (_clear == null || _taken != size) {
      if (!_take()) return super.paint(context, offset);
    }
    final canvas = context.canvas..save();
    canvas.translate(offset.dx, offset.dy);
    final clear = _clear!;
    final x = size.width * done;
    canvas.drawImageRect(
      clear,
      Offset.zero & Size(clear.width.toDouble(), clear.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(x, 0, size.width, size.height));
    _refract(canvas);
    canvas.restore();
    if (_edge > 0) _drawEdge(canvas, x);
    canvas.restore();
  }

  /// Снимок обложки и он же маленький и размытый: сквозь стекло мелочи не видны.
  bool _take() {
    _drop();
    final layer = OffsetLayer();
    try {
      final recorder = _Recorder(layer, Offset.zero & size);
      super.paint(recorder, Offset.zero);
      recorder.finish();
      _clear = layer.toImageSync(Offset.zero & size, pixelRatio: _density.clamp(1, 3));
    } catch (_) {
      // Снимок не удался (нет памяти): обложка просто без стекла.
      return false;
    } finally {
      layer.dispose();
    }
    _taken = size;
    final clear = _clear!;
    final width = math.min(_ribs * 14, clear.width);
    final height = math.max(1, width * clear.height ~/ clear.width);
    final small = ui.PictureRecorder();
    Canvas(small).drawImageRect(
      clear,
      Offset.zero & Size(clear.width.toDouble(), clear.height.toDouble()),
      Offset.zero & Size(width.toDouble(), height.toDouble()),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _ribs / 9,
          sigmaY: _ribs / 9,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = small.endRecording();
    _soft = picture.toImageSync(width, height);
    picture.dispose();
    return true;
  }

  void _refract(Canvas canvas) {
    final soft = _soft!;
    final rib = size.width / _ribs;
    final positions = <Offset>[];
    final texture = <Offset>[];
    final indices = <int>[];
    for (var i = 0; i < _ribs; i++) {
      final middle = (i + .5) * rib;
      for (var k = 0; k <= _steps; k++) {
        final u = k / _steps * 2 - 1;
        // Ребро — выпуклая линза: у краёв оно собирает картинку издалека.
        final from = middle + (u * .75 + u * u * u * .6) * 2.7 * rib / 2;
        final px = middle + u * rib / 2;
        final tx = from / size.width * soft.width;
        final at = positions.length;
        positions
          ..add(Offset(px, 0))
          ..add(Offset(px, size.height));
        texture
          ..add(Offset(tx, 0))
          ..add(Offset(tx, soft.height.toDouble()));
        if (k < _steps) indices.addAll([at, at + 1, at + 2, at + 1, at + 2, at + 3]);
      }
    }
    canvas.drawVertices(
      ui.Vertices(
        ui.VertexMode.triangles,
        positions,
        textureCoordinates: texture,
        indices: indices,
      ),
      BlendMode.srcOver,
      Paint()
        ..shader = ui.ImageShader(
          soft,
          // За краем обложки картинка отражается: пустых рёбер по бокам нет.
          TileMode.mirror,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
    // Блик слева на каждом ребре и тень справа.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(rib, 0),
          const [
            Color(0x12FFFFFF),
            Color(0x47FFFFFF),
            Color(0x17FFFFFF),
            Color(0x0DFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00000000),
            Color(0x1F000000),
            Color(0x4D000000),
          ],
          const [0, .09, .2, .36, .56, .68, .85, 1],
          TileMode.repeated,
        ),
    );
  }

  /// Грань стекла: белая линия и мягкий свет по обе стороны.
  void _drawEdge(Canvas canvas, double x) {
    final glow = _edge * 5;
    final line = Rect.fromLTWH(x - _edge / 2, 0, _edge, size.height);
    canvas
      ..drawRect(
        Rect.fromLTRB(x - glow, 0, x + glow, size.height),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - glow, 0),
            Offset(x + glow, 0),
            const [Color(0x00FFFFFF), Color(0x59FFFFFF), Color(0x00FFFFFF)],
            const [0, .5, 1],
          ),
      )
      ..drawRect(line, Paint()..color = const Color(0xF2FFFFFF));
  }
}

class _Recorder extends PaintingContext {
  _Recorder(super.containerLayer, super.estimatedBounds);

  void finish() => stopRecordingIfNeeded();
}

/// Обложка во всю ширину экрана: у книги 2:3 видна середина, низ тает в фоне приложения.
/// Стекло лежит на видимой части, поэтому снимать всю высокую обложку не нужно.
class CoverStage extends StatelessWidget {
  const CoverStage({
    super.key,
    required this.height,
    required this.done,
    required this.cover,
    this.align = .5,
  });

  final double height;
  final double done;

  /// Обложка без своего стекла и скругления.
  final Widget cover;

  /// Какая часть обложки видна: −1 — верх, 1 — низ.
  final double align;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.black, Colors.black, Colors.transparent],
      stops: [0, .74, 1],
    ).createShader(rect),
    child: SizedBox(
      height: height,
      child: FlutedGlass(
        done: done,
        edge: 3,
        ribs: MediaQuery.sizeOf(context).width >= 760 ? 30 : 15,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment(0, align),
            maxHeight: double.infinity,
            child: cover,
          ),
        ),
      ),
    ),
  );
}
