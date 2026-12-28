import 'dart:math' as math;

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

/// Украшения, которые висят на краю доски (Брэд, 14.12.2026): гирлянды светятся
/// и подсвечивают книги под собой, снег понемногу осыпается, горшок и звезда — на нитке.

/// Цвета на выбор (гирлянда, горшок, звезда).
const hangColors = [
  0xFFFFC46B, // тёплый
  0xFFFFF3DE, // белый
  0xFF9FD8FF, // холодный
  0xFFFF8FB8, // розовый
  0xFF8CE59A, // зелёный
  0xFFFF6B6B, // красный
  0xFFC69BFF, // сиреневый
  0xFFFFD98A, // золото
];

/// Разноцветная гирлянда: лампочки по кругу этих цветов.
const _rainbow = [0xFFFF5D5D, 0xFFFFC34D, 0xFF6EE27A, 0xFF5DB8FF, 0xFFE07BFF];

/// Цвет украшения, если читатель его не выбирал.
int hangColorOf(ShelfHang h) =>
    h.color ??
    switch (h.kind) {
      HangKind.pot => 0xFFE58FA6,
      HangKind.star => 0xFFFFD98A,
      _ => 0xFFFFC46B,
    };

/// Где висит украшение относительно доски: `x` — от левого края полки внутри
/// отступов ([inner] — ширина между ними), `y` — от нижнего края доски.
Rect hangRect(ShelfHang h, double inner, double scale) {
  final row = 150 * scale;
  if (h.kind.span) {
    final width = (h.length.clamp(.05, 1.0) * inner).clamp(24 * scale, inner);
    final left = (h.x.clamp(0.0, 1.0) * inner).clamp(0.0, inner - width);
    return Rect.fromLTWH(left, -6 * scale, width, _depth(h, scale) + 6 * scale);
  }
  final thread = h.length.clamp(.05, 1.0) * row * .9;
  final (w, body) = h.kind == HangKind.pot ? (60 * scale, 50 * scale) : (36 * scale, 32 * scale);
  final centre = h.x.clamp(0.0, 1.0) * inner;
  return Rect.fromLTWH(
    (centre - w / 2).clamp(-w / 3, inner - w * 2 / 3),
    -2 * scale,
    w,
    thread + body,
  );
}

/// Насколько длинное украшение провисает или свисает. Весь ползунок «Провисание» укладывается
/// в воздух между доской и книгами под ней (около 44 pt): названия и обложки всегда видны
/// (Брэд, 28.12.2026).
double hangDrop(ShelfHang h, double scale) {
  final s = h.sag.clamp(0.0, 1.0);
  return scale *
      switch (h.kind) {
        HangKind.lights || HangKind.rainbow => 8 + 24 * s,
        HangKind.bunting => 5 + 17 * s,
        HangKind.icicles => 10 + 32 * s,
        HangKind.snow => 6 + 24 * s,
        HangKind.ivy => 18 + 25 * s,
        _ => 0,
      };
}

/// Глубина длинного украшения под доской (без света и снежинок).
double _depth(ShelfHang h, double scale) =>
    hangDrop(h, scale) +
    switch (h.kind) {
          HangKind.lights || HangKind.rainbow => 12,
          HangKind.bunting => 22,
          HangKind.snow => 14,
          _ => 0,
        } *
        scale;

/// Украшение на краю доски. Гирлянды мерцают, снег падает — если [animate].
class HangArt extends StatefulWidget {
  const HangArt({
    super.key,
    required this.hang,
    required this.scale,
    this.selected = false,
    this.glow = 1,
  });

  final ShelfHang hang;
  final double scale;

  /// Его сейчас настраивают: обведено.
  final bool selected;

  /// Сила света гирлянд и звезды: на показе полки приглушена, чтобы не спорить с обложками.
  final double glow;

  /// Тесты выключают мерцание и снег: иначе экран никогда не успокоится.
  static bool animate = true;

  @override
  State<HangArt> createState() => _HangArtState();
}

class _HangArtState extends State<HangArt> with SingleTickerProviderStateMixin {
  AnimationController? _clock;

  bool get _moves =>
      HangArt.animate && (widget.hang.kind.glows || widget.hang.kind == HangKind.snow);

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(HangArt old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_moves && _clock == null) {
      _clock = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
    } else if (!_moves && _clock != null) {
      _clock!.dispose();
      _clock = null;
    }
  }

  @override
  void dispose() {
    _clock?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clock = _clock;
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, box) => CustomPaint(
          size: box.biggest,
          painter: HangPainter(
            hang: widget.hang,
            scale: widget.scale,
            time: clock == null || reduce ? null : clock,
            selected: widget.selected,
            glow: widget.glow,
            box: box.biggest,
          ),
        ),
      ),
    );
  }
}

/// Рисует одно украшение в его прямоугольнике ([hangRect]); свет и снежинки — ниже него.
class HangPainter extends CustomPainter {
  HangPainter({
    required this.hang,
    required this.scale,
    this.time,
    this.selected = false,
    this.box,
    this.glow = 1,
  }) : super(repaint: time);

  final double glow;

  /// Размер, где рисуется (для нажатия по самому украшению).
  final Size? box;

  final ShelfHang hang;
  final double scale;
  final Animation<double>? time;
  final bool selected;

  double get _t => time?.value ?? 0;

  /// Одно и то же «случайное» для украшения между запусками.
  int get _seed => hang.id.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7fffffff);

  /// Провисание: верёвка от (0, top) до (w, top) с глубиной [d] посередине.
  static double _sagY(double x, double w, double d, double top) {
    final t = w == 0 ? 0 : x / w;
    return top + 4 * d * t * (1 - t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    switch (hang.kind) {
      case HangKind.lights:
      case HangKind.rainbow:
        _lights(canvas, size);
      case HangKind.icicles:
        _icicles(canvas, size);
      case HangKind.snow:
        _snow(canvas, size);
      case HangKind.bunting:
        _bunting(canvas, size);
      case HangKind.ivy:
        _ivy(canvas, size);
      case HangKind.pot:
        _pot(canvas, size);
      case HangKind.star:
        _star(canvas, size);
    }
    if (selected) {
      canvas.drawRRect(
        RRect.fromRectAndRadius((Offset.zero & size).inflate(4), const Radius.circular(8)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xB3FFFFFF),
      );
    }
  }

  double get _top => 6 * scale;

  void _lights(Canvas canvas, Size size) {
    final w = size.width;
    final d = hangDrop(hang, scale);
    final wire = Path()..moveTo(0, _top);
    for (var x = 2.0; x <= w; x += 2) {
      wire.lineTo(x, _sagY(x, w, d, _top));
    }
    final rainbow = hang.kind == HangKind.rainbow;
    final base = Color(hangColorOf(hang));
    // Свет на книгах под гирляндой: мягкая полоса вниз от провода.
    final glowColor = rainbow ? const Color(0xFFFFE2B0) : base;
    // Овал света без резких краёв: ярче под проводом, к краям и вниз гаснет.
    final light = Rect.fromCenter(
      center: Offset(w / 2, _top + d * .6),
      width: w + 60 * scale,
      height: 2 * (d + 120 * scale),
    );
    canvas.save();
    canvas.translate(light.center.dx, light.center.dy);
    canvas.scale(1, light.height / light.width);
    final r = light.width / 2;
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          colors: [
            glowColor.withValues(alpha: .17 * glow),
            glowColor.withValues(alpha: .08 * glow),
            glowColor.withValues(alpha: 0),
          ],
          stops: const [0, .55, 1],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.restore();
    canvas.drawPath(
      wire,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4 * scale
        ..color = const Color(0xFF26272B),
    );
    final step = 17 * scale;
    final count = math.max(2, (w / step).floor());
    for (var i = 0; i <= count; i++) {
      final x = w * (i + .5) / (count + 1);
      final y = _sagY(x, w, d, _top);
      final color = rainbow ? Color(_rainbow[i % _rainbow.length]) : base;
      // Мерцание: каждая лампочка в своём ритме.
      final phase = (_t * 6 + i * .37 + (_seed % 13) / 13) * 2 * math.pi;
      final bright = time == null ? 1.0 : .72 + .28 * (.5 + .5 * math.sin(phase));
      final bulb = Offset(x, y + 6 * scale);
      canvas.drawCircle(
        bulb,
        20 * scale,
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: .5 * bright * glow),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: bulb, radius: 20 * scale)),
      );
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x, y + 1.5 * scale), width: 3 * scale, height: 3 * scale),
        Paint()..color = const Color(0xFF3A3B40),
      );
      canvas.drawOval(
        Rect.fromCenter(center: bulb, width: 5.5 * scale, height: 8 * scale),
        Paint()..color = Color.lerp(color, Colors.white, .35 * bright)!,
      );
    }
  }

  void _icicles(Canvas canvas, Size size) {
    final w = size.width;
    final rnd = math.Random(_seed);
    final longest = hangDrop(hang, scale);
    // Ледяная кромка по краю доски.
    canvas.drawRRect(
      RRect.fromLTRBR(0, _top - 2 * scale, w, _top + 2.5 * scale, Radius.circular(2 * scale)),
      Paint()..color = const Color(0xE6EAF6FF),
    );
    var x = 2 * scale;
    while (x < w - 3 * scale) {
      final width = (4 + rnd.nextDouble() * 6) * scale;
      final len = longest * (.25 + .75 * rnd.nextDouble() * rnd.nextDouble() + .1);
      final tip = Offset(x + width * (.4 + .2 * rnd.nextDouble()), _top + len);
      final path = Path()
        ..moveTo(x, _top)
        ..quadraticBezierTo(x + width * .2, _top + len * .5, tip.dx, tip.dy)
        ..quadraticBezierTo(x + width * .85, _top + len * .45, x + width, _top)
        ..close();
      final bounds = Rect.fromLTRB(x, _top, x + width, _top + len);
      canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xF2F4FAFF), Color(0xB3BFE3FF), Color(0x40BFE3FF)],
          ).createShader(bounds),
      );
      // Блик.
      canvas.drawLine(
        Offset(x + width * .35, _top + 2 * scale),
        Offset(x + width * .45, _top + len * .6),
        Paint()
          ..strokeWidth = .9 * scale
          ..color = const Color(0x99FFFFFF),
      );
      x += width + rnd.nextDouble() * 5 * scale;
    }
  }

  void _snow(Canvas canvas, Size size) {
    final w = size.width;
    final rnd = math.Random(_seed);
    final d = hangDrop(hang, scale);
    final thick = 7 * scale;
    // Снег на доске сверху.
    final cap = Path()..moveTo(0, _top - 4 * scale);
    for (var x = 0.0; x <= w; x += 6 * scale) {
      cap.lineTo(x, _top - 4 * scale - (2 + rnd.nextDouble() * 3) * scale);
    }
    cap
      ..lineTo(w, _top)
      ..lineTo(0, _top)
      ..close();
    final white = Paint()..color = const Color(0xFFF4F7FB);
    canvas.drawPath(cap, white);
    // Снежная «гирлянда»: пушистая лента с провисанием.
    final shade = Paint()..color = const Color(0xFFD5DEEA);
    for (var x = 0.0; x <= w; x += 4 * scale) {
      final y = _sagY(x, w, d, _top);
      final r = thick * (.7 + .5 * rnd.nextDouble());
      canvas.drawCircle(Offset(x, y + r * .35), r, shade);
      canvas.drawCircle(Offset(x, y), r, white);
    }
    // Снежинки осыпаются на книги.
    final fall = 120 * scale;
    final flake = Paint()..color = const Color(0xD9FFFFFF);
    final count = (w / (22 * scale)).ceil();
    for (var i = 0; i < count; i++) {
      final x0 = rnd.nextDouble() * w;
      final speed = .6 + rnd.nextDouble() * .8;
      final start = rnd.nextDouble();
      final p = (start + _t * 3 * speed) % 1;
      final y0 = _sagY(x0, w, d, _top) + thick;
      final drift = math.sin((p * 2 + start) * math.pi * 2) * 5 * scale;
      final alpha = p < .1 ? p / .1 : (p > .8 ? (1 - p) / .2 : 1.0);
      canvas.drawCircle(
        Offset(x0 + drift, y0 + p * fall),
        (1 + rnd.nextDouble() * 1.4) * scale,
        flake..color = Color.fromRGBO(255, 255, 255, .85 * alpha),
      );
    }
  }

  void _bunting(Canvas canvas, Size size) {
    final w = size.width;
    final d = hangDrop(hang, scale);
    final string = Path()..moveTo(0, _top);
    for (var x = 2.0; x <= w; x += 2) {
      string.lineTo(x, _sagY(x, w, d, _top));
    }
    canvas.drawPath(
      string,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 * scale
        ..color = const Color(0xFFCFC6B8),
    );
    const colors = [0xFFC9705A, 0xFFE2B657, 0xFF6F9A86, 0xFF5E7FA8, 0xFFE9E1D3, 0xFFB46A86];
    final flag = 14 * scale;
    final count = math.max(1, (w / (flag + 3 * scale)).floor());
    for (var i = 0; i < count; i++) {
      final x = w * (i + .5) / count;
      final a = x - flag / 2;
      final b = x + flag / 2;
      final path = Path()
        ..moveTo(a, _sagY(a, w, d, _top))
        ..lineTo(b, _sagY(b, w, d, _top))
        ..lineTo(x, _sagY(x, w, d, _top) + flag * 1.15)
        ..close();
      canvas.drawPath(path, Paint()..color = Color(colors[(i + _seed) % colors.length]));
    }
  }

  /// Лист плюща: сердцевидный, одна половина в тени.
  void _leaf(Canvas canvas, Offset at, double turn, double size, Color color) {
    Path half(double side) => Path()
      ..moveTo(0, 0)
      ..cubicTo(side * size * .7, size * .1, side * size * .6, size * .8, 0, size * 1.25)
      ..close();
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn)
      ..drawPath(half(-1), Paint()..color = color)
      ..drawPath(half(1), Paint()..color = Color.lerp(color, Colors.black, .14)!)
      ..restore();
  }

  void _ivy(Canvas canvas, Size size) {
    final w = size.width;
    final rnd = math.Random(_seed);
    final longest = hangDrop(hang, scale);
    const greens = [0xFF4C6F47, 0xFF5E8556, 0xFF3D5C3B, 0xFF6F9763];
    final stem = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9 * scale
      ..color = const Color(0xFF3F5E3A);
    final strands = math.max(2, (w / (17 * scale)).floor());
    for (var s = 0; s < strands; s++) {
      final x = w * (s + .5) / strands + (rnd.nextDouble() - .5) * 9 * scale;
      // Длина плавно меняется от пряди к пряди, как у живого плюща.
      final wave = .5 + .5 * math.sin(s * .9 + _seed);
      final len = longest * (.25 + .75 * wave * (.6 + .4 * rnd.nextDouble()));
      final sway = (rnd.nextDouble() - .5) * 10 * scale;
      canvas.drawPath(
        Path()
          ..moveTo(x, _top)
          ..quadraticBezierTo(x + sway, _top + len * .5, x + sway * .4, _top + len),
        stem,
      );
      var side = 1;
      for (var y = 0.0; y <= len; y += 5.5 * scale) {
        final k = y / len;
        _leaf(
          canvas,
          Offset(x + sway * 2 * k * (1 - k) + sway * .4 * k * k, _top + y - scale),
          side * (-.9 + .5 * rnd.nextDouble()),
          (6.2 - 2.6 * k + rnd.nextDouble()) * scale,
          Color(greens[rnd.nextInt(greens.length)]),
        );
        side = -side;
      }
    }
  }

  void _pot(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final potTop = size.height - 30 * scale;
    final rope = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 * scale
      ..color = const Color(0xFFCDBFA6);
    final hook = Offset(cx, 2 * scale);
    for (final dx in [-15.0, 0.0, 15.0]) {
      canvas.drawLine(hook, Offset(cx + dx * scale, potTop + 4 * scale), rope);
    }
    // Зелень свисает из горшка.
    final leaf = Paint()..color = const Color(0xFF5F8A55);
    for (final (dx, len) in [(-18.0, 30.0), (-10.0, 42.0), (14.0, 36.0), (20.0, 24.0)]) {
      for (var y = 0.0; y < len; y += 7) {
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(
              cx + dx * scale + (y.toInt().isEven ? 2 : -2) * scale,
              potTop + y * scale,
            ),
            width: 6 * scale,
            height: 4.5 * scale,
          ),
          leaf,
        );
      }
    }
    // Цветы над краем.
    final flower = Color(hangColorOf(hang));
    final rnd = math.Random(_seed);
    for (var i = 0; i < 6; i++) {
      final c = Offset(cx + (i - 2.5) * 6 * scale, potTop - (3 + rnd.nextDouble() * 7) * scale);
      canvas.drawCircle(c, 5 * scale, Paint()..color = const Color(0xFF6F9A60));
    }
    for (var i = 0; i < 5; i++) {
      final c = Offset(cx + (i - 2) * 7 * scale, potTop - (6 + rnd.nextDouble() * 8) * scale);
      canvas.drawCircle(c, 3.6 * scale, Paint()..color = flower);
      canvas.drawCircle(c, 1.3 * scale, Paint()..color = const Color(0xFFFFE9A8));
    }
    // Горшок.
    final pot = Path()
      ..moveTo(cx - 17 * scale, potTop)
      ..lineTo(cx + 17 * scale, potTop)
      ..lineTo(cx + 12 * scale, potTop + 22 * scale)
      ..quadraticBezierTo(cx, potTop + 27 * scale, cx - 12 * scale, potTop + 22 * scale)
      ..close();
    canvas.drawPath(pot, Paint()..color = const Color(0xFFB9705A));
    canvas.drawRRect(
      RRect.fromLTRBR(
        cx - 19 * scale,
        potTop - 2 * scale,
        cx + 19 * scale,
        potTop + 4 * scale,
        Radius.circular(2 * scale),
      ),
      Paint()..color = const Color(0xFFCB8064),
    );
  }

  void _star(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final c = Offset(cx, size.height - 15 * scale);
    canvas.drawLine(
      Offset(cx, 2 * scale),
      c - Offset(0, 12 * scale),
      Paint()
        ..strokeWidth = .9 * scale
        ..color = const Color(0xFFBFB8A8),
    );
    final color = Color(hangColorOf(hang));
    final bright = time == null ? 1.0 : .8 + .2 * math.sin(_t * 8 * math.pi);
    canvas.drawCircle(
      c,
      40 * scale,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: .4 * bright * glow),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: 40 * scale)),
    );
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final r = (i.isEven ? 13 : 5.5) * scale;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, Paint()..color = Color.lerp(color, Colors.white, .25)!);
  }

  /// Нажать можно по самому украшению, а не по всему прямоугольнику (книги под
  /// гирляндой остаются нажимаемыми).
  @override
  bool hitTest(Offset position) {
    if (!hang.kind.span) return true;
    final w = box?.width ?? 0;
    final band = 14 * scale;
    switch (hang.kind) {
      case HangKind.lights || HangKind.rainbow || HangKind.bunting:
        final bunting = hang.kind == HangKind.bunting;
        final d = hangDrop(hang, scale);
        final y = _sagY(position.dx, w, d, _top);
        // Между доской и проводом (и чуть ниже лампочек и флажков).
        return position.dy > _top - band && position.dy < y + band + (bunting ? 14 * scale : 0);
      default:
        return position.dy < (box?.height ?? 0) * .6 + band;
    }
  }

  @override
  bool shouldRepaint(HangPainter old) =>
      old.hang != hang ||
      old.scale != scale ||
      old.glow != glow ||
      old.selected != selected ||
      old.time != time ||
      old.box != box;
}
