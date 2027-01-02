import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart' show BookLooksScope, CroppedPicture;
import '../library/book_look_sheet.dart' show CropShade, CropSizeFields;
import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'cutout.dart';

/// Значок «Своя фигурка».
const figureIcon = 'M12 3a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM7 21v-5a5 5 0 0 1 10 0v5M5 21h14';

/// Своя фигурка на полке: картинка читателя. У PNG с прозрачным фоном пустые края
/// срезаются, и фигурка стоит прямо на полке; обычное фото стоит как карточка.
/// Фото можно обрезать (рамка любой ширины и высоты) и вставить в рамку.
class FigureArt extends StatelessWidget {
  const FigureArt({
    super.key,
    required this.figure,
    required this.height,
    this.path,
    this.framePath,
    this.standing = true,
  });

  final Figure figure;
  final double height;

  /// Путь к картинке; `null` — из хранилища (через [BookLooksScope]).
  final String? path;

  /// Путь к картинке своей рамки; `null` — из хранилища.
  final String? framePath;

  /// Стоит на доске: под низом мягкая тень.
  final bool standing;

  @override
  Widget build(BuildContext context) {
    final looks = BookLooksScope.maybeOf(context);
    final file = path ?? looks?.picture(figure.picture);
    final width = figure.widthFor(height);
    final frame = figure.frame;
    final transparent = figure.picture.endsWith('.png') && frame == null;
    final placeholder = Container(
      decoration: BoxDecoration(
        color: Graphite.glassFill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Graphite.glassBorder),
      ),
    );
    final crop = figure.crop;
    Widget picture = file == null
        ? placeholder
        : crop != null && crop.length == 4
        ? CroppedPicture(path: file, crop: crop, cacheHeight: 900, fallback: placeholder)
        : Image.file(
            File(file),
            fit: frame == null ? BoxFit.contain : BoxFit.cover,
            cacheHeight: 600,
            errorBuilder: (_, _, _) => placeholder,
          );
    if (frame != null) {
      picture = FrameArt(
        frame: frame,
        border: frame.border(height),
        path: frame.picture == null ? null : framePath ?? looks?.picture(frame.picture!),
        child: picture,
      );
    } else if (!transparent) {
      picture = ClipRRect(borderRadius: BorderRadius.circular(4), child: picture);
    }
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Мягкая тень на полке под фигуркой.
          if (standing)
            Positioned(
              left: width * .08,
              right: width * .08,
              bottom: -3,
              height: 8,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.all(Radius.elliptical(40, 4)),
                  boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                ),
              ),
            ),
          Positioned.fill(child: picture),
        ],
      ),
    );
  }
}

/// Рамка вокруг фото толщиной [border]: готовая (дерево, золото, паспарту, чёрная)
/// или своя картинка [path], разрезанная на углы, края и середину и растянутая под фото.
class FrameArt extends StatelessWidget {
  const FrameArt({
    super.key,
    required this.frame,
    required this.border,
    required this.child,
    this.path,
  });

  final FigureFrame frame;
  final double border;
  final Widget child;
  final String? path;

  @override
  Widget build(BuildContext context) {
    final b = border;
    const shadow = [BoxShadow(color: Color(0x73000000), blurRadius: 8, offset: Offset(0, 3))];
    Widget inset(Widget c, double by) => Padding(padding: EdgeInsets.all(by), child: c);
    switch (frame.style) {
      case FrameStyle.own:
        final file = path;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Фото чуть заходит под край рамки, чтобы не было щели.
            inset(child, b * .8),
            if (file != null) _NineFrame(path: file, edge: frame.edge, border: b),
          ],
        );
      case FrameStyle.mat:
        return Container(
          padding: EdgeInsets.all(b * .28),
          decoration: const BoxDecoration(color: Color(0xFF2A2B2F), boxShadow: shadow),
          child: Container(
            padding: EdgeInsets.all(b * .72),
            color: const Color(0xFFF1EDE4),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(border: Border.all(color: const Color(0x33000000))),
              child: child,
            ),
          ),
        );
      case FrameStyle.wood || FrameStyle.gold || FrameStyle.black:
        final colors = switch (frame.style) {
          FrameStyle.gold => const [Color(0xFFF2D995), Color(0xFFB08A45), Color(0xFFE6C77E)],
          FrameStyle.black => const [Color(0xFF3A3B40), Color(0xFF16171A), Color(0xFF2A2B2F)],
          _ => const [Color(0xFF8A6040), Color(0xFF5A3A24), Color(0xFF7A5234)],
        };
        return Container(
          padding: EdgeInsets.all(b),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(b * .25),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            boxShadow: shadow,
          ),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0x59000000), width: math.max(1, b * .12)),
            ),
            child: child,
          ),
        );
    }
  }
}

/// Своя рамка: картинка, разрезанная на девять частей. Углы не тянутся, края — вдоль,
/// так рамка подходит к фото любого размера.
class _NineFrame extends StatefulWidget {
  const _NineFrame({required this.path, required this.edge, required this.border});

  final String path;
  final double edge;
  final double border;

  @override
  State<_NineFrame> createState() => _NineFrameState();
}

class _NineFrameState extends State<_NineFrame> {
  ui.Image? _image;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_NineFrame old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  void _load() {
    _stop();
    final stream = FileImage(File(widget.path)).resolve(ImageConfiguration.empty);
    final listener = ImageStreamListener((info, _) {
      if (mounted) setState(() => _image = info.image);
    }, onError: (e, _) => debugPrint('Рамка не открылась: $e'));
    stream.addListener(listener);
    _stream = stream;
    _listener = listener;
  }

  void _stop() {
    if (_stream != null && _listener != null) _stream!.removeListener(_listener!);
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? const SizedBox.expand()
      : CustomPaint(
          painter: _NinePainter(_image!, widget.edge, widget.border),
          size: Size.infinite,
        );
}

class _NinePainter extends CustomPainter {
  const _NinePainter(this.image, this.edge, this.border);

  final ui.Image image;
  final double edge;
  final double border;

  @override
  void paint(Canvas canvas, Size size) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final e = (edge.clamp(.02, .45) * math.min(iw, ih)).clamp(1.0, math.min(iw, ih) / 2 - 1);
    // Край картинки рамки (e точек) на экране — [border]: масштаб k.
    final k = border / e;
    canvas.save();
    canvas.scale(k);
    final dst = Rect.fromLTWH(
      0,
      0,
      math.max(size.width / k, 2 * e + 2),
      math.max(size.height / k, 2 * e + 2),
    );
    canvas.drawImageNine(
      image,
      Rect.fromLTRB(e, e, iw - e, ih - e),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NinePainter old) =>
      old.image != image || old.edge != edge || old.border != border;
}

/// Картинка фигурки: не больше 900 точек по длинной стороне. С прозрачностью — PNG
/// без пустых краёв, иначе JPEG. Вернёт байты, расширение и пропорции; `null` — не картинка.
Future<(Uint8List, String, double)?> shrinkFigure(Uint8List bytes) => Isolate.run(() {
  var picture = img.decodeImage(bytes);
  if (picture == null) return null;
  final alpha = picture.hasAlpha && _hasTransparency(picture);
  if (alpha) picture = _trim(picture);
  const side = 900;
  final long = picture.width > picture.height ? picture.width : picture.height;
  final fitted = long <= side
      ? picture
      : picture.width >= picture.height
      ? img.copyResize(picture, width: side)
      : img.copyResize(picture, height: side);
  final out = alpha ? img.encodePng(fitted) : img.encodeJpg(fitted, quality: 88);
  return (out, alpha ? 'png' : 'jpg', fitted.width / fitted.height);
});

bool _hasTransparency(img.Image p) {
  final stepX = (p.width / 64).ceil().clamp(1, p.width);
  final stepY = (p.height / 64).ceil().clamp(1, p.height);
  for (var y = 0; y < p.height; y += stepY) {
    for (var x = 0; x < p.width; x += stepX) {
      if (p.getPixel(x, y).a < p.maxChannelValue) return true;
    }
  }
  return false;
}

/// Срезать прозрачные края, чтобы фигурка стояла на полке, а не висела.
img.Image _trim(img.Image p) {
  var left = p.width, right = -1, top = p.height, bottom = -1;
  final solid = p.maxChannelValue * .08;
  for (var y = 0; y < p.height; y++) {
    for (var x = 0; x < p.width; x++) {
      if (p.getPixel(x, y).a > solid) {
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }
  if (right < left || bottom < top) return p;
  return img.copyCrop(p, x: left, y: top, width: right - left + 1, height: bottom - top + 1);
}

/// Выбрать картинку для украшения, убрать у неё фон и сохранить; `null` — не выбрали или не
/// картинка.
Future<Figure?> pickFigure(BuildContext context, BookStore store, {Figure? from}) async {
  try {
    final files = await FilePicker.pickFiles(dialogTitle: 'Картинка фигурки', type: FileType.image);
    final file = files.firstOrNull;
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    return await cutFigure(context, store, bytes, from: from);
  } catch (e) {
    debugPrint('Фигурка не выбралась: $e');
    if (context.mounted) showNotice(context, 'Не открылось окно выбора картинки');
    return null;
  }
}

/// Окно «Фон» для картинки [bytes] и сохранение того, что получилось.
Future<Figure?> cutFigure(
  BuildContext context,
  BookStore store,
  Uint8List bytes, {
  Figure? from,
}) async {
  final picture = await openPicture(bytes);
  if (!context.mounted) return null;
  if (picture == null) {
    showNotice(context, 'Эту картинку не удалось открыть');
    return null;
  }
  final cut = await showCutout(context, picture);
  if (cut == null) return null;
  final name = await store.savePicture(cut.bytes, extension: cut.extension);
  // Новая картинка — без обрезки; рамка остаётся только у фото с фоном.
  return Figure(
    picture: name,
    aspect: cut.aspect,
    size: from?.size ?? .5,
    frame: cut.extension == 'png' ? null : from?.frame,
  );
}

/// Что решили в окне фигурки; [free] — снять с доски и ставить где угодно.
typedef FigureChoice = ({Figure figure, bool free});

/// Окно фигурки: размер, фон, обрезка, рамка, другая картинка. У украшения поверх полки
/// ([free]) размера нет: его меняют на самой полке.
Future<FigureChoice?> showFigureSheet(
  BuildContext context,
  Figure figure,
  BookStore store, {
  bool free = false,
}) => showGlassDialog<FigureChoice>(
  context,
  maxWidth: 440,
  maxHeight: 820,
  builder: (_) => _FigureSheet(figure: figure, store: store, free: free),
);

class _FigureSheet extends StatefulWidget {
  const _FigureSheet({required this.figure, required this.store, required this.free});

  final bool free;

  final Figure figure;
  final BookStore store;

  @override
  State<_FigureSheet> createState() => _FigureSheetState();
}

class _FigureSheetState extends State<_FigureSheet> {
  late var _figure = widget.figure;

  /// Последняя рамка: выключили и включили — толщина и своя картинка на месте.
  late var _lastFrame = widget.figure.frame ?? const FigureFrame();

  void _setFrame(FrameStyle? style) {
    setState(() {
      if (style == null) {
        _figure = _figure.copyWith(clearFrame: true);
      } else {
        _lastFrame = _lastFrame.copyWith(style: style);
        _figure = _figure.copyWith(frame: _lastFrame);
      }
    });
    if (style == FrameStyle.own && _lastFrame.picture == null) _pickFrame();
  }

  void _frame(FigureFrame frame) => setState(() {
    _lastFrame = frame;
    _figure = _figure.copyWith(frame: frame);
  });

  /// Своя рамка: картинка (лучше PNG с прозрачным окном посередине).
  Future<void> _pickFrame() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: 'Картинка рамки', type: FileType.image);
      final file = files.firstOrNull;
      if (file == null) return;
      final shrunk = await shrinkFigure(await file.readAsBytes());
      if (shrunk == null) {
        if (mounted) showNotice(context, 'Эту картинку не удалось открыть');
        return;
      }
      final (bytes, ext, _) = shrunk;
      final name = await widget.store.savePicture(bytes, extension: ext);
      if (!mounted) return;
      _frame(_lastFrame.copyWith(style: FrameStyle.own, picture: name));
    } catch (e) {
      debugPrint('Рамка не выбралась: $e');
      if (mounted) showNotice(context, 'Не открылось окно выбора картинки');
    }
  }

  /// Убрать фон у этой картинки или поправить край.
  Future<void> _background() async {
    final bytes = await widget.store.readPicture(_figure.picture);
    if (!mounted) return;
    if (bytes == null) return showNotice(context, 'Картинка ещё не загрузилась');
    final next = await cutFigure(context, widget.store, Uint8List.fromList(bytes), from: _figure);
    if (next != null && mounted) setState(() => _figure = next);
  }

  void _close({bool free = false}) => Navigator.of(context).pop((figure: _figure, free: free));

  Future<void> _crop() async {
    final path = widget.store.picturePath(_figure.picture);
    if (path == null) return;
    final crop = await showGlassDialog<List<double>>(
      context,
      maxWidth: 520,
      maxHeight: 760,
      builder: (_) => FigureCropEditor(path: path, crop: _figure.crop),
    );
    if (crop == null || !mounted) return;
    setState(() => _figure = _figure.copyWith(crop: crop));
  }

  @override
  Widget build(BuildContext context) {
    final frame = _figure.frame;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(
            widget.free ? 'Картинка' : 'Фигурка',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          // Фигурка на кусочке полки рядом с книгой — видно, какого она роста.
          Container(
            height: 170,
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            decoration: BoxDecoration(
              color: Graphite.glassFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    spacing: 10,
                    children: [
                      Container(
                        width: 24,
                        height: 150 * .84,
                        decoration: BoxDecoration(
                          color: const Color(0xFF3F4E63),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.bottomCenter,
                          child: FigureArt(
                            figure: _figure,
                            height: 150 * _figure.height,
                            path: widget.store.picturePath(_figure.picture),
                            framePath: frame?.picture == null
                                ? null
                                : widget.store.picturePath(frame!.picture!),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: Graphite.hairlineFill,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ],
            ),
          ),
          if (!widget.free) ...[
            const _Caption('Размер'),
            ThickSlider(
              value: _figure.size,
              label: 'Размер',
              onChanged: (v) => setState(() => _figure = _figure.copyWith(size: v)),
            ),
            QuietButton(label: 'Ставить где угодно', onPressed: () => _close(free: true)),
          ],
          QuietButton(label: 'Убрать фон', onPressed: _background),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: QuietButton(label: 'Обрезать фото', onPressed: _crop),
              ),
              if (_figure.crop != null)
                QuietButton(
                  label: 'Целиком',
                  onPressed: () => setState(() => _figure = _figure.copyWith(clearCrop: true)),
                ),
            ],
          ),
          Text('Рамка', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          Pills<FrameStyle?>(
            values: [(null, 'Без рамки'), for (final f in FrameStyle.values) (f, f.title)],
            value: frame?.style,
            onChanged: _setFrame,
          ),
          if (frame != null) ...[
            const _Caption('Толщина рамки'),
            ThickSlider(
              value: frame.width,
              label: 'Толщина рамки',
              onChanged: (v) => _frame(frame.copyWith(width: v)),
            ),
          ],
          if (frame?.style == FrameStyle.own) ...[
            const _Caption('Где у картинки рамки окно'),
            ThickSlider(
              value: (frame!.edge - .02) / .43,
              label: 'Где у картинки рамки окно',
              onChanged: (v) => _frame(frame.copyWith(edge: .02 + .43 * v)),
            ),
            QuietButton(
              label: frame.picture == null ? 'Выбрать картинку рамки' : 'Другая рамка',
              onPressed: _pickFrame,
            ),
            Text(
              'Своя рамка — картинка PNG с прозрачной серединой. Углы рамки не растягиваются, '
              'поэтому она подходит к фото любого размера. Ползунок «Где окно» — сколько от '
              'края картинки занимает сама рамка.',
              style: TextStyle(fontSize: 13, color: Graphite.textMuted),
            ),
          ] else
            Text(
              '«Убрать фон» оставит от фото только сам предмет; край можно поправить '
              'пальцем. Рамка подходит фото с фоном.',
              style: TextStyle(fontSize: 13, color: Graphite.textMuted),
            ),
          QuietButton(
            label: 'Другая картинка',
            onPressed: () async {
              final next = await pickFigure(context, widget.store, from: _figure);
              if (next != null && mounted) setState(() => _figure = next);
            },
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: AccentButton(label: 'Готово', onPressed: _close),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Кнопки-таблетки в несколько строк (когда вариантов больше, чем влезает в [Segments]).
class Pills<T> extends StatelessWidget {
  const Pills({super.key, required this.values, required this.value, required this.onChanged});

  final List<(T, String)> values;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label) in values)
        Semantics(
          button: true,
          selected: v == value,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => onChanged(v),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: v == value ? Graphite.text : Graphite.glassFillStrong,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: v == value ? Graphite.background : Graphite.text,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

enum _Grab { left, right, top, bottom, move }

/// Обрезка фото фигурки (Брэд, 14.12.2026): рамка любой ширины и высоты — так из
/// горизонтального фото выходит вертикальное. Края тянутся, рамка двигается целиком,
/// размер можно ввести числами. Вернёт `[лево, верх, право, низ]` долями картинки.
class FigureCropEditor extends StatefulWidget {
  const FigureCropEditor({super.key, required this.path, this.crop});

  final String path;
  final List<double>? crop;

  @override
  State<FigureCropEditor> createState() => _FigureCropEditorState();
}

class _FigureCropEditorState extends State<FigureCropEditor> {
  Size? _picture;
  _Grab? _grab;
  late List<double> _crop = [...?widget.crop];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final image = await decodeImageFromList(await File(widget.path).readAsBytes());
      if (!mounted) return;
      setState(() {
        _picture = Size(image.width.toDouble(), image.height.toDouble());
        if (_crop.length != 4) _crop = [.1, .05, .9, .95];
      });
      image.dispose();
    } catch (e) {
      debugPrint('Картинка фигурки не открылась: $e');
    }
  }

  /// Готовые пропорции: рамка самая большая такой формы посередине текущей.
  void _ratio(double aspect) {
    final p = _picture!;
    var w = 1.0;
    var h = w * p.width / aspect / p.height;
    if (h > 1) {
      h = 1;
      w = h * p.height * aspect / p.width;
    }
    _set(w * p.width, h * p.height);
  }

  /// Рамка [wPx] × [hPx] точек картинки вокруг середины текущей.
  void _set(double wPx, double hPx) {
    final p = _picture!;
    final w = (wPx / p.width).clamp(12 / p.width, 1.0);
    final h = (hPx / p.height).clamp(12 / p.height, 1.0);
    final cx = (_crop[0] + _crop[2]) / 2;
    final cy = (_crop[1] + _crop[3]) / 2;
    final l = (cx - w / 2).clamp(0.0, 1 - w);
    final t = (cy - h / 2).clamp(0.0, 1 - h);
    setState(() => _crop = [l, t, l + w, t + h]);
  }

  void _start(Offset at, Size box) {
    final x = at.dx / box.width;
    final y = at.dy / box.height;
    final ex = 22 / box.width;
    final ey = 22 / box.height;
    final inX = x > _crop[0] - ex && x < _crop[2] + ex;
    final inY = y > _crop[1] - ey && y < _crop[3] + ey;
    _grab = !inX || !inY
        ? null
        : (y - _crop[1]).abs() < ey
        ? _Grab.top
        : (y - _crop[3]).abs() < ey
        ? _Grab.bottom
        : (x - _crop[0]).abs() < ex
        ? _Grab.left
        : (x - _crop[2]).abs() < ex
        ? _Grab.right
        : _Grab.move;
  }

  void _drag(Offset delta, Size box) {
    final grab = _grab;
    if (grab == null) return;
    final dx = delta.dx / box.width;
    final dy = delta.dy / box.height;
    final minW = 24 / box.width;
    final minH = 24 / box.height;
    final c = [..._crop];
    switch (grab) {
      case _Grab.left:
        c[0] = (c[0] + dx).clamp(0.0, c[2] - minW);
      case _Grab.right:
        c[2] = (c[2] + dx).clamp(c[0] + minW, 1.0);
      case _Grab.top:
        c[1] = (c[1] + dy).clamp(0.0, c[3] - minH);
      case _Grab.bottom:
        c[3] = (c[3] + dy).clamp(c[1] + minH, 1.0);
      case _Grab.move:
        final w = c[2] - c[0];
        final h = c[3] - c[1];
        c[0] = (c[0] + dx).clamp(0.0, 1 - w);
        c[1] = (c[1] + dy).clamp(0.0, 1 - h);
        c[2] = c[0] + w;
        c[3] = c[1] + h;
    }
    setState(() => _crop = c);
  }

  @override
  Widget build(BuildContext context) {
    final p = _picture;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          const Text('Обрезать фото', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          Flexible(child: SizedBox(height: 360, child: p == null ? const SizedBox() : _frame(p))),
          Text(
            'Тяните края рамки: бока — ширина, верх и низ — высота. Рамку можно двигать '
            'целиком. На полке будет видно только то, что внутри.',
            style: TextStyle(fontSize: 13, color: Graphite.textMuted),
          ),
          if (p != null && _crop.length == 4) ...[
            Pills<double>(
              values: const [
                (2 / 3, 'Вертикально 2:3'),
                (1, 'Квадрат'),
                (3 / 2, 'Горизонтально 3:2'),
              ],
              value: -1,
              onChanged: _ratio,
            ),
            CropSizeFields(
              width: ((_crop[2] - _crop[0]) * p.width).round(),
              height: ((_crop[3] - _crop[1]) * p.height).round(),
              onWidth: (v) => _set(v.toDouble(), (_crop[3] - _crop[1]) * p.height),
              onHeight: (v) => _set((_crop[2] - _crop[0]) * p.width, v.toDouble()),
            ),
          ],
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
              ),
              Expanded(
                child: AccentButton(
                  label: 'Готово',
                  onPressed: p == null ? null : () => Navigator.of(context).pop([..._crop]),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _frame(Size picture) => LayoutBuilder(
    builder: (context, box) {
      final fit = math.min(box.maxWidth / picture.width, box.maxHeight / picture.height);
      final size = Size(picture.width * fit, picture.height * fit);
      final rect = Rect.fromLTRB(
        _crop[0] * size.width,
        _crop[1] * size.height,
        _crop[2] * size.width,
        _crop[3] * size.height,
      );
      return Center(
        child: SizedBox.fromSize(
          size: size,
          child: GestureDetector(
            onPanStart: (d) => _start(d.localPosition, size),
            onPanUpdate: (d) => _drag(d.delta, size),
            onPanEnd: (_) => _grab = null,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Image.file(File(widget.path), fit: BoxFit.fill, cacheHeight: 1200),
                ),
                Positioned.fill(child: CustomPaint(painter: CropShade(rect))),
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(border: Border.all(color: Graphite.text, width: 2)),
                    ),
                  ),
                ),
                for (final (c, vertical) in [
                  (Offset(rect.left, rect.center.dy), true),
                  (Offset(rect.right, rect.center.dy), true),
                  (Offset(rect.center.dx, rect.top), false),
                  (Offset(rect.center.dx, rect.bottom), false),
                ])
                  Positioned(
                    left: c.dx - (vertical ? 4 : 14),
                    top: c.dy - (vertical ? 14 : 4),
                    child: IgnorePointer(
                      child: Container(
                        width: vertical ? 8 : 28,
                        height: vertical ? 28 : 8,
                        decoration: BoxDecoration(
                          color: Graphite.text,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Подпись над ползунком.
class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(text, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
  );
}
