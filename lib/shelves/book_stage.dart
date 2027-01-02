import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/widgets.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';

/// Действие под книгой на сцене: id, подпись, значок (путь SVG).
typedef StageAction = (String id, String label, String icon);

/// Нажатие на книгу на полке (Брэд, 14.12.2026): книга вылетает с полки к вам,
/// разворачиваясь обложкой вперёд, фон размывается, под книгой — все её кнопки.
/// Вернёт id выбранного действия или `null` (нажали мимо).
Future<String?> showBookStage(
  BuildContext context, {
  required Book book,
  required Rect from,
  required List<StageAction> actions,
  List<StageAction> bottom = const [],
  bool fromSpine = true,
  StageState? state,
}) {
  HapticFeedback.lightImpact();
  return Navigator.of(context, rootNavigator: true).push<String>(
    PageRouteBuilder<String>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: 'Закрыть',
      transitionDuration: const Duration(milliseconds: 520),
      reverseTransitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (context, animation, _) => _BookStage(
        book: book,
        from: from,
        actions: actions,
        bottom: bottom,
        fromSpine: fromSpine,
        animation: animation,
        state: state,
      ),
    ),
  );
}

/// Что меняется на сцене, пока она открыта: что написать над кнопками
/// (книга готовится к прослушиванию — полоса прогресса).
final class StageState {
  const StageState({required this.changes, required this.status, this.figure});

  /// Сообщает, что пора перерисовать кнопки.
  final Listenable changes;

  /// Строка над кнопками; `null` — нет.
  final Widget? Function(BuildContext context) status;

  /// Фигурка за книгу под кнопками «Читать» и «Слушать»; `null` — нет.
  final Widget? Function(BuildContext context)? figure;
}

class _BookStage extends StatelessWidget {
  const _BookStage({
    required this.book,
    required this.from,
    required this.actions,
    required this.bottom,
    required this.fromSpine,
    required this.animation,
    this.state,
  });

  final Book book;
  final Rect from;
  final List<StageAction> actions;

  /// Отдельная группа в самом низу (удаление), отступом от остальных.
  final List<StageAction> bottom;
  final bool fromSpine;
  final Animation<double> animation;
  final StageState? state;

  /// Где встаёт книга: по центру сверху, места под кнопки хватает.
  Rect _target(Size screen, EdgeInsets pad) {
    final room = screen.height - pad.top - pad.bottom;
    final buttons =
        actions.length * 54.0 +
        40 +
        (bottom.isEmpty ? 0 : bottom.length * 50.0 + 14) +
        (state == null ? 0 : 58);
    // На маленьком телефоне книга не меньше этого, а кнопки прокручиваются.
    var height = math.max(120.0, math.min(room - buttons - 40, room * .52));
    var width = height * 2 / 3;
    final maxWidth = math.min(screen.width * .62, 300.0);
    if (width > maxWidth) {
      width = maxWidth;
      height = width * 3 / 2;
    }
    return Rect.fromLTWH(
      (screen.width - width) / 2,
      pad.top + math.max(24, (room - height - buttons) / 2),
      width,
      height,
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final target = _target(media.size, media.padding);
    final fly = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final late = CurvedAnimation(
      parent: animation,
      curve: const Interval(.45, 1, curve: Curves.easeOut),
      reverseCurve: const Interval(0, .4, curve: Curves.easeIn),
    );
    // С полки берём прямоугольник книги: у корешка — его высоту, ширину как у обложки.
    final start = fromSpine
        ? Rect.fromCenter(center: from.center, width: from.height * 2 / 3, height: from.height)
        : from;
    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = fly.value;
          final rect = Rect.lerp(start, target, t)!;
          // Корешок поворачивается к вам обложкой; обложка просто подлетает.
          final turn = fromSpine ? (1 - t) * math.pi / 2 * .92 : 0.0;
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: BackdropFilter(
                    filter: glassFilter(18 * t),
                    child: ColoredBox(color: Graphite.background.withValues(alpha: .62 * t)),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: rect,
                child: Transform(
                  alignment: Alignment.centerLeft,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0012)
                    ..rotateY(turn),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .5 * t),
                          blurRadius: 36 * t,
                        ),
                      ],
                    ),
                    child: FittedBox(
                      child: SizedBox(
                        width: 200,
                        height: 300,
                        child: BookCover(book: book, radius: 8, titleSize: 18),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: target.bottom + 22,
                bottom: 0,
                child: FadeTransition(
                  opacity: late,
                  child: SlideTransition(
                    position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(late),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SingleChildScrollView(
                        padding: EdgeInsets.only(bottom: media.padding.bottom + 12),
                        child: state == null
                            ? _actions(context)
                            : ListenableBuilder(
                                listenable: state!.changes,
                                builder: (context, _) => _actions(context),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _actions(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 340),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          book.title,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        if (book.author != null)
          Text(
            book.author!,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: Graphite.textMuted),
          ),
        const SizedBox(height: 14),
        if (state?.status(context) case final status?) ...[status, const SizedBox(height: 12)],
        // Первые два — пара крупных кнопок, остальные — строки.
        if (actions.length >= 2)
          Row(
            spacing: 10,
            children: [
              for (final (i, a) in actions.take(2).indexed)
                Expanded(
                  child: _BigButton(action: a, primary: i == 0),
                ),
            ],
          ),
        if (state?.figure?.call(context) case final figure?) ...[
          const SizedBox(height: 14),
          figure,
          const SizedBox(height: 4),
        ],
        const SizedBox(height: 10),
        _group(actions.skip(actions.length >= 2 ? 2 : 0)),
        if (bottom.isNotEmpty) ...[const SizedBox(height: 14), _group(bottom, danger: true)],
      ],
    ),
  );

  static Widget _group(Iterable<StageAction> actions, {bool danger = false}) => DecoratedBox(
    decoration: BoxDecoration(
      color: Graphite.glassFillStrong,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Graphite.glassBorder),
    ),
    child: Material(
      type: MaterialType.transparency,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          for (final (i, a) in actions.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: Graphite.hairlineBorder),
            _Row(action: a, danger: danger),
          ],
        ],
      ),
    ),
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.action, required this.primary});

  final StageAction action;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final (id, label, icon) = action;
    final fg = primary ? Graphite.onAccent : Graphite.text;
    return Material(
      color: primary ? Graphite.accent : Graphite.glassFillStrong,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.of(context).pop(id),
        child: SizedBox(
          height: 50,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 8,
            children: [
              LineIcon(icon, size: 18, color: fg),
              Text(
                label,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.action, this.danger = false});

  final StageAction action;

  /// Удаление: красным.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final (id, label, icon) = action;
    return InkWell(
      onTap: () => Navigator.of(context).pop(id),
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontSize: 16, color: danger ? Graphite.danger : null),
                ),
              ),
              LineIcon(icon, size: 18, color: danger ? Graphite.danger : Graphite.text),
            ],
          ),
        ),
      ),
    );
  }
}
