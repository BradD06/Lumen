import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_import/lumen_import.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_cover.dart';
import '../library/library_scope.dart';
import '../library/fluted_glass.dart';
import '../library/widgets.dart';
import '../shell/app_shell.dart';
import '../shell/tabs.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'book_screen.dart' show FactTile;
import 'tab_page.dart';

/// Вкладка «Добавить книгу»: выбрать файл (или перетащить на компьютере), вставить текст
/// или взять готовую в каталоге. Добавленная книга сразу появляется в библиотеке.
class AddBookScreen extends StatefulWidget {
  const AddBookScreen({super.key});

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  bool _busy = false;
  bool _dragging = false;
  String? _error;
  Book? _added;

  Future<void> _run(Future<Book> Function(Library) add) async {
    final library = LibraryScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final book = await add(library);
      if (!mounted) return;
      setState(() => _added = book);
    } on ImportException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      debugPrint('Книга не добавилась: $e');
      if (mounted) setState(() => _error = 'Книгу не удалось добавить. Попробуйте ещё раз.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFile() async {
    if (_busy) return;
    final List<PlatformFile> files;
    try {
      // На телефонах фильтр по расширению ломается на .fb2 — проверяем сами.
      files = isDesktop
          ? await FilePicker.pickFiles(
              dialogTitle: 'Выберите книгу',
              type: FileType.custom,
              allowedExtensions: supportedExtensions,
            )
          : await FilePicker.pickFiles(dialogTitle: 'Выберите книгу');
    } catch (e) {
      debugPrint('Выбор файла не открылся: $e');
      setState(() => _error = 'Не открылось окно выбора файла.');
      return;
    }
    final file = files.firstOrNull;
    if (file == null) return;
    await _run((library) async => library.addFile(file.name, await file.readAsBytes()));
  }

  Future<void> _dropped(DropDoneDetails details) async {
    setState(() => _dragging = false);
    final file = details.files.firstOrNull;
    if (file == null || _busy) return;
    await _run((library) async => library.addFile(file.name, await file.readAsBytes()));
  }

  Future<void> _pasteText() async {
    final result = await showDialog<(String, String)>(
      context: context,
      barrierColor: Graphite.panelBarrier,
      builder: (_) => const _PasteDialog(),
    );
    if (result == null) return;
    final (title, text) = result;
    await _run((library) => library.addText(text, title: title));
  }

  void _openLibrary() {
    setState(() => _added = null);
    TabSwitcher.of(context)(AppTab.library);
  }

  @override
  Widget build(BuildContext context) {
    final page = TabPage(
      title: 'Добавить книгу',
      spacing: 20,
      maxWidth: 520,
      children: [
        Text(
          'Lumen прочитает вслух любую вашу книгу.',
          style: TextStyle(fontSize: 16, height: 1.45, color: Graphite.textMuted),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_added != null)
              _AddedCard(
                book: _added!,
                onOpen: _openLibrary,
                onMore: () => setState(() => _added = null),
              )
            else ...[
              _DropZone(busy: _busy, dragging: _dragging, onTap: _pickFile),
              const SizedBox(height: 12),
              Text(
                isDesktop
                    ? 'EPUB, FB2, PDF или TXT. Файл можно перетащить в это окно.'
                    : 'EPUB, FB2, PDF или TXT',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: Graphite.textMuted),
              ),
            ],
            if (_error != null) ...[const SizedBox(height: 14), _ErrorCard(text: _error!)],
            if (_added == null) ...[
              const SizedBox(height: 8),
              _WayRow(
                icon: Icons24.paste,
                title: 'Вставить текст',
                text: 'Рассказ или статья из буфера',
                onTap: _busy ? null : _pasteText,
              ),
              _WayRow(
                icon: AppTab.catalog.iconPath,
                title: 'Взять готовую в каталоге',
                text: 'Уже озвучена, слушать можно сразу',
                onTap: () => TabSwitcher.of(context)(AppTab.catalog),
              ),
            ],
          ],
        ),
      ],
    );
    if (!isDesktop) return page;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: _dropped,
      child: page,
    );
  }
}

/// Страница книги, наполовину закрытая рифлёным стеклом, и «Выбрать файл»; на компьютере файл
/// можно бросить на экран.
class _DropZone extends StatelessWidget {
  const _DropZone({required this.busy, required this.dragging, required this.onTap});

  final bool busy;
  final bool dragging;
  final VoidCallback onTap;

  static const _text =
      'Наступила душная январская ночь аргентинского лета. Чёрное небо покрылось звёздами. '
      '«Медуза» спокойно стояла на якоре. Тишина ночи не нарушалась ни всплеском волны, ни '
      'скрипом снастей. Казалось, океан спал глубоким сном. На палубе шхуны лежали полуголые '
      'ловцы жемчуга.';

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: busy ? null : onTap,
    child: CustomPaint(
      foregroundPainter: GlassEdge(
        radius: 30,
        palette: Graphite.palette,
        border: dragging ? Graphite.accent : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: SizedBox(
          height: 310,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: TweenAnimationBuilder<double>(
                    // Файл над окном: стекло отъезжает и открывает страницу.
                    tween: Tween(end: dragging ? .85 : .42),
                    duration: const Duration(milliseconds: 320),
                    curve: Curves.easeOutCubic,
                    builder: (context, done, page) =>
                        FlutedGlass(done: done, edge: 2.5, child: page!),
                    child: const _Page(text: _text),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Glass(
                  radius: 26,
                  fill: Graphite.panelFill,
                  padding: const EdgeInsets.all(12),
                  child: AccentButton(
                    label: busy
                        ? 'Разбираю книгу…'
                        : dragging
                        ? 'Отпустите файл'
                        : Platform.isIOS
                        ? 'Открыть «Файлы»'
                        : 'Выбрать файл',
                    onPressed: onTap,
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

/// Нарисованная страница: одинаковая в обоих стилях, как бумага.
class _Page extends StatelessWidget {
  const _Page({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: ColoredBox(
      color: const Color(0xFFF6F7F5),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 24, 26, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                const Text(
                  'Морской дьявол',
                  style: TextStyle(
                    fontFamily: 'Literata',
                    fontSize: 24,
                    fontVariations: [FontVariation('wght', 700)],
                    color: Color(0xFF1B1F23),
                  ),
                ),
                Text(
                  text,
                  style: const TextStyle(
                    fontFamily: 'Literata',
                    fontSize: 18,
                    height: 1.55,
                    color: Color(0xFF1B1F23),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Другой способ добавить книгу.
class _WayRow extends StatelessWidget {
  const _WayRow({required this.icon, required this.title, required this.text, required this.onTap});

  final String icon;
  final String title;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Graphite.line)),
          ),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Graphite.glassFill,
                  border: Border.all(color: Graphite.glassRim),
                ),
                child: LineIcon(icon),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    Text(text, style: TextStyle(fontSize: 14, color: Graphite.textMuted)),
                  ],
                ),
              ),
              LineIcon(Icons24.forward, color: Graphite.textMuted),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Книга добавлена: обложка, название, формат, главы и примерное время звука.
class _AddedCard extends StatelessWidget {
  const _AddedCard({required this.book, required this.onOpen, required this.onMore});

  final Book book;
  final VoidCallback onOpen;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final characters = book.chapters.fold(0, (sum, c) => sum + c.text.length);
    return Glass(
      radius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            spacing: 14,
            children: [
              SizedBox(width: 64, child: BookCover(book: book, radius: 10, titleSize: 9)),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      'Книга добавлена',
                      style: TextStyle(fontSize: 12, color: Graphite.textMuted),
                    ),
                    Text(
                      book.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    if (book.author != null)
                      Text(book.author!, style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: FactTile(label: 'Формат', value: bookFormat(book)),
              ),
              Expanded(
                child: FactTile(label: 'Глав', value: '${book.chapters.length}'),
              ),
              Expanded(
                child: FactTile(label: 'Звука', value: '≈ ${listeningTime(characters)}'),
              ),
            ],
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: AccentButton(label: 'В библиотеку', onPressed: onOpen),
              ),
              Expanded(
                child: OutlineButton(label: 'Добавить ещё', onPressed: onMore),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Glass(
    radius: 18,
    shadow: false,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(
      spacing: 12,
      children: [
        const LineIcon('M12 8v5M12 16.5v.01M12 3l10 18H2z', size: 20),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14, height: 1.35))),
      ],
    ),
  );
}

/// Окно «Вставить текст»: название и сам текст; кнопка вставляет из буфера.
class _PasteDialog extends StatefulWidget {
  const _PasteDialog();

  @override
  State<_PasteDialog> createState() => _PasteDialogState();
}

class _PasteDialogState extends State<_PasteDialog> {
  final _title = TextEditingController();
  final _text = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _fromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) _text.text = text;
  }

  InputDecoration _field(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: Graphite.textMuted),
    filled: true,
    fillColor: Graphite.glassFill,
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
  );

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Glass(
          radius: 26,
          fill: Graphite.sheetFill,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Вставить текст',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: _fromClipboard,
                    style: TextButton.styleFrom(foregroundColor: Graphite.text),
                    child: const Text('Из буфера'),
                  ),
                ],
              ),
              TextField(
                controller: _title,
                style: TextStyle(color: Graphite.text),
                cursorColor: Graphite.text,
                decoration: _field('Название (необязательно)'),
              ),
              Flexible(
                child: TextField(
                  controller: _text,
                  minLines: 6,
                  maxLines: 12,
                  style: TextStyle(color: Graphite.text, height: 1.4),
                  cursorColor: Graphite.text,
                  decoration: _field('Текст книги или рассказа'),
                ),
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: OutlineButton(
                      label: 'Отмена',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: _text,
                      builder: (context, _) => AccentButton(
                        label: 'Добавить',
                        onPressed: _text.text.trim().isEmpty
                            ? null
                            : () => Navigator.of(context).pop((_title.text, _text.text)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
