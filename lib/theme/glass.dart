import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'graphite.dart';

/// Размытие под стеклом: цвета под ним чуть гуще, как у настоящего.
ImageFilter glassFilter(double sigma) => ImageFilter.compose(
  outer: const ColorFilter.matrix(_vivid),
  inner: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
);

/// Насыщенность 1,6.
const _vivid = <double>[
  1.4722, -.4291, -.0433, 0, 0, //
  -.1276, 1.1709, -.0433, 0, 0, //
  -.1276, -.4291, 1.5567, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// Стеклянная поверхность: размытие того, что под ней, полупрозрачная заливка и кромка,
/// на которую сверху падает свет.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 24,
    this.blur = 28,
    this.fill,
    this.border,
    this.padding = EdgeInsets.zero,
    this.shadow = true,
  });

  final Widget child;
  final double radius;

  /// Ноль — без размытия: карточка на ровном фоне, под которой нечего размывать.
  final double blur;

  /// `null` — обычная карточка.
  final Color? fill;

  /// Своя рамка поверх кромки.
  final Color? border;
  final EdgeInsetsGeometry padding;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    final shade = Shade.of(context);
    Widget body = CustomPaint(
      foregroundPainter: GlassEdge(radius: radius, palette: shade, border: border),
      child: ColoredBox(
        color: fill ?? shade.glassFill,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (blur > 0) body = BackdropFilter(filter: glassFilter(blur / 2), child: body);
    return CustomPaint(
      painter: shadow ? GlassShadow(color: shade.glassShadow, radius: radius) : null,
      child: ClipRRect(borderRadius: shape, child: body),
    );
  }
}

/// Тень стекла только снаружи формы: под полупрозрачным стеклом она бы темнила его.
/// Не [BlurStyle.outer]: у него вырез сдвигается вместе с тенью и виден вторым контуром.
void paintGlassShadow(
  Canvas canvas,
  Path shape, {
  required Color color,
  required double blur,
  required Offset offset,
}) {
  final around = shape.getBounds().shift(offset).inflate(blur * 2 + offset.distance);
  canvas
    ..save()
    ..clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(around)
        ..addPath(shape, Offset.zero),
    )
    ..drawPath(
      shape.shift(offset),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, Shadow.convertRadiusToSigma(blur)),
    )
    ..restore();
}

/// Тень скруглённого стекла; круг — это радиус в половину стороны.
class GlassShadow extends CustomPainter {
  const GlassShadow({
    required this.color,
    required this.radius,
    this.blur = 34,
    this.offset = const Offset(0, 14),
  });

  final Color color;
  final double radius;
  final double blur;
  final Offset offset;

  @override
  void paint(Canvas canvas, Size size) => paintGlassShadow(
    canvas,
    Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius))),
    color: color,
    blur: blur,
    offset: offset,
  );

  @override
  bool shouldRepaint(GlassShadow old) =>
      old.color != color || old.radius != radius || old.blur != blur || old.offset != offset;
}

/// Кромка стекла: сверху яркая, по бокам гаснет, снизу слабый отсвет.
class GlassEdge extends CustomPainter {
  const GlassEdge({required this.radius, required this.palette, this.border});

  final double radius;
  final Palette palette;
  final Color? border;

  /// Краска кромки для любой формы внутри [rect].
  static Paint paintFor(Rect rect, Palette palette, {double width = 1}) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        palette.glassHighlight,
        palette.glassRim,
        palette.glassRim,
        Color.lerp(palette.glassRim, palette.glassHighlight, .4)!,
      ],
      stops: const [0, .35, .75, 1],
    ).createShader(rect);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect.deflate(.5), Radius.circular(radius - .5));
    canvas.drawRRect(shape, paintFor(rect, palette));
    if (border case final color?) {
      canvas.drawRRect(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(GlassEdge old) =>
      old.radius != radius || old.palette != palette || old.border != border;
}

/// Фон приложения: ровный, одним цветом, без бликов (Брэд, 27.11.2026).
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: Shade.of(context).background, child: child);
  }
}

/// Всплывающее окно (музыка, скорость, голос, таймер, главы): прозрачное стекло
/// с сильным размытием, текст книги просвечивает (Брэд, 27.11.2026).
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 22,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Glass(
    radius: radius,
    blur: 40,
    fill: Shade.of(context).panelFill,
    padding: padding,
    // Material внутри стекла: строки списка рисуют выделение на нём, а не под заливкой.
    child: Material(type: MaterialType.transparency, child: child),
  );
}

/// Окно по центру из прозрачного стекла; затемнение под ним лёгкое.
Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 440,
  double maxHeight = 560,
}) => showDialog<T>(
  context: context,
  barrierColor: Shade.of(context).panelBarrier,
  builder: (context) => Dialog(
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      child: GlassPanel(radius: 24, child: builder(context)),
    ),
  ),
);
