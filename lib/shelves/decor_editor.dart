import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../reading/reader_controls.dart' show Segments;
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'cutout.dart' show OpenedPicture, openPicture;
import 'decor_editor_parts.dart';
import 'figure.dart';
import 'figure_light.dart';
import 'figure_region.dart';
import 'toy_art.dart';
import 'zoom_pan.dart';

// Редактор своего украшения (Брэд, 02.01.2027): свечение частей, размер, наклон, цвет, контур,
// тень, фон и рамка. Одинаковый для украшения поверх полки и для фигурки между книгами.
// На телефоне настройки снизу, на широком экране — сбоку.

/// Что правят: украшение и где оно стоит ([free] — поверх полки, иначе на доске между книгами;
/// тогда важны только картинка и размер).
typedef DecorDraft = ({ShelfToy toy, bool free});

/// Открыть редактор; `null` — ничего не менять.
Future<DecorDraft?> showDecorEditor(BuildContext context, DecorDraft draft, BookStore store) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<DecorDraft>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => DecorEditor(draft: draft, store: store),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );

enum _Tab {
  form('Форма'),
  light('Свет'),
  color('Цвет'),
  edges('Края'),
  photo('Фото');

  const _Tab(this.title);

  final String title;
}

/// Чем отмечают светящуюся часть.
enum _Tool { tap, brush, erase }

/// Что сейчас тащат на картинке.
enum _Drag { none, size, turn, mark, pan }

class DecorEditor extends StatefulWidget {
  const DecorEditor({super.key, required this.draft, required this.store});

  final DecorDraft draft;
  final BookStore store;

  @override
  State<DecorEditor> createState() => _DecorEditorState();
}

class _DecorEditorState extends State<DecorEditor> {
  late final _steps = EditSteps<DecorDraft>(widget.draft);
  var _tab = _Tab.form;

  /// Фон под украшением; `null` — как стиль приложения.
  bool? _night;

  var _glow = 0;
  var _tool = _Tool.tap;
  var _brush = .3;
  var _reach = .35;

  /// Последняя деталь, найденная нажатием: «Захват» меняет её, а не добавляет новую.
  ({Offset at, GlowMark mark})? _found;

  final _view = ZoomPan();
  final _fingers = <int, Offset>{};
  var _drag = _Drag.none;
  Offset? _cursor;

  /// Масштаб полки, пока тянут размер: иначе она убегает из-под пальца.
  double? _heldRow;

  /// Начало жеста: размер, наклон и точка.
  ({double size, double tilt, Offset at})? _from;
  Size _box = Size.zero;

  /// Открытая картинка, в которой ищут деталь, и её имя.
  OpenedPicture? _photo;
  String? _photoName;
  late var _lastFrame = _figure.frame ?? const FigureFrame();

  DecorDraft get _now => _steps.now;
  ShelfToy get _toy => _now.toy;
  Figure get _figure => _toy.figure;
  FigureLook get _look => _figure.look;
  List<FigureGlow> get _glows => _look.glows;
  FigureGlow? get _light => _glows.isEmpty ? null : _glows[math.min(_glow, _glows.length - 1)];

  /// Сейчас на картинке отмечают часть.
  bool get _marking => _tab == _Tab.light && _light != null && !_light!.whole;

  double get _sizeMin => _now.free ? ShelfToy.sizeMin : .35;
  double get _sizeMax => _now.free ? ShelfToy.sizeMax : 1;

  void _set(DecorDraft next, [String? knob]) => setState(() => _steps.set(next, knob));
  void _setToy(ShelfToy toy, [String? knob]) => _set((toy: toy, free: _now.free), knob);
  void _setFigure(Figure f, [String? knob]) => _setToy(_toy.copyWith(figure: f), knob);
  void _setLook(FigureLook look, [String? knob]) => _setFigure(_figure.copyWith(look: look), knob);

  void _setLight(FigureGlow g, [String? knob]) {
    final at = math.min(_glow, _glows.length - 1);
    _setLook(_look.copyWith(glows: [..._glows]..[at] = g), knob == null ? null : '$knob$at');
  }

  void _size(double size, [String? knob]) =>
      _setToy(_toy.copyWith(size: size.clamp(_sizeMin, _sizeMax)), knob);

  void _tilt(double tilt, [String? knob]) {
    var t = (tilt + 180) % 360 - 180;
    // Около ровного встаёт ровно.
    for (final even in const [-180.0, -90.0, 0.0, 90.0, 180.0]) {
      if ((t - even).abs() < 3) t = even;
    }
    _setToy(_toy.copyWith(tilt: t), knob);
  }

  void _undo() => setState(() {
    _found = null;
    _steps.undo();
  });

  void _redo() => setState(() {
    _found = null;
    _steps.redo();
  });

  Future<void> _close() async {
    if (_now != widget.draft) {
      final leave = await confirm(
        context,
        title: 'Выйти без сохранения?',
        text: 'Украшение останется таким, каким было.',
        action: 'Выйти',
      );
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  void _done() => Navigator.of(context).pop(_now);

  // ---------------------------------------------------------------- клавиатура

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    // По месту клавиши, а не по букве: в русской раскладке на месте Z стоит «я».
    final key = e.physicalKey;
    if (keys.isControlPressed || keys.isMetaPressed) {
      if (key == PhysicalKeyboardKey.keyZ) {
        keys.isShiftPressed ? _redo() : _undo();
      } else if (key == PhysicalKeyboardKey.keyY) {
        _redo();
      } else if (key == PhysicalKeyboardKey.keyS) {
        _done();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    final form = _tab == _Tab.form;
    if (key == PhysicalKeyboardKey.escape) {
      _close();
    } else if (key == PhysicalKeyboardKey.equal || key == PhysicalKeyboardKey.numpadAdd) {
      _wheel(1.1, _box.center(Offset.zero));
    } else if (key == PhysicalKeyboardKey.minus || key == PhysicalKeyboardKey.numpadSubtract) {
      _wheel(1 / 1.1, _box.center(Offset.zero));
    } else if (key == PhysicalKeyboardKey.digit0) {
      setState(_view.reset);
    } else if (_marking && key == PhysicalKeyboardKey.bracketLeft) {
      setState(() => _brush = math.max(0, _brush - .06));
    } else if (_marking && key == PhysicalKeyboardKey.bracketRight) {
      setState(() => _brush = math.min(1, _brush + .06));
    } else if (_marking && key == PhysicalKeyboardKey.keyV) {
      setState(() => _tool = _Tool.tap);
    } else if (_marking && key == PhysicalKeyboardKey.keyB) {
      setState(() => _tool = _Tool.brush);
    } else if (_marking && key == PhysicalKeyboardKey.keyE) {
      setState(() => _tool = _Tool.erase);
    } else if (form && _now.free && key == PhysicalKeyboardKey.comma) {
      _tilt(_toy.tilt - 5, 'tilt');
    } else if (form && _now.free && key == PhysicalKeyboardKey.period) {
      _tilt(_toy.tilt + 5, 'tilt');
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ------------------------------------------------------------------ картинка

  /// Где в окне стоит украшение (без наклона) и сколько точек в высоте ряда полки.
  (Rect, double) _place() {
    final box = _box;
    final high = _toy.size;
    final bare = Offset.zero & Size(_figure.widthFor(high), high);
    final around = tiltedBounds(bare, _now.free ? _toy.tilt : 0);
    if (_tab == _Tab.form) {
      // Кусочек полки с книгой: видно, какого украшение роста.
      final row =
          _heldRow ??
          math.min(
            (box.height - 96) / math.max(.95, around.height),
            (box.width - 72) / (around.width + .4),
          );
      final centre = Offset(box.width / 2 + .2 * row, _floor(box) - around.height * row / 2);
      return (
        Rect.fromCenter(center: centre, width: bare.width * row, height: bare.height * row),
        row,
      );
    }
    final k =
        math.min((box.width - 56) / around.width, (box.height - 56) / around.height) * _view.zoom;
    return (
      Rect.fromCenter(
        center: box.center(Offset.zero) + _view.pan,
        width: bare.width * k,
        height: bare.height * k,
      ),
      k,
    );
  }

  static double _floor(Size box) => box.height - 34;

  /// Точка окна — в прямоугольнике фигурки: наклон и отражение сняты.
  Offset _local(Offset at, Rect rect) {
    var p = _turned(at - rect.center, _now.free ? -_toy.tilt : 0);
    if (_now.free && _toy.flip) p = Offset(-p.dx, p.dy);
    return p + rect.size.center(Offset.zero);
  }

  static Offset _turned(Offset p, double degrees) {
    final a = degrees * math.pi / 180, c = math.cos(a), s = math.sin(a);
    return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }

  double get _shownTilt => _now.free ? _toy.tilt : 0;

  Offset _sizeDot(Rect r) => r.center + _turned(r.bottomRight - r.center, _shownTilt);
  Offset _turnDot(Rect r) => r.center + _turned(Offset(0, -r.height / 2 - 30), _shownTilt);

  double get _brushWidth => 6 + 58 * _brush;

  /// Приблизить, а на «Форме» — изменить размер.
  void _wheel(double by, Offset at, [Offset move = Offset.zero]) {
    if (_tab == _Tab.form) {
      _size(_toy.size * by, 'size');
    } else {
      setState(() => _view.zoomAt(_box, at, by, move));
    }
  }

  void _down(PointerDownEvent e) {
    _fingers[e.pointer] = e.localPosition;
    final (rect, row) = _place();
    if (_fingers.length > 1) {
      // Второй палец: приближение или размер с наклоном, а не мазок.
      if (_drag == _Drag.mark) setState(_steps.undo);
      _steps.begin();
      _drag = _Drag.none;
      _cursor = null;
      _heldRow = _tab == _Tab.form ? row : null;
      return;
    }
    _steps.begin();
    final at = e.localPosition;
    _from = (size: _toy.size, tilt: _toy.tilt, at: at);
    if (_tab == _Tab.form) {
      if ((at - _sizeDot(rect)).distance < 26) {
        _drag = _Drag.size;
      } else if (_now.free && (at - _turnDot(rect)).distance < 26) {
        _drag = _Drag.turn;
      }
      _heldRow = row;
    } else if (e.buttons != kPrimaryButton || !_marking) {
      _drag = _Drag.pan;
    } else if (_tool != _Tool.tap) {
      final place = FigurePlace(_figure, rect.size);
      final p = place.pictureAt(_local(at, rect));
      _drag = _Drag.mark;
      _cursor = at;
      _found = null;
      _mark(
        GlowMark(
          pen: _tool == _Tool.erase ? GlowPen.erase : GlowPen.brush,
          width: _brushWidth / place.whole.height,
          lines: [_dot(p)],
        ),
        knob: 'mark',
      );
    }
  }

  static List<int> _dot(Offset p) => [
    (p.dx * GlowMark.unit).round(),
    (p.dy * GlowMark.unit).round(),
  ];

  /// Добавить отметку к свету или заменить последнюю.
  void _mark(GlowMark mark, {bool last = false, String? knob}) {
    final marks = [..._light!.marks!];
    if (last) marks.removeLast();
    _setLight(_light!.copyWith(marks: [...marks, mark]), knob);
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    final before = [..._fingers.values];
    _fingers[e.pointer] = e.localPosition;
    final now = [..._fingers.values];
    if (now.length == 2) {
      final a = before[1] - before[0], b = now[1] - now[0];
      final by = a.distance < 1 ? 1.0 : b.distance / a.distance;
      if (_tab == _Tab.form) {
        var turn = (b.direction - a.direction) * 180 / math.pi;
        if (turn.abs() > 180) turn -= 360 * turn.sign;
        _setToy(
          _toy.copyWith(
            size: (_toy.size * by).clamp(_sizeMin, _sizeMax),
            tilt: _now.free ? (_toy.tilt + turn + 180) % 360 - 180 : null,
          ),
          'fingers',
        );
      } else {
        final middle = (before[0] + before[1]) / 2;
        _wheel(by, middle, (now[0] + now[1]) / 2 - middle);
      }
      return;
    }
    if (now.length > 2) return;
    final (rect, _) = _place();
    final at = e.localPosition;
    final from = _from;
    switch (_drag) {
      case _Drag.size when from != null:
        final was = (from.at - rect.center).distance;
        // Низ стоит на доске, поэтому считаем от середины в начале жеста.
        _size(
          from.size * math.max(.05, 1 + _along(at - from.at, from.at - rect.center) / was),
          'size',
        );
      case _Drag.turn:
        final to = at - rect.center;
        _tilt(math.atan2(to.dx, -to.dy) * 180 / math.pi, 'tilt');
      case _Drag.mark:
        final mark = _light!.marks!.last;
        final p = FigurePlace(_figure, rect.size).pictureAt(_local(at, rect));
        _cursor = at;
        _mark(
          GlowMark(
            pen: mark.pen,
            width: mark.width,
            lines: [
              [...mark.lines.single, ..._dot(p)],
            ],
          ),
          last: true,
          knob: 'mark',
        );
      case _Drag.pan when _view.zoom > 1:
        setState(() => _view.zoomAt(_box, at, 1, e.localDelta));
      default:
    }
  }

  static double _along(Offset m, Offset to) => (m.dx * to.dx + m.dy * to.dy) / to.distance;

  void _up(PointerEvent e) {
    if (_fingers.remove(e.pointer) == null) return;
    final from = _from;
    final tap =
        _fingers.isEmpty &&
        from != null &&
        e is PointerUpEvent &&
        (e.localPosition - from.at).distance < 10;
    if (_drag == _Drag.mark) {
      // Лишние точки ровного мазка не хранить.
      final mark = _light!.marks!.last;
      final line = mark.lines.single;
      final thin = thinLine([
        for (var i = 0; i + 1 < line.length; i += 2) (line[i], line[i + 1]),
      ], 4);
      _mark(
        GlowMark(
          pen: mark.pen,
          width: mark.width,
          lines: [
            [
              for (final (x, y) in thin) ...[x, y],
            ],
          ],
        ),
        last: true,
        knob: 'mark',
      );
    } else if (tap && _drag == _Drag.none && _marking && _tool == _Tool.tap) {
      _find(e.localPosition);
    }
    setState(() {
      _drag = _Drag.none;
      _cursor = null;
      if (_fingers.isEmpty) {
        _heldRow = null;
        _from = null;
      }
      if (_fingers.isEmpty) _steps.end();
    });
  }

  // ---------------------------------------------------------------------- свет

  /// Открыть картинку для поиска детали.
  Future<OpenedPicture?> _open() async {
    final name = _figure.picture;
    if (_photoName == name && _photo != null) return _photo;
    final bytes = await widget.store.readPicture(name);
    final photo = bytes == null ? null : await openPicture(Uint8List.fromList(bytes));
    _photo = photo;
    _photoName = name;
    return photo;
  }

  Future<void> _find(Offset at) async {
    final (rect, _) = _place();
    final local = _local(at, rect);
    final place = FigurePlace(_figure, rect.size);
    final p = place.pictureAt(local);
    final photo = await _open();
    if (!mounted || !_marking) return;
    if (photo == null) return showNotice(context, 'Картинка ещё не загрузилась');
    final mark = place.shown.contains(local) ? _region(photo, p) : null;
    if (mark == null) return showNotice(context, 'Нажмите на саму фигурку');
    HapticFeedback.selectionClick();
    _mark(mark);
    _found = (at: p, mark: mark);
  }

  GlowMark? _region(OpenedPicture p, Offset at) =>
      findRegion((rgba: p.rgba, width: p.width, height: p.height), at.dx, at.dy, _reach);

  void _setReach(double v) {
    setState(() => _reach = v);
    final found = _found, photo = _photo;
    if (found == null || photo == null || _light?.marks?.lastOrNull != found.mark) return;
    final mark = _region(photo, found.at);
    if (mark == null) return;
    _mark(mark, last: true, knob: 'reach');
    _found = (at: found.at, mark: mark);
  }

  void _addGlow(FigureGlow g) {
    _found = null;
    _glow = _glows.length;
    _tool = _Tool.tap;
    _setLook(_look.copyWith(glows: [..._glows, g]));
    if (!g.whole) _open();
  }

  void _dropGlow() {
    _found = null;
    final at = math.min(_glow, _glows.length - 1);
    _glow = math.max(0, at - 1);
    _setLook(_look.copyWith(glows: [..._glows]..removeAt(at)));
  }

  // ---------------------------------------------------------------------- фото

  Future<void> _background() async {
    final bytes = await widget.store.readPicture(_figure.picture);
    if (!mounted) return;
    if (bytes == null) return showNotice(context, 'Картинка ещё не загрузилась');
    final next = await cutFigure(
      context,
      widget.store,
      Uint8List.fromList(bytes),
      from: _figure,
      same: true,
    );
    if (next != null && mounted) _setFigure(next);
  }

  Future<void> _another() async {
    final next = await pickFigure(context, widget.store, from: _figure);
    if (next != null && mounted) _setFigure(next);
  }

  Future<void> _crop() async {
    final path = widget.store.picturePath(_figure.picture);
    if (path == null) return showNotice(context, 'Картинка ещё не загрузилась');
    final crop = await showGlassDialog<List<double>>(
      context,
      maxWidth: 520,
      maxHeight: 760,
      builder: (_) => FigureCropEditor(path: path, crop: _figure.crop),
    );
    if (crop != null && mounted) _setFigure(_figure.copyWith(crop: crop));
  }

  void _frame(FigureFrame frame, [String? knob]) {
    _lastFrame = frame;
    _setFigure(_figure.copyWith(frame: frame), knob);
  }

  void _frameStyle(FrameStyle? style) {
    if (style == null) return _setFigure(_figure.copyWith(clearFrame: true));
    _frame(_lastFrame.copyWith(style: style));
    if (style == FrameStyle.own && _lastFrame.picture == null) _pickFrame();
  }

  Future<void> _pickFrame() async {
    final name = await pickFramePicture(context, widget.store);
    if (name != null && mounted) {
      _frame(_lastFrame.copyWith(style: FrameStyle.own, picture: name));
    }
  }

  // --------------------------------------------------------------------- экран

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final wide = size.width >= 820 || (size.width >= 620 && size.width > size.height);
    final canvas = LayoutBuilder(
      builder: (context, constraints) {
        _box = constraints.biggest;
        return _canvas();
      },
    );
    final panel = _panel();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Scaffold(
          backgroundColor: Graphite.background,
          body: Padding(
            padding: EdgeInsets.fromLTRB(
              media.padding.left + 14,
              media.padding.top + TabPage.windowBar + 10,
              media.padding.right + 14,
              0,
            ),
            child: Column(
              spacing: 10,
              children: [
                _header(),
                Expanded(
                  child: wide
                      ? Padding(
                          padding: EdgeInsets.only(bottom: media.padding.bottom + 14),
                          child: Row(
                            spacing: 14,
                            children: [
                              Expanded(child: canvas),
                              SizedBox(width: math.min(372, size.width * .46), child: panel),
                            ],
                          ),
                        )
                      : Column(
                          spacing: 10,
                          children: [
                            Expanded(child: canvas),
                            SizedBox(height: (size.height * .44).clamp(250, 400), child: panel),
                            SizedBox(height: media.padding.bottom),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _dark => _night ?? !Graphite.isLight;

  Widget _header() => Row(
    spacing: 8,
    children: [
      GlassIconButton(icon: Icons24.close, label: 'Закрыть', onPressed: _close),
      const Spacer(),
      Opacity(
        opacity: _steps.canUndo ? 1 : .35,
        child: GlassIconButton(
          icon: undoIcon,
          label: 'Отменить',
          onPressed: _steps.canUndo ? _undo : null,
        ),
      ),
      Opacity(
        opacity: _steps.canRedo ? 1 : .35,
        child: GlassIconButton(
          icon: redoIcon,
          label: 'Повторить',
          onPressed: _steps.canRedo ? _redo : null,
        ),
      ),
      GlassIconButton(
        icon: _dark ? sunIcon : moonIcon,
        label: _dark ? 'Светлый фон' : 'Тёмный фон',
        onPressed: () => setState(() => _night = !_dark),
      ),
      Expanded(
        child: Align(
          alignment: Alignment.centerRight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(
              height: 44,
              child: AccentButton(label: 'Готово', onPressed: _done),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _canvas() {
    final (rect, row) = _place();
    final back = _dark ? Graphite.dark : Graphite.light;
    final form = _tab == _Tab.form;
    final toy = _now.free ? _toy : ShelfToy(id: _toy.id, figure: _figure, size: _toy.size);
    final brush = _marking && _tool != _Tool.tap;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Semantics(
        container: true,
        label: _marking ? 'Украшение: отметьте часть, которая светится' : 'Украшение',
        child: MouseRegion(
          cursor: _marking ? SystemMouseCursors.precise : MouseCursor.defer,
          onHover: brush ? (e) => setState(() => _cursor = e.localPosition) : null,
          onExit: (_) => setState(() => _cursor = null),
          child: Listener(
            key: const ValueKey('decor-canvas'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                _wheel(math.exp(-e.scrollDelta.dy / 400), e.localPosition);
              }
            },
            onPointerPanZoomStart: (_) => _view.startPinch(),
            onPointerPanZoomUpdate: (e) =>
                _wheel(_view.pinch(e.scale), e.localPosition, e.localPanDelta),
            child: Container(
              color: Color.alphaBlend(back.glassFill, back.background),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (form)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: ShelfPiecePainter(
                          floor: _floor(_box),
                          row: row,
                          left: rect.center.dx - tiltedBounds(rect, _shownTilt).width / 2,
                          book: back.textFaint,
                          board: back.track,
                        ),
                      ),
                    ),
                  Positioned.fromRect(
                    rect: rect,
                    child: ToyArt(
                      toy: toy,
                      height: rect.height,
                      path: widget.store.picturePath(_figure.picture),
                      framePath: _figure.frame?.picture == null
                          ? null
                          : widget.store.picturePath(_figure.frame!.picture!),
                    ),
                  ),
                  if (form)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: HandlesPainter(
                          rect: rect,
                          tilt: _shownTilt,
                          sizeDot: _sizeDot(rect),
                          turnDot: _now.free ? _turnDot(rect) : null,
                          color: back.accent,
                          ring: back.background,
                        ),
                      ),
                    ),
                  if (_cursor case final at? when brush)
                    Positioned.fromRect(
                      rect: Rect.fromCircle(center: at, radius: _brushWidth / 2),
                      child: const IgnorePointer(child: BrushRing()),
                    ),
                  if (_marking && _light!.marks!.isEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 14,
                      child: IgnorePointer(
                        child: Center(
                          child: GlassPanel(
                            radius: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                            child: Text(
                              _tool == _Tool.tap
                                  ? 'Нажмите на деталь: глаз, фонарик, окошко'
                                  : 'Закрасьте часть, которая светится',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel() => GlassPanel(
    radius: 26,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Segments<_Tab>(
          values: [for (final t in _Tab.values) (t, t.title)],
          value: _tab,
          onChanged: (t) => setState(() {
            _tab = t;
            _cursor = null;
          }),
        ),
        Expanded(
          child: ListView(
            key: ValueKey(_tab),
            padding: const EdgeInsets.only(bottom: 18),
            children: switch (_tab) {
              _Tab.form => _form(),
              _Tab.light => _lightTab(),
              _Tab.color => _color(),
              _Tab.edges => _edges(),
              _Tab.photo => _photoTab(),
            },
          ),
        ),
      ],
    ),
  );

  List<Widget> _form() {
    final span = math.log(_sizeMax / _sizeMin);
    final wide = math.log(Figure.stretchMax / Figure.stretchMin);
    return [
      Knob(
        label: 'Размер',
        text: '${(_toy.size * 100).round()} % полки',
        value: math.log(_toy.size / _sizeMin) / span,
        onChanged: (v) => _size(_sizeMin * math.exp(span * v), 'size'),
      ),
      Knob(
        label: 'Ширина',
        text: '${(_figure.stretch * 100).round()} %',
        value: math.log(_figure.stretch / Figure.stretchMin) / wide,
        onReset: _figure.stretch == 1 ? null : () => _setFigure(_figure.copyWith(stretch: 1)),
        onChanged: (v) {
          final s = Figure.stretchMin * math.exp(wide * v);
          _setFigure(_figure.copyWith(stretch: (s - 1).abs() < .04 ? 1 : s), 'stretch');
        },
      ),
      if (_now.free) ...[
        Knob(
          label: 'Наклон',
          text: '${_toy.tilt.round()}°',
          value: _toy.tilt / 360 + .5,
          onReset: _toy.tilt == 0 ? null : () => _tilt(0),
          onChanged: (v) => _tilt((v - .5) * 359.9, 'tilt'),
        ),
        QuietButton(
          label: 'Отразить',
          onPressed: () => _setToy(_toy.copyWith(flip: !_toy.flip)),
        ),
        Hint(
          isDesktop
              ? 'Тяните кружки на картинке или крутите колесо мыши. Клавиши: + и − меняют '
                    'размер, «,» и «.» наклоняют.'
              : 'Двумя пальцами на картинке меняются и размер, и наклон. Или тяните кружки.',
        ),
      ] else ...[
        QuietButton(label: 'Ставить где угодно', onPressed: () => _set((toy: _toy, free: true))),
        const Hint(
          'Сейчас фигурка стоит на доске между книгами. «Ставить где угодно» снимет её с доски: '
          'её можно будет наклонить и посадить куда хочется.',
        ),
      ],
    ];
  }

  List<Widget> _lightTab() {
    final g = _light;
    final at = math.min(_glow, _glows.length - 1);
    final full = _glows.length >= FigureLook.glowsMax;
    return [
      if (_glows.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, x) in _glows.indexed)
                GlowChip(
                  color: Color(x.color),
                  label: x.whole ? 'Вся фигурка' : 'Часть ${i + 1}',
                  selected: i == at,
                  onTap: () => setState(() {
                    _glow = i;
                    _found = null;
                  }),
                ),
            ],
          ),
        ),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: QuietButton(
              label: '+ Часть',
              onPressed: full ? null : () => _addGlow(const FigureGlow(marks: [])),
            ),
          ),
          Expanded(
            child: QuietButton(
              label: '+ Вся фигурка',
              onPressed: full || _glows.any((g) => g.whole)
                  ? null
                  : () => _addGlow(const FigureGlow.whole()),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      if (g == null)
        const Hint(
          '«Часть» зажигает отдельные детали: глаза, фонарик, окна домика. «Вся фигурка» светится '
          'по краю. У каждого света свой цвет, сила и движение.',
        )
      else ...[
        if (!g.whole) ...[
          Segments<_Tool>(
            values: const [(_Tool.tap, 'Нажать'), (_Tool.brush, 'Кисть'), (_Tool.erase, 'Ластик')],
            value: _tool,
            onChanged: (t) => setState(() => _tool = t),
          ),
          const SizedBox(height: 12),
          if (_tool == _Tool.tap) ...[
            Knob(label: 'Захват', value: _reach, onChanged: _setReach),
            const Hint(
              'Нажмите на деталь, и засветится всё вокруг похожего цвета. Взялось мало или много: '
              'подвиньте «Захват».',
            ),
          ] else
            Knob(
              label: 'Размер кисти',
              value: _brush,
              onChanged: (v) => setState(() => _brush = v),
            ),
        ],
        ColorChoice(
          value: g.color,
          onChanged: (c, k) => _setLight(g.copyWith(color: c), k),
        ),
        Knob(
          label: 'Сила',
          value: g.strength,
          onChanged: (v) => _setLight(g.copyWith(strength: v), 'strength'),
        ),
        Knob(
          label: 'Размах',
          value: g.spread,
          onChanged: (v) => _setLight(g.copyWith(spread: v), 'spread'),
        ),
        Knob(
          label: g.whole ? 'Свет на самой фигурке' : 'Свет на самой детали',
          value: g.core,
          onChanged: (v) => _setLight(g.copyWith(core: v), 'core'),
        ),
        Pills<GlowMotion>(
          values: [for (final m in GlowMotion.values) (m, m.title)],
          value: g.motion,
          onChanged: (m) => _setLight(g.copyWith(motion: m)),
        ),
        const SizedBox(height: 14),
        if (g.motion != GlowMotion.steady)
          Knob(
            label: 'Скорость',
            value: g.speed,
            onChanged: (v) => _setLight(g.copyWith(speed: v), 'speed'),
          ),
        OutlineButton(label: 'Убрать этот свет', onPressed: _dropGlow),
      ],
    ];
  }

  List<Widget> _color() {
    Widget signed(String label, double value, FigureLook Function(double) next) => Knob(
      label: label,
      text: '${value > 0 ? '+' : ''}${(value * 100).round()}',
      value: (value + 1) / 2,
      onReset: value == 0 ? null : () => _setLook(next(0)),
      onChanged: (v) {
        final s = v * 2 - 1;
        _setLook(next(s.abs() < .05 ? 0 : s), label);
      },
    );
    final material = Coating.of(_look);
    return [
      Pills<Coating?>(
        values: [for (final c in Coating.values) (c, c.title)],
        value: material,
        onChanged: (c) => _setLook(c!.on(_look)),
      ),
      const SizedBox(height: 14),
      if (_look.tint case final tint?) ...[
        ColorChoice(
          value: tint,
          onChanged: (c, k) => _setLook(_look.copyWith(tint: c), k),
        ),
        Knob(
          label: 'Сила перекраски',
          value: _look.tintAmount,
          onChanged: (v) => _setLook(_look.copyWith(tintAmount: v), 'tintAmount'),
        ),
      ],
      signed('Яркость', _look.light, (v) => _look.copyWith(light: v)),
      signed('Контраст', _look.contrast, (v) => _look.copyWith(contrast: v)),
      signed('Насыщенность', _look.saturation, (v) => _look.copyWith(saturation: v)),
      signed('Теплота', _look.warmth, (v) => _look.copyWith(warmth: v)),
      signed('Оттенок', _look.hue, (v) => _look.copyWith(hue: v)),
      Knob(
        label: 'Видимость',
        text: '${(_look.opacity * 100).round()} %',
        value: (_look.opacity - FigureLook.opacityMin) / (1 - FigureLook.opacityMin),
        onReset: _look.opacity == 1 ? null : () => _setLook(_look.copyWith(opacity: 1)),
        onChanged: (v) => _setLook(
          _look.copyWith(opacity: FigureLook.opacityMin + (1 - FigureLook.opacityMin) * v),
          'opacity',
        ),
      ),
      if (_look.recolored || _look.opacity != 1)
        OutlineButton(
          label: 'Цвета как на фото',
          onPressed: () => _setLook(
            FigureLook(
              shadow: _look.shadow,
              outline: _look.outline,
              outlineColor: _look.outlineColor,
              glows: _look.glows,
            ),
          ),
        ),
    ];
  }

  List<Widget> _edges() => [
    Knob(
      label: 'Контур',
      text: _look.outline == 0 ? 'Нет' : null,
      value: _look.outline,
      onReset: _look.outline == 0 ? null : () => _setLook(_look.copyWith(outline: 0)),
      onChanged: (v) => _setLook(_look.copyWith(outline: v < .03 ? 0 : v), 'outline'),
    ),
    if (_look.outline > 0)
      ColorChoice(
        value: _look.outlineColor,
        colors: outlineColors,
        onChanged: (c, k) => _setLook(_look.copyWith(outlineColor: c), k),
      ),
    Knob(
      label: 'Тень',
      text: _look.shadow == 0 ? 'Нет' : null,
      value: _look.shadow,
      onReset: _look.shadow == .5 ? null : () => _setLook(_look.copyWith(shadow: .5)),
      onChanged: (v) => _setLook(_look.copyWith(shadow: v < .03 ? 0 : v), 'shadow'),
    ),
    const Hint(
      'С белым контуром фигурка похожа на наклейку. Тень сажает её на полку, без тени она '
      'будто парит.',
    ),
  ];

  List<Widget> _photoTab() {
    final frame = _figure.frame;
    return [
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: QuietButton(label: 'Убрать фон', onPressed: _background),
          ),
          Expanded(
            child: QuietButton(label: 'Обрезать', onPressed: _crop),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: QuietButton(label: 'Другое фото', onPressed: _another),
          ),
          if (_figure.crop != null)
            Expanded(
              child: QuietButton(
                label: 'Целиком',
                onPressed: () => _setFigure(_figure.copyWith(clearCrop: true)),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      const KnobCaption('Рамка'),
      Pills<FrameStyle?>(
        values: [(null, 'Без рамки'), for (final f in FrameStyle.values) (f, f.title)],
        value: frame?.style,
        onChanged: _frameStyle,
      ),
      const SizedBox(height: 14),
      if (frame != null)
        Knob(
          label: 'Толщина рамки',
          value: frame.width,
          onChanged: (v) => _frame(frame.copyWith(width: v), 'frame'),
        ),
      if (frame != null && frame.style == FrameStyle.own) ...[
        Knob(
          label: 'Где у картинки рамки окно',
          value: (frame.edge - .02) / .43,
          onChanged: (v) => _frame(frame.copyWith(edge: .02 + .43 * v), 'edge'),
        ),
        QuietButton(
          label: frame.picture == null ? 'Выбрать картинку рамки' : 'Другая рамка',
          onPressed: _pickFrame,
        ),
        const Hint(
          'Своя рамка — картинка PNG с прозрачной серединой. Углы не растягиваются, поэтому она '
          'подходит к фото любого размера. «Где окно» — сколько от края занимает сама рамка.',
        ),
      ] else
        const Hint(
          '«Убрать фон» оставит от фото только сам предмет, край можно поправить пальцем. '
          'Рамка подходит фото с фоном.',
        ),
    ];
  }
}
