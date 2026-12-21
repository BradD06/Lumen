import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'avatar.dart';
import 'avatar_controller.dart';

const _pictureIcon = 'M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4M15 9h.01';

/// Окно «Фото профиля»: выбрать фото и поместить его в круг, взять из Google, убрать.
Future<void> showAvatarSheet(BuildContext context) {
  final avatar = AvatarScope.of(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    // Иначе движение фото вниз закрывало бы окно.
    enableDrag: false,
    backgroundColor: Graphite.background,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (_) => AvatarSheet(avatar: avatar),
  );
}

/// Выбрать фото: системное окно с картинками; `null` — передумали.
Future<Uint8List?> _pickPhoto() async {
  final files = await FilePicker.pickFiles(dialogTitle: 'Выберите фото', type: FileType.image);
  return files.firstOrNull?.readAsBytes();
}

class AvatarSheet extends StatefulWidget {
  const AvatarSheet({super.key, required this.avatar, this.pick = _pickPhoto});

  final AvatarController avatar;
  final Future<Uint8List?> Function() pick;

  @override
  State<AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<AvatarSheet> {
  /// Выбранное, ещё не обрезанное фото.
  ui.Image? _picked;
  Rect _crop = Rect.zero;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _picked?.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    ui.Image? image;
    String? error;
    try {
      final bytes = await widget.pick();
      if (bytes != null) image = await decodePhoto(bytes);
    } on Object catch (e) {
      debugPrint('Фото профиля не открылось: $e');
      error = 'Это фото не удалось открыть, попробуйте другое';
    }
    if (!mounted) {
      image?.dispose();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      if (image != null) {
        _picked?.dispose();
        _picked = image;
      }
    });
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.avatar.useOwn(await cropPhoto(_picked!, _crop));
      if (mounted) Navigator.of(context).pop();
    } on Object catch (e) {
      debugPrint('Фото профиля не сохранилось: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Не получилось сохранить фото';
      });
    }
  }

  void _apply(VoidCallback change) {
    change();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final avatar = widget.avatar;
    const hint = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return ListenableBuilder(
      listenable: avatar,
      builder: (context, _) {
        final picked = _picked;
        final photo = avatar.photo;
        final google = avatar.googlePhoto;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Фото профиля',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                if (picked != null) ...[
                  AvatarCropper(
                    key: ObjectKey(picked),
                    image: picked,
                    onChanged: (crop) => _crop = crop,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Двигайте и увеличивайте, чтобы поместить в круг',
                    textAlign: TextAlign.center,
                    style: hint,
                  ),
                  const SizedBox(height: 12),
                  AccentButton(label: 'Готово', onPressed: _busy ? null : _save),
                ] else
                  Center(
                    child: AvatarCircle(
                      size: 152,
                      photo: photo == null ? null : MemoryImage(photo),
                      letter: avatar.letter,
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14)),
                ],
                const SizedBox(height: 12),
                _Action(
                  leading: const LineIcon(_pictureIcon, size: 22),
                  title: picked == null && photo == null ? 'Выбрать фото' : 'Выбрать другое фото',
                  subtitle: 'Из галереи или файла',
                  onTap: _busy ? null : _pick,
                ),
                if (google != null)
                  _Action(
                    leading: AvatarCircle(size: 36, photo: MemoryImage(google)),
                    title: 'Взять фото из Google',
                    subtitle: 'Как в вашем аккаунте',
                    onTap: _busy ? null : () => _apply(avatar.useGoogle),
                  ),
                if (photo != null)
                  _Action(
                    leading: const LineIcon(Icons24.trash, size: 22, color: Graphite.danger),
                    title: 'Убрать фото',
                    color: Graphite.danger,
                    onTap: _busy ? null : () => _apply(avatar.remove),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.leading,
    required this.title,
    this.subtitle,
    this.color = Graphite.text,
    this.onTap,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          spacing: 14,
          children: [
            SizedBox(width: 36, child: Center(child: leading)),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Text(title, style: TextStyle(fontSize: 16, color: color)),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Фото под кругом: двигается пальцем или мышью, увеличивается щипком или колесом.
/// Круг всегда заполнен. Сообщает квадрат вокруг круга в точках фото.
class AvatarCropper extends StatefulWidget {
  const AvatarCropper({super.key, required this.image, required this.onChanged});

  final ui.Image image;
  final ValueChanged<Rect> onChanged;

  static const height = 216.0;
  static const circle = 184.0;
  static const maxZoom = 6.0;

  @override
  State<AvatarCropper> createState() => _AvatarCropperState();
}

class _AvatarCropperState extends State<AvatarCropper> {
  double _zoom = 1;
  double _startZoom = 1;

  /// Середина фото относительно середины круга.
  Offset _shift = Offset.zero;

  double get _w => widget.image.width.toDouble();
  double get _h => widget.image.height.toDouble();

  /// Сколько точек экрана в одной точке фото.
  double get _scale => AvatarCropper.circle / math.min(_w, _h) * _zoom;

  @override
  void initState() {
    super.initState();
    _report();
  }

  void _report() {
    final side = AvatarCropper.circle / _scale;
    widget.onChanged(
      Rect.fromCenter(
        center: Offset(_w / 2 - _shift.dx / _scale, _h / 2 - _shift.dy / _scale),
        width: side,
        height: side,
      ),
    );
  }

  /// Новый масштаб: точка фото под пальцем ([at] от середины круга, сдвинулся на [move])
  /// остаётся под ним.
  void _set(double zoom, Offset at, [Offset move = Offset.zero]) {
    final before = _scale;
    setState(() {
      _zoom = zoom.clamp(1.0, AvatarCropper.maxZoom);
      final shift = at - (at - move - _shift) * (_scale / before);
      final dx = math.max(0.0, (_w * _scale - AvatarCropper.circle) / 2);
      final dy = math.max(0.0, (_h * _scale - AvatarCropper.circle) / 2);
      _shift = Offset(shift.dx.clamp(-dx, dx), shift.dy.clamp(-dy, dy));
    });
    _report();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = Size(box.maxWidth, AvatarCropper.height);
      final center = size.center(Offset.zero);
      return Listener(
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent) return;
          // Колесо — фото, а не прокрутка окна.
          GestureBinding.instance.pointerSignalResolver.register(event, (_) {
            _set(_zoom * math.exp(-event.scrollDelta.dy / 400), event.localPosition - center);
          });
        },
        child: GestureDetector(
          onScaleStart: (_) => _startZoom = _zoom,
          onScaleUpdate: (d) =>
              _set(_startZoom * d.scale, d.localFocalPoint - center, d.focalPointDelta),
          child: Semantics(
            label: 'Фото в круге',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: CustomPaint(size: size, painter: _CropPainter(widget.image, _scale, _shift)),
            ),
          ),
        ),
      );
    },
  );
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.scale, this.shift);

  final ui.Image image;
  final double scale;
  final Offset shift;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final circle = Rect.fromCircle(center: center, radius: AvatarCropper.circle / 2);
    canvas.drawRect(Offset.zero & size, Paint()..color = Graphite.track);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: center + shift,
        width: image.width * scale,
        height: image.height * scale,
      ),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(circle),
      Paint()..color = const Color(0xA8101016),
    );
    canvas.drawOval(
      circle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Graphite.text,
    );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image || old.scale != scale || old.shift != shift;
}

/// Открыть фото средствами системы (на iPhone это и HEIC; поворот камеры учитывается),
/// не больше 1600 точек по длинной стороне.
Future<ui.Image> decodePhoto(Uint8List bytes) async {
  const side = 1600;
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) => math.max(w, h) <= side
        ? const ui.TargetImageSize()
        : w >= h
        ? const ui.TargetImageSize(width: side)
        : const ui.TargetImageSize(height: side),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

/// Вырезать квадрат [crop] и сжать в JPEG 512 × 512.
Future<Uint8List> cropPhoto(ui.Image image, Rect crop) async {
  const side = 512;
  final target = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    // Прозрачный PNG — на сером, как буква.
    ..drawRect(target, Paint()..color = Graphite.track)
    ..drawImageRect(image, crop, target, Paint()..filterQuality = FilterQuality.high);
  final picture = recorder.endRecording();
  final small = await picture.toImage(side, side);
  picture.dispose();
  final data = await small.toByteData();
  small.dispose();
  return _encode(data!.buffer.asUint8List(), side);
}

Future<Uint8List> _encode(Uint8List rgba, int side) => Isolate.run(
  () => img.encodeJpg(
    img.Image.fromBytes(width: side, height: side, bytes: rgba.buffer, numChannels: 4),
    quality: 88,
  ),
);
