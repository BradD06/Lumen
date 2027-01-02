import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'narration_controller.dart';
import 'narration_scope.dart';

/// Книга готовится к прослушиванию (один раз, с первого открытия): полоса прогресса и что
/// сервер делает сейчас.
class PreparingBar extends StatelessWidget {
  const PreparingBar({super.key, required this.preparation, this.waiting = false, this.onClose});

  final Preparation preparation;

  /// «Слушать» уже нажали: голос ждёт книгу.
  final bool waiting;

  /// Крестик, который прячет полосу; `null` — без него.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final (:share, :step) = preparation;
    final muted = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Книга готовится',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            Text('${(share * 100).floor()} %', style: muted),
            if (onClose != null)
              Semantics(
                button: true,
                label: 'Скрыть',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 0, 2),
                    child: Icon(Icons.close_rounded, size: 18, color: Graphite.textMuted),
                  ),
                ),
              ),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: share <= 0 ? null : share,
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        Text(
          waiting
              ? 'Голос начнёт сам. Не хотите ждать — нажмите «Слушать» ещё раз.'
              : '$step. Это один раз для книги, потом придёт уведомление.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
      ],
    );
  }
}

/// Та же полоса стеклянной карточкой поверх открытой книги [bookId]. Её можно скрыть.
class PreparingCard extends StatefulWidget {
  const PreparingCard({super.key, required this.bookId});

  final String bookId;

  @override
  State<PreparingCard> createState() => _PreparingCardState();
}

class _PreparingCardState extends State<PreparingCard> {
  var _hidden = false;

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final preparation = n.preparation(widget.bookId);
    final waiting = n.waitsForBook(widget.bookId);
    // Нажали «Слушать», а голос молчит: причину видно, даже если полосу скрывали.
    final shown = preparation != null && (!_hidden || waiting);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      child: !shown
          ? const SizedBox.shrink()
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Glass(
                radius: 18,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: PreparingBar(
                  preparation: preparation,
                  waiting: waiting,
                  onClose: waiting ? null : () => setState(() => _hidden = true),
                ),
              ),
            ),
    );
  }
}
