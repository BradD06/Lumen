import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:lumen_player/lumen_player.dart' show SleepTimer;
import 'package:material_ui/material_ui.dart';

import '../theme/graphite.dart';
import 'narration_controls.dart';
import 'reading_panel.dart';

/// Что показывает шторка плеера; её строит экран книги заново при каждой перемене.
@immutable
class PlayerSheetData {
  const PlayerSheetData({
    required this.view,
    required this.actions,
    required this.chapters,
    required this.chapter,
    required this.progress,
    required this.vinyl,
    this.onSeek,
    this.onChapter,
    this.onVinyl,
  });

  final NarrationView view;
  final NarrationActions actions;

  /// Названия глав по порядку.
  final List<String> chapters;

  /// Открытая глава.
  final int chapter;

  /// Сколько главы прочитано, 0…1.
  final double progress;

  /// Сейчас вид «Пластинка».
  final bool vinyl;
  final ValueChanged<double>? onSeek;
  final ValueChanged<int>? onChapter;
  final ValueChanged<bool>? onVinyl;
}

/// Плеер внизу читалки (Брэд, 01.12.2026): узкая капсула из тонкого стекла:
/// −15 с, предыдущая глава, пауза, следующая глава, +15 с. Чёрточка сверху — потянуть
/// вверх (или нажать): открывается шторка со всем остальным. В виде «Текст» под
/// кнопками тонкая янтарная линия прогресса главы.
class PlayerCapsule extends StatelessWidget {
  const PlayerCapsule({
    super.key,
    required this.view,
    required this.actions,
    required this.onOpen,
    this.progress,
    this.onPreviousChapter,
    this.onNextChapter,
  });

  final NarrationView view;
  final NarrationActions actions;
  final VoidCallback onOpen;

  /// Соседние главы; `null` — кнопка погашена (первая или последняя глава).
  final VoidCallback? onPreviousChapter;
  final VoidCallback? onNextChapter;

  /// Прогресс главы; `null` — без линии (у пластинки он на кольце).
  final ValueListenable<double>? progress;

  /// Высота капсулы: с линией прогресса и без неё.
  static double heightOf({required bool line}) => line ? 100 : 86;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    return GestureDetector(
      // Потянуть капсулу вверх — шторка.
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -100) onOpen();
      },
      child: HairlineGlass(
        radius: 30,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Tooltip(
              message: 'Плеер и настройки',
              child: Semantics(
                button: true,
                label: 'Плеер и настройки',
                excludeSemantics: true,
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(8),
                  child: const SizedBox(width: 64, height: 20, child: Center(child: _Grabber())),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                PlayerButton(
                  label: 'Назад на 15 секунд',
                  onPressed: actions.back15,
                  child: const PlayerIcon(PlayerPaths.back15, size: 20),
                ),
                PlayerButton(
                  label: 'Предыдущая глава',
                  onPressed: onPreviousChapter,
                  child: const PlayerIcon(PlayerPaths.previous, size: 18, filled: true),
                ),
                PlayPauseButton(
                  playing: view.playing,
                  loading: view.loading,
                  onPressed: actions.playPause,
                  size: 48,
                ),
                PlayerButton(
                  label: 'Следующая глава',
                  onPressed: onNextChapter,
                  child: const PlayerIcon(PlayerPaths.next, size: 18, filled: true),
                ),
                PlayerButton(
                  label: 'Вперёд на 15 секунд',
                  onPressed: actions.forward15,
                  child: const PlayerIcon(PlayerPaths.forward15, size: 20),
                ),
              ],
            ),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: 230,
                  child: ValueListenableBuilder<double>(
                    valueListenable: progress,
                    builder: (context, value, _) => _Line(value: value),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Чёрточка «потяни».
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 3,
    decoration: BoxDecoration(
      color: Graphite.hairlineBorder,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// Тонкая янтарная линия прогресса.
class _Line extends StatelessWidget {
  const _Line({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1.5,
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Graphite.hairlineBorder),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0.0, 1.0),
          child: const ColoredBox(color: Graphite.amber),
        ),
      ],
    ),
  );
}

/// Вкладки шторки.
enum PlayerTab {
  voice('Голос'),
  music('Музыка'),
  chapters('Главы'),
  text('Текст'),
  sleep('Сон');

  const PlayerTab(this.label);
  final String label;
}

/// Открыть шторку плеера над читалкой. [changes] — когда перестроить, [data] — что показать.
Future<void> showPlayerSheet(
  BuildContext context, {
  required Listenable changes,
  required PlayerSheetData Function() data,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Закрыть плеер',
  barrierColor: const Color(0x4D000000),
  transitionDuration: const Duration(milliseconds: 320),
  transitionBuilder: (context, animation, _, child) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curve),
      child: child,
    );
  },
  pageBuilder: (context, _, _) => Align(
    alignment: Alignment.bottomCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListenableBuilder(
        listenable: changes,
        builder: (context, _) => PlayerSheet(data: data()),
      ),
    ),
  ),
);

/// Шторка плеера: матовое стекло снизу экрана, сквозь него размыто видна книга.
/// Сверху прогресс главы, под ним все кнопки плеера, ниже вкладки
/// «Голос · Музыка · Главы · Текст · Сон». Потянуть вниз — закрыть.
class PlayerSheet extends StatefulWidget {
  const PlayerSheet({super.key, required this.data});

  final PlayerSheetData data;

  /// Вкладка, открытая в прошлый раз: шторка открывается на ней же.
  static PlayerTab lastTab = PlayerTab.voice;

  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet> {
  late var _tab = PlayerSheet.lastTab;

  void _select(PlayerTab tab) {
    PlayerSheet.lastTab = tab;
    setState(() => _tab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data;
    final view = d.view;
    final a = d.actions;
    final bottom = MediaQuery.paddingOf(context).bottom;
    const muted = TextStyle(fontSize: 12, color: Graphite.textFaint);
    return GestureDetector(
      onVerticalDragEnd: (e) {
        if ((e.primaryVelocity ?? 0) > 200) Navigator.of(context).maybePop();
      },
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Graphite.panelFill,
              border: Border(top: BorderSide(color: Graphite.islandBorder)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x14FFFFFF), Color(0x00FFFFFF)],
                stops: [0, .3],
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 20 + bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Tooltip(
                        message: 'Закрыть',
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          borderRadius: BorderRadius.circular(8),
                          child: const SizedBox(
                            width: 64,
                            height: 28,
                            child: Center(child: _Grabber()),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    ReadingProgressBar(value: d.progress, onSeek: d.onSeek, label: 'Прочитано'),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            view.notice ?? 'Глава ${d.chapter + 1} из ${d.chapters.length}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        ),
                        Text('${(d.progress * 100).round()} %', style: muted),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 14,
                      children: [
                        PlayerButton(
                          label: 'Назад на 15 секунд',
                          onPressed: a.back15,
                          child: const PlayerIcon(PlayerPaths.back15),
                        ),
                        PlayerButton(
                          label: 'Предыдущая фраза',
                          onPressed: a.previousPhrase,
                          child: const PlayerIcon(PlayerPaths.previous, size: 18, filled: true),
                        ),
                        PlayPauseButton(
                          playing: view.playing,
                          loading: view.loading,
                          onPressed: a.playPause,
                          size: 58,
                          glass: true,
                        ),
                        PlayerButton(
                          label: 'Следующая фраза',
                          onPressed: a.nextPhrase,
                          child: const PlayerIcon(PlayerPaths.next, size: 18, filled: true),
                        ),
                        PlayerButton(
                          label: 'Вперёд на 15 секунд',
                          onPressed: a.forward15,
                          child: const PlayerIcon(PlayerPaths.forward15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _Tabs(selected: _tab, onSelect: _select),
                    const SizedBox(height: 8),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: switch (_tab) {
                        PlayerTab.voice => _VoiceTab(view: view, actions: a),
                        PlayerTab.music => _MusicTab(view: view, actions: a),
                        PlayerTab.chapters => _ChaptersTab(data: d),
                        PlayerTab.text => _TextTab(data: d),
                        PlayerTab.sleep => _SleepTab(view: view, actions: a),
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Вкладки словами; выбранная — в маленькой стеклянной таблетке.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.selected, required this.onSelect});

  final PlayerTab selected;
  final ValueChanged<PlayerTab> onSelect;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [for (final tab in PlayerTab.values) _pill(tab)],
    ),
  );

  Widget _pill(PlayerTab tab) {
    final on = tab == selected;
    final text = Text(
      tab.label,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: on ? Graphite.text : Graphite.textFaint,
      ),
    );
    const padding = EdgeInsets.symmetric(horizontal: 13, vertical: 7);
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: () => onSelect(tab),
        borderRadius: BorderRadius.circular(16),
        child: on
            ? HairlineGlass(radius: 16, padding: padding, child: text)
            : Padding(padding: padding, child: text),
      ),
    );
  }
}

/// Строка «подпись … значение».
class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child, this.onTap});

  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          Text(label, style: const TextStyle(fontSize: 15, color: Graphite.textMuted)),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: child),
          ),
        ],
      ),
    ),
  );
}

/// Выбор из нескольких: выбранное — в стеклянной таблетке, остальное просто текстом.
class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.label,
    this.onChanged,
    this.alignment = WrapAlignment.end,
    this.inline = false,
  });

  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T>? onChanged;
  final WrapAlignment alignment;

  /// Одной строкой, без переноса.
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final children = _items();
    return inline
        ? Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: children)
        : Wrap(alignment: alignment, spacing: 2, runSpacing: 4, children: children);
  }

  List<Widget> _items() => [
    for (final v in values)
      Semantics(
        button: true,
        selected: v == selected,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged!(v),
          borderRadius: BorderRadius.circular(14),
          child: v == selected
              ? HairlineGlass(
                  radius: 14,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: Text(
                    label(v),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  child: Text(
                    label(v),
                    style: const TextStyle(fontSize: 14, color: Graphite.textFaint),
                  ),
                ),
        ),
      ),
  ];
}

/// Тонкий белый ползунок громкости.
class _Volume extends StatelessWidget {
  const _Volume({required this.label, required this.value, this.onChanged});

  final String label;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(label, style: const TextStyle(fontSize: 15, color: Graphite.textMuted)),
      ),
      SliderTheme(
        data: const SliderThemeData(
          activeTrackColor: Graphite.text,
          inactiveTrackColor: Graphite.hairlineBorder,
          thumbColor: Graphite.text,
          overlayColor: Color(0x14FFFFFF),
          trackHeight: 2,
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
          padding: EdgeInsets.symmetric(vertical: 12),
        ),
        child: Semantics(
          label: label,
          child: Slider(value: value.clamp(0.0, 1.0), onChanged: onChanged),
        ),
      ),
    ],
  );
}

class _VoiceTab extends StatelessWidget {
  const _VoiceTab({required this.view, required this.actions});

  final NarrationView view;
  final NarrationActions actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Row(
        label: 'Диктор',
        onTap: actions.voice,
        child: Text(
          '${view.voiceName ?? 'Голос'}  ›',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15),
        ),
      ),
      // Восемь скоростей в одну строку под подписью.
      const Padding(
        padding: EdgeInsets.only(top: 10, bottom: 6),
        child: Text('Скорость', style: TextStyle(fontSize: 15, color: Graphite.textMuted)),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: _Choices<double>(
          values: NarrationView.speeds,
          selected: view.speed,
          label: NarrationView.speedLabel,
          onChanged: actions.speed,
          inline: true,
        ),
      ),
      _Volume(label: 'Громкость диктора', value: view.voiceVolume, onChanged: actions.voiceVolume),
    ],
  );
}

class _MusicTab extends StatelessWidget {
  const _MusicTab({required this.view, required this.actions});

  final NarrationView view;
  final NarrationActions actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Row(
        label: 'Музыка на фоне',
        onTap: actions.music == null ? null : () => actions.music!(!view.musicOn),
        child: Switch(
          value: view.musicOn,
          activeThumbColor: Graphite.onAccent,
          activeTrackColor: Graphite.accent,
          inactiveThumbColor: Graphite.textMuted,
          inactiveTrackColor: Graphite.track,
          onChanged: actions.music,
        ),
      ),
      _Row(
        label: 'Мелодия',
        child: _Choices<int>(
          values: [for (var i = 0; i < NarrationView.musicTracks.length; i++) i],
          selected: view.musicTrack,
          label: (i) => NarrationView.musicTracks[i],
          onChanged: actions.musicTrack,
        ),
      ),
      _Volume(
        label: 'Громкость музыки',
        value: view.musicVolume,
        onChanged: view.musicOn ? actions.musicVolume : null,
      ),
      const Text(
        'Под голосом диктора музыка звучит тише.',
        style: TextStyle(fontSize: 12, color: Graphite.textFaint),
      ),
    ],
  );
}

class _ChaptersTab extends StatelessWidget {
  const _ChaptersTab({required this.data});

  final PlayerSheetData data;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: (height * .32).clamp(140.0, 320.0)),
      child: ListView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        // Открытая глава видна сразу, даже в длинной книге.
        controller: ScrollController(
          initialScrollOffset: (data.chapter - 2).clamp(0, 1 << 20) * 44.0,
        ),
        itemExtent: 44,
        itemCount: data.chapters.length,
        itemBuilder: (context, i) {
          final here = i == data.chapter;
          return InkWell(
            onTap: data.onChapter == null ? null : () => data.onChapter!(i),
            borderRadius: BorderRadius.circular(10),
            child: Row(
              spacing: 14,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      color: here ? Graphite.amber : Graphite.textFaint,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    data.chapters[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color: here ? Graphite.text : Graphite.textMuted,
                      fontWeight: here ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TextTab extends StatelessWidget {
  const _TextTab({required this.data});

  final PlayerSheetData data;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Row(
        label: 'Вид',
        child: _Choices<bool>(
          values: const [false, true],
          selected: data.vinyl,
          label: (v) => v ? 'Пластинка' : 'Текст',
          onChanged: data.onVinyl,
        ),
      ),
      const Padding(
        padding: EdgeInsets.only(top: 4),
        child: Text(
          'Размер и шрифт текста появятся позже.',
          style: TextStyle(fontSize: 12, color: Graphite.textFaint),
        ),
      ),
    ],
  );
}

class _SleepTab extends StatelessWidget {
  const _SleepTab({required this.view, required this.actions});

  final NarrationView view;
  final NarrationActions actions;

  /// «Выключен» — `null`, «В конце главы» — ноль.
  static const _off = Duration(days: 1);

  @override
  Widget build(BuildContext context) {
    final left = view.sleepTimer;
    final choices = [_off, ...SleepTimer.choices, Duration.zero];
    // Идущий таймер не совпадает ни с одним пунктом: подсвечиваем только «выкл» и «глава».
    final selected = left == null ? _off : (left == Duration.zero ? Duration.zero : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: _Choices<Duration>(
            alignment: WrapAlignment.start,
            values: choices,
            selected: selected,
            label: (d) => switch (d) {
              _off => 'Выключен',
              Duration.zero => 'В конце главы',
              _ => '${d.inMinutes} мин',
            },
            onChanged: actions.sleep == null ? null : (d) => actions.sleep!(d == _off ? null : d),
          ),
        ),
        Text(switch (left) {
          null => 'Книга остановится сама в выбранное время.',
          Duration.zero => 'Пауза в конце этой главы.',
          final d => 'Пауза через ${d.inMinutes + 1} мин.',
        }, style: const TextStyle(fontSize: 12, color: Graphite.textFaint)),
      ],
    );
  }
}
