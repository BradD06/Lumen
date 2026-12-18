import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Книга готовится к прослушиванию (первое открытие): сервер знакомится с героями, диктор
/// учится их играть. Полоса прогресса и что сервер делает сейчас; слушать пока нельзя.
class PreparingBar extends StatelessWidget {
  const PreparingBar({super.key, required this.cast});

  final BookCast cast;

  @override
  Widget build(BuildContext context) {
    final percent = (cast.progress * 100).round();
    final step = cast.step.isNotEmpty
        ? cast.step
        : cast.state == CastState.voicing
        ? 'Диктор учится играть героев'
        : 'Знакомлюсь с героями книги';
    const muted = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Готовлю книгу к прослушиванию',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            Text('$percent%', style: muted),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: cast.progress <= 0 ? null : cast.progress,
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        Text(
          '$step. Когда можно будет слушать, придёт уведомление.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
      ],
    );
  }
}
