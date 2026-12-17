import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../shelves/decor_art.dart' show plankOf;
import '../shelves/shelf_sheets.dart' show SwitchRow;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_cover.dart';
import 'book_look_art.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// Значок «Изменить вид» (палитра).
const lookIcon =
    'M12 3a9 9 0 1 0 0 18c1 0 1.5-.8 1.5-1.6 0-1.2-1-1.4-1-2.4 0-.9.7-1.5 1.6-1.5H16a5 5 0 0 0 5-5c0-4.1-4-7.5-9-7.5zM7.5 12h.01M9.5 8h.01M14.5 8h.01';

/// «Изменить вид»: обложка и корешок книги, с живым предпросмотром. Вид один на всё
/// приложение: полки, библиотека, главная, плеер.
Future<void> showBookLook(BuildContext context, Book book) async {
  final store = LibraryScope.of(context).store;
  final looks = BookLooksScope.maybeOf(context);
  final start = looks?.of(book.id) ?? BookLook.none;
  final look = await showGlassDialog<BookLook>(
    context,
    maxWidth: 560,
    maxHeight: 820,
    builder: (_) => BookLookSheet(book: book, start: start, store: store, looks: looks),
  );
  if (look == null || look == start) return;
  await store.saveLook(book.id, look);
}

/// Выбрать картинку с устройства, уменьшить и сохранить в хранилище: вернёт её имя
/// и пропорции (ширина к высоте); `null` — не выбрали или не открылась.
Future<({String name, double aspect})?> pickStoredPicture(
  BuildContext context,
  BookStore store,
) async {
  try {
    final files = await FilePicker.pickFiles(
      dialogTitle: 'Выберите картинку',
      type: FileType.image,
    );
    final file = files.firstOrNull;
    if (file == null) return null;
    final bytes = await shrinkPicture(await file.readAsBytes());
    if (bytes == null) {
      if (context.mounted) showNotice(context, 'Эту картинку не удалось открыть');
      return null;
    }
    final aspect = await Isolate.run(() {
      final picture = img.decodeImage(bytes);
      return picture == null || picture.height == 0 ? 1.0 : picture.width / picture.height;
    });
    return (name: await store.savePicture(bytes), aspect: aspect);
  } catch (e) {
    debugPrint('Картинка не выбралась: $e');
    if (context.mounted) showNotice(context, 'Не открылось окно выбора картинки');
    return null;
  }
}

/// Окно «Вид книги» (открывается через [showBookLook]).
class BookLookSheet extends StatefulWidget {
  const BookLookSheet({
    super.key,
    required this.book,
    required this.start,
    required this.store,
    this.looks,
    this.spineFirst = false,
  });

  final Book book;
  final BookLook start;
  final BookStore store;
  final BookLooks? looks;

  /// Открыть сразу вкладку «Корешок».
  final bool spineFirst;

  @override
  State<BookLookSheet> createState() => _BookLookSheetState();
}

class _BookLookSheetState extends State<BookLookSheet> {
  late var _look = widget.start;
  late var _spineTab = widget.spineFirst;
  var _busy = false;

  Book get _book => widget.book;

  void _set(BookLook look) => setState(() => _look = look);

  String? _path(String? name) => name == null ? null : widget.store.picturePath(name);

  /// Выбрать картинку и сохранить её в хранилище; вернёт имя или `null`.
  Future<String?> _pick() async {
    if (_busy) return null;
    setState(() => _busy = true);
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Выберите картинку',
        type: FileType.image,
      );
      final file = files.firstOrNull;
      if (file == null) return null;
      final bytes = await shrinkPicture(await file.readAsBytes());
      if (bytes == null) {
        if (mounted) showNotice(context, 'Эту картинку не удалось открыть');
        return null;
      }
      return await widget.store.savePicture(bytes);
    } catch (e) {
      debugPrint('Картинка не выбралась: $e');
      if (mounted) showNotice(context, 'Не открылось окно выбора картинки');
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCover() async {
    final name = await _pick();
    if (name == null) return;
    _set(
      _look.copyWith(
        cover: CoverSource.picture,
        coverPicture: name,
        alignX: 0,
        alignY: 0,
        zoom: 1,
        clearCoverCrop: true,
      ),
    );
  }

  Future<void> _pickSpine() async {
    final name = await _pick();
    if (name == null) return;
    _set(
      _look.copyWith(
        spine: SpineBase.picture,
        spinePicture: name,
        spineOffset: .5,
        clearSpineCrop: true,
        spineTurns: 0,
      ),
    );
    await _crop();
  }

  /// Выбрать кусочек картинки для корешка (рамка, поворот, высота на полке).
  Future<void> _crop() async {
    final path = _path(_look.spineSource);
    if (path == null || !mounted) return;
    final cropped = await showGlassDialog<BookLook>(
      context,
      maxWidth: 460,
      maxHeight: 860,
      builder: (_) => SpineCropEditor(book: _book, look: _look, path: path, pick: _pick),
    );
    if (cropped != null) _set(cropped);
  }

  /// Корешок из картинки обложки: своей или из файла книги.
  Future<void> _spineFromCover() async {
    if (_look.coverPicture != null) {
      _set(
        _look.copyWith(
          spine: SpineBase.picture,
          clearSpinePicture: true,
          clearSpineCrop: true,
          spineTurns: 0,
        ),
      );
    } else {
      final path = _book.coverPath;
      if (path == null) return;
      try {
        final name = await widget.store.savePicture(await File(path).readAsBytes());
        _set(
          _look.copyWith(
            spine: SpineBase.picture,
            spinePicture: name,
            clearSpineCrop: true,
            spineTurns: 0,
          ),
        );
      } catch (e) {
        debugPrint('Обложка не прочиталась: $e');
        return;
      }
    }
    await _crop();
  }

  Future<void> _frame() async {
    final path = _path(_look.coverPicture);
    if (path == null) return;
    final framed = await showGlassDialog<BookLook>(
      context,
      maxWidth: 460,
      maxHeight: 860,
      builder: (_) =>
          SpineCropEditor(book: _book, look: _look, path: path, pick: _pick, cover: true),
    );
    if (framed != null) _set(framed);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const Text('Вид книги', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        _preview(),
        Segments<bool>(
          values: const [(false, 'Обложка'), (true, 'Корешок')],
          value: _spineTab,
          onChanged: (v) => setState(() => _spineTab = v),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: _spineTab ? _spineControls() : _coverControls(),
          ),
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
                onPressed: () => Navigator.of(context).pop(_look),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  /// Обложка и корешок рядом на кусочке полки.
  Widget _preview() {
    final (width, height) = spineSize(_book.id, _look);
    const row = 150.0;
    final spinePath = _look.spine == SpineBase.picture ? _path(_look.spineSource) : null;
    return Column(
      children: [
        SizedBox(
          height: row,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 18,
            children: [
              SizedBox(
                height: row,
                child: BookCover(book: _book, look: _look, radius: 6, titleSize: 11),
              ),
              BookSpine(
                book: _book,
                id: _book.id,
                look: _look,
                width: width,
                height: row * height,
                picturePath: spinePath,
              ),
            ],
          ),
        ),
        Container(
          height: 10,
          margin: const EdgeInsets.symmetric(horizontal: 60),
          decoration: plankOf(ShelfWood.walnut),
        ),
      ],
    );
  }

  List<Widget> _coverControls() {
    final hasFile = _book.coverPath != null;
    return [
      Segments<CoverSource>(
        values: [
          (CoverSource.file, hasFile ? 'Из файла' : 'Обычная'),
          (CoverSource.picture, 'Картинка'),
          (CoverSource.drawn, 'Нарисовать'),
        ],
        value: _look.cover,
        onChanged: (v) {
          if (v == CoverSource.picture && _look.coverPicture == null) {
            _pickCover();
          } else {
            _set(_look.copyWith(cover: v));
          }
        },
      ),
      const SizedBox(height: 14),
      if (_look.cover == CoverSource.picture) ...[
        QuietButton(label: 'Рамка обложки', onPressed: _frame),
        const SizedBox(height: 8),
        QuietButton(label: 'Выбрать другую картинку', onPressed: _busy ? null : _pickCover),
        const SizedBox(height: 8),
        SwitchRow(
          label: 'Название поверх картинки',
          value: _look.titleOnPicture,
          onChanged: (v) => _set(_look.copyWith(titleOnPicture: v)),
        ),
        _label('Шрифт названия'),
        _fonts(),
      ],
      if (_look.cover == CoverSource.drawn) ...[
        _label('Цвет'),
        Swatches(
          value: _look.coverColor,
          auto: BookCover.colorsFor(_book.id).$1,
          onChanged: (c) => _set(
            c == null ? _look.copyWith(clearCoverColor: true) : _look.copyWith(coverColor: c),
          ),
        ),
        _label('Узор'),
        Segments<CoverPattern>(
          values: [for (final p in CoverPattern.values) (p, p.title)],
          value: _look.pattern,
          onChanged: (p) => _set(_look.copyWith(pattern: p)),
        ),
        _label('Шрифт названия'),
        _fonts(),
      ],
      if (_look.cover == CoverSource.file)
        Text(
          hasFile
              ? 'Обложка из файла книги. Можно поставить свою картинку или нарисовать обложку.'
              : 'В файле книги нет обложки, приложение рисует её само. '
                    'Можно поставить свою картинку или выбрать цвет и узор.',
          style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
        ),
      const SizedBox(height: 10),
      if (_look.cover != CoverSource.file)
        TextButton(
          onPressed: () => _set(_look.coverReset()),
          style: TextButton.styleFrom(foregroundColor: Graphite.textMuted),
          child: Text(hasFile ? 'Вернуть как в файле книги' : 'Вернуть как было'),
        ),
    ];
  }

  Widget _fonts() => Segments<LookFont>(
    values: [for (final f in LookFont.values) (f, f.title)],
    value: _look.font,
    onChanged: (f) => _set(_look.copyWith(font: f)),
  );

  List<Widget> _spineControls() {
    final (autoW, _) = spineSize(_book.id, BookLook.none);
    final canFromCover = _look.coverPicture != null || _book.coverPath != null;
    return [
      Segments<SpineBase>(
        values: const [(SpineBase.binding, 'Переплёт'), (SpineBase.picture, 'Своя картинка')],
        value: _look.spine,
        onChanged: (v) {
          if (v == SpineBase.picture && _look.spineSource == null) {
            canFromCover ? _spineFromCover() : _pickSpine();
          } else {
            _set(_look.copyWith(spine: v));
          }
        },
      ),
      const SizedBox(height: 14),
      if (_look.spine == SpineBase.binding) ...[
        _label('Переплёт'),
        Segments<SpineBinding>(
          values: [for (final b in SpineBinding.values) (b, b.title)],
          value: _look.binding,
          onChanged: (b) => _set(_look.copyWith(binding: b)),
        ),
        _label('Цвет'),
        SwitchRow(
          label: 'Как у обложки',
          value: _look.spineColor == null,
          onChanged: (v) => _set(
            v
                ? _look.copyWith(clearSpineColor: true)
                : _look.copyWith(spineColor: coverColorOf(_book.id, _look).toARGB32()),
          ),
        ),
        if (_look.spineColor != null)
          Swatches(
            value: _look.spineColor,
            onChanged: (c) => _set(_look.copyWith(spineColor: c)),
          ),
      ] else ...[
        if (canFromCover) ...[
          QuietButton(label: 'Взять картинку обложки', onPressed: _spineFromCover),
          const SizedBox(height: 8),
        ],
        QuietButton(label: 'Выбрать другую картинку', onPressed: _busy ? null : _pickSpine),
        const SizedBox(height: 8),
        QuietButton(label: 'Выбрать кусочек картинки', onPressed: _crop),
        const SizedBox(height: 6),
        SwitchRow(
          label: 'Название на корешке',
          value: _look.spineTitle,
          onChanged: (v) => _set(_look.copyWith(spineTitle: v)),
        ),
      ],
      _label('Тиснение'),
      Segments<Emboss>(
        values: [for (final e in Emboss.values) (e, e.title)],
        value: _look.emboss,
        onChanged: (e) => _set(_look.copyWith(emboss: e)),
      ),
      // У кусочка картинки толщину задаёт рамка.
      if (_look.spine == SpineBase.binding || _look.spineCrop == null) ...[
        _label('Толщина'),
        ThickSlider(
          value: _look.spineWidth ?? ((autoW - 18) / 28).clamp(0.0, 1.0),
          label: 'Толщина корешка',
          onChanged: (v) => _set(_look.copyWith(spineWidth: v)),
        ),
      ],
      _label('Высота на полке'),
      HeightChoice(look: _look, onChanged: _set),
      const SizedBox(height: 10),
      TextButton(
        onPressed: () => _set(_look.spineReset()),
        style: TextButton.styleFrom(foregroundColor: Graphite.textMuted),
        child: const Text('Вернуть как было'),
      ),
    ];
  }

  static Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(text, style: const TextStyle(fontSize: 13, color: Graphite.textMuted)),
  );
}

/// Кружки цветов; [auto] — первый кружок «как приложение выбрало» (`null`).
class Swatches extends StatelessWidget {
  const Swatches({
    super.key,
    required this.value,
    required this.onChanged,
    this.auto,
    this.colors = lookColors,
  });

  final List<int> colors;
  final int? value;
  final Color? auto;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      if (auto != null) _dot(auto!, value == null, () => onChanged(null), 'Цвет по умолчанию'),
      for (final (i, c) in colors.indexed)
        _dot(Color(c), value == c, () => onChanged(c), 'Цвет ${i + 1}'),
    ],
  );

  static Widget _dot(Color color, bool on, VoidCallback onTap, String label) => Semantics(
    button: true,
    selected: on,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: on ? Graphite.accent : Graphite.glassBorder,
            width: on ? 2.5 : 1,
          ),
        ),
      ),
    ),
  );
}

/// Картинка для обложки или корешка: не больше 1400 точек по длинной стороне, JPEG.
/// `null` — файл не картинка.
Future<Uint8List?> shrinkPicture(Uint8List bytes) => Isolate.run(() {
  final picture = img.decodeImage(bytes);
  if (picture == null) return null;
  const side = 1400;
  final long = picture.width > picture.height ? picture.width : picture.height;
  final fitted = long <= side
      ? picture
      : picture.width >= picture.height
      ? img.copyResize(picture, width: side)
      : img.copyResize(picture, height: side);
  return img.encodeJpg(fitted, quality: 86);
});

/// «Авто · Низкая · Средняя · Высокая»: рост книги на полке (корешком и обложкой).
class HeightChoice extends StatelessWidget {
  const HeightChoice({super.key, required this.look, required this.onChanged});

  final BookLook look;
  final ValueChanged<BookLook> onChanged;

  @override
  Widget build(BuildContext context) {
    // Своя высота, выставленная раньше ползунком, — ближайший вариант.
    double? current = look.spineHeight;
    if (current != null) {
      current = bookHeights
          .where((h) => h.$1 != null)
          .reduce((a, b) => (a.$1! - current!).abs() <= (b.$1! - current).abs() ? a : b)
          .$1;
    }
    return Segments<double?>(
      values: bookHeights,
      value: current,
      onChanged: (h) => onChanged(
        h == null ? look.copyWith(clearSpineHeight: true) : look.copyWith(spineHeight: h),
      ),
    );
  }
}

/// Рамка на картинке: бока — толщина корешка, верх и низ — его высота; рамку можно
/// двигать целиком, картинку — повернуть или выбрать другую.
class SpineCropEditor extends StatefulWidget {
  const SpineCropEditor({
    super.key,
    required this.book,
    required this.look,
    required this.path,
    required this.pick,
    this.cover = false,
  });

  final Book book;
  final BookLook look;
  final String path;

  /// Рамка обложки (всегда 2:3, без поворота); иначе — корешка.
  final bool cover;

  /// Выбрать другую картинку; вернёт её имя.
  final Future<String?> Function() pick;

  @override
  State<SpineCropEditor> createState() => _SpineCropEditorState();
}

enum _Grab { left, right, top, bottom, move }

class _SpineCropEditorState extends State<SpineCropEditor> {
  late var _look = widget.look;
  late var _path = widget.path;
  Size? _picture; // в точках картинки, без поворота
  _Grab? _grab;
  late List<double> _crop;

  @override
  void initState() {
    super.initState();
    _crop = [...?(widget.cover ? widget.look.coverCrop : widget.look.spineCrop)];
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(_path).readAsBytes();
      final image = await decodeImageFromList(bytes);
      if (!mounted) return;
      setState(() {
        _picture = Size(image.width.toDouble(), image.height.toDouble());
        if (_crop.length != 4) _crop = _defaultCrop();
      });
      image.dispose();
    } catch (e) {
      debugPrint('Картинка корешка не открылась: $e');
    }
  }

  /// Картинка с поворотом (её ширина и высота в точках).
  Size get _turned {
    final p = _picture!;
    return !widget.cover && _look.spineTurns.isOdd ? Size(p.height, p.width) : p;
  }

  int get _turns => widget.cover ? 0 : _look.spineTurns;

  /// Узкая полоса посередине во всю высоту: как обычный корешок.
  List<double> _defaultCrop() {
    final t = _turned;
    if (widget.cover) {
      // Самая большая рамка 2:3 посередине.
      final w = math.min(1.0, t.height / 1.5 / t.width);
      final h = math.min(1.0, w * t.width * 1.5 / t.height);
      return [.5 - w / 2, .5 - h / 2, .5 + w / 2, .5 + h / 2];
    }
    final w = (t.height * .96 * .14 / t.width).clamp(.04, 1.0);
    return [.5 - w / 2, .02, .5 + w / 2, .98];
  }

  BookLook get _result {
    if (widget.cover) return _look.copyWith(coverCrop: [..._crop]);
    final t = _turned;
    final aspect = (_crop[2] - _crop[0]) * t.width / ((_crop[3] - _crop[1]) * t.height);
    return _look.copyWith(spineCrop: [..._crop], spineAspect: aspect);
  }

  void _start(Offset at, Size box) {
    final x = at.dx / box.width;
    final y = at.dy / box.height;
    final edgeX = 22 / box.width;
    final edgeY = 22 / box.height;
    final inX = x > _crop[0] - edgeX && x < _crop[2] + edgeX;
    final inY = y > _crop[1] - edgeY && y < _crop[3] + edgeY;
    _grab = !inX || !inY
        ? null
        : (y - _crop[1]).abs() < edgeY
        ? _Grab.top
        : (y - _crop[3]).abs() < edgeY
        ? _Grab.bottom
        : (x - _crop[0]).abs() < edgeX
        ? _Grab.left
        : (x - _crop[2]).abs() < edgeX
        ? _Grab.right
        : _Grab.move;
  }

  void _drag(Offset delta, Size box) {
    final grab = _grab;
    if (grab == null) return;
    final dx = delta.dx / box.width;
    final dy = delta.dy / box.height;
    final minW = 8 / box.width;
    final minH = 40 / box.height;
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
    setState(() => _crop = widget.cover ? _keep23(c, grab) : c);
  }

  /// Рамка обложки остаётся 2:3 в точках картинки: тянули бок — высота следом,
  /// верх или низ — ширина; середина на месте, рамка не выходит за картинку.
  List<double> _keep23(List<double> c, _Grab grab) {
    final t = _turned;
    if (grab == _Grab.move) return c;
    final byWidth = grab == _Grab.left || grab == _Grab.right;
    final wPx = byWidth ? (c[2] - c[0]) * t.width : (c[3] - c[1]) * t.height / 1.5;
    return _sized(wPx, Offset((c[0] + c[2]) / 2, (c[1] + c[3]) / 2));
  }

  /// Рамка шириной [wPx] точек картинки (у обложки высота 1,5 ширины) вокруг [center].
  List<double> _sized(double wPx, Offset center, [double? hPx]) {
    final t = _turned;
    var w = wPx / t.width;
    var h = (hPx ?? wPx * 1.5) / t.height;
    // Больше картинки нельзя; у обложки уменьшаем обе стороны вместе.
    final k = math.min(1.0, math.min(1 / w, 1 / h));
    if (widget.cover) {
      w *= k;
      h *= k;
    } else {
      w = math.min(w, 1.0);
      h = math.min(h, 1.0);
    }
    final minW = 8 / t.width;
    final minH = 12 / t.height;
    w = math.max(w, minW);
    h = math.max(h, minH);
    final l = (center.dx - w / 2).clamp(0.0, 1 - w);
    final top = (center.dy - h / 2).clamp(0.0, 1 - h);
    return [l, top, l + w, top + h];
  }

  /// Размер рамки, введённый числами (в точках картинки).
  void _typed({double? width, double? height}) {
    final t = _turned;
    final c = _crop;
    final center = Offset((c[0] + c[2]) / 2, (c[1] + c[3]) / 2);
    final w = width ?? (widget.cover ? height! / 1.5 : (c[2] - c[0]) * t.width);
    final h = widget.cover ? null : (height ?? (c[3] - c[1]) * t.height);
    setState(() => _crop = _sized(w, center, h));
  }

  void _turn() {
    HapticFeedback.selectionClick();
    setState(() {
      _look = _look.copyWith(spineTurns: (_look.spineTurns + 1) % 4);
      _crop = _defaultCrop();
    });
  }

  Future<void> _other() async {
    final name = await widget.pick();
    if (name == null || !mounted) return;
    final path = LibraryScope.of(context).store.picturePath(name);
    if (path == null) return;
    setState(() {
      _look = widget.cover
          ? _look.copyWith(coverPicture: name)
          : _look.copyWith(spinePicture: name, spineTurns: 0);
      _path = path;
      _picture = null;
      _crop = [];
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          widget.cover ? 'Обложка' : 'Корешок',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        Flexible(
          child: SizedBox(height: 360, child: _picture == null ? const SizedBox() : _frame()),
        ),
        Row(
          spacing: 12,
          children: [
            if (_picture != null && _crop.length == 4) widget.cover ? _miniCover() : _miniShelf(),
            Expanded(
              child: Text(
                widget.cover
                    ? 'Потяните край рамки или двигайте её целиком. '
                          'Рамка всегда в пропорции обложки 2:3.'
                    : 'Потяните края рамки: бока — толщина корешка, верх и низ — высота. '
                          'Рамку можно двигать целиком.',
                style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
              ),
            ),
          ],
        ),
        if (_picture != null && _crop.length == 4)
          CropSizeFields(
            width: ((_crop[2] - _crop[0]) * _turned.width).round(),
            height: ((_crop[3] - _crop[1]) * _turned.height).round(),
            onWidth: (v) => _typed(width: v.toDouble()),
            onHeight: (v) => _typed(height: v.toDouble()),
          ),
        if (!widget.cover) ...[
          const Text('Высота на полке', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          HeightChoice(look: _look, onChanged: (l) => setState(() => _look = l)),
          QuietButton(label: 'Повернуть картинку', onPressed: _turn),
        ],
        QuietButton(label: 'Другая картинка', onPressed: _other),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlineButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
            ),
            Expanded(
              child: AccentButton(
                label: 'Готово',
                onPressed: _picture == null ? null : () => Navigator.of(context).pop(_result),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  /// Картинка целиком, вписанная в поле, и рамка поверх.
  Widget _frame() => LayoutBuilder(
    builder: (context, box) {
      final t = _turned;
      final fit = math.min(box.maxWidth / t.width, box.maxHeight / t.height);
      final size = Size(t.width * fit, t.height * fit);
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
                  child: RotatedBox(
                    quarterTurns: _turns,
                    child: Image.file(File(_path), fit: BoxFit.fill, cacheHeight: 1200),
                  ),
                ),
                // Вне рамки темнее.
                Positioned.fill(child: CustomPaint(painter: CropShade(rect))),
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(border: Border.all(color: Graphite.text, width: 2)),
                    ),
                  ),
                ),
                // Ручки: посередине каждого края.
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

  /// Обложка с этой рамкой — какой она будет.
  Widget _miniCover() => SizedBox(
    width: 96,
    child: BookCover(
      book: widget.book,
      look: _result.copyWith(cover: CoverSource.picture, coverPicture: _look.coverPicture),
      radius: 8,
      titleSize: 9,
    ),
  );

  /// Корешок среди соседей на кусочке полки — каким он встанет.
  Widget _miniShelf() {
    final look = _result;
    const row = 96.0;
    final (w, h) = spineSize(widget.book.id, look);
    final k = row / 150;
    Widget other(double height, Color color) => Container(
      width: 14,
      height: row * height,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
    );
    return Container(
      width: 110,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      decoration: BoxDecoration(color: Graphite.glassFill, borderRadius: BorderRadius.circular(14)),
      child: Column(
        children: [
          SizedBox(
            height: row,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 2,
              children: [
                other(.82, const Color(0xFF5C5048)),
                BookSpine(
                  book: widget.book,
                  id: widget.book.id,
                  look: look,
                  width: w * k,
                  height: row * h,
                  scale: k,
                  picturePath: _path,
                ),
                other(.92, const Color(0xFF6B6258)),
                other(.78, const Color(0xFF55605A)),
              ],
            ),
          ),
          Container(height: 5, decoration: plankOf(ShelfWood.oak)),
        ],
      ),
    );
  }
}

class CropShade extends CustomPainter {
  const CropShade(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(hole);
    canvas.drawPath(path, Paint()..color = const Color(0x99000000));
  }

  @override
  bool shouldRepaint(CropShade old) => old.hole != hole;
}

/// Размер рамки числами: ширина × высота в точках картинки. Новое число применяется
/// по «Готово» на клавиатуре или когда поле теряет фокус.
class CropSizeFields extends StatefulWidget {
  const CropSizeFields({
    super.key,
    required this.width,
    required this.height,
    required this.onWidth,
    required this.onHeight,
  });

  final int width;
  final int height;
  final ValueChanged<int> onWidth;
  final ValueChanged<int> onHeight;

  @override
  State<CropSizeFields> createState() => _CropSizeFieldsState();
}

class _CropSizeFieldsState extends State<CropSizeFields> {
  final _w = TextEditingController();
  final _h = TextEditingController();
  final _wFocus = FocusNode();
  final _hFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _wFocus.addListener(() => _left(_wFocus, _w, widget.onWidth));
    _hFocus.addListener(() => _left(_hFocus, _h, widget.onHeight));
  }

  @override
  void dispose() {
    _w.dispose();
    _h.dispose();
    _wFocus.dispose();
    _hFocus.dispose();
    super.dispose();
  }

  void _left(FocusNode focus, TextEditingController c, ValueChanged<int> done) {
    if (!focus.hasFocus) _apply(c, done);
  }

  void _apply(TextEditingController c, ValueChanged<int> done) {
    final v = int.tryParse(c.text.trim());
    if (v != null && v > 0) done(v);
  }

  Widget _field(String label, TextEditingController c, FocusNode f, ValueChanged<int> done) =>
      SizedBox(
        width: 74,
        child: Glass(
          radius: 12,
          shadow: false,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: TextField(
            controller: c,
            focusNode: f,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => _apply(c, done),
            style: const TextStyle(fontSize: 15, color: Graphite.text),
            cursorColor: Graphite.text,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              semanticCounterText: label,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Пока поле не в фокусе, в нём текущий размер рамки.
    if (!_wFocus.hasFocus) _w.text = '${widget.width}';
    if (!_hFocus.hasFocus) _h.text = '${widget.height}';
    return Row(
      spacing: 6,
      children: [
        const Expanded(
          child: Text('Размер рамки', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
        ),
        ...[
          Semantics(label: 'Ширина рамки', child: _field('Ширина', _w, _wFocus, widget.onWidth)),
          const Text('×', style: TextStyle(fontSize: 15, color: Graphite.textMuted)),
          Semantics(label: 'Высота рамки', child: _field('Высота', _h, _hFocus, widget.onHeight)),
          const Text('точек', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
        ],
      ],
    );
  }
}
