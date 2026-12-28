import 'dart:async';
import 'dart:convert';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_infos.dart';
import '../library/book_look_art.dart';
import '../library/cover_tint.dart';
import '../library/library_scope.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../screens/book_screen.dart' show BookMode;
import '../screens/home_screen.dart' show StartedBook, findStarted, listenTo;
import '../shell/app_navigator.dart';
import '../shell/tabs.dart';
import '../theme/graphite.dart';
import 'widget_art.dart';
import 'widget_bridge.dart';
import 'listen_now.dart';

/// Держит виджет «Продолжить слушать» свежим и выполняет то, что на нём нажали.
class WidgetFeed extends StatefulWidget {
  const WidgetFeed({super.key, required this.select, required this.child});

  /// Открыть раздел приложения.
  final ValueChanged<AppTab> select;
  final Widget child;

  @override
  State<WidgetFeed> createState() => _WidgetFeedState();
}

class _WidgetFeedState extends State<WidgetFeed> with WidgetsBindingObserver {
  final WidgetBridge? _bridge = WidgetBridge.instance;
  BookStore? _store;
  NarrationController? _narration;
  BookInfos? _infos;
  BookLooks? _looks;
  StreamSubscription<List<Book>>? _watch;
  List<Book>? _books;
  Timer? _soon;
  Timer? _minute;

  /// Последнее показанное: одно и то же виджету дважды не отправляется.
  String? _shown;
  Object? _art;
  bool _showing = false;
  bool _again = false;

  @override
  void initState() {
    super.initState();
    if (_bridge == null) return;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bridge.listen(_command));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bridge == null || _store != null) return;
    _store = LibraryScope.of(context).store;
    _narration = NarrationScope.read(context)..addListener(_later);
    _infos = BookInfosScope.maybeOf(context)?..addListener(_later);
    _looks = BookLooksScope.maybeOf(context)?..addListener(_later);
    _watch = _store!.watchBooks().listen((books) {
      _books = books;
      _later();
    });
  }

  @override
  void dispose() {
    _bridge?.stop();
    _watch?.cancel();
    _soon?.cancel();
    _minute?.cancel();
    _narration?.removeListener(_later);
    _infos?.removeListener(_later);
    _looks?.removeListener(_later);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Приложение сворачивают: место в книге на виджете — последнее.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _soon?.cancel();
      unawaited(_show());
    }
  }

  /// Изменений бывает много подряд (озвучка сообщает о каждой фразе): собрать их в одно.
  void _later() {
    _soon ??= Timer(const Duration(milliseconds: 400), () {
      _soon = null;
      unawaited(_show());
    });
    // Пока книга играет, «осталось» уменьшается само.
    final playing = _narration!.state.playing;
    if (playing) {
      _minute ??= Timer.periodic(const Duration(minutes: 1), (_) => unawaited(_show()));
    } else {
      _minute?.cancel();
      _minute = null;
    }
  }

  Future<void> _show() async {
    _soon = null;
    final books = _books;
    if (books == null || !mounted) return;
    if (_showing) {
      _again = true;
      return;
    }
    _showing = true;
    try {
      final state = await ListenNow.read(_narration!, _store!, books, _infos?.all ?? const {});
      final book = state.book;
      final looks = _looks;
      final look = book == null ? BookLook.none : looks?.of(book.id) ?? BookLook.none;
      final tint = book == null
          ? null
          : await CoverTint.of(book, look, picture: looks?.picture(look.coverPicture));
      final json = {
        ...state.toJson(),
        'dark': Palette.dark.tinted(tint).accent.toARGB32(),
        'light': Palette.light.tinted(tint).accent.toARGB32(),
      };
      final art = book == null ? null : (book.id, book.title, book.author, look, book.coverPath);
      final text = jsonEncode(json);
      if (text == _shown && art == _art || !mounted) return;
      final pictures = art == null || art == _art || looks == null
          ? null
          : await WidgetArt.of(book!, looks, View.of(context));
      if (!mounted) return;
      await _bridge!.show(json, cover: pictures?.$1, back: pictures?.$2);
      _shown = text;
      _art = art;
    } catch (error) {
      debugPrint('Виджет не обновился: $error');
    } finally {
      _showing = false;
      if (_again) {
        _again = false;
        _later();
      }
    }
  }

  Future<void> _command(WidgetCommand command) async {
    // Приложение могло открыться этим же нажатием: сначала книги.
    for (var i = 0; _books == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final store = _store, n = _narration;
    if (!mounted || store == null || n == null) return;
    switch (command) {
      case WidgetCommand.add:
        widget.select(AppTab.add);
      case WidgetCommand.next:
        widget.select(AppTab.home);
      case WidgetCommand.open || WidgetCommand.toggle:
        final playing = n.text == null ? null : n.book;
        if (command == WidgetCommand.toggle && playing != null) return n.toggle();
        StartedBook? started;
        if (playing == null) {
          started = (await findStarted(store, _books!, _infos?.all ?? const {})).firstOrNull;
        }
        final book = playing ?? started?.book;
        if (book == null || !mounted) return;
        openBook(book, null, command == WidgetCommand.toggle ? BookMode.listen : null);
        if (command == WidgetCommand.open) return;
        // Звук и сервер поднимаются пару секунд после запуска.
        await n.ready.timeout(const Duration(seconds: 15), onTimeout: () {});
        if (!mounted || n.state.playing || started == null) return;
        listenTo(n, started, store);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
