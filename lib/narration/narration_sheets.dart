import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'narration_controller.dart';
import 'narration_scope.dart';

/// Окно в стиле «Графит»: прозрачное стекло, заголовок, список.
Future<T?> _sheet<T>(BuildContext context, {required String title, required WidgetBuilder body}) =>
    showGlassDialog<T>(
      context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
          Flexible(child: body(context)),
        ],
      ),
    );

Widget _row({
  required String title,
  String? subtitle,
  bool selected = false,
  VoidCallback? onTap,
  Widget? trailing,
}) => ListTile(
  selected: selected,
  selectedColor: Graphite.text,
  selectedTileColor: Graphite.islandOn,
  title: Text(title),
  subtitle: subtitle == null
      ? null
      : Text(subtitle, style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
  trailing: trailing ?? (selected ? const Icon(Icons.check, size: 18) : null),
  onTap: onTap,
);

/// Голос диктора: голоса сервера и системный; если сервера нет или он молчит — почему.
Future<void> showVoicePicker(
  BuildContext context,
  NarrationController narration, {
  VoidCallback? openServer,
}) => _sheet<void>(
  context,
  title: 'Голос диктора',
  body: (context) => _VoiceList(openServer: openServer),
);

class _VoiceList extends StatelessWidget {
  const _VoiceList({this.openServer});

  final VoidCallback? openServer;

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final error = n.serverError ?? n.state.fallback;
    final awaiting = n.awaitingVoice != null;
    final system = n.systemOnly || (n.voices.isEmpty && !awaiting);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 10),
      children: [
        for (final voice in n.voices)
          _row(
            title: voice.name,
            subtitle: 'Голос Lumen с сервера',
            selected: !system && voice.id == n.voiceId,
            onTap: () {
              n.chooseVoice(voice);
              Navigator.of(context).pop();
            },
          ),
        if (n.voices.isEmpty && (awaiting || n.systemOnly))
          _row(
            title: 'Голос Lumen',
            subtitle: awaiting ? 'Жду ответа, начнёт сам' : 'Голос Lumen с сервера',
            selected: awaiting,
            onTap: () {
              n.useLumenVoice();
              Navigator.of(context).pop();
            },
          ),
        _row(
          title: 'Системный голос',
          subtitle: 'Голос устройства, работает без сервера',
          selected: system,
          onTap: n.voices.isEmpty && !awaiting
              ? null
              : () {
                  n.useSystemVoice();
                  Navigator.of(context).pop();
                },
        ),
        if (error != null) ServerProblem(error: error, ownServer: !n.onBuiltIn),
        if (n.serverLink == null || (error != null && !n.onBuiltIn))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Graphite.text,
                side: BorderSide(color: Graphite.glassBorder),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                openServer?.call();
              },
              child: Text(n.serverLink == null ? 'Подключить сервер голоса' : 'Сервер голоса'),
            ),
          ),
      ],
    );
  }
}

/// «Сервер не отвечает» / «Нет интернета» и что проверить.
class ServerProblem extends StatelessWidget {
  const ServerProblem({super.key, required this.error, this.ownServer = true});

  /// Сервер свой: есть что проверить самому. У голоса Lumen человек может только подождать.
  final bool ownServer;

  final VoiceError error;

  static List<String> checksFor(VoiceError error, {bool ownServer = true}) => switch (error.kind) {
    VoiceErrorKind.limit => const ['Подписка и подарочный ключ — в профиле'],
    VoiceErrorKind.paused => const [
      'Бесплатные часы и подписка на месте',
      'Голос Lumen продолжит сам, когда сервер включат',
    ],
    VoiceErrorKind.noInternet => const [
      'Wi-Fi или мобильная сеть включены',
      'Режим полёта выключен',
      'Голос Lumen вернётся сам, когда сеть появится',
    ],
    VoiceErrorKind.wrongKey when !ownServer => const ['Вход обновляется, нажмите «Слушать»'],
    VoiceErrorKind.wrongKey => const [
      'Скопируйте ссылку с ключом из окна сервера заново',
      'Вставьте её во вкладке «Голоса» целиком',
    ],
    VoiceErrorKind.blocked => const ['Если это ошибка, напишите нам: адрес есть в профиле'],
    VoiceErrorKind.starting => const [
      'Сервер просыпается после простоя, это пара минут',
      'Голос Lumen продолжит сам, когда сервер будет готов',
    ],
    VoiceErrorKind.slow => const [
      'Сервер на связи, фраза ещё озвучивается',
      'Если так с каждой фразой, выберите другой голос во вкладке «Голоса»',
    ],
    _ when !ownServer => const ['Голос Lumen продолжит сам, когда сервер ответит'],
    _ => const [
      'Сервер голоса запущен',
      'Устройство и сервер в одной сети или в Tailscale',
      'Адрес сервера не поменялся',
      'Голос Lumen продолжит сам, когда сервер ответит',
    ],
  };

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Graphite.glassFillStrong,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Graphite.glassBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Text(error.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        Text(
          error.message,
          style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
        ),
        for (final check in checksFor(error, ownServer: ownServer))
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 6, right: 8),
                child: SizedBox(
                  width: 5,
                  height: 5,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Graphite.textMuted, shape: BoxShape.circle),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  check,
                  style: TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

/// Герои книги: кого сервер нашёл, как книга их описывает и кого диктор уже умеет играть.
Future<void> showBookCast(BuildContext context) =>
    _sheet<void>(context, title: 'Герои книги', body: (context) => const _CastList());

/// Строка для вкладки «Голос»: как идут дела у героев открытой книги; `null` — нечего сказать.
String? castSummary(BookCast? cast) {
  if (cast == null) return null;
  if (!cast.enabled) return 'читает диктор';
  return switch (cast.state) {
    CastState.reading || CastState.needText => 'знакомлюсь…',
    CastState.voicing => 'диктор учится: ${cast.voiced}',
    CastState.failed => 'не получилось',
    CastState.ready when cast.characters.isEmpty => 'не нашлись',
    CastState.ready => '${cast.characters.length}, сыграно ${cast.voiced}',
  };
}

class _CastList extends StatelessWidget {
  const _CastList();

  @override
  Widget build(BuildContext context) {
    final n = NarrationScope.of(context);
    final cast = n.cast;
    final note = TextStyle(fontSize: 13, color: Graphite.textMuted);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 10),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(switch (cast?.state) {
            null => 'Сервер познакомится с героями один раз, когда нажмёте «Слушать».',
            CastState.reading || CastState.needText =>
              cast!.step.isEmpty ? 'Сервер читает книгу и ищет героев.' : '${cast.step}.',
            CastState.voicing =>
              '${cast!.step}. Пока не научился, реплики героя звучат как раньше.',
            CastState.failed => 'Не получилось: ${cast!.error ?? 'сервер не ответил'}.',
            CastState.ready =>
              cast!.enabled
                  ? 'Книгу читает один диктор, но героев он играет по-разному: как их описывает книга.'
                  : 'Играть героев выключено на сервере: реплики звучат как раньше.',
          }, style: note),
        ),
        if (cast?.state == CastState.failed) _row(title: 'Попробовать снова', onTap: n.retryCast),
        for (final c in cast?.characters ?? const <CastCharacter>[])
          _row(
            title: c.name,
            subtitle: [
              if (c.about.isNotEmpty) c.about,
              if (c.look.isNotEmpty) c.look,
              if (c.quote.isNotEmpty) '«${c.quote}»',
            ].join('\n'),
            trailing: c.voiced
                ? const Tooltip(
                    message: 'Диктор умеет его играть',
                    child: Icon(Icons.record_voice_over_outlined, size: 18),
                  )
                : null,
          ),
      ],
    );
  }
}
