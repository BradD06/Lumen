import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Звуковой отпечаток голоса: кольцо из чёрточек разной длины вокруг середины диска.
/// Свой у каждого голоса и всегда один и тот же (от его id и имени).
@immutable
final class VoicePrint {
  const VoicePrint(this.bars);

  /// Длины чёрточек по кругу, 0…1.
  final List<double> bars;

  static const count = 56;

  factory VoicePrint.of(String seed) {
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    final random = math.Random(hash);
    // Несколько волн с разными частотами: узор похож на запись голоса, а не на шум.
    final waves = [
      for (var i = 0; i < 4; i++)
        (1 + random.nextInt(7), random.nextDouble() * math.pi * 2, 0.4 + random.nextDouble()),
    ];
    final bars = <double>[];
    for (var i = 0; i < count; i++) {
      final t = i / count * math.pi * 2;
      var v = 0.0;
      for (final (k, phase, weight) in waves) {
        v += math.sin(t * k + phase) * weight;
      }
      final jitter = random.nextDouble() * 0.35;
      bars.add(((v / 3 + 1) / 2 * 0.75 + jitter).clamp(0.12, 1.0));
    }
    return VoicePrint(bars);
  }

  /// Системный голос: ровное кольцо, без своего голоса.
  static final system = VoicePrint(List.filled(count, 0.3));

  @override
  bool operator ==(Object other) =>
      other is VoicePrint && other.bars.length == bars.length && _same(other.bars);

  bool _same(List<double> other) {
    for (var i = 0; i < bars.length; i++) {
      if (bars[i] != other[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(bars);
}

/// Стеклянный диск: еле видные дорожки, блик и отпечаток голоса лучами в цвет акцента.
class _DiscPainter extends CustomPainter {
  _DiscPainter(this.print, {required this.lit, required this.blank}) : palette = Graphite.palette;

  final VoicePrint print;

  /// Лучи в цвет акцента: голос звучит или выбран.
  final bool lit;

  /// Пустой диск без отпечатка («Создать голос»).
  final bool blank;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    final light = palette.brightness == Brightness.light;
    canvas.drawCircle(
      c,
      r,
      Paint()..color = light ? const Color(0xB3FFFFFF) : const Color(0x17FFFFFF),
    );
    // Блик: два светлых сектора напротив друг друга.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            const Color(0x00FFFFFF),
            Color(light ? 0xCCFFFFFF : 0x24FFFFFF),
            const Color(0x00FFFFFF),
            const Color(0x00FFFFFF),
            Color(light ? 0xB3FFFFFF : 0x1CFFFFFF),
            const Color(0x00FFFFFF),
            const Color(0x00FFFFFF),
          ],
          stops: const [0, 0.1, 0.22, 0.5, 0.6, 0.72, 1],
          transform: const GradientRotation(-0.6),
        ).createShader(rect),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = palette.line;
    canvas
      ..drawCircle(c, r * .9, ring)
      ..drawCircle(c, r * .22, ring)
      ..drawCircle(c, r - .5, GlassEdge.paintFor(rect, palette));
    if (light) canvas.drawCircle(c, r - .5, ring);
    if (!blank) {
      paintPrint(
        canvas,
        c,
        r * .9,
        print,
        lit ? palette.accent : palette.textMuted.withValues(alpha: .6),
      );
      canvas.drawCircle(c, math.max(1.5, r * .045), Paint()..color = palette.background);
      canvas.drawCircle(c, math.max(1.5, r * .045), ring);
    }
  }

  @override
  bool shouldRepaint(_DiscPainter old) =>
      old.print != print || old.lit != lit || old.blank != blank || old.palette != palette;
}

/// Кольцо отпечатка в круге радиуса [radius]: чёрточки от трети радиуса наружу.
void paintPrint(Canvas canvas, Offset c, double radius, VoicePrint print, Color color) {
  final inner = radius * 0.3;
  final reach = radius * 0.6;
  final bar = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = math.max(1.0, inner * 2 * math.pi / print.bars.length * 0.62)
    ..color = color;
  for (var i = 0; i < print.bars.length; i++) {
    final a = i / print.bars.length * math.pi * 2 - math.pi / 2;
    final dir = Offset(math.cos(a), math.sin(a));
    canvas.drawLine(c + dir * inner, c + dir * (inner + reach * print.bars[i]), bar);
  }
}

class _PrintArtPainter extends CustomPainter {
  const _PrintArtPainter(this.print, this.color);

  final VoicePrint print;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      paintPrint(canvas, size.center(Offset.zero), size.shortestSide / 2, print, color);

  @override
  bool shouldRepaint(_PrintArtPainter old) => old.print != print || old.color != color;
}

/// Отпечаток голоса крупно, без пластинки: рисунок на конверте.
class VoicePrintArt extends StatelessWidget {
  const VoicePrintArt({super.key, required this.print, this.color = const Color(0x2EFFFFFF)});

  final VoicePrint print;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _PrintArtPainter(print, color)));
}

/// Стеклянный диск голоса. Пока голос звучит, она медленно крутится.
class VinylRecord extends StatefulWidget {
  const VinylRecord({
    super.key,
    required this.print,
    this.size = 56,
    this.spinning = false,
    this.lit = false,
    this.blank = false,
    this.child,
  });

  final VoicePrint print;
  final double size;
  final bool spinning;

  /// Выбранный голос: лучи в цвет акцента, даже пока он молчит.
  final bool lit;
  final bool blank;

  /// Значок поверх яблока («+», кольцо загрузки).
  final Widget? child;

  @override
  State<VinylRecord> createState() => _VinylRecordState();
}

class _VinylRecordState extends State<VinylRecord> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 3));

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _turn.repeat();
  }

  @override
  void didUpdateWidget(VinylRecord old) {
    super.didUpdateWidget(old);
    if (widget.spinning && !_turn.isAnimating) {
      _turn.repeat();
    } else if (!widget.spinning && _turn.isAnimating) {
      _turn.stop();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        RotationTransition(
          turns: _turn,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _DiscPainter(
                widget.print,
                lit: widget.spinning || widget.lit,
                blank: widget.blank,
              ),
            ),
          ),
        ),
        ?widget.child,
      ],
    ),
  );
}
