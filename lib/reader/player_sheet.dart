import 'dart:ui';

import 'package:lumen_player/lumen_player.dart' show SleepTimer;
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart' show ThickSlider;
import '../reading/reader_controls.dart';
import '../reading/reader_look.dart';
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
    this.onSeek,
    this.onChapter,
    this.look,
    this.chapterNotes = const [],
  });

  final NarrationView view;
  final NarrationActions actions;

  /// Названия глав по порядку.
  final List<String> chapters;

  /// Книга из каталога: подпись главы, которую ещё нельзя слушать («Не озвучена»),
  /// `null` — можно. Пусто — все главы доступны.
  final List<String?> chapterNotes;

  /// Открытая глава.
  final int chapter;

  /// Сколько главы прочитано, 0…1.
  final double progress;

  final ValueChanged<double>? onSeek;
  final ValueChanged<int>? onChapter;

  /// Вид текста — тот же, что в чтении страницами.
  final ReaderLook? look;
}

/// Чёрточка «потяни».
class _Grabber extends StatelessWidget {
  const _Grabber();

  @override
  Widget build(BuildContext context) => Container(
    width: 26,
    height: 3,
    decoration: BoxDecoration(
      color: Shade.of(context).hairlineBorder,
      borderRadius: BorderRadius.circular(2),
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
  PlayerTab? tab,
}) {
  if (tab != null) PlayerSheet.lastTab = tab;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Закрыть плеер',
    barrierColor: Shade.of(context).panelBarrier,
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
          // Шторка поверх страницы — в цветах её темы.
          builder: (context, _) {
            final d = data();
            return Shade.over(
              d.look?.theme.palette ?? Graphite.palette,
              child: PlayerSheet(data: d),
            );
          },
        ),
      ),
    ),
  );
}

/// Шторка плеера: матовое стекло снизу экрана, сквозь него размыто видна книга.
/// Сверху прогресс главы (кнопки плеера — на самом экране), ниже вкладки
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
    final muted = TextStyle(fontSize: 12, color: Shade.of(context).textFaint);
    return GestureDetector(
      onVerticalDragEnd: (e) {
        if ((e.primaryVelocity ?? 0) > 200) Navigator.of(context).maybePop();
      },
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Shade.of(context).panelFill,
              border: Border(top: BorderSide(color: Shade.of(context).islandBorder)),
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
      children: [for (final tab in PlayerTab.values) _pill(context, tab)],
    ),
  );

  Widget _pill(BuildContext context, PlayerTab tab) {
    final on = tab == selected;
    // Выбранная вкладка — песочная таблетка с тёмным текстом, остальные — серые
    // таблетки (макет в стиле Apple Music, Брэд, 02.12.2026).
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? Shade.of(context).accent : Shade.of(context).glassFill,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onSelect(tab),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Text(
              tab.label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? Shade.of(context).onAccent : Shade.of(context).text,
              ),
            ),
          ),
        ),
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
          Text(label, style: TextStyle(fontSize: 15, color: Shade.of(context).textMuted)),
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
    final children = _items(context);
    return inline
        ? Row(mainAxisSize: MainAxisSize.min, spacing: 2, children: children)
        : Wrap(alignment: alignment, spacing: 2, runSpacing: 4, children: children);
  }

  List<Widget> _items(BuildContext context) => [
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
                    style: TextStyle(fontSize: 14, color: Shade.of(context).textFaint),
                  ),
                ),
        ),
      ),
  ];
}

/// Белая толстая полоса громкости без кружка (Apple Music).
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
        child: Text(label, style: TextStyle(fontSize: 15, color: Shade.of(context).textMuted)),
      ),
      ThickSlider(value: value, label: label, onChanged: onChanged),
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
      if (view.heroes case final heroes?)
        _Row(
          label: 'Герои',
          onTap: actions.heroes,
          child: Text(
            '$heroes  ›',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15),
          ),
        ),
      // Восемь скоростей в одну строку под подписью.
      Padding(
        padding: EdgeInsets.only(top: 10, bottom: 6),
        child: Text('Скорость', style: TextStyle(fontSize: 15, color: Shade.of(context).textMuted)),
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
          activeThumbColor: Shade.of(context).onAccent,
          activeTrackColor: Shade.of(context).accent,
          inactiveThumbColor: Shade.of(context).textMuted,
          inactiveTrackColor: Shade.of(context).track,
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
      Text(
        'Под голосом диктора музыка звучит тише.',
        style: TextStyle(fontSize: 12, color: Shade.of(context).textFaint),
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
          final note = i < data.chapterNotes.length ? data.chapterNotes[i] : null;
          final row = InkWell(
            onTap: data.onChapter == null || note != null ? null : () => data.onChapter!(i),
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
                      color: here ? Shade.of(context).amber : Shade.of(context).textFaint,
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
                      color: here
                          ? Shade.of(context).text
                          : (note == null
                                ? Shade.of(context).textMuted
                                : Shade.of(context).textFaint),
                      fontWeight: here ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                // Глава из каталога, которую сервер ещё не озвучил: видна, но не открывается.
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      note,
                      style: TextStyle(fontSize: 13, color: Shade.of(context).textFaint),
                    ),
                  ),
              ],
            ),
          );
          return note == null ? row : Opacity(opacity: .55, child: row);
        },
      ),
    );
  }
}

class _TextTab extends StatefulWidget {
  const _TextTab({required this.data});

  final PlayerSheetData data;

  @override
  State<_TextTab> createState() => _TextTabState();
}

/// Вид текста: те же настройки, что в чтении страницами, по одной карточке.
class _TextTabState extends State<_TextTab> {
  static var _card = ReaderCard.type;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final look = data.look;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (look != null) ...[
          Segments<ReaderCard>(
            values: const [
              (ReaderCard.type, 'Шрифт'),
              (ReaderCard.theme, 'Тема'),
              (ReaderCard.width, 'Поля'),
            ],
            value: _card,
            onChanged: (c) => setState(() => _card = c),
          ),
          switch (_card) {
            ReaderCard.theme => ThemeCard(look: look),
            ReaderCard.width => WidthCard(look: look),
            _ => TypeCard(look: look),
          },
        ],
      ],
    );
  }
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
    final selected = switch (left) {
      null => view.fallingAsleep ? null : _off,
      Duration.zero => Duration.zero,
      _ => null,
    };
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
          null when view.fallingAsleep => 'Дочитываю фразу и плавно стихаю.',
          null => 'В выбранное время книга дочитает фразу и плавно стихнет.',
          Duration.zero => 'Пауза в конце этой главы.',
          final d => 'Пауза через ${d.inMinutes + 1} мин.',
        }, style: TextStyle(fontSize: 12, color: Shade.of(context).textFaint)),
      ],
    );
  }
}
