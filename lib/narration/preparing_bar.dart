import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';

/// Книга готовится к прослушиванию (один раз, после «Слушать»): сервер знакомится с героями,
/// диктор учится их играть. Полоса прогресса и что сервер делает сейчас.
class PreparingBar extends StatelessWidget {
  const PreparingBar({super.key, required this.cast});

  /// `null` — сервер ещё не ответил.
  final BookCast? cast;

  @override
  Widget build(BuildContext context) {
    final progress = cast?.progress ?? 0;
    final percent = (progress * 100).round();
    final said = cast?.step ?? '';
    final step = said.isNotEmpty
        ? said
        : cast?.state == CastState.voicing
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
            value: progress <= 0 ? null : progress,
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        Text(
          '$step. Это один раз для книги; когда будет готово, голос начнёт или придёт уведомление.',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
      ],
    );
  }
}
