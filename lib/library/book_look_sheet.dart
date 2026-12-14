import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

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

/// Окно «Вид книги» (открывается через [showBookLook]).
class BookLookSheet extends StatefulWidget {
  const BookLookSheet({
    super.key,
    required this.book,
    required this.start,
    required this.store,
    this.looks,
  });

  final Book book;
  final BookLook start;
  final BookStore store;
  final BookLooks? looks;

  @override
  State<BookLookSheet> createState() => _BookLookSheetState();
}

class _BookLookSheetState extends State<BookLookSheet> {
  late var _look = widget.start;
  var _spineTab = false;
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
      _look.copyWith(cover: CoverSource.picture, coverPicture: name, alignX: 0, alignY: 0, zoom: 1),
    );
  }

  Future<void> _pickSpine() async {
    final name = await _pick();
    if (name == null) return;
    _set(_look.copyWith(spine: SpineBase.picture, spinePicture: name, spineOffset: .5));
  }

  /// Корешок из картинки обложки: своей или из файла книги.
  Future<void> _spineFromCover() async {
    if (_look.coverPicture != null) {
      _set(_look.copyWith(spine: SpineBase.picture, clearSpinePicture: true));
      return;
    }
    final path = _book.coverPath;
    if (path == null) return;
    try {
      final name = await widget.store.savePicture(await File(path).readAsBytes());
      _set(_look.copyWith(spine: SpineBase.picture, spinePicture: name));
    } catch (e) {
      debugPrint('Обложка не прочиталась: $e');
    }
  }

  Future<void> _frame() async {
    final path = _path(_look.coverPicture);
    if (path == null) return;
    final framed = await showGlassDialog<BookLook>(
      context,
      maxWidth: 420,
      maxHeight: 700,
      builder: (_) => _FrameEditor(book: _book, look: _look, path: path),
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
        QuietButton(label: 'Подвинуть кадр', onPressed: _frame),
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
        _Swatches(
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
    final (autoW, autoH) = spineSize(_book.id, BookLook.none);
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
          _Swatches(
            value: _look.spineColor,
            onChanged: (c) => _set(_look.copyWith(spineColor: c)),
          ),
      ] else ...[
        if (canFromCover) ...[
          QuietButton(label: 'Взять картинку обложки', onPressed: _spineFromCover),
          const SizedBox(height: 8),
        ],
        QuietButton(label: 'Выбрать другую картинку', onPressed: _busy ? null : _pickSpine),
        _label('Какую полосу картинки взять'),
        ThickSlider(
          value: _look.spineOffset,
          label: 'Полоса картинки',
          onChanged: (v) => _set(_look.copyWith(spineOffset: v)),
        ),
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
      _label('Толщина'),
      ThickSlider(
        value: _look.spineWidth ?? ((autoW - 18) / 28).clamp(0.0, 1.0),
        label: 'Толщина корешка',
        onChanged: (v) => _set(_look.copyWith(spineWidth: v)),
      ),
      _label('Высота'),
      ThickSlider(
        value: _look.spineHeight ?? ((autoH - .70) / .30).clamp(0.0, 1.0),
        label: 'Высота корешка',
        onChanged: (v) => _set(_look.copyWith(spineHeight: v)),
      ),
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
class _Swatches extends StatelessWidget {
  const _Swatches({required this.value, required this.onChanged, this.auto});

  final int? value;
  final Color? auto;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      if (auto != null) _dot(auto!, value == null, () => onChanged(null), 'Цвет по умолчанию'),
      for (final (i, c) in lookColors.indexed)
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

/// Кадр своей картинки: тянуть — сдвинуть, щипок или ползунок — увеличить.
class _FrameEditor extends StatefulWidget {
  const _FrameEditor({required this.book, required this.look, required this.path});

  final Book book;
  final BookLook look;
  final String path;

  @override
  State<_FrameEditor> createState() => _FrameEditorState();
}

class _FrameEditorState extends State<_FrameEditor> {
  late var _look = widget.look;
  double _startZoom = 1;

  static const _width = 240.0;

  void _drag(ScaleUpdateDetails d) {
    final zoom = (_startZoom * d.scale).clamp(1.0, 3.0);
    // Тянем картинку вправо — видна её левая часть.
    final dx = -d.focalPointDelta.dx / (_width / 2) / zoom;
    final dy = -d.focalPointDelta.dy / (_width * 1.5 / 2) / zoom;
    setState(
      () => _look = _look.copyWith(
        zoom: zoom,
        alignX: (_look.alignX + dx).clamp(-1.0, 1.0),
        alignY: (_look.alignY + dy).clamp(-1.0, 1.0),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        const Text('Кадр обложки', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Text(
          'Двигайте картинку пальцем или мышью, увеличьте ползунком.',
          style: TextStyle(fontSize: 13, color: Graphite.textMuted),
        ),
        Center(
          child: GestureDetector(
            onScaleStart: (_) => _startZoom = _look.zoom,
            onScaleUpdate: _drag,
            child: MouseRegion(
              cursor: SystemMouseCursors.move,
              child: SizedBox(
                width: _width,
                child: BookCover(book: widget.book, look: _look, radius: 8, titleSize: 15),
              ),
            ),
          ),
        ),
        ThickSlider(
          value: (_look.zoom - 1) / 2,
          label: 'Увеличение',
          onChanged: (v) => setState(() => _look = _look.copyWith(zoom: 1 + 2 * v)),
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
