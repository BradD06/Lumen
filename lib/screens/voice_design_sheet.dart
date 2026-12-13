import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:lumen_voice/lumen_voice.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../library/widgets.dart' show confirm;
import '../narration/narration_controller.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tab_page.dart';

/// «Создать голос»: описать голос словами, послушать три варианта с сервера и оставить
/// понравившийся. Возвращает голос, который стал диктором, или `null`.
Future<VoiceInfo?> showVoiceDesign(BuildContext context, NarrationController narration) =>
    showGlassDialog<VoiceInfo>(
      context,
      maxWidth: 520,
      maxHeight: 680,
      builder: (context) => VoiceDesignFlow(narration: narration),
    );

/// Подсказки к описанию: нажатие дописывает слово в описание.
/// Шаблон описания (Брэд, 08.12.2026): строки по порядку, каждую можно поправить под себя.
/// Уже как есть он даёт спокойного рассказчика для аудиокниг.
const designTemplate =
    'Пол и возраст: мужчина, около 45 лет.\n'
    'Тембр: низкий, бархатный, с лёгкой хрипотцой.\n'
    'Темп: неторопливый, с паузами между фразами.\n'
    'Манера: спокойный рассказчик, тёплый и уверенный, без театральности.\n'
    'Для чего: аудиокниги, фантастика и приключения.\n'
    'Звук: чистая студийная запись, без эха и шума.';

const designHints = [
  'мужской',
  'женский',
  'молодой',
  'около 40 лет',
  'пожилой',
  'низкий',
  'бархатный',
  'звонкий',
  'с хрипотцой',
  'спокойный',
  'тёплый',
  'драматичный',
  'живой',
  'неторопливый',
];

/// Что видно в окне сейчас.
enum _Stage { loading, unavailable, form, job }

class VoiceDesignFlow extends StatefulWidget {
  const VoiceDesignFlow({super.key, required this.narration, this.server, this.pollEvery});

  final NarrationController narration;

  /// Сервер голоса; по умолчанию — подключённый в [narration] (в тестах — свой).
  final VoiceServer? server;

  /// Как часто спрашивать сервер, готовы ли варианты (в тестах — быстрее).
  final Duration? pollEvery;

  @override
  State<VoiceDesignFlow> createState() => _VoiceDesignFlowState();
}

class _VoiceDesignFlowState extends State<VoiceDesignFlow> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  var _stage = _Stage.loading;
  DesignInfo? _info;
  DesignJob? _job;
  VoiceError? _error;
  var _attempt = 0;
  var _sending = false;
  int? _chosen;
  int? _playing;
  Timer? _poll;
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _playerStates;

  VoiceServer? get _server => widget.server ?? widget.narration.voiceServer;

  @override
  void initState() {
    super.initState();
    _description.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _playerStates?.cancel();
    _player?.dispose();
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final server = _server;
    if (server == null) {
      setState(() => _stage = _Stage.unavailable);
      return;
    }
    try {
      final info = await server.designInfo();
      if (!mounted) return;
      final job = info.job;
      setState(() {
        _info = info;
        if (!info.available) {
          _stage = _Stage.unavailable;
        } else if (job != null && job.state != DesignState.failed) {
          // Окно закрывали, пока сервер работал: продолжаем с того же места.
          _job = job;
          _description.text = job.description;
          _stage = _Stage.job;
        } else {
          _stage = _Stage.form;
        }
      });
      if (job != null && job.busy && info.available) _watch();
    } on VoiceError catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _stage = _Stage.unavailable;
      });
    }
  }

  Future<void> _start() async {
    final server = _server;
    final description = _description.text.trim();
    if (server == null || description.length < 3) return;
    await _stopPlaying();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final job = await server.startDesign(description, attempt: _attempt);
      if (!mounted) return;
      setState(() {
        _job = job;
        _chosen = null;
        _stage = _Stage.job;
      });
      _watch();
    } on VoiceError catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _watch() {
    _poll?.cancel();
    _poll = Timer.periodic(widget.pollEvery ?? const Duration(seconds: 3), (_) => _check());
  }

  Future<void> _check() async {
    final server = _server;
    final job = _job;
    if (server == null || job == null) return;
    try {
      final fresh = await server.designStatus(job.id);
      if (!mounted) return;
      setState(() {
        _job = fresh;
        _error = null;
      });
      if (!fresh.busy) _poll?.cancel();
    } on VoiceError catch (error) {
      // Связь моргнула: продолжаем спрашивать, но показываем, что ждём.
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _more() async {
    _attempt++;
    await _start();
  }

  Future<void> _edit() async {
    await _stopPlaying();
    _poll?.cancel();
    setState(() {
      _job = null;
      _chosen = null;
      _error = null;
      _stage = _Stage.form;
    });
  }

  Future<void> _play(int variant) async {
    final server = _server;
    final job = _job;
    if (server == null || job == null) return;
    if (_playing == variant) {
      await _stopPlaying();
      return;
    }
    // Книга не должна звучать поверх образца.
    if (widget.narration.state.playing) widget.narration.pause();
    setState(() {
      _playing = variant;
      _chosen = variant;
    });
    try {
      final sound = await server.designVariant(job.id, variant);
      final folder = await getTemporaryDirectory();
      final file = File('${folder.path}${Platform.pathSeparator}voice_design_$variant.wav');
      await file.writeAsBytes(sound, flush: true);
      if (!mounted || _playing != variant) return;
      final player = _player ??= AudioPlayer();
      await player.setFilePath(file.path);
      _playerStates?.cancel();
      _playerStates = player.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed && mounted) {
          setState(() => _playing = null);
        }
      });
      unawaited(player.play());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _playing = null;
        _error = error is VoiceError
            ? error
            : VoiceError(VoiceErrorKind.noSound, detail: error.toString());
      });
    }
  }

  Future<void> _stopPlaying() async {
    _playerStates?.cancel();
    _playerStates = null;
    await _player?.stop();
    if (mounted) setState(() => _playing = null);
  }

  Future<void> _keep() async {
    final server = _server;
    final job = _job;
    final chosen = _chosen;
    if (server == null || job == null || chosen == null) return;
    await _stopPlaying();
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final name = _name.text.trim().isEmpty ? 'Мой голос' : _name.text.trim();
      final voice = await server.keepDesign(job.id, chosen, name: name);
      await widget.narration.voiceAdded(voice);
      if (mounted) Navigator.of(context).pop(voice);
    } on VoiceError catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _sending = false;
        });
      }
    }
  }

  /// Вставить шаблон: пустое поле — сразу, а написанное не затирается без спроса.
  Future<void> _template() async {
    if (_description.text.trim().isNotEmpty) {
      final replace = await confirm(
        context,
        title: 'Заменить описание шаблоном?',
        text: 'То, что уже написано, пропадёт.',
        action: 'Заменить',
      );
      if (!replace || !mounted) return;
    }
    _description.value = const TextEditingValue(
      text: designTemplate,
      selection: TextSelection.collapsed(offset: designTemplate.length),
    );
  }

  void _hint(String word) {
    final text = _description.text.trimRight();
    final joined = text.isEmpty
        ? '${word[0].toUpperCase()}${word.substring(1)}'
        : '${text.endsWith(',') || text.endsWith('.') ? text : '$text,'} $word';
    _description.value = TextEditingValue(
      text: joined,
      selection: TextSelection.collapsed(offset: joined.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: Text('Создать голос', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: switch (_stage) {
                _Stage.loading => [const _Progress(text: 'Спрашиваю сервер…')],
                _Stage.unavailable => _unavailable(),
                _Stage.form => _form(),
                _Stage.job => _jobView(_job!),
              },
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _unavailable() => [
    Text(
      _error?.message ?? _info?.reason ?? 'Подключите сервер голоса: голоса по описанию делает он.',
      style: const TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted),
    ),
    Align(
      alignment: Alignment.centerLeft,
      child: QuietButton(label: 'Закрыть', onPressed: () => Navigator.of(context).pop()),
    ),
  ];

  List<Widget> _form() {
    final max = _info?.maxDescription ?? 500;
    final ready = _description.text.trim().length >= 3 && !_sending;
    return [
      const Text(
        'Опишите голос словами: кто говорит, возраст, тембр, манера. Сервер сделает три '
        'варианта, вы послушаете и оставите лучший.',
        style: TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
      ),
      TextField(
        key: const Key('design-name'),
        controller: _name,
        enabled: !_sending,
        maxLength: 40,
        style: const TextStyle(fontSize: 14),
        decoration: glassInput('Название голоса'),
      ),
      TextField(
        key: const Key('design-description'),
        controller: _description,
        enabled: !_sending,
        minLines: 3,
        maxLines: 6,
        maxLength: max,
        style: const TextStyle(fontSize: 14, height: 1.35),
        decoration: glassInput(
          'Мужской голос, около 40 лет, низкий и бархатный. Спокойный рассказчик, '
          'говорит неторопливо и тепло.',
          hintLines: 4,
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _Hint(label: 'Шаблон', plus: false, onTap: _sending ? null : _template),
          for (final word in designHints)
            _Hint(label: word, onTap: _sending ? null : () => _hint(word)),
        ],
      ),
      const Text(
        'Займёт 2–5 минут. Пока сервер делает голос, чтение книг может ненадолго '
        'остановиться.',
        style: TextStyle(fontSize: 12, height: 1.35, color: Graphite.textFaint),
      ),
      if (_error case final error?) _ErrorText(error: error),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          AccentButton(
            label: _sending ? 'Отправляю…' : 'Создать',
            onPressed: ready ? _start : null,
          ),
          QuietButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop()),
        ],
      ),
    ];
  }

  List<Widget> _jobView(DesignJob job) => [
    Text(
      job.description,
      style: const TextStyle(fontSize: 13, height: 1.4, color: Graphite.textMuted),
    ),
    if (job.busy) ...[
      _Progress(
        text: job.step.isEmpty ? 'Сервер делает голос…' : '${job.step}…',
        done: job.variants.length,
        total: job.total,
        value: job.progress,
        time: designTime(job),
      ),
      const Text(
        'Можно закрыть окно: варианты дождутся вас на сервере.',
        style: TextStyle(fontSize: 12, color: Graphite.textFaint),
      ),
      if (_error case final error?) _ErrorText(error: error, waiting: true),
      Align(
        alignment: Alignment.centerLeft,
        child: QuietButton(label: 'Закрыть', onPressed: () => Navigator.of(context).pop()),
      ),
    ] else if (job.state == DesignState.failed) ...[
      Text(
        'Не получилось: ${job.error ?? 'сервер не сказал почему'}',
        style: const TextStyle(fontSize: 14, height: 1.4),
      ),
      if (_error case final error?) _ErrorText(error: error),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          AccentButton(label: 'Попробовать снова', onPressed: _sending ? null : _start),
          QuietButton(label: 'Изменить описание', onPressed: _edit),
        ],
      ),
    ] else ...[
      const Text(
        'Послушайте варианты и выберите голос.',
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      Glass(
        radius: 18,
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              for (final n in job.variants)
                _VariantRow(
                  number: n,
                  chosen: _chosen == n,
                  playing: _playing == n,
                  onPlay: () => _play(n),
                  onChoose: () => setState(() => _chosen = n),
                ),
            ],
          ),
        ),
      ),
      TextField(
        key: const Key('design-keep-name'),
        controller: _name,
        enabled: !_sending,
        maxLength: 40,
        style: const TextStyle(fontSize: 14),
        decoration: glassInput('Название голоса'),
      ),
      if (_error case final error?) _ErrorText(error: error),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          AccentButton(
            label: _sending ? 'Сохраняю…' : 'Оставить голос',
            onPressed: _chosen == null || _sending ? null : _keep,
          ),
          QuietButton(label: 'Ещё три варианта', onPressed: _sending ? null : _more),
          QuietButton(label: 'Изменить описание', onPressed: _sending ? null : _edit),
        ],
      ),
    ],
  ];
}

/// Поле ввода на стекле, как поле ссылки сервера.
InputDecoration glassInput(String hint, {int hintLines = 1}) => InputDecoration(
  hintText: hint,
  hintMaxLines: hintLines,
  hintStyle: const TextStyle(color: Graphite.textFaint),
  counterStyle: const TextStyle(fontSize: 11, color: Graphite.textFaint),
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
);

/// Янтарное кольцо и что делает сервер; янтарь — только для хода работы.
/// «Идёт 1:40 · осталось около 2 мин»; null, если сервер старый и времени не присылает.
String? designTime(DesignJob job) {
  final elapsed = job.elapsed;
  if (elapsed == null) return null;
  final clock = '${elapsed ~/ 60}:${(elapsed % 60).toString().padLeft(2, '0')}';
  final left = job.left ?? 0;
  final rest = left <= 0
      ? 'ещё немного'
      : left < 90
      ? 'осталось около $left с'
      : 'осталось около ${(left / 60).round()} мин';
  return 'Идёт $clock · $rest';
}

class _Progress extends StatelessWidget {
  const _Progress({required this.text, this.done = 0, this.total = 0, this.value, this.time});

  final String text;
  final int done;
  final int total;
  final double? value;
  final String? time;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 14,
    children: [
      SizedBox.square(
        dimension: 26,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: Graphite.amber,
          backgroundColor: Graphite.track,
          value: value ?? (total > 0 && done > 0 ? done / total : null),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              total > 0 && done > 0 ? '$text  $done из $total' : text,
              style: const TextStyle(fontSize: 14, height: 1.35),
            ),
            if (time case final time?)
              Text(time, style: const TextStyle(fontSize: 12, color: Graphite.textFaint)),
          ],
        ),
      ),
    ],
  );
}

class _VariantRow extends StatelessWidget {
  const _VariantRow({
    required this.number,
    required this.chosen,
    required this.playing,
    required this.onPlay,
    required this.onChoose,
  });

  final int number;
  final bool chosen;
  final bool playing;
  final VoidCallback onPlay;
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context) => ListTile(
    selected: chosen,
    selectedColor: Graphite.text,
    selectedTileColor: Graphite.islandOn,
    leading: IconButton(
      tooltip: playing ? 'Остановить' : 'Послушать',
      onPressed: onPlay,
      icon: Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
    ),
    title: Text('Вариант $number'),
    trailing: chosen ? const Icon(Icons.check, size: 18) : null,
    onTap: onChoose,
  );
}

class _Hint extends StatelessWidget {
  const _Hint({required this.label, this.onTap, this.plus = true});

  final String label;
  final bool plus;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Graphite.glassFill,
    shape: const StadiumBorder(side: BorderSide(color: Graphite.glassBorder)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Text(plus ? '+ $label' : label, style: const TextStyle(fontSize: 13)),
      ),
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.error, this.waiting = false});

  final VoiceError error;

  /// Связь пропала, пока ждём варианты: спрашиваем дальше.
  final bool waiting;

  @override
  Widget build(BuildContext context) => Text(
    waiting
        ? '${error.title}. Жду и спрашиваю снова.'
        : error.kind == VoiceErrorKind.server && error.detail.isNotEmpty
        ? error.detail
        : error.message,
    style: const TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
  );
}
