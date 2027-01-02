import 'package:lumen_core/lumen_core.dart' show Book, ReadingProgress;
import 'package:material_ui/material_ui.dart';

import '../catalog/catalog_shelf.dart';
import '../library/book_cover.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../reader/narration_controls.dart' show PlayerPaths;
import '../reader/voice_problem.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'app_navigator.dart';

/// Мини-плеер, как в Apple Music (Брэд, 02.12.2026): книга играет, пока ходишь по
/// разделам. Стеклянная плашка над островом на любой ширине окна (Брэд, 06.12.2026):
/// обложка (закладка на ней показывает место в книге), книга и глава, пауза и следующая
/// фраза. На широком окне добавлены «предыдущая фраза» и пауза в цвет акцента. На паузе вместо
/// следующей фразы — крестик: убрать книгу из плеера. Нажатие — открыть книгу. Голос молчит —
/// плашка вырастает, и под кнопками целиком написано почему (Брэд, 02.01.2027).
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  static const height = 62.0;

  /// Сколько места под списком добавить, пока в плеере написана причина.
  static const problemRoom = 84.0;

  /// Зазор между мини-плеером и островом.
  static const gap = 10.0;

  /// С какой ширины окна у мини-плеера кнопки, как у широкого плеера.
  static const wideFrom = 960.0;

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final book = n.book;
    final text = n.text;
    if (book == null || text == null) return const SizedBox.shrink();
    final wide = MediaQuery.sizeOf(context).width >= wideFrom;
    final s = n.state;
    final chapter = book.chapters[n.chapterIndex];
    // Отрывок из каталога: у него страница книги, а не читалка.
    void open() => CatalogShelf.isSample(book)
        ? openCatalogBook(book.catalog!.id)
        : openBook(book, n.chapterIndex);

    final playing = s.playing;
    // На паузе вместо «следующей фразы» — крестик.
    final last = playing
        ? _MiniButton(
            label: 'Следующая фраза',
            path: PlayerPaths.fastForward,
            onPressed: n.nextPhrase,
          )
        : _MiniButton(label: 'Закрыть', path: Icons24.close, line: true, onPressed: n.close);
    // Сколько книги прослушано — видно по закладке на обложке.
    final chars = [for (final c in book.chapters) c.text.length];
    final cover = ValueListenableBuilder(
      valueListenable: n.live,
      builder: (context, live, _) => _Cover(
        book: book,
        height: 48,
        done: ReadingProgress.empty
            .withChapter(n.chapterIndex, text.progressAt(live.offset))
            .ofBook(chars),
      ),
    );
    final subtitle = n.preparing(book.id) && !s.playing
        ? 'Книга готовится'
        : n.waitingText ?? n.problem?.title ?? chapter.title;
    final why = n.problemText;
    final body = SizedBox(
      height: height,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
            child: Row(
              spacing: 10,
              children: [
                cover,
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [_title(book.title, 15), _subtitle(subtitle, 12)],
                  ),
                ),
                if (wide)
                  _MiniButton(
                    label: 'Предыдущая фраза',
                    path: PlayerPaths.rewind,
                    onPressed: n.previousPhrase,
                  ),
                _MiniButton(
                  label: playing ? 'Пауза' : 'Слушать',
                  loading: playing && s.loading,
                  white: wide,
                  path: playing ? PlayerPaths.pause : PlayerPaths.play,
                  onPressed: n.toggle,
                ),
                last,
              ],
            ),
          ),
        ],
      ),
    );
    const radius = height / 2;
    final withWhy = AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: why == null
          ? body
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                body,
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
                  child: VoiceProblemText(why),
                ),
              ],
            ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Semantics(
        container: true,
        label: 'Мини-плеер',
        child: Glass(
          radius: radius,
          fill: Graphite.islandFill,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: open,
              child: withWhy,
            ),
          ),
        ),
      ),
    );
  }

  static Widget _title(String text, double size) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: size, fontWeight: FontWeight.w600),
  );

  static Widget _subtitle(String text, double size) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: size, color: Graphite.textMuted),
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.book, required this.height, required this.done});

  final Book book;
  final double height;
  final double done;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: height * 2 / 3,
    height: height,
    child: BookCover(book: book, radius: 7, titleSize: 5, done: done),
  );
}

class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.label,
    required this.path,
    required this.onPressed,
    this.white = false,
    this.line = false,
    this.loading = false,
  });

  final String label;
  final String path;
  final VoidCallback onPressed;

  /// Песочный круг с тёмным значком (пауза рядом с островом).
  final bool white;

  /// Значок линией (крестик), а не заливкой.
  final bool line;
  final bool loading;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Material(
              color: white ? Graphite.accent : Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onPressed,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: LineIcon(
                      path,
                      size: line ? 20 : 22,
                      color: white ? Graphite.onAccent : Graphite.text,
                      filled: !line,
                    ),
                  ),
                ),
              ),
            ),
            if (loading)
              IgnorePointer(
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Graphite.amber),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
