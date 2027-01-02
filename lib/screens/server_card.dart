import 'package:flutter/services.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_controller.dart';
import '../narration/narration_sheets.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';

/// Сервер голоса в «Профиле и настройках» (Брэд, 21.12.2026: только там, не во вкладке
/// «Голоса»): переключатель между серверами, к которым уже подключались («Домашний»,
/// «Удалённый»), ссылка нового сервера из его окна, «Проверить», «Очистить озвучку».
/// При запуске приложение само подключается к серверу, выбранному последним.
class ServerCard extends StatefulWidget {
  const ServerCard({super.key, required this.narration});

  final NarrationController narration;

  @override
  State<ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<ServerCard> {
  final _field = TextEditingController();
  var _busy = false;

  /// Поле ссылки открыто, хотя серверы уже есть («Добавить сервер»).
  var _adding = false;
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
    if (error == null) {
      _field.clear();
      setState(() => _adding = false);
    }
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

  Future<void> _switch(SavedServer server) async {
    setState(() => _error = null);
    final n = widget.narration;
    await (server.link.isListener ? n.useBuiltIn() : n.switchTo(server));
  }

  Future<void> _remove(SavedServer server) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Убрать «${server.name}»?'),
        content: const Text(
          'Сервер пропадёт из списка. Чтобы вернуть его, понадобится ссылка с ключом '
          'из окна сервера.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Убрать')),
        ],
      ),
    );
    if (yes == true) await widget.narration.removeSaved(server);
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
    // Свой сервер; голос Lumen для всех — первая кнопка переключателя.
    final link = n.onBuiltIn ? null : n.serverLink;
    final saved = n.savedServers;
    final choices = [
      if (saved.isNotEmpty)
        if (n.builtIn case final builtIn?) SavedServer(name: 'Lumen', link: builtIn),
      ...saved,
    ];
    SavedServer? current = saved.isNotEmpty && n.onBuiltIn ? choices.first : null;
    for (final s in saved) {
      if (link != null && s.sameAs(link)) current = s;
    }
    final problem = _error ?? (n.serverChecking ? null : n.serverError ?? n.problem);
    // Список голосов мог прийти из копии: связь есть, а озвучка стоит.
    final stopped = problem?.kind == VoiceErrorKind.paused;
    // Серверы уже есть — поле ссылки только по «Добавить сервер», чтобы карточка была короче.
    final field = saved.isEmpty || _adding;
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
                n.serverChecking
                    ? 'Проверяю…'
                    : stopped
                    ? problem!.title
                    : _status(n.serverState),
                style: TextStyle(
                  fontSize: 13,
                  color: n.serverState == ServerState.connected && !stopped
                      ? Graphite.text
                      : Graphite.textMuted,
                ),
              ),
            ],
          ),
          if (saved.isNotEmpty)
            ServerSwitch(servers: choices, current: current, onSelect: _busy ? null : _switch),
          if (link != null && current == null)
            Text(link.baseUrl.host, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          if (link == null && !n.onBuiltIn)
            Text(
              'Голос Lumen читает книги нейроголосом с вашего сервера. Скопируйте ссылку с '
              'ключом из окна сервера и вставьте её сюда. Без сервера книги читает системный '
              'голос устройства.',
              style: TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
            ),
          if (field)
            TextField(
              autofocus: _adding,
              controller: _field,
              enabled: !_busy,
              autocorrect: false,
              keyboardType: TextInputType.url,
              onSubmitted: (_) => _connect(),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: saved.isEmpty ? 'https://…/#key=…' : 'Ссылка ещё одного сервера',
                hintStyle: TextStyle(color: Graphite.textFaint),
                filled: true,
                fillColor: Graphite.glassFillStrong,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Graphite.glassBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Graphite.glassBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Graphite.text),
                ),
              ),
            ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (field)
                AccentButton(
                  label: _busy ? 'Проверяю…' : 'Подключить',
                  onPressed: _busy ? null : _connect,
                ),
              if (field) QuietButton(label: 'Вставить ссылку', onPressed: _busy ? null : _paste),
              if (!field)
                QuietButton(
                  label: 'Добавить сервер',
                  onPressed: _busy ? null : () => setState(() => _adding = true),
                ),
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
              if (current != null && link != null)
                QuietButton(
                  label: 'Убрать из списка',
                  onPressed: _busy ? null : () => _remove(current!),
                ),
            ],
          ),
          if (problem != null) ServerProblem(error: problem, ownServer: !n.onBuiltIn),
          if (n.startupError case final error?)
            Text(
              'Звук не запустился на этом устройстве: $error',
              style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
            ),
          Text(
            'При запуске приложение само подключается к серверу, выбранному последним. '
            'Ключи хранятся только в защищённом хранилище системы. «Очистить озвучку» стирает '
            'фразы, сохранённые на устройстве: нужно после обновления сервера.',
            style: TextStyle(fontSize: 12, color: Graphite.textFaint),
          ),
        ],
      ),
    );
  }
}

/// Серверы, к которым подключались: нажатие переключает на сервер (имя и адрес).
class ServerSwitch extends StatelessWidget {
  const ServerSwitch({super.key, required this.servers, this.current, this.onSelect});

  final List<SavedServer> servers;
  final SavedServer? current;
  final ValueChanged<SavedServer>? onSelect;

  Widget _pill(SavedServer s) => _ServerPill(
    server: s,
    on: current != null && s.sameAs(current!.link),
    onTap: onSelect == null ? null : () => onSelect!(s),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Graphite.glassFill,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Graphite.glassBorder),
    ),
    // До трёх серверов — поровну в один ряд, как переключатель; больше — в несколько рядов.
    child: servers.length <= 3
        ? Row(spacing: 4, children: [for (final s in servers) Expanded(child: _pill(s))])
        : Wrap(spacing: 4, runSpacing: 4, children: [for (final s in servers) _pill(s)]),
  );
}

class _ServerPill extends StatelessWidget {
  const _ServerPill({required this.server, required this.on, this.onTap});

  final SavedServer server;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    label: server.name,
    child: GestureDetector(
      key: ValueKey('server-${server.baseUrl}'),
      behavior: HitTestBehavior.opaque,
      onTap: on ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Graphite.islandOn : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                server.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                  color: on ? Graphite.text : Graphite.islandOffText,
                ),
              ),
              Text(
                server.baseUrl.host,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: Graphite.textFaint),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
