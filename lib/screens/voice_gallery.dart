import 'dart:math' as math;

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
            const Text(
              'Он пропадёт с сервера. Книги, которые он читал, продолжит другой голос.',
              style: TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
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
    final system = n.systemOnly || n.voices.isEmpty;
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
              _Featured(
                voices: n.voices,
                current: system ? null : n.voiceId,
                preview: preview,
                onChoose: n.chooseVoice,
                onCreate: n.serverLink == null ? null : _create,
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
                    colors: VoiceColors.of('${voice.id}|${voice.name}'),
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
                    onRemove: voice.custom ? () => _remove(voice) : null,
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
                    colors: VoiceColors.system,
                    title: 'Системный голос',
                    subtitle: 'Голос устройства, без сервера',
                    selected: system,
                    onTap: n.voices.isEmpty ? null : n.useSystemVoice,
                  ),
                if (_filter == VoiceFilter.all && n.serverLink != null) _CreateRow(onTap: _create),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Крупные карточки голосов в ряд, листаются вбок; последняя — «Создать голос».
class _Featured extends StatelessWidget {
  const _Featured({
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

  @override
  Widget build(BuildContext context) {
    final width = math.min(260.0, MediaQuery.sizeOf(context).width * 0.66);
    final count = voices.length + (onCreate == null ? 0 : 1);
    return SizedBox(
      height: 200,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          if (i == voices.length) return _CreateCard(width: width, onTap: onCreate!);
          final voice = voices[i];
          return _VoiceCard(
            width: width,
            voice: voice,
            selected: voice.id == current,
            playing: preview.playing == voice.id,
            loading: preview.loading == voice.id,
            onTap: () => onChoose(voice),
            onListen: () => preview.toggle(voice),
          );
        },
      ),
    );
  }
}

class _VoiceCard extends StatelessWidget {
  const _VoiceCard({
    required this.width,
    required this.voice,
    required this.selected,
    required this.playing,
    required this.loading,
    required this.onTap,
    required this.onListen,
  });

  final double width;
  final VoiceInfo voice;
  final bool selected;
  final bool playing;
  final bool loading;
  final VoidCallback onTap;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    final about = voice.about.isNotEmpty
        ? voice.about
        : voice.custom
        ? 'Свой голос'
        : 'Голос Lumen';
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: selected ? Graphite.text : Graphite.glassBorder,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: const [
            BoxShadow(color: Graphite.glassShadow, blurRadius: 24, offset: Offset(0, 10)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: Stack(
            fit: StackFit.expand,
            children: [
              VoiceArt(colors: VoiceColors.of('${voice.id}|${voice.name}')),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x8C000000)],
                    stops: [0.35, 1],
                  ),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (selected) const _Pill(label: 'Читает книги'),
                            const Spacer(),
                            _ListenButton(
                              playing: playing,
                              loading: loading,
                              onPressed: onListen,
                              size: 44,
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          voice.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          about,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.3,
                            color: Color(0xD9FFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateCard extends StatelessWidget {
  const _CreateCard({required this.width, required this.onTap});

  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width * 0.8,
    child: Glass(
      radius: 26,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('create-voice-card'),
          borderRadius: BorderRadius.circular(26),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 10,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Graphite.glassFillStrong,
                  foregroundColor: Graphite.text,
                  child: Icon(Icons.add_rounded, size: 26),
                ),
                Text(
                  'Создать голос',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                Text(
                  'Опишите словами, каким он должен быть',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, height: 1.3, color: Graphite.textMuted),
                ),
              ],
            ),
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
    required this.colors,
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

  final VoiceColors colors;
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
    Widget orb = VoiceOrb(
      colors: colors,
      child: playing || loading ? _ListenGlyph(playing: playing, loading: loading, size: 22) : null,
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
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        child: Row(
          spacing: 14,
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: Graphite.glassFillStrong,
              foregroundColor: Graphite.text,
              child: Icon(Icons.add_rounded, size: 26),
            ),
            Expanded(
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

class _Pill extends StatelessWidget {
  const _Pill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0x52000000),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: const Color(0x33FFFFFF)),
    ),
    child: Text(
      label,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
    ),
  );
}

/// Кнопка «Послушать» на карточке: тёмное стекло, белый значок.
class _ListenButton extends StatelessWidget {
  const _ListenButton({
    required this.playing,
    required this.loading,
    required this.onPressed,
    required this.size,
  });

  final bool playing;
  final bool loading;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: playing || loading ? 'Остановить' : 'Послушать',
    child: Material(
      color: const Color(0x52000000),
      shape: const CircleBorder(side: BorderSide(color: Color(0x33FFFFFF))),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: _ListenGlyph(playing: playing, loading: loading, size: size * 0.5),
          ),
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
