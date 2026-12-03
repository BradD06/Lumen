import 'package:lumen_core/lumen_core.dart' show Book;
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../reader/narration_controls.dart' show PlayerPaths;
import '../screens/library_screen.dart' show openBookInLibrary;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'app_shell.dart' show TabSwitcher;
import 'island.dart' show IslandMetrics;
import 'tabs.dart';

/// Мини-плеер, как в Apple Music (Брэд, 02.12.2026): книга играет, пока ходишь по
/// разделам. На телефоне — стеклянная плашка над островом: обложка, книга и глава,
/// пауза и следующая фраза, снизу тонкая янтарная полоска главы. На широком окне он
/// стоит в одном ряду с островом (DESIGN.md): обложка, книга, глава и полоска,
/// «предыдущая фраза», белая пауза, «следующая фраза». На паузе вместо следующей
/// фразы — крестик: убрать книгу из плеера. Нажатие — открыть книгу.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.inline = false});

  /// Рядом с островом на широком окне.
  final bool inline;

  static const height = 62.0;

  /// Зазор между мини-плеером и островом.
  static const gap = 10.0;

  /// Ширина мини-плеера рядом с островом.
  static const inlineWidth = 420.0;

  /// С какой ширины окна мини-плеер стоит рядом с островом, а не над ним.
  static const besideFrom = 960.0;

  static bool besideIsland(BuildContext context) => MediaQuery.sizeOf(context).width >= besideFrom;

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final book = n.book;
    final text = n.text;
    if (book == null || text == null) return const SizedBox.shrink();
    final s = n.state;
    final chapter = book.chapters[n.chapterIndex];
    void open() {
      TabSwitcher.of(context)(AppTab.library);
      openBookInLibrary(book, n.chapterIndex);
    }

    final playing = s.playing;
    final pause = _MiniButton(
      label: playing ? 'Пауза' : 'Слушать',
      loading: playing && s.loading,
      white: inline,
      path: playing ? PlayerPaths.pause : PlayerPaths.play,
      onPressed: n.toggle,
    );
    // На паузе вместо «следующей фразы» — крестик.
    final last = playing
        ? _MiniButton(
            label: 'Следующая фраза',
            path: PlayerPaths.fastForward,
            onPressed: n.nextPhrase,
          )
        : _MiniButton(label: 'Закрыть', path: Icons24.close, line: true, onPressed: n.close);
    final bar = ValueListenableBuilder(
      valueListenable: n.live,
      builder: (context, live, _) => _Bar(value: text.progressAt(live.offset)),
    );
    final subtitle = s.waiting?.title ?? chapter.title;
    final Widget body;
    if (inline) {
      body = SizedBox(
        width: inlineWidth,
        height: IslandMetrics.height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
          child: Row(
            spacing: 10,
            children: [
              _Cover(book: book, height: 48),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(child: _title(book.title, 13)),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 130),
                          child: _subtitle(subtitle, 13),
                        ),
                      ],
                    ),
                    SizedBox(height: 4, child: bar),
                  ],
                ),
              ),
              _MiniButton(
                label: 'Предыдущая фраза',
                path: PlayerPaths.rewind,
                onPressed: n.previousPhrase,
              ),
              pause,
              last,
            ],
          ),
        ),
      );
    } else {
      body = SizedBox(
        height: height,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
              child: Row(
                spacing: 10,
                children: [
                  _Cover(book: book, height: 44),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [_title(book.title, 15), _subtitle(subtitle, 12)],
                    ),
                  ),
                  pause,
                  last,
                ],
              ),
            ),
            // Сколько главы прослушано — тонкая янтарная полоска по низу.
            Positioned(left: 50, right: 18, bottom: 0, height: 2, child: bar),
          ],
        ),
      );
    }
    final radius = inline ? IslandMetrics.height / 2 : 18.0;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Semantics(
        container: true,
        label: 'Мини-плеер',
        child: Glass(
          radius: radius,
          fill: Graphite.islandFill,
          border: Graphite.islandBorder,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: open, child: body),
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
  const _Cover({required this.book, required this.height});

  final Book book;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: height * .72,
    height: height,
    child: BookCover(book: book, radius: 6, titleSize: 5),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Graphite.track),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0.0, 1.0),
          child: const ColoredBox(color: Graphite.amber),
        ),
      ],
    ),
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

  /// Белый круг с тёмным значком (пауза рядом с островом).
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
              const IgnorePointer(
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
