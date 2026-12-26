import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Обложка во всю ширину экрана: у книги 2:3 видна середина, низ тает в фоне приложения.
class CoverStage extends StatelessWidget {
  const CoverStage({
    super.key,
    required this.height,
    required this.cover,
    this.align = .5,
    this.soft = false,
  });

  final double height;

  /// Обложка без скругления и закладки.
  final Widget cover;

  /// Какая часть обложки видна: −1 — верх, 1 — низ.
  final double align;

  /// Размыта: сверху лежит сама обложка.
  final bool soft;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.black, Colors.black, Colors.transparent],
      stops: [0, .74, 1],
    ).createShader(rect),
    child: SizedBox(
      height: height,
      child: CoverFill(cover: cover, align: align, soft: soft),
    ),
  );
}

/// Середина обложки на всё отведённое место; [soft] — размытая, как сквозь гладкое стекло.
class CoverFill extends StatelessWidget {
  const CoverFill({super.key, required this.cover, this.align = 0, this.soft = false});

  final Widget cover;
  final double align;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final fill = ClipRect(
      child: OverflowBox(alignment: Alignment(0, align), maxHeight: double.infinity, child: cover),
    );
    if (!soft) return fill;
    return ClipRect(
      child: RepaintBoundary(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26, tileMode: TileMode.clamp),
          child: fill,
        ),
      ),
    );
  }
}
