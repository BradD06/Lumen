import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../figures/figure_views.dart';
import '../library/widgets.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/text_consent.dart';
import '../screens/add_book_screen.dart';
import '../screens/catalog_screen.dart';
import '../screens/home_screen.dart';
import '../screens/library_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/voices_screen.dart';
import '../screens/tab_page.dart';
import '../theme/fading_glass.dart';
import '../theme/glass.dart';
import '../widget/widget_feed.dart';
import 'app_navigator.dart';
import 'island.dart';
import 'mini_player.dart';
import 'profile_button.dart';
import 'tabs.dart';

/// Корень окна: разделы, над ними открытая книга, внизу плавающий остров.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _tabs = ValueNotifier<AppTab>(AppTab.home);
  AppTab get _tab => _tabs.value;

  /// Поверх разделов открыт экран (книга, полка, книга каталога): тогда остров и профиль
  /// спрятаны, у экрана своя кнопка «Назад».
  final _bookOpen = ValueNotifier<bool>(false);

  /// Какой голосовой сервер каталог уже спрашивали и какой у слушателя был тариф.
  (Uri, String?)? _catalogFor;
  bool _catalogAsked = false;
  Object? _planFor;

  NarrationController? _narration;
  bool _asking = false;
  bool _giving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = NarrationScope.read(context);
    final plan = AccountScope.of(context)?.account?.plan;
    if (plan != null && _planFor != null && plan != _planFor) unawaited(n.catalog.refresh());
    _planFor = plan ?? _planFor;
    if (identical(n, _narration)) return;
    _narration?.consentAsked.removeListener(_askConsent);
    _narration?.removeListener(_loadCatalog);
    _narration?.figures.arrived.removeListener(_giveFigures);
    n.figures.arrived.addListener(_giveFigures);
    _narration = n
      ..consentAsked.addListener(_askConsent)
      ..addListener(_loadCatalog);
    _loadCatalog();
  }

  /// Список готовых книг: при запуске, с новым сервером и когда поменялся тариф.
  void _loadCatalog() {
    final n = _narration!;
    final link = n.serverLink;
    final from = link == null ? null : (link.baseUrl, link.key);
    if (_catalogAsked && _catalogFor == from) return;
    _catalogAsked = true;
    _catalogFor = from;
    unawaited(n.catalog.refresh());
    unawaited(n.figures.refresh());
  }

  /// Книга дочитана, за неё дали фигурку: показать её. Пока окно открыто, новые ждут.
  Future<void> _giveFigures() async {
    final figures = _narration!.figures;
    if (_giving || !mounted || figures.arrived.value.isEmpty) return;
    _giving = true;
    try {
      while (mounted && figures.arrived.value.isNotEmpty) {
        final given = figures.arrived.value;
        figures.arrived.value = const [];
        if (await showFigureGift(context, figures, given) && mounted) _select(AppTab.library);
      }
    } finally {
      _giving = false;
    }
  }

  /// «Слушать» впервые: спросить, можно ли отправлять текст книги серверу голоса.
  Future<void> _askConsent() async {
    if (_asking || !mounted) return;
    _asking = true;
    try {
      final allowed = await showTextConsent(context);
      if (allowed == null || !mounted) return;
      allowed ? _narration?.allowServerText() : _narration?.declineServerText();
    } finally {
      _asking = false;
    }
  }

  @override
  void dispose() {
    _narration?.consentAsked.removeListener(_askConsent);
    _narration?.removeListener(_loadCatalog);
    _narration?.figures.arrived.removeListener(_giveFigures);
    _tabs.dispose();
    _bookOpen.dispose();
    super.dispose();
  }

  void _select(AppTab tab) {
    // Раздел лежит под открытой книгой: чтобы его увидеть, она закрывается.
    if (_bookOpen.value) appNavigator.currentState?.popUntil((route) => route.isFirst);
    if (tab == AppTab.catalog) unawaited(_narration!.catalog.refresh());
    if (tab != _tab) setState(() => _tabs.value = tab);
  }

  /// Кружок «Поиск»: в библиотеке — по своим книгам, на главной — по каталогу, а пока
  /// его нет, тоже по своим.
  void _search() {
    if (_tab == AppTab.library || _narration!.catalog.list.isEmpty) {
      _select(AppTab.library);
      librarySearchRequests.value++;
    } else {
      _select(AppTab.catalog);
      catalogRequests.value = const CatalogRequest.search();
    }
  }

  /// То, что есть только в разделах: прячется, пока открыта книга.
  Widget _overTabs(Widget child, {Listenable? also, bool Function()? when}) => ListenableBuilder(
    listenable: also == null ? _bookOpen : Listenable.merge([_bookOpen, also]),
    builder: (context, child) {
      final hidden = _bookOpen.value || !(when?.call() ?? true);
      return IgnorePointer(
        ignoring: hidden,
        child: ExcludeSemantics(
          excluding: hidden,
          child: AnimatedOpacity(
            opacity: hidden ? 0 : 1,
            duration: const Duration(milliseconds: 180),
            child: child,
          ),
        ),
      );
    },
    child: child,
  );

  static bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;

  SingleActivator _cmd(LogicalKeyboardKey key) =>
      SingleActivator(key, meta: _apple, control: !_apple);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + TabPage.windowBar;
    return CallbackShortcuts(
      bindings: {
        // ⌘1…⌘5 — разделы острова, ⌘, — профиль.
        for (final tab in AppTab.values) _cmd(tab.key): () => _select(tab),
        _cmd(LogicalKeyboardKey.keyO): () => _select(AppTab.add),
      },
      child: Focus(
        autofocus: true,
        child: TabSwitcher(
          select: _select,
          bookOpen: _bookOpen,
          child: WidgetFeed(
            select: _select,
            child: Scaffold(
              body: AppBackground(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AppNavigator(
                        open: _bookOpen,
                        child: _TabStack(tabs: _tabs),
                      ),
                    ),
                    // Стекло под часами и кружками: прокрученный текст уходит под него.
                    // На главной вверху обложка, там стекло появляется после неё.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: top + ProfileButton.top + ProfileButton.size / 2 + 30,
                      child: ListenableBuilder(
                        listenable: Listenable.merge([_bookOpen, homeUnderCover]),
                        builder: (context, glass) => Visibility(
                          visible:
                              !_bookOpen.value && !(_tab == AppTab.home && homeUnderCover.value),
                          child: glass!,
                        ),
                        child: const FadingGlass(fadeEdge: AxisDirection.down),
                      ),
                    ),
                    Positioned(
                      left: ProfileButton.left,
                      top: top + ProfileButton.top,
                      child: _overTabs(
                        ProfileButton(
                          selected: _tab == AppTab.profile,
                          onTap: () => _select(AppTab.profile),
                        ),
                      ),
                    ),
                    if (_tab == AppTab.home || _tab == AppTab.library)
                      Positioned(
                        right: ProfileButton.left,
                        top: top + ProfileButton.top,
                        child: _overTabs(
                          GlassIconButton(icon: Icons24.search, label: 'Поиск', onPressed: _search),
                          also: libraryAtRoot,
                          when: () => _tab == AppTab.home || libraryAtRoot.value,
                        ),
                      ),
                    // Мини-плеер над островом, пока книга играет, на любой ширине окна
                    // (Брэд, 06.12.2026); в книге его место — плеер.
                    Positioned(
                      key: const Key('mini-player'),
                      left: 12,
                      right: 12,
                      bottom: islandClearance(context) + MiniPlayer.gap,
                      child: _overTabs(const Center(child: MiniPlayer())),
                    ),
                    // В открытой книге остров уезжает вниз, его место занимает плеер
                    // (Брэд, 27.11.2026).
                    // Ключ: кнопка «Поиск» выше то есть, то нет, а остров должен оставаться тем же,
                    // иначе кружок прыгает, а не едет.
                    Positioned(
                      key: const Key('island'),
                      left: 12,
                      right: 12,
                      bottom: islandBottom(context),
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _bookOpen,
                        builder: (context, bookOpen, island) {
                          return IgnorePointer(
                            ignoring: bookOpen,
                            child: ExcludeSemantics(
                              excluding: bookOpen,
                              child: AnimatedSlide(
                                offset: bookOpen ? const Offset(0, 1.6) : Offset.zero,
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                child: AnimatedOpacity(
                                  opacity: bookOpen ? 0 : 1,
                                  duration: const Duration(milliseconds: 200),
                                  child: island,
                                ),
                              ),
                            ),
                          );
                        },
                        child: Center(
                          child: NavIsland(selected: _tab, onSelect: _select),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Отступ острова от низа окна.
double islandBottom(BuildContext context) {
  final bottom = MediaQuery.paddingOf(context).bottom;
  return (bottom > 0 ? bottom : 12) + 12;
}

/// Сколько места снизу занимает остров вместе с кружком над ним:
/// панели экрана (прогресс, плеер) ставятся выше.
double islandClearance(BuildContext context) =>
    islandBottom(context) + IslandMetrics.height + IslandMetrics.lift;

/// Разделы: видно один, остальные помнят своё место.
class _TabStack extends StatelessWidget {
  const _TabStack({required this.tabs});

  final ValueNotifier<AppTab> tabs;

  static const _screens = {
    AppTab.home: HomeScreen(),
    AppTab.catalog: CatalogScreen(),
    AppTab.library: LibraryScreen(),
    AppTab.add: AddBookScreen(),
    AppTab.voices: VoicesScreen(),
    AppTab.profile: SettingsScreen(),
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: tabs,
    builder: (context, shown, _) => IndexedStack(
      index: shown.index,
      children: [
        // Одна книга бывает и на главной, и в библиотеке: перелетает только обложка с экрана.
        for (final tab in AppTab.values) HeroMode(enabled: tab == shown, child: _screens[tab]!),
      ],
    ),
  );
}

/// Даёт экранам переключить раздел (например, «Добавить книгу» с главной)
/// и узнать, открыта ли поверх разделов книга.
class TabSwitcher extends InheritedWidget {
  const TabSwitcher({
    super.key,
    required this.select,
    required this.bookOpen,
    required super.child,
  });

  final ValueChanged<AppTab> select;

  /// `true`, пока поверх разделов открыта книга, полка или страница каталога.
  final ValueNotifier<bool> bookOpen;

  static ValueChanged<AppTab> of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabSwitcher>()!.select;

  static ValueNotifier<bool>? bookOpenOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabSwitcher>()?.bookOpen;

  @override
  bool updateShouldNotify(TabSwitcher oldWidget) => false;
}
