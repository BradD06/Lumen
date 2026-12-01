import 'package:flutter/services.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/narration_sheets.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';
import 'voice_design_sheet.dart';

/// «Голоса»: сервер голоса (ссылка из его окна) и голос диктора для всех книг.
/// Озвученные заранее книги появятся здесь на этапе 8.
class VoicesScreen extends StatelessWidget {
  const VoicesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    return TabPage(
      title: 'Голоса',
      children: [
        _ServerCard(narration: n),
        _VoicesCard(narration: n),
      ],
    );
  }
}

class _ServerCard extends StatefulWidget {
  const _ServerCard({required this.narration});

  final NarrationController narration;

  @override
  State<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<_ServerCard> {
  final _field = TextEditingController();
  var _busy = false;
  VoiceError? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final input = _field.text.trim();
    if (input.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.narration.connect(input);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) _field.clear();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    _field.text = text;
    await _connect();
  }

  Future<void> _clearCache() async {
    setState(() => _busy = true);
    await widget.narration.clearVoiceCache();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Озвучка на устройстве стёрта: фразы придут с сервера заново')),
    );
  }

  Future<void> _check() async {
    setState(() => _busy = true);
    await widget.narration.refreshServer();
    if (mounted) setState(() => _busy = false);
  }

  static String _status(ServerState state) => switch (state) {
    ServerState.notSet => 'Не подключён',
    ServerState.connected => 'Подключён',
    ServerState.notResponding => 'Не отвечает',
    ServerState.noInternet => 'Нет интернета',
    ServerState.wrongKey => 'Ключ не подходит',
  };

  @override
  Widget build(BuildContext context) {
    final n = widget.narration;
    final link = n.serverLink;
    final problem = _error ?? n.serverError;
    return Glass(
      radius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Сервер голоса',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                _status(n.serverState),
                style: TextStyle(
                  fontSize: 13,
                  color: n.serverState == ServerState.connected
                      ? Graphite.text
                      : Graphite.textMuted,
                ),
              ),
            ],
          ),
          if (link != null)
            Text(
              link.baseUrl.host,
              style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
            ),
          if (link == null)
            const Text(
              'Голос Lumen читает книги нейроголосом с вашего сервера. Скопируйте ссылку с '
              'ключом из окна сервера и вставьте её сюда. Без сервера книги читает системный '
              'голос устройства.',
              style: TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
            ),
          TextField(
            controller: _field,
            enabled: !_busy,
            autocorrect: false,
            keyboardType: TextInputType.url,
            onSubmitted: (_) => _connect(),
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: link == null ? 'https://…/#key=…' : 'Новая ссылка сервера',
              hintStyle: const TextStyle(color: Graphite.textFaint),
              filled: true,
              fillColor: Graphite.glassFillStrong,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Graphite.glassBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Graphite.glassBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Graphite.text),
              ),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              AccentButton(
                label: _busy ? 'Проверяю…' : 'Подключить',
                onPressed: _busy ? null : _connect,
              ),
              QuietButton(label: 'Вставить ссылку', onPressed: _busy ? null : _paste),
              if (link != null) QuietButton(label: 'Проверить', onPressed: _busy ? null : _check),
              if (link != null)
                QuietButton(label: 'Очистить озвучку', onPressed: _busy ? null : _clearCache),
              if (link != null)
                QuietButton(
                  label: 'Отключить',
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() => _error = null);
                          n.disconnect();
                        },
                ),
            ],
          ),
          if (problem != null) ServerProblem(error: problem),
          if (n.startupError case final error?)
            Text(
              'Звук не запустился на этом устройстве: $error',
              style: const TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
            ),
          const Text(
            'Ключ хранится только в защищённом хранилище системы. «Очистить озвучку» стирает '
            'фразы, сохранённые на устройстве: нужно после обновления сервера.',
            style: TextStyle(fontSize: 12, color: Graphite.textFaint),
          ),
        ],
      ),
    );
  }
}

class _VoicesCard extends StatelessWidget {
  const _VoicesCard({required this.narration});

  final NarrationController narration;

  @override
  Widget build(BuildContext context) {
    final n = narration;
    final system = n.systemOnly || n.voices.isEmpty;
    return Glass(
      radius: 22,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 8, 18, 4),
            child: Text(
              'Голос диктора',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 0, 18, 6),
            child: Text(
              'Один диктор на всю книгу: персонажей он различает интонацией.',
              style: TextStyle(fontSize: 13, color: Graphite.textMuted),
            ),
          ),
          for (final voice in n.voices)
            _VoiceRow(
              title: voice.name,
              subtitle: voice.custom ? 'Свой голос, сделан по описанию' : 'Голос Lumen',
              selected: !system && voice.id == n.voiceId,
              onTap: () => n.chooseVoice(voice),
              onRemove: voice.custom ? () => _remove(context, voice) : null,
            ),
          _VoiceRow(
            title: 'Системный голос',
            subtitle: 'Голос устройства, без сервера',
            selected: system,
            onTap: n.voices.isEmpty ? null : n.useSystemVoice,
          ),
          if (n.serverLink != null)
            ListTile(
              key: const Key('create-voice'),
              leading: const Icon(Icons.add_rounded),
              title: const Text('Создать голос'),
              subtitle: const Text(
                'Опишите словами, каким он должен быть: сервер сделает три варианта',
                style: TextStyle(fontSize: 12, color: Graphite.textMuted),
              ),
              onTap: () => _create(context),
            ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final voice = await showVoiceDesign(context, narration);
    if (voice == null || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text('Голос «${voice.name}» готов и читает книги')));
  }

  Future<void> _remove(BuildContext context, VoiceInfo voice) async {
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
    final error = await narration.removeVoice(voice);
    if (!context.mounted) return;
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
}

class _VoiceRow extends StatelessWidget {
  const _VoiceRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    this.onTap,
    this.onRemove,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  /// Убрать голос: только у голосов, сделанных в приложении.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: selected,
    selectedColor: Graphite.text,
    title: Text(title),
    subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: Graphite.textMuted)),
    trailing: onRemove == null
        ? (selected ? const Icon(Icons.check, size: 18) : null)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) const Icon(Icons.check, size: 18),
              IconButton(
                tooltip: 'Убрать голос',
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
              ),
            ],
          ),
    onTap: onTap,
  );
}
