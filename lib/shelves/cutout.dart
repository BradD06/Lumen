import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'cutout_mask.dart';
import 'cutout_net.dart';

// Своё украшение из фото (Брэд, 02.01.2027): фон убирается сам, на устройстве и без
// интернета; что не так — поправить пальцем.

/// Длинная сторона картинки украшения.
const _maxSide = 900;

/// Открытая картинка: точки RGBA, цвет не умножен на прозрачность.
final class OpenedPicture {
  const OpenedPicture(this.rgba, this.width, this.height);

  final Uint8List rgba;
  final int width;
  final int height;

  /// Есть ли у картинки прозрачный фон.
  bool get transparent {
    for (var i = 3; i < rgba.length; i += 4) {
      if (rgba[i] < 250) return true;
    }
    return false;
  }

  Uint8List get alpha {
    final out = Uint8List(width * height);
    for (var i = 0; i < out.length; i++) {
      out[i] = rgba[i * 4 + 3];
    }
    return out;
  }
}

/// Открыть картинку не больше [_maxSide] точек; `null` — не картинка. Фото открывает система
/// (HEIC с iPhone, поворот камеры), PNG — пакет `image`: он сохраняет цвет прозрачных точек,
/// и стёртый фон потом можно вернуть.
Future<OpenedPicture?> openPicture(Uint8List bytes) async {
  final png = bytes.length > 4 && bytes[0] == 0x89 && bytes[1] == 0x50;
  if (png) {
    final opened = await Isolate.run(() => _openPng(bytes));
    if (opened != null) return opened;
  }
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final k = math.min(1.0, _maxSide / math.max(w, h));
        return ui.TargetImageSize(
          width: math.max(1, (w * k).round()),
          height: math.max(1, (h * k).round()),
        );
      },
    );
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    final opened = OpenedPicture(data!.buffer.asUint8List(), image.width, image.height);
    image.dispose();
    codec.dispose();
    return opened;
  } catch (e) {
    debugPrint('Картинка не открылась: $e');
    return null;
  }
}

OpenedPicture? _openPng(Uint8List bytes) {
  try {
    var p = img.decodePng(bytes);
    if (p == null) return null;
    if (p.hasPalette || p.numChannels != 4 || p.format != img.Format.uint8) {
      p = p.convert(format: img.Format.uint8, numChannels: 4, alpha: 255);
    }
    if (math.max(p.width, p.height) > _maxSide) {
      p = p.width >= p.height
          ? img.copyResize(p, width: _maxSide, interpolation: img.Interpolation.average)
          : img.copyResize(p, height: _maxSide, interpolation: img.Interpolation.average);
    }
    return OpenedPicture(p.getBytes(order: img.ChannelOrder.rgba), p.width, p.height);
  } catch (_) {
    return null;
  }
}

/// Готовая картинка украшения: файл, расширение и ширина к высоте.
typedef CutoutFile = ({Uint8List bytes, String extension, double aspect});

/// Сохранить предмет: прозрачность из [alpha], пустые края срезаны. `null` — всё стёрто.
Future<CutoutFile?> saveCutout(OpenedPicture picture, Uint8List alpha) => Isolate.run(() {
  final w = picture.width, h = picture.height;
  var left = w, right = -1, top = h, bottom = -1;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (alpha[y * w + x] < 24) continue;
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }
  }
  if (right < left) return null;
  final cw = right - left + 1, ch = bottom - top + 1;
  final out = Uint8List(cw * ch * 4);
  for (var y = 0; y < ch; y++) {
    for (var x = 0; x < cw; x++) {
      final from = (y + top) * w + x + left, to = (y * cw + x) * 4;
      out[to] = picture.rgba[from * 4];
      out[to + 1] = picture.rgba[from * 4 + 1];
      out[to + 2] = picture.rgba[from * 4 + 2];
      out[to + 3] = alpha[from];
    }
  }
  final image = img.Image.fromBytes(width: cw, height: ch, bytes: out.buffer, numChannels: 4);
  return (bytes: img.encodePng(image), extension: 'png', aspect: cw / ch);
});

/// Сохранить фото как есть, с фоном.
Future<CutoutFile> savePhoto(OpenedPicture p) => Isolate.run(() {
  final image = img.Image.fromBytes(
    width: p.width,
    height: p.height,
    bytes: p.rgba.buffer,
    bytesOffset: p.rgba.offsetInBytes,
    numChannels: 4,
  );
  return (
    bytes: img.encodeJpg(image.convert(numChannels: 3), quality: 88),
    extension: 'jpg',
    aspect: p.width / p.height,
  );
});

/// Найти предмет на фото; `null` — не нашёлся.
typedef SubjectFinder = Future<Uint8List?> Function(OpenedPicture picture);

Future<Uint8List?> findSubject(OpenedPicture p) async {
  final data = await rootBundle.load('assets/models/cutout.bin');
  final model = Uint8List.sublistView(data);
  return Isolate.run(() => subjectMask(CutoutNet(model), p.rgba, p.width, p.height));
}

/// Окно «Фон»: предмет без фона, ластик и «Вернуть». Вернёт готовую картинку или `null`.
Future<CutoutFile?> showCutout(
  BuildContext context,
  OpenedPicture picture, {
  SubjectFinder find = findSubject,
}) => showGlassDialog<CutoutFile>(
  context,
  maxWidth: 560,
  maxHeight: 820,
  builder: (_) => CutoutEditor(picture: picture, find: find),
);

enum _Tool { erase, restore }

/// Мазок кисти: точки и толщина — в точках картинки.
final class _Stroke {
  _Stroke(this.erase, this.width, Offset start) : points = [start];

  final bool erase;
  final double width;
  final List<Offset> points;
}

class CutoutEditor extends StatefulWidget {
  const CutoutEditor({super.key, required this.picture, this.find = findSubject});

  final OpenedPicture picture;
  final SubjectFinder find;

  @override
  State<CutoutEditor> createState() => _CutoutEditorState();
}

class _CutoutEditorState extends State<CutoutEditor> {
  ui.Image? _photo;
  ui.Image? _mask;
  var _searching = true;
  var _saving = false;
  var _cut = true;
  var _tool = _Tool.erase;
  var _brush = .35;
  final _strokes = <_Stroke>[];

  /// Сообщение под картинкой, если предмет не нашёлся.
  String? _note;

  /// Найденный предмет, который ещё не показали крупно.
  Rect? _focus;

  // Приближение: масштаб и сдвиг поверх «картинка целиком в окне».
  var _zoom = 1.0;
  var _pan = Offset.zero;
  final _fingers = <int, Offset>{};
  _Stroke? _drawing;
  Offset? _cursor;

  OpenedPicture get _p => widget.picture;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void dispose() {
    _photo?.dispose();
    _mask?.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    final solid = Uint8List.fromList(_p.rgba);
    for (var i = 3; i < solid.length; i += 4) {
      solid[i] = 255;
    }
    final photo = await _image(solid);
    if (!mounted) return photo.dispose();
    setState(() => _photo = photo);
    Uint8List? alpha;
    if (_p.transparent) {
      alpha = _p.alpha;
    } else {
      try {
        alpha = await widget.find(_p);
      } catch (e) {
        debugPrint('Фон не убрался: $e');
      }
      if (alpha == null) _note = 'Предмет на фото не нашёлся. Сотрите фон пальцем.';
    }
    final focus = alpha == null ? null : _bounds(alpha);
    final mask = await _image(
      _white(alpha ?? (Uint8List(_p.width * _p.height)..fillRange(0, _p.width * _p.height, 255))),
    );
    if (!mounted) return mask.dispose();
    setState(() {
      _mask = mask;
      _searching = false;
      _focus = focus;
    });
  }

  /// Где на картинке предмет.
  Rect? _bounds(Uint8List alpha) {
    Rect? out;
    for (var y = 0; y < _p.height; y += 2) {
      for (var x = 0; x < _p.width; x += 2) {
        if (alpha[y * _p.width + x] < 128) continue;
        final dot = Rect.fromLTWH(x.toDouble(), y.toDouble(), 2, 2);
        out = out?.expandToInclude(dot) ?? dot;
      }
    }
    return out;
  }

  /// Показать найденный предмет крупно, один раз, когда известен размер окна.
  void _showFocus(Size box) {
    final focus = _focus;
    if (focus == null) return;
    _focus = null;
    if (_fingers.isNotEmpty || _zoom != 1) return;
    final (fit, _) = _place(box);
    _zoom = (.85 * math.min(box.width / focus.width, box.height / focus.height) / fit).clamp(
      1.0,
      8.0,
    );
    _pan = (Offset(_p.width / 2, _p.height / 2) - focus.center) * (fit * _zoom);
  }

  /// Маска как картинка: белое с прозрачностью [alpha].
  static Uint8List _white(Uint8List alpha) {
    final out = Uint8List(alpha.length * 4);
    for (var i = 0; i < alpha.length; i++) {
      // Точки уже умножены на прозрачность, как их ждёт decodeImageFromPixels.
      out.fillRange(i * 4, i * 4 + 4, alpha[i]);
    }
    return out;
  }

  Future<ui.Image> _image(Uint8List rgba) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, _p.width, _p.height, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  Future<void> _done() async {
    if (_saving || _searching) return;
    setState(() => _saving = true);
    final CutoutFile? file;
    if (_cut) {
      // Прозрачность с мазками рисует видеокарта, цвет берётся из самой картинки.
      final recorder = ui.PictureRecorder();
      _paintMask(Canvas(recorder), _mask!, _strokes);
      final image = await recorder.endRecording().toImage(_p.width, _p.height);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      final alpha = OpenedPicture(data!.buffer.asUint8List(), _p.width, _p.height).alpha;
      file = await saveCutout(_p, alpha);
    } else {
      file = await savePhoto(_p);
    }
    if (!mounted) return;
    if (file == null) {
      setState(() => _saving = false);
      showNotice(context, 'Всё стёрто: верните хотя бы часть предмета');
      return;
    }
    Navigator.of(context).pop(file);
  }

  /// Куда ложится картинка в окне [box].
  (double, Offset) _place(Size box) {
    final fit = math.min((box.width - 24) / _p.width, (box.height - 24) / _p.height);
    final k = fit * _zoom;
    final at = box.center(Offset.zero) + _pan - Offset(_p.width * k / 2, _p.height * k / 2);
    return (k, at);
  }

  /// Толщина кисти на экране.
  double get _brushWidth => 8 + 64 * _brush;

  /// Приблизить в [by] раз так, чтобы точка [at] осталась под пальцами.
  void _zoomAt(Size box, Offset at, double by, [Offset move = Offset.zero]) {
    final next = (_zoom * by).clamp(1.0, 8.0);
    final k = next / _zoom;
    final centre = box.center(Offset.zero);
    _pan = next == 1 ? Offset.zero : (at - centre) - (at - centre - _pan) * k + move;
    // Картинку нельзя увести из окна.
    final w = box.width * next / 2, h = box.height * next / 2;
    _pan = Offset(_pan.dx.clamp(-w, w), _pan.dy.clamp(-h, h));
    _zoom = next;
  }

  void _down(PointerDownEvent e, Size box) {
    _fingers[e.pointer] = e.localPosition;
    if (!_cut || _searching || _saving) return;
    setState(() {
      if (_fingers.length > 1) {
        // Второй палец: это приближение, а не мазок.
        if (_drawing != null) _strokes.remove(_drawing);
        _drawing = null;
        _cursor = null;
        return;
      }
      final (k, at) = _place(box);
      _drawing = _Stroke(_tool == _Tool.erase, _brushWidth / k, (e.localPosition - at) / k);
      _strokes.add(_drawing!);
      _cursor = e.localPosition;
    });
  }

  void _move(PointerMoveEvent e, Size box) {
    final before = Map.of(_fingers);
    if (!before.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length == 2) {
      final [a0, b0] = before.values.toList();
      final [a1, b1] = _fingers.values.toList();
      final was = (a0 - b0).distance;
      setState(
        () => _zoomAt(
          box,
          (a0 + b0) / 2,
          was < 1 ? 1 : (a1 - b1).distance / was,
          (a1 + b1) / 2 - (a0 + b0) / 2,
        ),
      );
    } else if (_drawing != null) {
      final (k, at) = _place(box);
      setState(() {
        _drawing!.points.add((e.localPosition - at) / k);
        _cursor = e.localPosition;
      });
    }
  }

  void _up(PointerEvent e) {
    _fingers.remove(e.pointer);
    if (_drawing == null) return;
    setState(() {
      _drawing = null;
      _cursor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final busy = _searching || _saving;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Своё украшение',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              if (_cut && _strokes.isNotEmpty)
                SizedBox(
                  height: 36,
                  child: QuietButton(
                    label: 'Отменить мазок',
                    onPressed: busy ? null : () => setState(_strokes.removeLast),
                  ),
                ),
            ],
          ),
          Segments<bool>(
            values: const [(true, 'Без фона'), (false, 'С фоном')],
            value: _cut,
            onChanged: (v) => setState(() => _cut = v),
          ),
          Expanded(child: _canvas()),
          if (_cut) ...[
            Segments<_Tool>(
              values: const [(_Tool.erase, 'Стереть'), (_Tool.restore, 'Вернуть')],
              value: _tool,
              onChanged: (v) => setState(() => _tool = v),
            ),
            ExcludeSemantics(
              child: Text(
                'Размер кисти',
                style: TextStyle(fontSize: 13, color: Graphite.textMuted),
              ),
            ),
            ThickSlider(
              value: _brush,
              label: 'Размер кисти',
              onChanged: (v) => setState(() => _brush = v),
            ),
          ],
          Text(
            !_cut
                ? 'Фото встанет карточкой, как есть.'
                : _note ??
                      'Поправьте край пальцем, если нужно. Двумя пальцами или колесом мыши '
                          'картинка приближается.',
            style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: AccentButton(
                  label: _saving ? 'Сохраняю…' : 'Готово',
                  onPressed: busy ? null : _done,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _canvas() => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest;
        _showFocus(box);
        final (k, at) = _place(box);
        return Semantics(
          container: true,
          label: 'Картинка: водите пальцем, чтобы стереть или вернуть',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, box),
            onPointerMove: (e) => _move(e, box),
            onPointerUp: _up,
            onPointerCancel: _up,
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                setState(() => _zoomAt(box, e.localPosition, math.exp(-e.scrollDelta.dy / 300)));
              }
            },
            onPointerPanZoomUpdate: (e) => setState(
              // Щипок на тачпаде приходит общим масштабом с начала жеста.
              () => _zoomAt(box, e.localPosition, _pinch(e.scale), e.panDelta),
            ),
            onPointerPanZoomStart: (_) => _pinched = 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _CutoutPainter(
                    photo: _photo,
                    mask: _cut ? _mask : null,
                    strokes: _strokes,
                    points: _strokes.fold(0, (n, s) => n + s.points.length),
                    ghost: _cut && _tool == _Tool.restore,
                    scale: k,
                    at: at,
                    light: Graphite.glassFill,
                    dark: Graphite.glassFillStrong,
                    cursor: _cursor,
                    cursorWidth: _brushWidth,
                  ),
                ),
                if (_searching && _cut)
                  Center(
                    child: GlassPanel(
                      radius: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 12,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Graphite.text),
                          ),
                          const Text('Убираю фон…', style: TextStyle(fontSize: 15)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );

  var _pinched = 1.0;

  double _pinch(double total) {
    final by = total / _pinched;
    _pinched = total;
    return by;
  }
}

/// Прозрачность предмета: маска и мазки поверх неё.
void _paintMask(Canvas canvas, ui.Image mask, List<_Stroke> strokes) {
  canvas.drawImage(mask, Offset.zero, Paint());
  for (final s in strokes) {
    final pen = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..blendMode = s.erase ? BlendMode.dstOut : BlendMode.srcOver
      ..strokeWidth = s.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(.5, s.width * .04));
    if (s.points.length == 1) {
      canvas.drawCircle(s.points.single, s.width / 2, pen..style = PaintingStyle.fill);
    } else {
      canvas.drawPath(Path()..addPolygon(s.points, false), pen);
    }
  }
}

class _CutoutPainter extends CustomPainter {
  const _CutoutPainter({
    required this.photo,
    required this.mask,
    required this.strokes,
    required this.points,
    required this.ghost,
    required this.scale,
    required this.at,
    required this.light,
    required this.dark,
    required this.cursor,
    required this.cursorWidth,
  });

  final ui.Image? photo;

  /// `null` — показать фото целиком.
  final ui.Image? mask;
  final List<_Stroke> strokes;

  /// Сколько точек в мазках: список тот же, а рисунок изменился.
  final int points;

  /// Показать стёртое бледно, чтобы было видно, что возвращать.
  final bool ghost;
  final double scale;
  final Offset at;
  final Color light;
  final Color dark;
  final Offset? cursor;
  final double cursorWidth;

  @override
  void paint(Canvas canvas, Size size) {
    // Шашечки: сквозь них видно, где прозрачно.
    const cell = 12.0;
    canvas.drawRect(Offset.zero & size, Paint()..color = light);
    final square = Paint()..color = dark;
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = y % 2; x * cell < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), square);
      }
    }
    final photo = this.photo, mask = this.mask;
    if (photo == null) return;
    final smooth = Paint()..filterQuality = FilterQuality.medium;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    final whole = Offset.zero & Size(photo.width.toDouble(), photo.height.toDouble());
    if (mask == null) {
      canvas.drawImage(photo, Offset.zero, smooth);
    } else {
      if (ghost) {
        canvas.drawImage(
          photo,
          Offset.zero,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = const Color(0x4DFFFFFF),
        );
      }
      canvas.saveLayer(whole, Paint());
      canvas.drawImage(photo, Offset.zero, smooth);
      canvas.saveLayer(whole, Paint()..blendMode = BlendMode.dstIn);
      _paintMask(canvas, mask, strokes);
      canvas.restore();
      canvas.restore();
    }
    canvas.restore();
    if (cursor case final c?) {
      for (final (color, width) in const [(Color(0xB3000000), 3.0), (Color(0xFFFFFFFF), 1.5)]) {
        canvas.drawCircle(
          c,
          cursorWidth / 2,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = width,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CutoutPainter old) =>
      old.photo != photo ||
      old.mask != mask ||
      old.points != points ||
      old.ghost != ghost ||
      old.scale != scale ||
      old.at != at ||
      old.cursor != cursor ||
      old.light != light;
}
