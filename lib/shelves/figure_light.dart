import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import 'hang_art.dart' show HangArt;

// Вид своей фигурки на экране (Брэд, 02.01.2027): свет, контур и тень. Каждый свет рисуется
// один раз в свою картинку, а мерцание меняет только её яркость — полка не тормозит.

/// Где лежит картинка фигурки внутри её прямоугольника.
final class FigurePlace {
  FigurePlace(Figure figure, this.size)
    : transparent = figure.picture.endsWith('.png') && figure.frame == null,
      shown = (Offset.zero & size).deflate(figure.frame?.border(size.height) ?? 0) {
    final c = figure.crop;
    crop = c == null || c.length != 4 ? const Rect.fromLTRB(0, 0, 1, 1) : _rect(c);
    final w = shown.width / crop.width, h = shown.height / crop.height;
    whole = Rect.fromLTWH(shown.left - crop.left * w, shown.top - crop.top * h, w, h);
  }

  static Rect _rect(List<double> c) =>
      Rect.fromLTRB(c[0], c[1], math.max(c[2], c[0] + .01), math.max(c[3], c[1] + .01));

  final Size size;

  /// Без фона: свет и тень идут по самому предмету, а не по прямоугольнику.
  final bool transparent;

  /// Видимая часть картинки (без рамки) и вся картинка, вместе с обрезанным.
  final Rect shown;
  late final Rect whole;
  late final Rect crop;

  /// Точка картинки (доли) под точкой [at] фигурки.
  Offset pictureAt(Offset at) =>
      Offset((at.dx - whole.left) / whole.width, (at.dy - whole.top) / whole.height);
}

/// Насколько ярок свет в секунду [t]; [turn] — чтобы два света не мигали вместе.
double glowLevel(FigureGlow glow, double t, int turn) {
  final s = t * (.25 + 1.75 * glow.speed) + turn * 1.7;
  return switch (glow.motion) {
    GlowMotion.steady => 1,
    GlowMotion.breathe => .65 + .35 * math.sin(s * 2.2),
    // Огонь: несколько волн, которые никогда не совпадают.
    GlowMotion.flicker =>
      (.74 + .12 * math.sin(s * 9) + .09 * math.sin(s * 15.7 + 1) + .09 * math.sin(s * 27.1 + 2))
          .clamp(.3, 1.0),
    GlowMotion.blink => .08 + .92 * (.5 + 2.2 * math.sin(s * 3)).clamp(0.0, 1.0),
  };
}

/// Картинка одного света, контура или тени: поля [pad] вокруг фигурки, высота которой [high].
final class _Layer {
  const _Layer(this.image, this.pad, this.high);

  final ui.Image image;
  final double pad;
  final double high;

  void paint(Canvas canvas, Size size, Paint paint, [Offset shift = Offset.zero]) {
    final k = size.height / high;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(shift.dx - pad * k, shift.dy - pad * k, image.width * k, image.height * k),
      paint..filterQuality = FilterQuality.medium,
    );
  }
}

/// Фигурка [child] размером [size] со своим светом, цветом, контуром и тенью.
class FigureLight extends StatefulWidget {
  const FigureLight({
    super.key,
    required this.figure,
    required this.size,
    required this.path,
    required this.cacheHeight,
    required this.child,
    this.shadow,
  });

  final Figure figure;
  final Size size;

  /// Файл картинки; `null` — ещё не загрузилась.
  final String? path;

  /// С каким размером её открывает [child]: тогда она в памяти одна.
  final int cacheHeight;

  /// Куда падает тень по силуэту, в долях высоты; `null` — без неё.
  final Offset? shadow;
  final Widget child;

  @override
  State<FigureLight> createState() => _FigureLightState();
}

class _FigureLightState extends State<FigureLight> with SingleTickerProviderStateMixin {
  ui.Image? _picture;
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _drop();
      _picture = info.image;
    });
  }, onError: (e, _) => debugPrint('Картинка для света не открылась: $e'));

  final _layers = <Object, _Layer>{};
  Ticker? _ticker;
  final _time = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FigureLight old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.cacheHeight != widget.cacheHeight) _load();
  }

  void _load() {
    _stream?.removeListener(_listener);
    _stream = null;
    final path = widget.path;
    if (path == null) return;
    _stream = ResizeImage(
      FileImage(File(path)),
      height: widget.cacheHeight,
    ).resolve(ImageConfiguration.empty)..addListener(_listener);
  }

  void _drop() {
    for (final l in _layers.values) {
      l.image.dispose();
    }
    _layers.clear();
    _picture?.dispose();
    _picture = null;
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _ticker?.dispose();
    _time.dispose();
    _drop();
    super.dispose();
  }

  /// Часы идут, только пока есть что мерцать.
  void _tick(bool on) {
    if (on && _ticker == null) {
      _ticker = createTicker((t) {
        final now = t.inMicroseconds / 1e6;
        // Тридцати кадров в секунду свету хватает.
        if (now - _time.value > .03 || now < _time.value) _time.value = now;
      })..start();
    } else if (!on && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
      _time.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final figure = widget.figure, look = figure.look, size = widget.size;
    final picture = _picture;
    final back = <(_Layer, FigureGlow, int)>[], front = <(_Layer, FigureGlow, int)>[];
    _Layer? shadow, outline;
    if (picture != null && size.height > 0 && size.width > 0) {
      final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
      final high = [
        96.0,
        192.0,
        288.0,
        400.0,
      ].firstWhere((h) => h >= size.height * dpr, orElse: () => 400);
      // Форма фигурки округлена: от дрожания размера свет не рисуется заново.
      final wide = (high * size.width / size.height).clamp(8.0, 1600.0).roundToDouble();
      final place = FigurePlace(figure, Size(wide, high));
      final brush = _Brush(picture, place);
      final used = <Object>{};
      _Layer layer(Object key, double pad, void Function(Canvas) draw) {
        final k = (key, wide, high, place.whole, place.shown, place.transparent);
        used.add(k);
        return _layers[k] ??= _record(Size(wide, high), pad, draw);
      }

      if (widget.shadow != null && look.shadow > 0) {
        final blur = high * (.01 + .02 * look.shadow);
        shadow = layer(('shadow', look.shadow), blur * 3, (c) {
          brush.silhouette(
            c,
            Color.fromRGBO(0, 0, 0, .9 * look.shadow),
            blur: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
          );
        });
      }
      if (look.outline > 0) {
        final r = high * (.004 + .036 * look.outline);
        outline = layer(('outline', look.outline, look.outlineColor), r + 2, (c) {
          const turns = 28;
          for (var i = 0; i < turns; i++) {
            final a = i * 2 * math.pi / turns;
            c.save();
            c.translate(r * math.cos(a), r * math.sin(a));
            brush.silhouette(c, Color(look.outlineColor));
            c.restore();
          }
        });
      }
      for (final (i, g) in look.glows.indexed) {
        if (g.strength == 0 || (!g.whole && g.marks!.isEmpty)) continue;
        final still = g.copyWith(motion: GlowMotion.steady, speed: 0);
        final reach = high * (.012 + .11 * g.spread);
        final halo = layer(('halo', still), reach * 3 + 2, (c) => brush.halo(c, g, reach));
        (g.whole ? back : front).add((halo, g, i));
        if (g.core > 0) {
          front.add((layer(('core', still), 2, (c) => brush.core(c, g)), g, i));
        }
      }
      for (final k in [..._layers.keys.where((k) => !used.contains(k))]) {
        _layers.remove(k)!.image.dispose();
      }
    }
    final moves =
        HangArt.animate &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false) &&
        look.glows.any((g) => g.motion != GlowMotion.steady);
    _tick(moves);

    Widget child = widget.child;
    if (look.recolored) {
      child = ColorFiltered(colorFilter: ColorFilter.matrix(look.colorMatrix), child: child);
    }
    child = CustomPaint(
      painter: _LightPainter(
        time: moves ? _time : null,
        lamps: back,
        shadow: shadow,
        shift: (widget.shadow ?? Offset.zero) * size.height,
        outline: outline,
      ),
      foregroundPainter: _LightPainter(time: moves ? _time : null, lamps: front, over: true),
      child: child,
    );
    return look.opacity < 1 ? Opacity(opacity: look.opacity, child: child) : child;
  }

  static _Layer _record(Size size, double pad, void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..translate(pad, pad);
    draw(canvas);
    final record = recorder.endRecording();
    final image = record.toImageSync((size.width + pad * 2).ceil(), (size.height + pad * 2).ceil());
    record.dispose();
    return _Layer(image, pad, size.height);
  }
}

/// Рисует силуэт фигурки и отмеченные части в размере картинки света.
final class _Brush {
  const _Brush(this.picture, this.place);

  final ui.Image picture;
  final FigurePlace place;

  Rect get _source => Rect.fromLTRB(
    place.crop.left * picture.width,
    place.crop.top * picture.height,
    place.crop.right * picture.width,
    place.crop.bottom * picture.height,
  );

  /// Вся фигурка одним цветом.
  void silhouette(Canvas canvas, Color color, {ui.ImageFilter? blur}) {
    if (blur != null) canvas.saveLayer(null, Paint()..imageFilter = blur);
    if (place.transparent) {
      canvas.drawImageRect(
        picture,
        _source,
        place.shown,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & place.size, Radius.circular(place.size.height * .02)),
        Paint()..color = color,
      );
    }
    if (blur != null) canvas.restore();
  }

  /// Отмеченные части белым; за край фигурки не выходят.
  void _marks(Canvas canvas, List<GlowMark> marks) {
    final bounds = place.shown;
    canvas.saveLayer(bounds, Paint());
    canvas.clipRect(bounds);
    final whole = place.whole;
    for (final m in marks) {
      final pen = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..blendMode = m.pen == GlowPen.erase ? BlendMode.dstOut : BlendMode.srcOver;
      final width = m.width * whole.height;
      final path = Path()..fillType = PathFillType.evenOdd;
      for (final line in m.lines) {
        final dots = [
          for (var i = 0; i + 1 < line.length; i += 2)
            Offset(
              whole.left + line[i] / GlowMark.unit * whole.width,
              whole.top + line[i + 1] / GlowMark.unit * whole.height,
            ),
        ];
        if (m.pen != GlowPen.area && dots.length == 1) {
          canvas.drawCircle(dots.single, width / 2, pen);
        } else {
          path.addPolygon(dots, m.pen == GlowPen.area);
        }
      }
      if (m.pen != GlowPen.area) {
        pen
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      canvas.drawPath(path, pen);
    }
    if (place.transparent) {
      canvas.drawImageRect(
        picture,
        _source,
        bounds,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..blendMode = BlendMode.dstIn,
      );
    }
    canvas.restore();
  }

  /// Форма света цветом [color], размытая на [blur]; [gain] — во сколько раз плотнее.
  void _shape(Canvas canvas, FigureGlow g, Color color, double blur, double gain) {
    canvas.saveLayer(
      null,
      Paint()
        ..blendMode = BlendMode.plus
        ..imageFilter = ui.ImageFilter.compose(
          outer: ColorFilter.matrix([
            0, 0, 0, 0, color.r * 255, //
            0, 0, 0, 0, color.g * 255,
            0, 0, 0, 0, color.b * 255,
            0, 0, 0, gain, 0,
          ]),
          inner: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
        ),
    );
    if (g.marks case final marks?) {
      _marks(canvas, marks);
    } else {
      silhouette(canvas, const Color(0xFFFFFFFF));
    }
    canvas.restore();
  }

  static double _power(FigureGlow g) => math.min(1, g.strength * 1.35);

  /// Ореол: широкое мягкое пятно и плотный свет у самой детали.
  void halo(Canvas canvas, FigureGlow g, double reach) {
    final color = Color(g.color);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, _power(g)));
    _shape(canvas, g, color, reach, .5 + 1.5 * g.strength);
    _shape(canvas, g, color, math.max(1, reach * .3), .15 + .35 * g.strength);
    canvas.restore();
  }

  /// Сама деталь: её цвет, к середине светлее.
  void core(Canvas canvas, FigureGlow g) {
    final color = Color.lerp(Color(g.color), const Color(0xFFFFFFFF), .15 + .4 * g.core)!;
    final blur = math.max(.6, place.size.height * .004);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, _power(g) * g.core * .8));
    _shape(canvas, g, color, blur, 1);
    canvas.restore();
  }
}

class _LightPainter extends CustomPainter {
  _LightPainter({
    required this.time,
    required this.lamps,
    this.shadow,
    this.shift = Offset.zero,
    this.outline,
    this.over = false,
  }) : super(repaint: time);

  final ValueNotifier<double>? time;
  final List<(_Layer, FigureGlow, int)> lamps;
  final _Layer? shadow;
  final Offset shift;
  final _Layer? outline;

  /// Свет поверх фигурки: высветляет, а не закрашивает.
  final bool over;

  @override
  void paint(Canvas canvas, Size size) {
    shadow?.paint(canvas, size, Paint(), shift);
    for (final (layer, glow, turn) in lamps) {
      final level = time == null ? 1.0 : glowLevel(glow, time!.value, turn);
      layer.paint(
        canvas,
        size,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, level)
          ..blendMode = over ? BlendMode.screen : BlendMode.srcOver,
      );
    }
    outline?.paint(canvas, size, Paint());
  }

  @override
  bool shouldRepaint(_LightPainter old) =>
      old.time != time ||
      old.shadow != shadow ||
      old.shift != shift ||
      old.outline != outline ||
      old.over != over ||
      old.lamps.length != lamps.length ||
      [for (var i = 0; i < lamps.length; i++) lamps[i] != old.lamps[i]].contains(true);

  @override
  bool? hitTest(Offset position) => false;
}
