import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../reading/reader_controls.dart' show Segments;
import '../screens/book_screen.dart' show BookMode, bookRoute;
import '../screens/tab_page.dart';
import '../share/picture_page.dart' show ShareIcons;
import '../share/quote_studio.dart';
import '../shelves/book_groups.dart';
import '../shelves/shelf_sheets.dart' show CheckRow, books;
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_cover.dart';
import 'book_editor_parts.dart';
import 'book_editor_world.dart';
import 'book_finder.dart';
import 'book_infos.dart';
import 'book_look_art.dart';
import 'book_look_sheet.dart';
import 'isbn_fill.dart';
import 'isbn_scanner.dart';
import 'library_scope.dart';
import 'widgets.dart';

/// Значок «Изменить книгу» (карандаш).
const editIcon = 'M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4';

/// «Изменить книгу» (Брэд, 16.12.2026): обложка и корешок, название, автор, статус и всё,
/// что пользователь пишет о книге сам. Открывается поверх всего окна.
Future<void> showBookEditor(BuildContext context, Book book) =>
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (_, _, _) => BookEditor(book: book),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .03),
              end: Offset.zero,
            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: child,
          ),
        ),
      ),
    );

enum _Tab {
  main('Главная'),
  quotes('Цитаты'),
  notes('Заметки'),
  arts('Арты');

  const _Tab(this.title);

  final String title;
}

class BookEditor extends StatefulWidget {
  const BookEditor({super.key, required this.book, this.finder, this.scan});

  final Book book;

  /// Поиск по ISBN и сканер — свои только в тестах.
  final BookFinder? finder;
  final Future<Isbn?> Function(BuildContext context)? scan;

  @override
  State<BookEditor> createState() => _BookEditorState();
}

class _BookEditorState extends State<BookEditor> {
  late BookStore _store;
  BookInfos? _infos;
  var _ready = false;

  late BookLook _startLook;
  late BookInfo _startInfo;
  late BookLook _look;
  late BookInfo _info;
  late String _language = widget.book.language;
  var _tab = _Tab.main;

  /// Идёт поиск по ISBN.
  var _finding = false;

  late final _title = TextEditingController(text: widget.book.title);
  late final _author = TextEditingController(text: widget.book.author ?? '');
  final _year = TextEditingController();
  final _pages = TextEditingController();
  final _isbn = TextEditingController();
  final _series = TextEditingController();
  final _seriesNo = TextEditingController();
  final _about = TextEditingController();
  final _impressions = TextEditingController();
  final _notes = TextEditingController();

  /// Доля прочитанного и дочитана ли книга по месту чтения.
  double _read = 0;
  var _started = false;
  var _finished = false;

  Book get _book => widget.book;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _store = LibraryScope.of(context).store;
    _infos = BookInfosScope.maybeOf(context);
    _startLook = BookLooksScope.lookOf(context, _book.id);
    _startInfo = _infos?.of(_book.id) ?? BookInfo.none;
    _look = _startLook;
    _info = _startInfo;
    _year.text = _info.year?.toString() ?? '';
    _pages.text = _info.pages?.toString() ?? '';
    _isbn.text = _info.isbn;
    _series.text = _info.series;
    _seriesNo.text = _info.seriesNumberText ?? '';
    _about.text = _info.description;
    _impressions.text = _info.impressions;
    _notes.text = _info.notes;
    _series.addListener(_rebuild);
    _loadProgress();
  }

  void _rebuild() => setState(() {});

  Future<void> _loadProgress() async {
    final full = await _store.book(_book.id);
    final p = await _store.progress(_book.id);
    final finished = await _store.finishedBooks();
    if (!mounted) return;
    setState(() {
      final lengths = [
        for (final c in full?.chapters ?? const <Chapter>[]) math.max(1, c.text.length),
      ];
      _read = lengths.isEmpty ? 0 : p.ofBook(lengths);
      _started = p.current != null;
      _finished = finished.contains(_book.id);
    });
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _author,
      _year,
      _pages,
      _isbn,
      _series,
      _seriesNo,
      _about,
      _impressions,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Сведения из полей и выбранного.
  BookInfo get _collected {
    final no = double.tryParse(_seriesNo.text.trim().replaceAll(',', '.'));
    final year = int.tryParse(_year.text.trim());
    final pages = int.tryParse(_pages.text.trim());
    return BookInfo(
      status: _info.status,
      rating: _info.rating,
      parts: _info.parts,
      tags: _info.tags,
      year: year,
      pages: pages != null && pages > 0 ? pages : null,
      isbn: _isbn.text.trim(),
      series: _series.text.trim(),
      seriesNumber: no,
      formats: _info.formats,
      started: _info.started,
      finished: _info.finished,
      description: _about.text.trim(),
      impressions: _impressions.text.trim(),
      notes: _notes.text.trim(),
      quotes: _info.quotes,
      arts: _info.arts,
      characters: _info.characters,
      collections: _info.collections,
    );
  }

  Book get _edited {
    final title = _title.text.trim();
    final author = _author.text.trim();
    return Book(
      id: _book.id,
      title: title.isEmpty ? _book.title : title,
      author: author.isEmpty ? null : author,
      language: _language,
      narratorVoiceId: _book.narratorVoiceId,
      coverPath: _book.coverPath,
      addedAt: _book.addedAt,
      sourceName: _book.sourceName,
    );
  }

  bool get _bookChanged =>
      _edited.title != _book.title ||
      _edited.author != _book.author ||
      _edited.language != _book.language;

  bool get _dirty => _bookChanged || _look != _startLook || _collected != _startInfo;

  void _set(BookInfo info) => setState(() => _info = info);

  Future<void> _save() async {
    if (_bookChanged) await _store.save(_edited);
    if (_look != _startLook) await _store.saveLook(_book.id, _look);
    final info = _collected;
    if (info != _startInfo) await _store.saveInfo(_book.id, info);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _close() async {
    if (_dirty) {
      final drop = await confirm(
        context,
        title: 'Не сохранять?',
        text: 'Изменения в книге пропадут.',
        action: 'Не сохранять',
      );
      if (!drop) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<String?> _pickName() async => (await pickStoredPicture(context, _store))?.name;

  // --- Обложка и корешок -----------------------------------------------------

  Future<void> _lookSheet({bool spine = false}) async {
    final look = await showGlassDialog<BookLook>(
      context,
      maxWidth: 560,
      maxHeight: 820,
      builder: (_) => BookLookSheet(
        book: _edited,
        start: _look,
        store: _store,
        looks: BookLooksScope.maybeOf(context),
        spineFirst: spine,
      ),
    );
    if (look != null) setState(() => _look = look);
  }

  Future<void> _coverPhoto() async {
    final name = await _pickName();
    if (name == null || !mounted) return;
    final look = _look.copyWith(
      cover: CoverSource.picture,
      coverPicture: name,
      alignX: 0,
      alignY: 0,
      zoom: 1,
      clearCoverCrop: true,
    );
    setState(() => _look = look);
    await _frame(cover: true);
  }

  Future<void> _spinePhoto() async {
    final name = await _pickName();
    if (name == null || !mounted) return;
    setState(
      () => _look = _look.copyWith(
        spine: SpineBase.picture,
        spinePicture: name,
        spineOffset: .5,
        clearSpineCrop: true,
        spineTurns: 0,
      ),
    );
    await _frame(cover: false);
  }

  /// Рамка на картинке: для обложки — 2:3, для корешка — полоса с высотой на полке.
  Future<void> _frame({required bool cover}) async {
    final name = cover ? _look.coverPicture : _look.spineSource;
    final path = name == null ? null : _store.picturePath(name);
    if (path == null) {
      cover ? await _coverPhoto() : await _spinePhoto();
      return;
    }
    final framed = await showGlassDialog<BookLook>(
      context,
      maxWidth: 460,
      maxHeight: 860,
      builder: (_) =>
          SpineCropEditor(book: _edited, look: _look, path: path, pick: _pickName, cover: cover),
    );
    if (framed != null) setState(() => _look = framed);
  }

  // --- Заполнить по ISBN -------------------------------------------------------

  Future<void> _scanIsbn() async {
    final isbn = await (widget.scan ?? scanIsbn)(context);
    if (isbn == null || !mounted) return;
    setState(() => _isbn.text = isbn.digits);
    await _fillByIsbn();
  }

  Future<void> _fillByIsbn() async {
    if (_finding) return;
    final isbn = Isbn.tryParse(_isbn.text);
    if (isbn == null) {
      showNotice(context, 'В номере ошибка. В нём 13 цифр (в старых книгах 10), проверьте их');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _finding = true);
    FoundBook? found;
    String? problem;
    try {
      found = await (widget.finder ?? BookFinder()).find(isbn);
      if (found == null) problem = 'В открытых базах этой книги нет. Заполните поля сами';
    } on FinderException catch (e) {
      problem = e.message;
    }
    if (!mounted) return;
    setState(() => _finding = false);
    if (found == null) {
      showNotice(context, problem!);
      return;
    }
    final hasCover = _book.coverPath != null || _look.cover != CoverSource.file;
    final fields = await showFoundBook(context, found, {
      FoundField.cover: hasCover ? 'есть' : '',
      FoundField.title: _title.text.trim(),
      FoundField.author: _author.text.trim(),
      FoundField.year: _year.text.trim(),
      FoundField.pages: _pages.text.trim(),
      FoundField.description: _about.text.trim(),
    });
    if (fields == null || !mounted) return;
    setState(() {
      for (final (field, controller) in [
        (FoundField.title, _title),
        (FoundField.author, _author),
        (FoundField.year, _year),
        (FoundField.pages, _pages),
        (FoundField.description, _about),
      ]) {
        if (fields.contains(field)) controller.text = field.of(found!);
      }
    });
    final cover = found.cover;
    if (cover != null && fields.contains(FoundField.cover)) await _useCover(cover);
  }

  Future<void> _useCover(Uint8List picture) async {
    try {
      final bytes = await shrinkPicture(picture);
      final name = bytes == null ? null : await _store.savePicture(bytes);
      if (!mounted) return;
      if (name == null) {
        showNotice(context, 'Обложку не удалось открыть, остальное подставлено');
        return;
      }
      setState(
        () => _look = _look.copyWith(
          cover: CoverSource.picture,
          coverPicture: name,
          alignX: 0,
          alignY: 0,
          zoom: 1,
          clearCoverCrop: true,
        ),
      );
    } on Object catch (e) {
      debugPrint('Обложка по ISBN не сохранилась: $e');
      if (mounted) showNotice(context, 'Обложку не удалось сохранить, остальное подставлено');
    }
  }

  // --- Экран -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + TabPage.windowBar + 12;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      // Scaffold, а не Material: иначе подсказки (showNotice) уходят под экран.
      child: Scaffold(
        backgroundColor: Graphite.background,
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            return Column(
              children: [
                Padding(padding: EdgeInsets.fromLTRB(20, top, 20, 10), child: _header(wide)),
                Expanded(child: wide ? _wide(media) : _narrow(media)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _header(bool wide) => Row(
    spacing: 10,
    children: [
      GlassIconButton(icon: Icons24.back, label: 'Назад', onPressed: _close),
      Expanded(
        child: Text(
          'Изменить книгу',
          textAlign: wide ? TextAlign.start : TextAlign.center,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Graphite.textMuted),
        ),
      ),
      if (wide) ...[
        SizedBox(
          width: 130,
          child: QuietButton(label: 'Отменить', onPressed: _close),
        ),
        SizedBox(
          width: 140,
          child: AccentButton(label: 'Сохранить', onPressed: _save),
        ),
      ] else ...[
        GlassIconButton(icon: Icons24.close, label: 'Отменить', onPressed: _close),
        Tooltip(
          message: 'Сохранить',
          child: Semantics(
            button: true,
            label: 'Сохранить',
            child: Material(
              color: Graphite.accent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _save,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: LineIcon(Icons24.check, size: 20, color: Graphite.onAccent)),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );

  Widget _narrow(MediaQueryData media) => ListView(
    padding: EdgeInsets.fromLTRB(20, 6, 20, media.padding.bottom + 40),
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          _coverArt(122),
          _spineArt(183),
          Expanded(child: _titleBlock(compact: true)),
        ],
      ),
      const SizedBox(height: 22),
      _tabs(),
      const SizedBox(height: 22),
      ..._tabContent(twoColumns: false),
    ],
  );

  Widget _wide(MediaQueryData media) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 380,
        decoration: BoxDecoration(
          color: Graphite.hairlineFill,
          border: Border(right: BorderSide(color: Graphite.line)),
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(28, 18, 28, media.padding.bottom + 40),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 16,
              children: [_coverArt(180), _spineArt(270)],
            ),
            const SizedBox(height: 24),
            _titleBlock(compact: false),
          ],
        ),
      ),
      Expanded(
        child: ListView(
          padding: EdgeInsets.fromLTRB(36, 18, 36, media.padding.bottom + 40),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(width: 460, child: _tabs()),
            ),
            const SizedBox(height: 22),
            ..._tabContent(twoColumns: true),
          ],
        ),
      ),
    ],
  );

  Widget _tabs() => Segments<_Tab>(
    values: [for (final t in _Tab.values) (t, t.title)],
    value: _tab,
    onChanged: (t) => setState(() => _tab = t),
  );

  List<Widget> _tabContent({required bool twoColumns}) => switch (_tab) {
    _Tab.main => _mainTab(twoColumns),
    _Tab.quotes => _quotesTab(),
    _Tab.notes => [
      EditField(
        label: 'Заметки',
        controller: _notes,
        hint: 'Мысли по ходу чтения, план, список слов…',
        lines: 12,
      ),
    ],
    _Tab.arts => _artsTab(),
  };

  // --- Обложка, корешок, название -------------------------------------------

  Widget _mini(String icon, String label, VoidCallback onTap) => Tooltip(
    message: label,
    child: Semantics(
      button: true,
      label: label,
      child: Material(
        color: Graphite.islandFill,
        shape: CircleBorder(side: BorderSide(color: Graphite.glassHighlight)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 32, height: 32, child: Center(child: LineIcon(icon, size: 15))),
        ),
      ),
    ),
  );

  Widget _coverArt(double width) {
    final height = width * 1.5;
    return SizedBox(
      width: width + 8,
      height: height + 8,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 8,
            width: width,
            height: height,
            child: BookCover(book: _edited, look: _look, radius: 8, titleSize: width / 11),
          ),
          if (_look.cover != CoverSource.file)
            Positioned(
              right: 0,
              top: 0,
              child: _mini(Icons24.close, 'Обложка как была', () {
                setState(() => _look = _look.coverReset());
              }),
            ),
          Positioned(
            left: 8,
            bottom: 8,
            child: _mini(frameIcon, 'Вид обложки', () {
              _look.cover == CoverSource.picture ? _frame(cover: true) : _lookSheet();
            }),
          ),
          Positioned(
            left: width - 40,
            bottom: 8,
            child: _mini(cameraIcon, 'Фото обложки', _coverPhoto),
          ),
        ],
      ),
    );
  }

  Widget _spineArt(double height) {
    final (w, _) = spineSize(_book.id, _look);
    final width = (w * height / 150).clamp(22.0, 60.0);
    final path = _look.spine == SpineBase.picture && _look.spineSource != null
        ? _store.picturePath(_look.spineSource!)
        : null;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        width: math.max(width, 32),
        height: height,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            BookSpine(
              book: _edited,
              id: _book.id,
              look: _look,
              width: width,
              height: height,
              scale: height / 150,
              picturePath: path,
            ),
            Positioned(
              top: height * .22,
              child: _mini(frameIcon, 'Корешок: вид и высота на полке', () {
                _look.spine == SpineBase.picture ? _frame(cover: false) : _lookSheet(spine: true);
              }),
            ),
            Positioned(bottom: 8, child: _mini(cameraIcon, 'Фото корешка', _spinePhoto)),
          ],
        ),
      ),
    );
  }

  ReadStatus get _status => _info.statusFor(started: _started, finished: _finished);

  Widget _titleBlock({required bool compact}) {
    final pages = int.tryParse(_pages.text.trim());
    final percent = (_read * 100).round();
    final readText = pages != null && pages > 0
        ? '$percent % · стр. ${(_read * pages).round()} из $pages'
        : '$percent % прочитано';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        _underlined(
          _title,
          hint: 'Название',
          style: TextStyle(fontSize: compact ? 20 : 24, fontWeight: FontWeight.w700, height: 1.2),
          lines: 3,
        ),
        _underlined(
          _author,
          hint: 'Автор',
          style: TextStyle(fontSize: 16, color: Graphite.textMuted),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChipButton(
              label: _status.title,
              trailing: chevronDownIcon,
              selected: false,
              onTap: () async {
                final picked = await pickStatus(
                  context,
                  current: _info.status,
                  auto: ReadStatus.auto(started: _started, finished: _finished),
                );
                if (picked == null) return;
                final (status,) = picked;
                _set(
                  status == null
                      ? _info.copyWith(autoStatus: true)
                      : _info.copyWith(status: status),
                );
              },
            ),
            if (!compact && _info.rating != null)
              ChoiceChipButton(
                label: '${ratingText(_info.rating!)} / 10',
                icon: starIcon,
                selected: false,
                onTap: _rate,
              ),
          ],
        ),
        if (_started || _read > 0) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: _read,
              minHeight: 4,
              color: Graphite.amber,
              backgroundColor: Graphite.track,
            ),
          ),
          Text(readText, style: TextStyle(fontSize: 12, color: Graphite.textFaint)),
        ],
      ],
    );
  }

  Widget _underlined(
    TextEditingController controller, {
    required String hint,
    required TextStyle style,
    int lines = 1,
  }) => TextField(
    controller: controller,
    minLines: 1,
    maxLines: lines,
    onChanged: (_) => setState(() {}),
    textCapitalization: TextCapitalization.sentences,
    style: style.copyWith(color: style.color ?? Graphite.text),
    cursorColor: Graphite.text,
    decoration: InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: style.copyWith(color: Graphite.textFaint),
      contentPadding: const EdgeInsets.only(bottom: 8),
      enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Graphite.glassBorder)),
      focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Graphite.text)),
    ),
  );

  // --- Вкладка «Главная» --------------------------------------------------------

  Future<void> _rate() async {
    final r = await pickRating(context, _info);
    if (r == null) return;
    _set(
      r.rating == null
          ? _info.copyWith(clearRating: true, parts: r.parts)
          : _info.copyWith(rating: r.rating, parts: r.parts),
    );
  }

  Future<void> _tags() async {
    final tags = await pickTags(context, _info.tags, _infos?.usedTags ?? const []);
    if (tags != null) _set(_info.copyWith(tags: tags));
  }

  Future<void> _collections() async {
    final used = {for (final i in (_infos?.all ?? const {}).values) ...i.collections}.toList()
      ..sort();
    final picked = await pickCollections(context, _info.collections, used);
    if (picked != null) _set(_info.copyWith(collections: picked));
  }

  /// Сколько книг в цикле, который записан у этой книги; пока его правят в поле — 0.
  int get _cycleSize {
    final key = labelKey(_startInfo.series);
    if (key.isEmpty || labelKey(_series.text) != key) return 0;
    return (_infos?.all.values ?? const []).where((i) => labelKey(i.series) == key).length;
  }

  /// Цикл сразу у всех его книг (Брэд, 29.12.2026). Окно сохраняет само, здесь — то, что
  /// поменялось у этой книги; остальные несохранённые правки остаются в полях.
  Future<void> _wholeCycle() async {
    if (await showGroupSheet(context, BookGroupKind.series, name: _startInfo.series) == null) {
      return;
    }
    final now = (await _store.watchInfos().first)[_book.id] ?? BookInfo.none;
    if (!mounted) return;
    setState(() {
      _startInfo = _startInfo.copyWith(
        series: now.series,
        seriesNumber: now.seriesNumber,
        clearSeriesNumber: now.seriesNumber == null,
      );
      _series.text = now.series;
      _seriesNo.text = now.seriesNumberText ?? '';
    });
  }

  Future<void> _date({required bool start}) async {
    final picked = await pickLooseDate(
      context,
      start ? 'Начато' : 'Дочитано',
      start ? _info.started : _info.finished,
    );
    if (picked == null) return;
    final (date,) = picked;
    _set(
      start
          ? (date == null ? _info.copyWith(clearStarted: true) : _info.copyWith(started: date))
          : (date == null ? _info.copyWith(clearFinished: true) : _info.copyWith(finished: date)),
    );
  }

  Future<void> _world() async {
    final infos = _infos;
    final titles = {
      for (final b in await _store.watchBooks().first)
        b.id: b.id == _book.id ? _edited.title : b.title,
    };
    if (!mounted) return;
    await showWorldSheet(
      context,
      store: _store,
      bookId: _book.id,
      series: _series.text,
      world: _worldHere,
      titles: titles,
      infos: {...?infos?.all, _book.id: _collected},
    );
    if (mounted) setState(() {});
  }

  BookWorld? get _worldHere {
    final info = _collected;
    for (final w in _infos?.worlds ?? const <BookWorld>[]) {
      if (w.includes(_book.id, info)) return w;
    }
    return null;
  }

  Future<void> _characters() async {
    final list = await showCharacters(
      context,
      characters: _info.characters,
      store: _store,
      pickPicture: _pickName,
      arts: _info.arts,
    );
    if (list != null) _set(_info.copyWith(characters: list));
  }

  List<Widget> _mainTab(bool twoColumns) {
    final world = _worldHere;
    final left = <Widget>[
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: PickRow(
              icon: peopleIcon,
              label: 'Персонажи',
              note: _info.characters.isEmpty ? 'добавить' : '${_info.characters.length}',
              onTap: _characters,
            ),
          ),
          Expanded(
            child: PickRow(
              icon: starIcon,
              label: 'Оценка',
              note: _info.rating == null ? 'нет' : '${ratingText(_info.rating!)} из 10',
              onTap: _rate,
            ),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FieldLabel('Жанры и теги'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in _info.tags) ChoiceChipButton(label: t, selected: false, onTap: _tags),
              ChoiceChipButton(
                label: _info.tags.isEmpty ? 'Добавить жанры и теги' : 'Изменить',
                icon: plusIcon,
                dashed: true,
                selected: false,
                onTap: _tags,
              ),
            ],
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FieldLabel('Подборки'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _info.collections)
                ChoiceChipButton(
                  label: c,
                  icon: collectionIcon,
                  selected: false,
                  onTap: _collections,
                ),
              ChoiceChipButton(
                label: _info.collections.isEmpty ? 'Добавить в подборку' : 'Изменить подборки',
                icon: plusIcon,
                dashed: true,
                selected: false,
                onTap: _collections,
              ),
            ],
          ),
        ],
      ),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: EditField(label: 'Год', controller: _year, hint: '2019', number: true),
          ),
          Expanded(
            child: EditField(label: 'Страниц', controller: _pages, hint: '412', number: true),
          ),
        ],
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'Со страницами прогресс показывает и номер страницы, как в бумажной книге.',
          style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
        ),
      ),
      IsbnField(
        controller: _isbn,
        busy: _finding,
        onFind: _fillByIsbn,
        onScan: widget.scan != null || canScanIsbn ? _scanIsbn : null,
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Expanded(
            child: EditField(label: 'Цикл', controller: _series, hint: 'например, Дюна'),
          ),
          SizedBox(
            width: 104,
            child: EditField(
              label: '№ в цикле',
              controller: _seriesNo,
              hint: '1',
              number: true,
              center: true,
            ),
          ),
        ],
      ),
      if (_cycleSize > 0)
        PickRow(
          icon: seriesIcon,
          label: 'Изменить весь цикл',
          note: '$_cycleSize ${books(_cycleSize)}: название и номера сразу у всех',
          onTap: _wholeCycle,
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Один мир'),
          PickRow(
            icon: linkIcon,
            label: world?.title ?? 'Связать с другими циклами',
            note: world == null
                ? 'циклы и книги встанут рядом, в вашем порядке'
                : '${world.parts.length} ${world.parts.length == 1 ? 'часть' : 'части'} · стоят рядом',
            onTap: _world,
          ),
        ],
      ),
    ];
    final right = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FieldLabel('Где книга'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final f in BookFormat.values)
                ChoiceChipButton(
                  label: f.title,
                  selected: _info.formats.contains(f),
                  onTap: () {
                    final set = {..._info.formats};
                    if (!set.remove(f)) set.add(f);
                    _set(_info.copyWith(formats: set));
                  },
                ),
            ],
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Язык'),
          PickRow(
            label: languageName(_language),
            onTap: () async {
              final code = await pickLanguage(context, _language);
              if (code != null) setState(() => _language = code);
            },
          ),
        ],
      ),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Начато'),
                PickRow(label: _info.started?.text ?? '—', onTap: () => _date(start: true)),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const FieldLabel('Дочитано'),
                PickRow(label: _info.finished?.text ?? '—', onTap: () => _date(start: false)),
              ],
            ),
          ),
        ],
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: 4),
        child: Text(
          'Можно указать только месяц, если точный день не помните.',
          style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
        ),
      ),
      EditField(label: 'Краткое описание', controller: _about, hint: 'О чём эта книга…', lines: 3),
      EditField(
        label: 'Мои впечатления',
        controller: _impressions,
        hint: 'Что вы думаете об этой книге…',
        lines: 4,
      ),
    ];
    Widget column(List<Widget> children) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 20, children: children);
    if (!twoColumns) {
      return [
        column([...left, ...right]),
      ];
    }
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 28,
        children: [
          Expanded(child: column(left)),
          Expanded(child: column(right)),
        ],
      ),
    ];
  }

  // --- Вкладка «Цитаты» ---------------------------------------------------------

  Future<void> _ownQuote([Quote? old]) async {
    final text = TextEditingController(text: old?.text ?? '');
    final saved = await showGlassDialog<String>(
      context,
      maxWidth: 480,
      maxHeight: 560,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            SheetTitle(old == null ? 'Своя цитата' : 'Цитата'),
            EditField(
              label: 'Текст',
              controller: text,
              hint: 'Слова, которые хочется помнить',
              lines: 5,
            ),
            AccentButton(
              label: 'Готово',
              onPressed: () => Navigator.of(context).pop(text.text.trim()),
            ),
          ],
        ),
      ),
    );
    text.dispose();
    if (saved == null || saved.isEmpty) return;
    final quotes = [..._info.quotes];
    if (old == null) {
      quotes.insert(
        0,
        Quote(id: 'q${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', text: saved),
      );
    } else {
      final i = quotes.indexWhere((q) => q.id == old.id);
      if (i >= 0) {
        quotes[i] = Quote(id: old.id, text: saved, chapter: old.chapter, item: old.item);
      }
    }
    _set(_info.copyWith(quotes: quotes));
  }

  /// Сохранить и открыть книгу на главе цитаты: читать или слушать.
  Future<void> _openQuote(Quote q, BookMode mode) async {
    final navigator = Navigator.of(context);
    if (_bookChanged) await _store.save(_edited);
    if (_look != _startLook) await _store.saveLook(_book.id, _look);
    if (_collected != _startInfo) await _store.saveInfo(_book.id, _collected);
    navigator.pop();
    navigator.push(bookRoute(_edited, chapter: q.chapter, mode: mode));
  }

  List<Widget> _quotesTab() => [
    Row(
      spacing: 10,
      children: [
        Expanded(
          child: QuietButton(label: 'Своя цитата', onPressed: _ownQuote),
        ),
      ],
    ),
    const SizedBox(height: 16),
    if (_info.quotes.isEmpty)
      Padding(
        padding: EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Text(
          'В книге нажмите на предложение и подержите — оно попадёт сюда. '
          'Цитата помнит главу: с неё можно читать или слушать.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, height: 1.45, color: Graphite.textMuted),
        ),
      ),
    for (final q in _info.quotes)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Glass(
          radius: 16,
          shadow: false,
          padding: const EdgeInsets.fromLTRB(16, 16, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(
                '«${q.text}»',
                style: const TextStyle(fontFamily: 'Literata', fontSize: 17, height: 1.45),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      q.chapter == null ? 'своя цитата' : 'Глава ${q.chapter! + 1}',
                      style: TextStyle(fontSize: 12, color: Graphite.textFaint),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Сделать картинку',
                    onPressed: () => showQuotePicture(context, _edited, q),
                    icon: LineIcon(ShareIcons.picture, size: 19, color: Graphite.amber),
                  ),
                  if (q.chapter != null) ...[
                    IconButton(
                      tooltip: 'Слушать с этой главы',
                      onPressed: () => _openQuote(q, BookMode.listen),
                      icon: const LineIcon('M7 4.5v15l13-7.5z', size: 16, filled: true),
                    ),
                    IconButton(
                      tooltip: 'Читать с этой главы',
                      onPressed: () => _openQuote(q, BookMode.read),
                      icon: const LineIcon(
                        'M4 5h7a2 2 0 0 1 2 2v12a2 2 0 0 0-2-2H4zM20 5h-5a2 2 0 0 0-2 2v12a2 2 0 0 1 2-2h5z',
                        size: 17,
                      ),
                    ),
                  ],
                  IconButton(
                    tooltip: 'Изменить',
                    onPressed: () => _ownQuote(q),
                    icon: const LineIcon(editIcon, size: 17),
                  ),
                  IconButton(
                    tooltip: 'Удалить',
                    onPressed: () => _set(
                      _info.copyWith(quotes: [..._info.quotes]..removeWhere((x) => x.id == q.id)),
                    ),
                    icon: LineIcon(Icons24.trash, size: 17, color: Graphite.textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
  ];

  // --- Вкладка «Арты» -------------------------------------------------------------

  Future<void> _addArt() async {
    final picked = await pickStoredPicture(context, _store);
    if (picked == null) return;
    _set(
      _info.copyWith(
        arts: [
          ..._info.arts,
          BookArt(picture: picked.name, aspect: picked.aspect),
        ],
      ),
    );
  }

  Future<void> _artMenu(int index) async {
    final art = _info.arts[index];
    final choice = await showGlassDialog<String>(
      context,
      maxWidth: 420,
      maxHeight: 520,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          SheetTitle(art.title.isEmpty ? 'Арт' : art.title),
          for (final (value, label) in const [
            ('title', 'Подпись'),
            ('cover', 'Сделать обложкой книги'),
            ('figure', 'Поставить на полку фигуркой'),
            ('character', 'Картинка персонажа'),
            ('remove', 'Удалить'),
          ])
            CheckRow(label: label, onTap: () => Navigator.of(context).pop(value)),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'title':
        final title = await _askTitle(art.title);
        if (title == null) return;
        final arts = [..._info.arts]..[index] = art.copyWith(title: title);
        _set(_info.copyWith(arts: arts));
      case 'cover':
        setState(
          () => _look = _look.copyWith(
            cover: CoverSource.picture,
            coverPicture: art.picture,
            alignX: 0,
            alignY: 0,
            zoom: 1,
            clearCoverCrop: true,
          ),
        );
        await _frame(cover: true);
      case 'figure':
        await _artOnShelf(art);
      case 'character':
        await _artToCharacter(art);
      case 'remove':
        _set(_info.copyWith(arts: [..._info.arts]..removeAt(index)));
    }
  }

  Future<String?> _askTitle(String start) async {
    final field = TextEditingController(text: start);
    final title = await showGlassDialog<String>(
      context,
      maxWidth: 420,
      maxHeight: 320,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            const SheetTitle('Подпись'),
            EditField(label: 'Подпись арта', controller: field, hint: 'Гавань в тумане'),
            AccentButton(
              label: 'Готово',
              onPressed: () => Navigator.of(context).pop(field.text.trim()),
            ),
          ],
        ),
      ),
    );
    field.dispose();
    return title;
  }

  Future<void> _artOnShelf(BookArt art) async {
    final shelf = Shelf.common(await _store.watchShelves().first, await _store.watchBooks().first);
    await _store.saveShelf(
      shelf.copyWith(
        items: [
          ...shelf.items,
          ShelfItem.figure(Figure(picture: art.picture, aspect: art.aspect)),
        ],
      ),
    );
    if (mounted) showNotice(context, 'Фигурка стоит на полке в библиотеке');
  }

  Future<void> _artToCharacter(BookArt art) async {
    if (_info.characters.isEmpty) {
      showNotice(context, 'Сначала добавьте персонажа на вкладке «Главная»');
      return;
    }
    final id = await showGlassDialog<String>(
      context,
      maxWidth: 420,
      maxHeight: 560,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        children: [
          const SheetTitle('Чья картинка'),
          for (final c in _info.characters)
            CheckRow(label: c.name, onTap: () => Navigator.of(context).pop(c.id)),
        ],
      ),
    );
    if (id == null) return;
    _set(
      _info.copyWith(
        characters: [
          for (final c in _info.characters) c.id == id ? c.copyWith(picture: art.picture) : c,
        ],
      ),
    );
  }

  List<Widget> _artsTab() => [
    LayoutBuilder(
      builder: (context, c) {
        final columns = math.max(2, (c.maxWidth / 240).floor());
        final width = (c.maxWidth - 10 * (columns - 1)) / columns;
        final lists = List.generate(columns, (_) => <Widget>[]);
        final heights = List.filled(columns, 0.0);
        void put(Widget w, double h) {
          var col = 0;
          for (var i = 1; i < columns; i++) {
            if (heights[i] < heights[col]) col = i;
          }
          lists[col].add(Padding(padding: const EdgeInsets.only(bottom: 10), child: w));
          heights[col] += h + 10;
        }

        for (final (i, art) in _info.arts.indexed) {
          final h = width / art.aspect.clamp(.4, 2.5);
          put(_artTile(i, art, width, h), h);
        }
        put(_addArtTile(width), width * .7);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            for (final l in lists)
              SizedBox(
                width: width,
                child: Column(children: l),
              ),
          ],
        );
      },
    ),
    const SizedBox(height: 8),
    Text(
      'Нажмите на арт: подпись, обложка книги, фигурка на полке или картинка персонажа.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
    ),
  ];

  Widget _artTile(int index, BookArt art, double width, double height) {
    final path = _store.picturePath(art.picture);
    return Semantics(
      button: true,
      label: art.title.isEmpty ? 'Арт ${index + 1}' : art.title,
      child: GestureDetector(
        onTap: () => _artMenu(index),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: width,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                path == null
                    ? ColoredBox(color: Graphite.glassFillStrong)
                    : Image.file(File(path), fit: BoxFit.cover),
                if (art.title.isNotEmpty)
                  Positioned(
                    left: 8,
                    bottom: 8,
                    right: 8,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Graphite.islandFill,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          art.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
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

  Widget _addArtTile(double width) => Semantics(
    button: true,
    label: 'Добавить арт',
    excludeSemantics: true,
    child: InkWell(
      onTap: _addArt,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: width,
        height: width * .7,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Graphite.glassBorder, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            LineIcon(plusIcon, size: 22, color: Graphite.textMuted),
            Text('Добавить арт', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
          ],
        ),
      ),
    ),
  );
}
