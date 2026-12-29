import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/bookmark.dart';
import '../theme/graphite.dart';

/// Что тащат по полке (Брэд, 28.12.2026: зажать книгу или табличку цикла и переставить):
/// вещи с мест [what] вместе или новая вещь [item] из шторки «Украсить».
@immutable
final class ShelfDrag {
  const ShelfDrag({
    this.what = const {},
    this.item,
    this.lying = false,
    this.loose = false,
    required this.grip,
  });

  /// Номера вещей в `Shelf.items`.
  final Set<int> what;
  final ShelfItem? item;

  /// Тащат одну лежащую книгу: её можно вложить в стопку.
  final bool lying;

  /// Тащат не книгу: предмет, фигурку или пустое место можно поставить и внутрь цикла.
  final bool loose;

  /// Где палец на картинке, которая едет под ним.
  final Offset grip;
}

/// Место, куда можно поставить вещь: перед вещью [at], черта — [mark] (в координатах полки).
@immutable
final class ShelfSlot {
  const ShelfSlot({
    required this.at,
    required this.mark,
    this.stack,
    this.inside = false,
    this.cell,
    this.area,
  });

  final int at;
  final Rect mark;

  /// Место между книгами стопки: прямоугольник стопки. Только для лежащих книг.
  final Rect? stack;

  /// Место между книгами одного цикла. Только для вещей, не для книг.
  final bool inside;

  /// Ячейка стеллажа, куда встанет вещь, и её прямоугольник (светится под пальцем).
  final int? cell;
  final Rect? area;

  /// Ближайшее к пальцу [p] место из [rows] (места каждого ряда); `null` — мест нет.
  static ShelfSlot? nearest(List<List<ShelfSlot>> rows, Offset p, ShelfDrag drag) {
    double far(ShelfSlot s) => (s.mark.center.dy - p.dy).abs();
    List<ShelfSlot>? row;
    var best = double.infinity;
    for (final all in rows) {
      final r = [
        for (final s in all)
          if (drag.loose || !s.inside) s,
      ];
      final standing = r.where((s) => s.stack == null).firstOrNull;
      if (standing == null || far(standing) >= best) continue;
      best = far(standing);
      row = r;
    }
    if (row == null) return null;
    if (drag.lying) {
      final inside = [
        for (final s in row)
          if (s.stack case final Rect box
              when EdgeInsets.symmetric(horizontal: box.width * .15).deflateRect(box).contains(p))
            s,
      ];
      if (inside.isNotEmpty) return inside.reduce((a, b) => far(a) <= far(b) ? a : b);
    }
    double aside(ShelfSlot s) => (s.mark.center.dx - p.dx).abs();
    return row.where((s) => s.stack == null).reduce((a, b) => aside(a) <= aside(b) ? a : b);
  }
}

/// Полка, по которой тащат вещи: показывает чертой, куда встанет вещь, прокручивает страницу,
/// когда палец у края экрана, и сообщает место в [onDrop].
class ShelfDragLayer extends StatefulWidget {
  const ShelfDragLayer({super.key, required this.find, required this.onDrop, required this.child});

  /// Место для вещи под пальцем; `null` — ставить некуда.
  final ShelfSlot? Function(Offset p, ShelfDrag drag) find;
  final void Function(ShelfDrag drag, ShelfSlot slot) onDrop;
  final Widget child;

  @override
  State<ShelfDragLayer> createState() => _ShelfDragLayerState();
}

class _ShelfDragLayerState extends State<ShelfDragLayer> {
  /// Что сейчас тащат: эти вещи на полке бледнеют.
  final _drag = ValueNotifier<ShelfDrag?>(null);
  EdgeDraggingAutoScroller? _scroller;
  Offset? _finger;
  ShelfDrag? _over;
  ShelfSlot? _slot;

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    _drag.dispose();
    super.dispose();
  }

  void _start(ShelfDrag drag) {
    _drag.value = drag;
    final scrollable = Scrollable.maybeOf(context);
    _scroller = scrollable == null
        ? null
        : EdgeDraggingAutoScroller(scrollable, velocityScalar: 20, onScrollViewScrolled: _find);
  }

  void _follow(Offset finger) {
    _finger = finger;
    if (_over == null) _find();
    // Снизу больше: там остров с кнопками.
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromLTRB(finger.dx, finger.dy - 60, finger.dx + 1, finger.dy + 130),
    );
  }

  void _end() {
    _scroller?.stopAutoScroll();
    _scroller = null;
    if (!mounted) return;
    final (drag, slot) = (_drag.value, _slot);
    _drag.value = null;
    // Отпустили сбоку от полки: [DragTarget] этого не видит.
    if (drag == null || slot == null) return;
    _clear();
    widget.onDrop(drag, slot);
  }

  /// Палец сбоку от полки, на полях экрана: вещь встаёт с ближнего края.
  bool _beside(RenderBox box, Offset finger) {
    final p = box.globalToLocal(finger);
    return p.dy >= 0 && p.dy <= box.size.height && p.dx > -48 && p.dx < box.size.width + 48;
  }

  /// Место под пальцем; страница могла прокрутиться под неподвижным пальцем.
  void _find() {
    final finger = _finger;
    if (!mounted || finger == null) return;
    final box = context.findRenderObject()! as RenderBox;
    final drag = _over ?? (_beside(box, finger) ? _drag.value : null);
    final slot = drag == null ? null : widget.find(box.globalToLocal(finger), drag);
    if (slot?.mark == _slot?.mark) return;
    if (_slot != null && slot != null) HapticFeedback.selectionClick();
    setState(() => _slot = slot);
  }

  void _clear() => setState(() {
    _over = null;
    _slot = null;
  });

  @override
  Widget build(BuildContext context) => _DragScope(
    layer: this,
    child: DragTarget<ShelfDrag>(
      onMove: (d) {
        _over = d.data;
        _finger = d.offset + d.data.grip;
        _find();
      },
      onLeave: (_) => _clear(),
      onAcceptWithDetails: (d) {
        final slot = _slot;
        _clear();
        if (slot != null) widget.onDrop(d.data, slot);
      },
      builder: (context, _, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (_slot?.area case final area?)
            Positioned.fromRect(
              rect: area,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: Graphite.accent, width: 2)),
                ),
              ),
            ),
          if (_slot case final slot?)
            Positioned.fromRect(
              rect: slot.mark,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Graphite.accent,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(color: Graphite.accent.withValues(alpha: .6), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _DragScope extends InheritedWidget {
  const _DragScope({required this.layer, required super.child});

  final _ShelfDragLayerState layer;

  @override
  bool updateShouldNotify(_DragScope old) => old.layer != layer;
}

/// Вещь или табличка, которую берут долгим нажатием. Под пальцем едет [picture] размером
/// [size]; пока её тащат, вещи [what] на полке бледные.
class ShelfGrab extends StatelessWidget {
  const ShelfGrab({
    super.key,
    required this.what,
    required this.size,
    required this.picture,
    required this.child,
    this.fade = true,
    this.lying = false,
    this.loose = false,
    this.delay = const Duration(milliseconds: 300),
  });

  /// Номера вещей, которые едут вместе.
  final Set<int> what;
  final Size size;
  final WidgetBuilder picture;
  final bool fade;
  final bool lying;
  final bool loose;
  final Duration delay;
  final Widget child;

  /// Цикл из многих книг едет уменьшенным, чтобы видеть, куда его ставят.
  static const _widest = 260.0;

  @override
  Widget build(BuildContext context) {
    final layer = context.dependOnInheritedWidgetOfExactType<_DragScope>()?.layer;
    if (layer == null) return child;
    final small = size * math.min(1, _widest / size.width);
    // Картинка над пальцем: лежащая книга низкая, она целиком выше, чтобы не закрыть черту.
    final drag = ShelfDrag(
      what: what,
      lying: lying,
      loose: loose,
      grip: Offset(small.width / 2, lying ? small.height + 16 : small.height * .8),
    );
    final progress = context.getInheritedWidgetOfExactType<CoverProgress>()?.done;
    return LongPressDraggable<ShelfDrag>(
      data: drag,
      delay: delay,
      hapticFeedbackOnStart: true,
      dragAnchorStrategy: (_, _, _) => drag.grip,
      onDragStarted: () => layer._start(drag),
      onDragUpdate: (d) => layer._follow(d.globalPosition),
      onDragCompleted: layer._end,
      onDraggableCanceled: (_, _) => layer._end(),
      feedback: Material(
        type: MaterialType.transparency,
        child: Transform.rotate(
          angle: -.04,
          child: SizedBox.fromSize(
            size: small,
            child: FittedBox(
              child: SizedBox.fromSize(
                size: size,
                child: CoverProgress(
                  done: progress ?? const {},
                  child: Builder(builder: (_) => picture(context)),
                ),
              ),
            ),
          ),
        ),
      ),
      child: !fade
          ? child
          : ValueListenableBuilder(
              valueListenable: layer._drag,
              child: child,
              builder: (_, now, child) => AnimatedOpacity(
                opacity: now != null && now.what.any(what.contains) ? .25 : 1,
                duration: const Duration(milliseconds: 120),
                child: child,
              ),
            ),
    );
  }
}

/// Новая вещь из шторки «Украсить»: тянуть на полку. Под пальцем едет [picture] размером [size].
class ShelfItemDraggable extends StatelessWidget {
  const ShelfItemDraggable({
    super.key,
    required this.item,
    required this.size,
    required this.picture,
    required this.child,
  });

  final ShelfItem item;
  final Size size;
  final Widget picture;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final grip = Offset(size.width / 2, size.height * .8);
    return LongPressDraggable<ShelfDrag>(
      data: ShelfDrag(item: item, loose: true, grip: grip),
      delay: const Duration(milliseconds: 150),
      dragAnchorStrategy: (_, _, _) => grip,
      feedback: Material(type: MaterialType.transparency, child: picture),
      child: child,
    );
  }
}
