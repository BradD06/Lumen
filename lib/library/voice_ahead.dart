import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_sync/lumen_sync.dart' show VoiceCloud;
import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../narration/book_voicing.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/narration_sheets.dart';
import '../narration/text_consent.dart';
import '../narration/voicing_bar.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_cover.dart';
import 'cloud_voice_card.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// «Озвучить заранее» (Брэд, 28.12.2026): выбрать главы, сервер озвучит их целиком, готовое
/// скачается на устройство, в конце придёт уведомление.
Future<void> showVoiceAhead(BuildContext context, Book book) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => VoiceAheadScreen(book: book),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );

class VoiceAheadScreen extends StatefulWidget {
  const VoiceAheadScreen({super.key, required this.book});

  final Book book;

  @override
  State<VoiceAheadScreen> createState() => _VoiceAheadScreenState();
}

/// Глава на экране: сколько звучит и какая доля уже на устройстве.
typedef _Row = ({int index, String title, double seconds, int parts, int have});

class _VoiceAheadScreenState extends State<VoiceAheadScreen> {
  NarrationController? _narration;
  Book? _book;
  List<_Row>? _rows;
  Object? _rowsFor;
  final _picked = <int>{};
  var _touched = false;
  var _asking = false;
  var _open = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = NarrationScope.of(context);
    if (!identical(n, _narration)) {
      _unlisten();
      _narration = n
        ..voicing.addListener(_changed)
        ..cloudVoice.addListener(_changed);
    }
    // Другой голос — другая озвучка: что лежит на устройстве, считается заново.
    final key = (n.voiceId, n.systemOnly, n.serverLink?.baseUrl);
    if (key != _rowsFor) {
      _rowsFor = key;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _unlisten();
    super.dispose();
  }

  void _unlisten() {
    _narration?.voicing.removeListener(_changed);
    _narration?.cloudVoice.removeListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    final open = _narration!.voicing.openOf(widget.book.id).length;
    if (open != _open) unawaited(_load()); // закончили или отменили
    _open = open;
    // Глава нашлась в облаке или скачалась: озвучивать её больше не нужно.
    setState(
      () => _picked.removeWhere((i) => !(_rows ?? const []).any((r) => r.index == i && _free(r))),
    );
  }

  Future<void> _load() async {
    final n = _narration!;
    final asked = _rowsFor;
    final book = _book ??= await LibraryScope.of(context).store.book(widget.book.id) ?? widget.book;
    final rows = await n.voicingRows(book);
    if (!mounted || asked != _rowsFor) return;
    setState(() {
      _rows = rows;
      if (!_touched) {
        _picked
          ..clear()
          ..addAll([
            for (final r in rows)
              if (_free(r)) r.index,
          ]);
      } else {
        _picked.removeWhere((i) => !rows.any((r) => r.index == i && _free(r)));
      }
    });
  }

  /// Главы, которые уже попросили.
  Set<int> get _going => {
    for (final job in _narration!.voicing.openOf(widget.book.id))
      if (job.voice == _narration!.voiceId) ...job.chapters,
  };

  /// Озвучена на этом устройстве.
  static bool _voiced(_Row row) => row.parts > 0 && row.have >= row.parts;

  /// Есть на этом устройстве: озвучена здесь или скачана из облака.
  bool _ready(_Row row) {
    if (_voiced(row)) return true;
    final voiced = _narration!.cloudVoice.chapterOf(widget.book.id, row.index);
    return voiced != null && _narration!.playsCloudVoice(VoiceCloud.voiceMark(voiced.voice));
  }

  /// Лежит в облаке тем же голосом: её скачивают, а не озвучивают заново.
  bool _inCloud(_Row row) =>
      !_ready(row) &&
      _narration!.cloudVoice
          .missing(widget.book.id)
          .any((c) => c.chapter == row.index && _narration!.playsCloudVoice(c.voice));

  bool _free(_Row row) =>
      row.parts > 0 && !_ready(row) && !_inCloud(row) && !_going.contains(row.index);

  /// Озвученные здесь главы, которых в облаке нет и которые туда не собираются.
  List<int> get _unsaved {
    final cloud = _narration!.cloudVoice;
    if (!cloud.signedIn || cloud.waitingToSend(widget.book.id) > 0) return const [];
    final stored = {for (final c in cloud.cloudOf(widget.book.id)) c.chapter};
    return [
      for (final r in _rows ?? const <_Row>[])
        if (_voiced(r) && !stored.contains(r.index)) r.index,
    ];
  }

  void _toggle(int index) => setState(() {
    _touched = true;
    if (!_picked.remove(index)) _picked.add(index);
  });

  Future<void> _start() async {
    if (_asking) return;
    _asking = true;
    try {
      final n = _narration!;
      if (n.needsConsent) {
        final allowed = await showTextConsent(context);
        if (allowed == null || !mounted) return;
        if (!allowed) {
          n.useSystemVoice();
          return;
        }
        n.allowServerText(andPlay: false);
      }
      final chapters = _picked.toList()..sort();
      final whole = _rows!.every((r) => _picked.contains(r.index) || !_free(r));
      _touched = true;
      await n.voiceAhead(_book!, chapters, whole: whole);
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _narration!;
    final media = MediaQuery.of(context);
    final rows = _rows;
    final open = n.voicing.openOf(widget.book.id);
    final problem = n.voicingProblem;
    final unsaved = _unsaved;
    final chosen = [
      for (final r in rows ?? const <_Row>[])
        if (_picked.contains(r.index)) r,
    ];
    return Scaffold(
      backgroundColor: Graphite.background,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  media.padding.top + TabPage.windowBar + 12,
                  20,
                  12,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    GlassIconButton(
                      icon: Icons24.back,
                      label: 'Назад',
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: Text(
                        'Озвучить заранее',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Graphite.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                  children: [
                    _Head(book: widget.book),
                    const SizedBox(height: 18),
                    if (open.isNotEmpty) ...[
                      _Open(jobs: open, voicing: n.voicing),
                      const SizedBox(height: 18),
                    ],
                    if (CloudVoiceCard.shows(n.cloudVoice, widget.book.id, unsaved)) ...[
                      CloudVoiceCard(narration: n, book: widget.book, unsaved: unsaved),
                      const SizedBox(height: 18),
                    ],
                    SettingsGroup(
                      rows: [
                        SettingsRow(
                          label: 'Голос',
                          value: n.voiceName,
                          last: true,
                          onTap: () => showVoicePicker(context, n),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(problem ?? _about(n, chosen), style: _muted),
                    const SizedBox(height: 18),
                    if (rows == null)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (rows.isEmpty)
                      Text(
                        problem == null ? 'Голос Lumen не читает на языке этой книги.' : '',
                        style: _muted,
                      )
                    else ...[
                      _ChaptersTitle(
                        all: rows.where(_free).every((r) => _picked.contains(r.index)),
                        onTap: rows.any(_free) ? _all : null,
                      ),
                      const SizedBox(height: 8),
                      SettingsGroup(
                        rows: [
                          for (final (i, row) in rows.indexed)
                            _ChapterRow(
                              title: row.title,
                              note: _ready(row)
                                  ? 'на устройстве'
                                  : _going.contains(row.index)
                                  ? 'озвучивается'
                                  : _inCloud(row)
                                  ? 'в облаке'
                                  : _length(row.seconds),
                              ready: _ready(row),
                              picked: _picked.contains(row.index),
                              last: i == rows.length - 1,
                              onTap: _free(row)
                                  ? () => _toggle(row.index)
                                  : _inCloud(row)
                                  ? () => n.downloadVoiced(widget.book.id, chapter: row.index)
                                  : null,
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (rows != null && rows.any(_free))
                Padding(
                  padding: EdgeInsets.fromLTRB(20, 10, 20, media.padding.bottom + 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Text(_summary(chosen), textAlign: TextAlign.center, style: _muted),
                      AccentButton(
                        label: 'Озвучить',
                        onPressed: chosen.isEmpty || problem != null ? null : _start,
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

  static TextStyle get _muted => TextStyle(fontSize: 14, height: 1.35, color: Graphite.textMuted);

  void _all() => setState(() {
    _touched = true;
    final free = [
      for (final r in _rows!)
        if (_free(r)) r.index,
    ];
    if (_picked.containsAll(free)) {
      _picked.clear();
    } else {
      _picked.addAll(free);
    }
  });

  static String _length(double seconds) => spokenLength(Duration(seconds: seconds.round()));

  /// Как это будет: на своём сервере и на общем по-разному.
  String _about(NarrationController n, List<_Row> chosen) {
    if (!n.onBuiltIn) {
      return 'Сервер озвучит выбранные главы целиком, приложение можно закрыть. Готовое '
          'скачается на устройство и будет играть без интернета, в конце придёт уведомление.';
    }
    const text =
        'Главы озвучиваются, пока приложение открыто. Готовое остаётся на устройстве и '
        'играет без интернета, в конце придёт уведомление.';
    final account = AccountScope.of(context)?.account;
    if (account == null || account.unlimited) return text;
    return '$text Бесплатные часы тратятся так же, как при прослушивании: осталось '
        '${spokenLength(account.left)}.';
  }

  static String _summary(List<_Row> chosen) {
    if (chosen.isEmpty) return 'Выберите главы';
    final seconds = chosen.fold(0.0, (sum, r) => sum + r.seconds * (1 - r.have / r.parts));
    // Сервер отдаёт mp3 96 кбит/с: 12 КБ на секунду.
    final megabytes = (seconds * 12 / 1024).ceil();
    return '${chaptersCount(chosen.length)}, примерно ${_length(seconds)} звука, $megabytes МБ';
  }
}

/// «1 глава», «3 главы», «12 глав».
String chaptersCount(int n) {
  final a = n % 10, b = n % 100;
  final word = a == 1 && b != 11
      ? 'глава'
      : a >= 2 && a <= 4 && (b < 12 || b > 14)
      ? 'главы'
      : 'глав';
  return '$n $word';
}

class _Head extends StatelessWidget {
  const _Head({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 16,
    children: [
      SizedBox(
        width: 60,
        height: 90,
        child: FittedBox(
          child: SizedBox(
            width: 200,
            height: 300,
            child: BookCover(book: book, radius: 10, titleSize: 18),
          ),
        ),
      ),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              book.title,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.15),
            ),
            if (book.author != null)
              Text(book.author!, style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
          ],
        ),
      ),
    ],
  );
}

/// Что идёт сейчас: полоса, «Отменить», а после остановки ещё «Продолжить».
class _Open extends StatelessWidget {
  const _Open({required this.jobs, required this.voicing});

  final List<VoicingJob> jobs;
  final BookVoicing voicing;

  @override
  Widget build(BuildContext context) {
    final book = jobs.first.bookId;
    final stopped = jobs.any((j) => j.state == VoicingState.stopped);
    return Glass(
      radius: 22,
      blur: 0,
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          VoicingBar(jobs: jobs),
          Row(
            spacing: 10,
            children: [
              if (stopped)
                Expanded(
                  child: QuietButton(label: 'Продолжить', onPressed: () => voicing.resume(book)),
                ),
              Expanded(
                child: QuietButton(label: 'Отменить', onPressed: () => voicing.cancel(book)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChaptersTitle extends StatelessWidget {
  const _ChaptersTitle({required this.all, this.onTap});

  final bool all;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Text('Главы', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      ),
      if (onTap != null)
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(foregroundColor: Graphite.textMuted),
          child: Text(all ? 'Снять все' : 'Выбрать все'),
        ),
    ],
  );
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.title,
    required this.note,
    required this.ready,
    required this.picked,
    required this.last,
    this.onTap,
  });

  final String title;
  final String note;
  final bool ready;
  final bool picked;
  final bool last;

  /// Выбрать, а главу из облака — скачать; `null` — уже озвучена или озвучивается.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: onTap == null ? null : picked,
    child: InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: Graphite.line)),
        ),
        child: Row(
          spacing: 12,
          children: [
            _Mark(on: picked || ready, faint: onTap == null),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: onTap == null ? Graphite.textMuted : null),
              ),
            ),
            Text(note, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          ],
        ),
      ),
    ),
  );
}

/// Кружок выбора: в цвет книги с галочкой или пустой.
class _Mark extends StatelessWidget {
  const _Mark({required this.on, required this.faint});

  final bool on;
  final bool faint;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: on && !faint ? Graphite.accent : null,
      border: on && !faint ? null : Border.all(color: Graphite.textFaint, width: 1.5),
    ),
    child: on
        ? Center(
            child: LineIcon(
              Icons24.check,
              size: 14,
              color: faint ? Graphite.textMuted : Graphite.onAccent,
            ),
          )
        : null,
  );
}
