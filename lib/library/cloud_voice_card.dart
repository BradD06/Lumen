import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_sync/lumen_sync.dart' show CloudChapter;
import 'package:material_ui/material_ui.dart';

import '../narration/cloud_voice.dart';
import '../narration/cloud_voice_bar.dart';
import '../narration/narration_controller.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'voice_ahead.dart' show chaptersCount;
import 'widgets.dart';

/// Озвучка книги в облаке: скачать сделанную на другом устройстве, сохранить свою, убрать.
class CloudVoiceCard extends StatelessWidget {
  const CloudVoiceCard({
    super.key,
    required this.narration,
    required this.book,
    this.unsaved = const [],
  });

  final NarrationController narration;
  final Book book;

  /// Главы, озвученные на этом устройстве, которых в облаке нет.
  final List<int> unsaved;

  static bool shows(CloudVoice cloud, String book, List<int> unsaved) =>
      cloud.signedIn && (cloud.cloudOf(book).isNotEmpty || unsaved.isNotEmpty) ||
      CloudVoiceBar.shows(cloud, book);

  static String _amount(List<CloudChapter> chapters) =>
      '${chaptersCount(chapters.length)}, '
      '${voiceSize(chapters.fold(0, (sum, c) => sum + c.bytes))}';

  Future<void> _remove(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Убрать озвучку из облака?',
      text:
          'Место в облаке освободится. Где озвучка «${book.title}» уже скачана, она останется, '
          'а другие устройства скачать её больше не смогут.',
      action: 'Убрать',
    );
    if (ok) await narration.cloudVoice.removeFromCloud(book.id);
  }

  @override
  Widget build(BuildContext context) {
    final cloud = narration.cloudVoice;
    final stored = cloud.cloudOf(book.id);
    final fresh = cloud.toDownload(book.id);
    final busy = CloudVoiceBar.shows(cloud, book.id);
    final sending = cloud.work?.book == book.id && cloud.work!.sending;
    final (title, text) = sending
        ? (
            'Сохраняю озвучку в облако',
            'Глава ${cloud.work!.chapter + 1}. Потом её смогут скачать другие ваши устройства.',
          )
        : fresh.isNotEmpty
        ? (
            'Озвучено на другом устройстве',
            '${_amount(fresh)}. Скачанное играет без интернета и сервера.',
          )
        : stored.isNotEmpty
        ? ('Озвучка в облаке', '${_amount(stored)}. Её могут скачать другие ваши устройства.')
        : (
            'Озвучка только на этом устройстве',
            'Сохраните её в облако, чтобы слушать на других ваших устройствах.',
          );
    final buttons = [
      if (busy)
        QuietButton(label: 'Остановить', onPressed: () => cloud.stopDownload(book.id))
      else if (fresh.isNotEmpty)
        AccentButton(label: 'Скачать', onPressed: () => narration.downloadVoiced(book.id)),
      if (!sending && unsaved.isNotEmpty)
        QuietButton(
          label: 'Сохранить в облако',
          onPressed: () => narration.saveToCloud(book, unsaved),
        ),
      if (!busy && !sending && stored.isNotEmpty)
        QuietButton(label: 'Убрать из облака', onPressed: () => _remove(context)),
    ];
    return Glass(
      radius: 22,
      blur: 0,
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          if (busy)
            CloudVoiceBar(cloud: cloud, book: book.id)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(
                  cloud.problem == null ? text : '$text\n${cloud.problem}.',
                  style: TextStyle(fontSize: 14, height: 1.35, color: Graphite.textMuted),
                ),
              ],
            ),
          if (buttons.isNotEmpty) Wrap(spacing: 10, runSpacing: 10, children: buttons),
        ],
      ),
    );
  }
}
