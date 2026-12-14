import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart' show BookLooksScope;
import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Значок «Своя фигурка».
const figureIcon = 'M12 3a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM7 21v-5a5 5 0 0 1 10 0v5M5 21h14';

/// Своя фигурка на полке: картинка читателя. У PNG с прозрачным фоном пустые края
/// срезаются, и фигурка стоит прямо на полке; обычное фото стоит как карточка.
class FigureArt extends StatelessWidget {
  const FigureArt({super.key, required this.figure, required this.height, this.path});

  final Figure figure;
  final double height;

  /// Путь к картинке; `null` — из хранилища (через [BookLooksScope]).
  final String? path;

  @override
  Widget build(BuildContext context) {
    final file = path ?? BookLooksScope.maybeOf(context)?.picture(figure.picture);
    final width = height * figure.aspect;
    final transparent = figure.picture.endsWith('.png');
    final placeholder = Container(
      decoration: BoxDecoration(
        color: Graphite.glassFill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Graphite.glassBorder),
      ),
    );
    final picture = file == null
        ? placeholder
        : Image.file(
            File(file),
            fit: BoxFit.contain,
            cacheHeight: 600,
            errorBuilder: (_, _, _) => placeholder,
          );
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Мягкая тень на полке под фигуркой.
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
          Positioned.fill(
            child: transparent
                ? picture
                : ClipRRect(borderRadius: BorderRadius.circular(4), child: picture),
          ),
        ],
      ),
    );
  }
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

/// Выбрать картинку для фигурки и сохранить её; `null` — не выбрали или не картинка.
Future<Figure?> pickFigure(BuildContext context, BookStore store, {Figure? from}) async {
  try {
    final files = await FilePicker.pickFiles(dialogTitle: 'Картинка фигурки', type: FileType.image);
    final file = files.firstOrNull;
    if (file == null) return null;
    final shrunk = await shrinkFigure(await file.readAsBytes());
    if (shrunk == null) {
      if (context.mounted) showNotice(context, 'Эту картинку не удалось открыть');
      return null;
    }
    final (bytes, ext, aspect) = shrunk;
    final name = await store.savePicture(bytes, extension: ext);
    return Figure(picture: name, aspect: aspect, size: from?.size ?? .5);
  } catch (e) {
    debugPrint('Фигурка не выбралась: $e');
    if (context.mounted) showNotice(context, 'Не открылось окно выбора картинки');
    return null;
  }
}

/// Окно фигурки: размер ползунком, другая картинка. Вернёт новую фигурку или `null`.
Future<Figure?> showFigureSheet(BuildContext context, Figure figure, BookStore store) =>
    showGlassDialog<Figure>(
      context,
      maxWidth: 420,
      maxHeight: 620,
      builder: (_) => _FigureSheet(figure: figure, store: store),
    );

class _FigureSheet extends StatefulWidget {
  const _FigureSheet({required this.figure, required this.store});

  final Figure figure;
  final BookStore store;

  @override
  State<_FigureSheet> createState() => _FigureSheetState();
}

class _FigureSheetState extends State<_FigureSheet> {
  late var _figure = widget.figure;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const Text('Фигурка', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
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
                    FigureArt(
                      figure: _figure,
                      height: 150 * _figure.height,
                      path: widget.store.picturePath(_figure.picture),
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
        ThickSlider(
          value: _figure.size,
          label: 'Размер',
          onChanged: (v) => setState(() => _figure = _figure.copyWith(size: v)),
        ),
        const Text(
          'Лучше всего смотрится картинка с прозрачным фоном (PNG): на iPhone '
          'долгое нажатие на предмет на фото — «Скопировать» или «Поделиться».',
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
              child: AccentButton(
                label: 'Готово',
                onPressed: () => Navigator.of(context).pop(_figure),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
