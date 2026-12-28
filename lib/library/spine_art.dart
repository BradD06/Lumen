import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import 'book_look_art.dart';

/// Откуда взять корешок «как у обложки»: картинка обложки и её кадр в виде книги.
@immutable
final class SpineSource {
  const SpineSource(this.path, {this.crop, this.alignX = 0, this.alignY = 0, this.zoom = 1});

  /// Картинка, которая сейчас на обложке книги; `null` — обложка нарисована.
  static SpineSource? of(Book? book, BookLook look, BookLooks? looks) {
    switch (look.cover) {
      case CoverSource.drawn:
        return null;
      case CoverSource.file:
        final path = book?.coverPath;
        return path == null ? null : SpineSource(path);
      case CoverSource.picture:
        final path = looks?.picture(look.coverPicture);
        return path == null
            ? null
            : SpineSource(
                path,
                crop: look.coverCrop,
                alignX: look.alignX,
                alignY: look.alignY,
                zoom: look.zoom,
              );
    }
  }

  final String path;
  final List<double>? crop;
  final double alignX;
  final double alignY;
  final double zoom;

  String get _key => '$path|${crop?.join(',')}|$alignX|$alignY|$zoom';

  /// Часть картинки [w]×[h], которую видно на обложке 2:3.
  ui.Rect frame(double w, double h) {
    if (crop case final c?) return Rect.fromLTRB(c[0] * w, c[1] * h, c[2] * w, c[3] * h);
    final k = math.min(w / 2, h / 3) / math.max(1.0, zoom);
    final size = Size(2 * k, 3 * k);
    return Alignment(alignX, alignY).inscribe(size, Offset.zero & Size(w, h));
  }

  @override
  bool operator ==(Object other) => other is SpineSource && other._key == _key;

  @override
  int get hashCode => _key.hashCode;
}

/// Край обложки для корешка: узкая полоса картинки и её средний цвет. Из двух боковых краёв
/// берётся спокойный, где меньше букв и деталей, поэтому корешок продолжает обложку.
final class SpineEdge {
  const SpineEdge(this.color, this.image);

  final Color color;
  final ui.Image image;

  /// Ширина полосы — доля ширины обложки.
  static const _strip = .13;

  static final _ready = <SpineSource, SpineEdge?>{};
  static final _loading = <SpineSource, Future<SpineEdge?>>{};

  /// Обложки раскрываются по одной: в большой библиотеке их сотни.
  static Future<void> _queue = Future.value();

  /// Уже найденный край; `null` — его ещё не искали или картинка не открылась.
  static SpineEdge? peek(SpineSource source) => _ready[source];

  static bool known(SpineSource source) => _ready.containsKey(source);

  static Future<SpineEdge?> of(SpineSource source) => _loading[source] ??= () {
    final edge = _queue.then((_) => _read(source));
    _queue = edge;
    return edge.then((e) => _ready[source] = e);
  }();

  static Future<SpineEdge?> _read(SpineSource source) async {
    try {
      final codec = await ui.instantiateImageCodec(
        await File(source.path).readAsBytes(),
        targetHeight: 360,
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final bytes = (await image.toByteData())!.buffer.asUint8List();
      final all = Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
      final frame = source.frame(all.width, all.height).intersect(all);
      final (part, color) = calmEdge(bytes, image.width, frame);
      final recorder = ui.PictureRecorder();
      final size = Size(math.max(1, part.width), math.max(1, part.height));
      ui.Canvas(recorder).drawImageRect(image, part, Offset.zero & size, Paint());
      final picture = recorder.endRecording();
      final strip = await picture.toImage(size.width.ceil(), size.height.ceil());
      picture.dispose();
      image.dispose();
      return SpineEdge(color, strip);
    } catch (_) {
      return null;
    }
  }

  /// Спокойный боковой край кадра [frame] картинки RGBA шириной [stride] точек и его цвет.
  @visibleForTesting
  static (Rect, Color) calmEdge(Uint8List rgba, int stride, Rect frame) {
    final strip = frame.width * _strip;
    (double, Color) look(Rect part) {
      final left = part.left.floor();
      final right = math.max(left + 1, part.right.floor());
      final top = part.top.floor();
      final bottom = math.max(top + 1, part.bottom.floor());
      final height = bottom - top;
      var noise = 0.0, r = 0, g = 0, b = 0, count = 0;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final i = (y * stride + x) * 4;
          if (y > top) {
            for (var k = 0; k < 3; k++) {
              noise += (rgba[i + k] - rgba[i + k - stride * 4]).abs();
            }
          }
          // Верх и низ обложки часто с рамкой: цвет берётся из середины.
          if (height > 8 && (y - top < height * .12 || y - top > height * .88)) continue;
          r += rgba[i];
          g += rgba[i + 1];
          b += rgba[i + 2];
          count++;
        }
      }
      if (count == 0) return (noise, const Color(0xFF808080));
      return (noise, Color.fromARGB(255, r ~/ count, g ~/ count, b ~/ count));
    }

    final left = Rect.fromLTWH(frame.left, frame.top, strip, frame.height);
    final right = Rect.fromLTWH(frame.right - strip, frame.top, strip, frame.height);
    final (l, r) = (look(left), look(right));
    return l.$1 <= r.$1 ? (left, l.$2) : (right, r.$2);
  }
}

/// Находит край обложки [source] и отдаёт его [builder]; пока ищет (или обложки нет) — `null`.
class SpineEdgeBuilder extends StatefulWidget {
  const SpineEdgeBuilder({super.key, required this.source, required this.builder});

  final SpineSource? source;
  final Widget Function(BuildContext context, SpineEdge? edge, {required bool loading}) builder;

  @override
  State<SpineEdgeBuilder> createState() => _SpineEdgeBuilderState();
}

class _SpineEdgeBuilderState extends State<SpineEdgeBuilder> {
  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(SpineEdgeBuilder old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _find();
  }

  void _find() {
    final source = widget.source;
    if (source == null || SpineEdge.known(source)) return;
    SpineEdge.of(source).then((_) {
      if (mounted && widget.source == source) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.source;
    return widget.builder(
      context,
      source == null ? null : SpineEdge.peek(source),
      loading: source != null && !SpineEdge.known(source),
    );
  }
}

/// Переплёты книг без обложки: приглушённые ткани, те же оттенки, что у [coverPalette].
const _cloths = [
  Color(0xFF7A3A33),
  Color(0xFF33564B),
  Color(0xFF5C3A54),
  Color(0xFF33476B),
  Color(0xFF8F6A35),
  Color(0xFF474263),
];

/// Ткань книги без обложки, одна и та же между запусками.
Color clothOf(String id) => _cloths[idHash(id) % _cloths.length];

/// Название вдоль корешка целиком: одна или две строки, размер подбирается сам.
class SpineTitle extends StatelessWidget {
  const SpineTitle({
    super.key,
    required this.title,
    required this.room,
    required this.scale,
    required this.style,
  });

  final String title;

  /// Место под название: длина вдоль корешка и ширина поперёк.
  final Size room;
  final double scale;

  /// Шрифт и цвет; размер подбирается.
  final TextStyle style;

  static final _sizes = <(String, Size, double, String?), double>{};

  /// Самый крупный размер, при котором [title] помещается в [room] без обрезки и без
  /// переноса внутри слова; мельче 7 pt не бывает.
  static double sizeFor(String title, Size room, double scale, TextStyle style) {
    if (_sizes.length > 2000) _sizes.clear();
    return _sizes[(title, room, scale, style.fontFamily)] ??= () {
      final words = title.split(RegExp(r'\s+'));
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 2,
        textScaler: TextScaler.noScaling,
      );
      var size = 14.5 * scale;
      for (; size > 7 * scale; size -= .5 * scale) {
        final sized = style.copyWith(fontSize: size);
        painter
          ..text = TextSpan(text: title, style: sized)
          ..layout(maxWidth: room.width);
        final lines = painter.computeLineMetrics().length;
        if (painter.didExceedMaxLines || painter.height > room.height * (lines > 1 ? .97 : 1.12)) {
          continue;
        }
        final whole = words.every((word) {
          painter
            ..text = TextSpan(text: word, style: sized)
            ..layout();
          return painter.width <= room.width;
        });
        if (whole) break;
      }
      painter.dispose();
      return size;
    }();
  }

  @override
  Widget build(BuildContext context) => RotatedBox(
    quarterTurns: 3,
    child: SizedBox(
      width: room.width,
      child: Text(
        title,
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: style.copyWith(fontSize: sizeFor(title, room, scale, style)),
      ),
    ),
  );
}
