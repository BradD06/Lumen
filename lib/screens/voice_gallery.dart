import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_controller.dart';
import '../narration/voice_preview.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';
import 'voice_art.dart';
import 'voice_design_sheet.dart';

/// Какие голоса показывать в списке.
enum VoiceFilter {
  all('Все'),
  recent('Недавние'),
  favorite('Избранное');

  const VoiceFilter(this.label);
  final String label;
}

/// Голоса сервера: крупные цветные карточки сверху, ниже «Все · Недавние · Избранное»
/// и список с шариками, сердечками и «Послушать».
class VoiceGallery extends StatefulWidget {
  const VoiceGallery({super.key, required this.narration, required this.preview});

  final NarrationController narration;
  final VoicePreview preview;

  @override
  State<VoiceGallery> createState() => _VoiceGalleryState();
}

class _VoiceGalleryState extends State<VoiceGallery> {
  var _filter = VoiceFilter.all;

  NarrationController get n => widget.narration;

  List<VoiceInfo> _shown() {
    final voices = n.voices;
    return switch (_filter) {
      VoiceFilter.all => voices,
      VoiceFilter.favorite => [
        for (final v in voices)
          if (n.favoriteVoices.contains(v.id)) v,
      ],
      VoiceFilter.recent => [for (final id in n.recentVoices) ...voices.where((v) => v.id == id)],
    };
  }

  Future<void> _create() async {
    await widget.preview.stop();
    if (!mounted) return;
    final voice = await showVoiceDesign(context, n);
    if (voice == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text('Голос «${voice.name}» готов и читает книги')));
  }

  Future<void> _remove(VoiceInfo voice) async {
    final sure = await showGlassDialog<bool>(
      context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(
              'Убрать голос «${voice.name}»?',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              voice.custom
                  ? 'Он пропадёт с сервера. Книги, которые он читал, продолжит другой голос.'
                  : 'Он пропадёт из списка голосов. Книги, которые он читал, продолжит другой '
                        'голос. Файл голоса останется на сервере в папке voices\\removed.',
              style: const TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
            ),
            Wrap(
              spacing: 10,
              children: [
                AccentButton(label: 'Убрать', onPressed: () => Navigator.of(context).pop(true)),
                QuietButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop(false)),
              ],
            ),
          ],
        ),
      ),
    );
    if (sure != true) return;
    final error = await n.removeVoice(voice);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? 'Голос «${voice.name}» убран'
              : (error.detail.isNotEmpty ? error.detail : error.message),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final awaiting = n.awaitingVoice != null;
    final system = n.systemOnly || (n.voices.isEmpty && !awaiting);
    final shown = _shown();
    final favorites = n.favoriteVoices;
    return ListenableBuilder(
      listenable: widget.preview,
      builder: (context, _) {
        final preview = widget.preview;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            if (n.voices.isNotEmpty)
              _Crate(
                voices: n.voices,
                current: system ? null : n.voiceId,
                preview: preview,
                onChoose: n.chooseVoice,
                onCreate: n.ownsVoices ? _create : null,
              ),
            if (preview.error case final error?)
              Text(
                'Не прозвучал: ${error.detail.isNotEmpty ? error.detail : error.message}',
                style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
              ),
            if (n.voices.isNotEmpty)
              _Segments(value: _filter, onChanged: (f) => setState(() => _filter = f)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final voice in shown)
                  VoiceRow(
                    key: ValueKey('voice-${voice.id}'),
                    print: VoicePrint.of('${voice.id}|${voice.name}'),
                    title: voice.name,
                    subtitle: voice.about.isNotEmpty
                        ? voice.about
                        : voice.custom
                        ? 'Свой голос, сделан по описанию'
                        : 'Голос Lumen',
                    selected: !system && voice.id == n.voiceId,
                    favorite: favorites.contains(voice.id),
                    playing: preview.playing == voice.id,
                    loading: preview.loading == voice.id,
                    onTap: () => n.chooseVoice(voice),
                    onListen: () => preview.toggle(voice),
                    onFavorite: () => n.toggleFavorite(voice.id),
                    onRemove: voice.removable && n.ownsVoices ? () => _remove(voice) : null,
                  ),
                if (shown.isEmpty && n.voices.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      _filter == VoiceFilter.favorite
                          ? 'Здесь будут голоса с сердечком.'
                          : 'Здесь будут голоса, которые вы выбирали диктором.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: Graphite.textMuted),
                    ),
                  ),
                if (_filter == VoiceFilter.all)
                  VoiceRow(
                    key: const ValueKey('voice-system'),
                    print: VoicePrint.system,
                    title: 'Системный голос',
                    subtitle: 'Голос устройства, без сервера',
                    selected: system,
                    onTap: n.voices.isEmpty && !awaiting ? null : n.useSystemVoice,
                  ),
                if (_filter == VoiceFilter.all && n.ownsVoices) _CreateRow(onTap: _create),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Пластинки в конвертах, в ряд вбок: конверт с именем, пластинка выглядывает справа.
/// Нажатие на пластинку — послушать (она крутится), на конверт — выбрать диктором.
/// Последняя — пустая пластинка «Создать голос».
class _Crate extends StatelessWidget {
  const _Crate({
    required this.voices,
    required this.current,
    required this.preview,
    required this.onChoose,
    required this.onCreate,
  });

  final List<VoiceInfo> voices;
  final String? current;
  final VoicePreview preview;
  final ValueChanged<VoiceInfo> onChoose;
  final VoidCallback? onCreate;

  static const sleeve = 150.0;

  @override
  Widget build(BuildContext context) {
    final count = voices.length + (onCreate == null ? 0 : 1);
    return SizedBox(
      height: sleeve + 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemBuilder: (context, i) {
          if (i == voices.length) {
            return _RecordInSleeve(
              key: const Key('create-voice-card'),
              print: VoicePrint.system,
              blank: true,
              title: 'Создать голос',
              subtitle: 'Опишите словами',
              onTap: onCreate!,
              onRecord: onCreate!,
            );
          }
          final voice = voices[i];
          return _RecordInSleeve(
            key: ValueKey('record-${voice.id}'),
            print: VoicePrint.of('${voice.id}|${voice.name}'),
            title: voice.name,
            subtitle: voice.about.isNotEmpty
                ? voice.about
                : voice.custom
                ? 'Свой голос'
                : 'Голос Lumen',
            current: voice.id == current,
            playing: preview.playing == voice.id,
            loading: preview.loading == voice.id,
            onTap: () => onChoose(voice),
            onRecord: () => preview.toggle(voice),
          );
        },
      ),
    );
  }
}

class _RecordInSleeve extends StatelessWidget {
  const _RecordInSleeve({
    super.key,
    required this.print,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.onRecord,
    this.current = false,
    this.playing = false,
    this.loading = false,
    this.blank = false,
  });

  final VoicePrint print;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback onRecord;
  final bool current;
  final bool playing;
  final bool loading;
  final bool blank;

  @override
  Widget build(BuildContext context) {
    const s = _Crate.sleeve;
    // Звучит или выбран диктором — пластинка выдвинута дальше.
    final out = playing || loading ? s * 0.62 : (current ? s * 0.5 : s * 0.4);
    return SizedBox(
      width: s + s * 0.62,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: s,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                  left: out,
                  top: s * 0.04,
                  child: Tooltip(
                    message: blank
                        ? 'Создать голос'
                        : (playing || loading ? 'Остановить' : 'Послушать'),
                    child: GestureDetector(
                      onTap: onRecord,
                      child: VinylRecord(
                        print: print,
                        size: s * 0.92,
                        spinning: playing,
                        blank: blank,
                        child: loading
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Graphite.amber,
                                ),
                              )
                            : blank
                            ? const Icon(Icons.add_rounded, size: 26, color: Graphite.text)
                            : null,
                      ),
                    ),
                  ),
                ),
                _Sleeve(size: s, print: print, current: current, blank: blank, onTap: onTap),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Graphite.textMuted),
          ),
        ],
      ),
    );
  }
}

/// Конверт пластинки: тёмный картон, на нём крупно отпечаток голоса; у диктора — белая рамка
/// и «Читает книги».
class _Sleeve extends StatelessWidget {
  const _Sleeve({
    required this.size,
    required this.print,
    required this.current,
    required this.blank,
    required this.onTap,
  });

  final double size;
  final VoicePrint print;
  final bool current;
  final bool blank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2C2C35), Color(0xFF17171D)],
        ),
        border: Border.all(
          color: current ? Graphite.text : Graphite.glassBorder,
          width: current ? 1.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x73000000), blurRadius: 18, offset: Offset(6, 8)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Stack(
            children: [
              if (blank)
                const Center(child: Icon(Icons.add_rounded, size: 44, color: Graphite.textMuted))
              else
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.all(size * 0.1),
                    child: VoicePrintArt(
                      print: print,
                      color: current ? const Color(0x47FFFFFF) : const Color(0x26FFFFFF),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(11),
                child: Text(
                  blank ? 'НОВЫЙ ГОЛОС' : (current ? 'ЧИТАЕТ КНИГИ' : 'LUMEN'),
                  style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w600,
                    color: current ? Graphite.text : Graphite.textFaint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// «Все · Недавние · Избранное»: стеклянная капсула, выбранное — светлее.
class _Segments extends StatelessWidget {
  const _Segments({required this.value, required this.onChanged});

  final VoiceFilter value;
  final ValueChanged<VoiceFilter> onChanged;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 24,
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final f in VoiceFilter.values)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(f),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: f == value ? Graphite.islandOn : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  f.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: f == value ? FontWeight.w600 : FontWeight.w500,
                    color: f == value ? Graphite.text : Graphite.islandOffText,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Строка голоса: шарик (нажатие — послушать), имя и подпись, сердечко.
class VoiceRow extends StatelessWidget {
  const VoiceRow({
    super.key,
    required this.print,
    required this.title,
    required this.subtitle,
    required this.selected,
    this.favorite = false,
    this.playing = false,
    this.loading = false,
    this.onTap,
    this.onListen,
    this.onFavorite,
    this.onRemove,
  });

  final VoicePrint print;
  final String title;
  final String subtitle;
  final bool selected;
  final bool favorite;
  final bool playing;
  final bool loading;
  final VoidCallback? onTap;
  final VoidCallback? onListen;
  final VoidCallback? onFavorite;

  /// Убрать голос: только у голосов, сделанных в приложении.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    Widget orb = VinylRecord(
      print: print,
      spinning: playing,
      child: loading ? _ListenGlyph(playing: false, loading: true, size: 22) : null,
    );
    if (onListen != null) {
      orb = Tooltip(
        message: playing ? 'Остановить' : 'Послушать',
        child: GestureDetector(onTap: onListen, child: orb),
      );
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            spacing: 14,
            children: [
              orb,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Row(
                      spacing: 6,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (selected) const Icon(Icons.check_rounded, size: 18),
                      ],
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Убрать голос',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded, color: Graphite.textMuted),
                ),
              if (onFavorite != null)
                IconButton(
                  tooltip: favorite ? 'Убрать из избранного' : 'В избранное',
                  onPressed: onFavorite,
                  icon: Icon(
                    favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: favorite ? Graphite.text : Graphite.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateRow extends StatelessWidget {
  const _CreateRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: InkWell(
      key: const Key('create-voice'),
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(
          spacing: 14,
          children: [
            VinylRecord(
              print: VoicePrint.system,
              blank: true,
              child: const Icon(Icons.add_rounded, size: 20, color: Graphite.text),
            ),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    'Создать голос',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Опишите словами: сервер сделает три варианта',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: Graphite.textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Играет — пауза, готовится — янтарное кольцо (ход работы), иначе — «играть».
class _ListenGlyph extends StatelessWidget {
  const _ListenGlyph({required this.playing, required this.loading, required this.size});

  final bool playing;
  final bool loading;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return SizedBox.square(
        dimension: size * 0.85,
        child: const CircularProgressIndicator(strokeWidth: 2.2, color: Graphite.amber),
      );
    }
    return Icon(
      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      size: size,
      color: Colors.white,
    );
  }
}
