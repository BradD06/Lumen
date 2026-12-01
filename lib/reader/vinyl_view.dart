import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/book_cover.dart';
import '../screens/voice_art.dart';
import '../theme/graphite.dart';

/// Что сейчас читается: предложение крупно (слово под голосом — янтарь) и следующее бледно.
@immutable
class VinylLine {
  const VinylLine({required this.sentence, this.word, this.next});

  final String sentence;

  /// Слово под голосом, место внутри [sentence].
  final TextRange? word;
  final String? next;

  @override
  bool operator ==(Object other) =>
      other is VinylLine && other.sentence == sentence && other.word == word && other.next == next;

  @override
  int get hashCode => Object.hash(sentence, word, next);
}

/// Вид «Пластинка» (Брэд, 01.12.2026): вместо страницы текста — пластинка с круглой
/// обложкой книги, пока голос читает, она крутится и на ней лежит тонарм; тонкое
/// янтарное кольцо вокруг — сколько главы прочитано. Под пластинкой (на широком
/// окне — справа) звучащее предложение. Нажатие на пластинку — пауза / «Слушать».
class VinylView extends StatelessWidget {
  const VinylView({
    super.key,
    required this.book,
    required this.line,
    required this.progress,
    required this.playing,
    this.onToggle,
    this.top = 0,
    this.bottom = 0,
  });

  final Book book;
  final ValueListenable<VinylLine?> line;
  final ValueListenable<double> progress;
  final bool playing;
  final VoidCallback? onToggle;

  /// Место под шапку и под плеер.
  final double top;
  final double bottom;

  /// С какой ширины пластинка слева, а текст справа.
  static const wideFrom = 760.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final height = (box.maxHeight - top - bottom).clamp(0.0, double.infinity);
        final wide = width >= wideFrom;
        final size = wide
            ? math.min(height * .78, width * .36).clamp(160.0, 480.0)
            : math.min(width - 96, height * .5).clamp(140.0, 360.0);
        final deck = Turntable(
          size: size,
          book: book,
          progress: progress,
          spinning: playing,
          onTap: onToggle,
        );
        final text = ValueListenableBuilder<VinylLine?>(
          valueListenable: line,
          builder: (context, value, _) => _Sentence(line: value, wide: wide),
        );
        return Padding(
          padding: EdgeInsets.only(top: top, bottom: bottom),
          child: wide
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 64),
                  child: Row(
                    spacing: 72,
                    children: [
                      deck,
                      Expanded(child: text),
                    ],
                  ),
                )
              : Column(
                  children: [
                    const Spacer(),
                    deck,
                    const SizedBox(height: 32),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 28), child: text),
                    const Spacer(flex: 2),
                  ],
                ),
        );
      },
    );
  }
}

class _Sentence extends StatelessWidget {
  const _Sentence({required this.line, required this.wide});

  final VinylLine? line;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final line = this.line;
    if (line == null) return const SizedBox.shrink();
    final align = wide ? TextAlign.start : TextAlign.center;
    final base = TextStyle(
      fontSize: wide ? 28 : 21,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: Graphite.text,
    );
    final word = line.word;
    final s = line.sentence;
    final spans = <InlineSpan>[];
    if (word != null && word.start >= 0 && word.end <= s.length && word.length > 0) {
      spans
        ..add(TextSpan(text: s.substring(0, word.start)))
        ..add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: Graphite.wordMark,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(s.substring(word.start, word.end), style: base),
            ),
          ),
        )
        ..add(TextSpan(text: s.substring(word.end)));
    } else {
      spans.add(TextSpan(text: s));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 12,
      children: [
        Text.rich(
          TextSpan(style: base, children: spans),
          textAlign: align,
          maxLines: wide ? 6 : 5,
          overflow: TextOverflow.ellipsis,
        ),
        if (line.next case final next?)
          Text(
            next,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: wide ? 17 : 15, height: 1.4, color: Graphite.textFaint),
          ),
      ],
    );
  }
}

/// Проигрыватель: пластинка с круглой обложкой, кольцо прогресса и тонарм.
class Turntable extends StatefulWidget {
  const Turntable({
    super.key,
    required this.size,
    required this.book,
    required this.progress,
    required this.spinning,
    this.onTap,
  });

  /// Диаметр пластинки.
  final double size;
  final Book book;
  final ValueListenable<double> progress;
  final bool spinning;
  final VoidCallback? onTap;

  @override
  State<Turntable> createState() => _TurntableState();
}

class _TurntableState extends State<Turntable> with SingleTickerProviderStateMixin {
  // Медленнее настоящих 33 оборотов: пластинка не должна отвлекать от текста.
  late final _turn = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void initState() {
    super.initState();
    if (widget.spinning) _turn.repeat();
  }

  @override
  void didUpdateWidget(Turntable old) {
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
  Widget build(BuildContext context) {
    final size = widget.size;
    const gap = 12.0;
    final ring = size + gap * 2;
    return Semantics(
      button: widget.onTap != null,
      label: widget.spinning ? 'Пауза' : 'Слушать',
      child: SizedBox(
        width: ring + size * .1,
        height: ring,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: ring,
              height: ring,
              child: RepaintBoundary(
                child: ValueListenableBuilder<double>(
                  valueListenable: widget.progress,
                  builder: (context, value, _) =>
                      CustomPaint(painter: _ProgressRing(value.clamp(0.0, 1.0))),
                ),
              ),
            ),
            Positioned(
              left: gap,
              top: gap,
              child: GestureDetector(
                onTap: widget.onTap,
                child: RotationTransition(
                  turns: _turn,
                  child: VinylRecord(
                    print: VoicePrint.system,
                    size: size,
                    blank: true,
                    child: ClipOval(
                      child: SizedBox.square(
                        dimension: size * .5,
                        child: _RoundCover(book: widget.book, size: size * .5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Тонарм опускается на пластинку, пока она играет, и отходит на паузе.
            Positioned(
              left: size * .2,
              top: -size * .02,
              width: size,
              height: size,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: widget.spinning ? 0 : 1),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeInOutCubic,
                  builder: (context, lifted, _) =>
                      RepaintBoundary(child: CustomPaint(painter: _Tonearm(lifted))),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Обложка книги кругом: картинка обложки, иначе цвет обложки и название.
class _RoundCover extends StatelessWidget {
  const _RoundCover({required this.book, required this.size});

  final Book book;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = BookCover.colorsFor(book.id);
    final drawn = ColoredBox(
      color: bg,
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(size * .16),
          child: Text(
            book.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: size * .1,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ),
      ),
    );
    final path = book.coverPath;
    final cover = path == null
        ? drawn
        : Image.file(
            File(path),
            fit: BoxFit.cover,
            cacheWidth: 600,
            errorBuilder: (_, _, _) => drawn,
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        cover,
        // Дырочка в центре.
        Center(
          child: Container(
            width: size * .07,
            height: size * .07,
            decoration: const BoxDecoration(color: Graphite.background, shape: BoxShape.circle),
          ),
        ),
      ],
    );
  }
}

class _ProgressRing extends CustomPainter {
  const _ProgressRing(this.value);

  final double value;

  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.shortestSide / 2 - 1);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = const Color(0x14FFFFFF)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
    if (value > 0) {
      canvas.drawArc(
        r,
        -math.pi / 2,
        math.pi * 2 * value,
        false,
        Paint()
          ..color = Graphite.amber
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_ProgressRing old) => old.value != value;
}

/// Тонарм одной тонкой серой линией; [lifted] 0 — игла на пластинке, 1 — отведён.
class _Tonearm extends CustomPainter {
  const _Tonearm(this.lifted);

  final double lifted;

  @override
  void paint(Canvas canvas, Size s) {
    final pivot = Offset(s.width * .93, s.height * .07);
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(-0.42 * lifted);
    canvas.translate(-pivot.dx, -pivot.dy);
    final elbow = Offset(s.width * .87, s.height * .30);
    final tip = Offset(s.width * .72, s.height * .40);
    final paint = Paint()
      ..color = Graphite.textFaint
      ..strokeWidth = math.max(1.5, s.width / 140)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(pivot.dx, pivot.dy)
        ..lineTo(elbow.dx, elbow.dy)
        ..lineTo(tip.dx, tip.dy),
      paint,
    );
    final dot = Paint()..color = Graphite.textFaint;
    canvas.drawCircle(tip, math.max(3, s.width / 75), dot);
    canvas.restore();
    canvas.drawCircle(pivot, math.max(4.5, s.width / 48), dot);
  }

  @override
  bool shouldRepaint(_Tonearm old) => old.lifted != lifted;
}
