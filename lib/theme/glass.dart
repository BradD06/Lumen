import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'graphite.dart';

/// Стеклянная поверхность: размытие того, что под ней, полупрозрачная заливка,
/// тонкая рамка и светлая кромка сверху, как в макете «Графит».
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
  final double blur;

  /// `null` — обычная карточка без рамки.
  final Color? fill;
  final Color? border;
  final EdgeInsetsGeometry padding;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      // Тень — на форме, а не на содержимом.
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: shadow
            ? [
                // Только снаружи: под полупрозрачным стеклом тень не темнит его.
                BoxShadow(
                  color: Shade.of(context).glassShadow,
                  blurRadius: 30,
                  offset: Offset(0, 10),
                  blurStyle: BlurStyle.outer,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur / 2, sigmaY: blur / 2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill ?? Shade.of(context).glassFill,
              borderRadius: shape,
              border: border == null ? null : Border.all(color: border!),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Фон приложения: ровный графит одним цветом, без бликов (Брэд, 27.11.2026).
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
