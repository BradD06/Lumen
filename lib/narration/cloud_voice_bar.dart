import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';
import 'cloud_voice.dart';

/// Размер озвучки для подписи: «412 МБ», «1,3 ГБ».
String voiceSize(int bytes) {
  final megabytes = bytes / (1024 * 1024);
  if (megabytes < 1) return 'меньше 1 МБ';
  if (megabytes < 1000) return '${megabytes.round()} МБ';
  return '${(megabytes / 1024).toStringAsFixed(1).replaceAll('.', ',')} ГБ';
}

/// Озвучка книги скачивается из облака: сколько осталось или почему остановилось.
class CloudVoiceBar extends StatelessWidget {
  const CloudVoiceBar({super.key, required this.cloud, required this.book});

  final CloudVoice cloud;
  final String book;

  /// Есть что показать: книгу скачивают, и ещё не всё здесь.
  static bool shows(CloudVoice cloud, String book) =>
      _receiving(cloud, book) || cloud.following(book) && cloud.toDownload(book).isNotEmpty;

  static bool _receiving(CloudVoice cloud, String book) =>
      cloud.work?.book == book && !cloud.work!.sending;

  @override
  Widget build(BuildContext context) {
    final left = cloud.toDownload(book);
    final work = _receiving(cloud, book) ? cloud.work : null;
    final done = work?.bytes ?? 0;
    final size = left.where((c) => c.chapter == work?.chapter).firstOrNull?.bytes ?? 0;
    final total = left.fold(0, (sum, c) => sum + c.bytes);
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
                work == null ? 'Скачаю озвучку' : 'Скачиваю озвучку: глава ${work.chapter + 1}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
            if (size > 0) Text('${(done / size * 100).floor()}%', style: muted),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: size == 0 ? 0 : (done / size).clamp(0.0, 1.0),
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
        Text(
          cloud.problem ?? 'Осталось ${voiceSize(total - done)}. Скачанное уже можно слушать.',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
      ],
    );
  }
}
