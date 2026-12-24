import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_controller.dart';
import '../narration/voice_preview.dart';
import '../reading/reader_controls.dart' show Segments;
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

/// Голоса сервера: сверху «Ваш рассказчик», ниже «Все · Недавние · Избранное» и список
/// с пластинками (нажатие — послушать) и сердечками.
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
              () {
                final voice = system
                    ? null
                    : n.voices.where((v) => v.id == n.voiceId).firstOrNull ?? n.voices.first;
                return _NarratorCard(
                  voice: voice,
                  playing: voice != null && preview.playing == voice.id,
                  loading: voice != null && preview.loading == voice.id,
                  onListen: () => preview.toggle(voice!),
                );
              }(),
            if (preview.error case final error?)
              Text(
                'Не прозвучал: ${error.detail.isNotEmpty ? error.detail : error.message}',
                style: TextStyle(fontSize: 13, color: Graphite.textMuted),
              ),
            if (n.voices.isNotEmpty)
              Segments<VoiceFilter>(
                big: true,
                values: [for (final f in VoiceFilter.values) (f, f.label)],
                value: _filter,
                onChanged: (f) => setState(() => _filter = f),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final voice in shown)
                  VoiceRow(
                    key: ValueKey('voice-${voice.id}'),
                    print: VoicePrint.of('${voice.id}|${voice.name}'),
                    title: voice.name,
                    subtitle: voiceNote(voice),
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
                      style: TextStyle(fontSize: 14, color: Graphite.textMuted),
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

/// «Ваш рассказчик»: кто читает книги, его пластинка и «Послушать».
class _NarratorCard extends StatelessWidget {
  const _NarratorCard({
    required this.voice,
    required this.playing,
    required this.loading,
    required this.onListen,
  });

  /// `null` — читает системный голос.
  final VoiceInfo? voice;
  final bool playing;
  final bool loading;
  final VoidCallback onListen;

  @override
  Widget build(BuildContext context) {
    final voice = this.voice;
    const height = 236.0;
    return Shade.over(
      Palette.dark,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Container(
          height: height,
          color: Graphite.art,
          child: Stack(
            children: [
              Positioned(
                right: -72,
                top: 0,
                child: VinylRecord(
                  print: voice == null
                      ? VoicePrint.system
                      : VoicePrint.of('${voice.id}|${voice.name}'),
                  size: height,
                  spinning: playing,
                ),
              ),
              Positioned(
                left: 20,
                top: 20,
                bottom: 20,
                right: 176,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ваш рассказчик',
                      maxLines: 1,
                      style: TextStyle(fontSize: 14, color: Palette.dark.textMuted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      voice?.name ?? 'Системный голос',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 25,
                        height: 1.12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: Text(
                        voice == null ? 'Голос устройства' : voiceNote(voice),
                        overflow: TextOverflow.fade,
                        style: TextStyle(fontSize: 14, height: 1.35, color: Palette.dark.textMuted),
                      ),
                    ),
                    if (voice != null)
                      FilledButton.icon(
                        onPressed: onListen,
                        style: FilledButton.styleFrom(
                          backgroundColor: Palette.dark.accent,
                          foregroundColor: Palette.dark.onAccent,
                          minimumSize: const Size(0, 46),
                          padding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontFamily: Graphite.font,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: _ListenGlyph(playing: playing, loading: loading, size: 22),
                        label: Text(playing || loading ? 'Остановить' : 'Послушать'),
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
}

/// Что сказать о голосе, если сервер его не описал.
String voiceNote(VoiceInfo voice) => voice.about.isNotEmpty
    ? voice.about
    : voice.custom
    ? 'Свой голос, сделан по описанию'
    : 'Голос Lumen';

/// Строка голоса: пластинка (нажатие — послушать), имя и подпись, сердечко.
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
                      style: TextStyle(fontSize: 13, color: Graphite.textMuted),
                    ),
                  ],
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Убрать голос',
                  onPressed: onRemove,
                  icon: Icon(Icons.delete_outline_rounded, color: Graphite.textMuted),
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
              child: Icon(Icons.add_rounded, size: 20, color: Graphite.text),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    'Создать голос по описанию',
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
        child: CircularProgressIndicator(strokeWidth: 2.2, color: Graphite.amber),
      );
    }
    return Icon(
      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      size: size,
      color: IconTheme.of(context).color,
    );
  }
}
