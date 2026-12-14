import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart' hide TextRange;

import '../library/book_cover.dart';
import '../library/book_look_art.dart';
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

/// Звучащее предложение крупно (слово под голосом — янтарная плашка) и следующее
/// бледно; на широком окне — справа от пластинки полноэкранного плеера.
class VinylSentence extends StatelessWidget {
  const VinylSentence({
    super.key,
    required this.line,
    this.size = 21,
    this.align = TextAlign.center,
  });

  final VinylLine? line;
  final double size;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final line = this.line;
    if (line == null) return const SizedBox.shrink();
    final base = TextStyle(
      fontSize: size,
      height: 1.35,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.2,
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
    final start = align == TextAlign.start;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      spacing: 10,
      children: [
        Text.rich(
          TextSpan(style: base, children: spans),
          textAlign: align,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
        ),
        if (line.next case final next?)
          Text(
            next,
            textAlign: align,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size * .8,
              height: 1.35,
              fontWeight: FontWeight.w700,
              color: Graphite.text.withValues(alpha: .3),
            ),
          ),
      ],
    );
  }
}

/// Где пластинка встаёт слева от кнопок.
abstract final class VinylView {
  static const wideFrom = 760.0;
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
    final (auto, autoFg) = BookCover.colorsFor(book.id);
    final custom = BookLooksScope.lookOf(context, book.id);
    final bg = custom.cover == CoverSource.drawn && custom.coverColor != null
        ? Color(custom.coverColor!)
        : auto;
    final fg = bg == auto ? autoFg : inkOn(bg);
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
    final looks = BookLooksScope.maybeOf(context);
    final look = looks?.of(book.id) ?? BookLook.none;
    final picture = look.cover == CoverSource.picture ? looks?.picture(look.coverPicture) : null;
    final path = picture ?? (look.cover == CoverSource.file ? book.coverPath : null);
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
    final r = Rect.fromCircle(center: s.center(Offset.zero), radius: s.shortestSide / 2 - 1.5);
    canvas.drawArc(
      r,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = const Color(0x1AFFFFFF)
        ..strokeWidth = 3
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
          ..strokeWidth = 3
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
