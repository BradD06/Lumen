import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Звуковой отпечаток голоса: кольцо из чёрточек разной длины вокруг яблока пластинки.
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

/// Пластинка: тёмные дорожки, блик, яблоко с отпечатком голоса. Играет — отпечаток янтарный.
class _VinylPainter extends CustomPainter {
  const _VinylPainter(this.print, {required this.lit, required this.blank});

  final VoicePrint print;
  final bool lit;

  /// Пустая пластинка без отпечатка («Создать голос»).
  final bool blank;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    // Диск и дорожки.
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0C0C10));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.5, r / 160)
      ..color = const Color(0x12FFFFFF);
    for (var g = r * 0.97; g > r * 0.5; g -= math.max(1.6, r / 34)) {
      canvas.drawCircle(c, g, groove);
    }
    canvas.drawCircle(
      c,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x24FFFFFF),
    );
    // Блик: два светлых сектора напротив друг друга.
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: const [
            Color(0x00FFFFFF),
            Color(0x1AFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x14FFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
          ],
          stops: const [0, 0.1, 0.22, 0.5, 0.6, 0.72, 1],
          transform: const GradientRotation(-0.6),
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    // Яблоко (наклейка) и отпечаток вокруг дырочки.
    final label = r * 0.6;
    canvas.drawCircle(c, label, Paint()..color = const Color(0xFF262C39));
    canvas.drawCircle(
      c,
      label,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x1FFFFFFF),
    );
    if (!blank) {
      paintPrint(canvas, c, label, print, lit ? Palette.dark.accent : const Color(0xE6F2F2F5));
    }
    canvas.drawCircle(c, math.max(1.5, r * 0.035), Paint()..color = Graphite.background);
  }

  @override
  bool shouldRepaint(_VinylPainter old) =>
      old.print != print || old.lit != lit || old.blank != blank;
}

/// Кольцо отпечатка в круге радиуса [radius]: чёрточки от трети радиуса наружу.
void paintPrint(Canvas canvas, Offset c, double radius, VoicePrint print, Color color) {
  final inner = radius * 0.3;
  final reach = radius * 0.6;
  final bar = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = math.max(1.0, inner * 2 * math.pi / print.bars.length * 0.5)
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

/// Пластинка голоса. Пока голос звучит, она медленно крутится.
class VinylRecord extends StatefulWidget {
  const VinylRecord({
    super.key,
    required this.print,
    this.size = 56,
    this.spinning = false,
    this.blank = false,
    this.child,
  });

  final VoicePrint print;
  final double size;
  final bool spinning;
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
              painter: _VinylPainter(widget.print, lit: widget.spinning, blank: widget.blank),
            ),
          ),
        ),
        ?widget.child,
      ],
    ),
  );
}
