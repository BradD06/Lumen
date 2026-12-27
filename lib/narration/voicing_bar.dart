import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';
import 'book_voicing.dart';

/// Главы озвучиваются заранее: сколько готово и сколько примерно осталось, или почему
/// остановилось.
class VoicingBar extends StatelessWidget {
  const VoicingBar({super.key, required this.jobs});

  /// Просьбы одной книги, которые ещё не закончились; хотя бы одна.
  final List<VoicingJob> jobs;

  @override
  Widget build(BuildContext context) {
    final total = jobs.fold(0, (sum, j) => sum + j.total);
    final voiced = jobs.fold(0, (sum, j) => sum + j.voiced);
    final progress = total == 0 ? 0.0 : (voiced / total).clamp(0.0, 1.0);
    final stopped = jobs.where((j) => j.state == VoicingState.stopped).firstOrNull;
    final muted = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                stopped == null ? 'Озвучиваю заранее' : 'Озвучка остановилась',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            Text('${(progress * 100).floor()}%', style: muted),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        Text(
          stopped?.stopped ?? _now(jobs),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
      ],
    );
  }

  static String _now(List<VoicingJob> jobs) {
    final job = jobs.first;
    if (job.waiting.isNotEmpty) return '${job.waiting}. Продолжу сам.';
    if (job.onDevice) return 'Озвучивается, пока приложение открыто.';
    // У нескольких просьб одной книги дольше всех ждать последнюю.
    final left = jobs.map((j) => j.left).nonNulls.fold(Duration.zero, (a, b) => a > b ? a : b);
    if (left == Duration.zero) return 'Приложение можно закрыть, пришлю уведомление.';
    return 'Осталось примерно ${spokenLength(left)}. Приложение можно закрыть.';
  }
}

/// «6 ч 20 мин», «45 мин», «меньше минуты».
String spokenLength(Duration length) {
  final minutes = (length.inSeconds / 60).round();
  if (minutes < 1) return 'меньше минуты';
  final hours = minutes ~/ 60, rest = minutes % 60;
  return [if (hours > 0) '$hours ч', if (rest > 0) '$rest мин'].join(' ');
}
