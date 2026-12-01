import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Цвета голоса: свои у каждого, всегда одни и те же (от его id и имени).
/// Это «картинка» голоса, поэтому она цветная, как обложки книг; рамка приложения остаётся серой.
@immutable
final class VoiceColors {
  const VoiceColors(this.colors, this.spots);

  /// Три цвета пятен.
  final List<Color> colors;

  /// Где пятна (доли ширины и высоты) и какого они размера.
  final List<(double, double, double)> spots;

  factory VoiceColors.of(String seed) {
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    final random = math.Random(hash);
    final hue = random.nextDouble() * 360;
    final shifts = [0.0, 40 + random.nextDouble() * 80, 170 + random.nextDouble() * 60];
    final colors = [
      for (final shift in shifts)
        HSLColor.fromAHSL(
          1,
          (hue + shift) % 360,
          0.55 + random.nextDouble() * 0.25,
          0.46 + random.nextDouble() * 0.14,
        ).toColor(),
    ];
    final spots = [
      for (var i = 0; i < 3; i++)
        (
          0.15 + random.nextDouble() * 0.7,
          0.15 + random.nextDouble() * 0.7,
          0.45 + random.nextDouble() * 0.3,
        ),
    ];
    return VoiceColors(colors, spots);
  }

  /// Системный голос: серый шарик, без цвета.
  static const system = VoiceColors(
    [Color(0xFF6B6B78), Color(0xFF3A3A44), Color(0xFF9A9AA6)],
    [(0.3, 0.3, 0.6), (0.7, 0.7, 0.6), (0.6, 0.25, 0.4)],
  );
}

/// Размытые цветные пятна: фон крупной карточки голоса или его шарик.
class _VoicePainter extends CustomPainter {
  const _VoicePainter(this.voice, {required this.orb});

  final VoiceColors voice;
  final bool orb;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final side = size.shortestSide;
    if (orb) canvas.clipPath(Path()..addOval(rect));
    canvas.drawRect(rect, Paint()..color = Color.lerp(voice.colors[1], Graphite.background, 0.55)!);
    for (var i = 0; i < voice.colors.length; i++) {
      final (x, y, r) = voice.spots[i];
      canvas.drawCircle(
        Offset(size.width * x, size.height * y),
        side * r * (orb ? 0.6 : 0.75),
        Paint()
          ..color = voice.colors[i].withValues(alpha: 0.9)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, side * (orb ? 0.16 : 0.22)),
      );
    }
    if (!orb) return;
    // Свет сверху слева и тень снизу: пятна становятся шаром.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.45, -0.55),
          radius: 0.75,
          colors: [Colors.white.withValues(alpha: 0.35), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.2, 0.3),
          radius: 0.9,
          colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.45)],
          stops: const [0.55, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_VoicePainter old) => old.voice != voice || old.orb != orb;
}

/// Круглый шарик голоса в списке.
class VoiceOrb extends StatelessWidget {
  const VoiceOrb({super.key, required this.colors, this.size = 52, this.child});

  final VoiceColors colors;
  final double size;

  /// Значок поверх шарика (пауза, «играет»).
  final Widget? child;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _VoicePainter(colors, orb: true),
        child: child == null ? null : Center(child: child),
      ),
    ),
  );
}

/// Фон крупной карточки голоса: те же цвета, что у шарика, разлитые на всю карточку.
class VoiceArt extends StatelessWidget {
  const VoiceArt({super.key, required this.colors});

  final VoiceColors colors;

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(child: CustomPaint(painter: _VoicePainter(colors, orb: false)));
}
