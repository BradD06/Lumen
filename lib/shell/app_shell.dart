import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../narration/text_consent.dart';
import '../screens/add_book_screen.dart';
import '../screens/home_screen.dart' show HomeHeader;
import '../screens/library_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/voices_screen.dart';
import '../screens/tab_page.dart';
import '../theme/fading_glass.dart';
import '../theme/glass.dart';
import 'island.dart';
import 'mini_player.dart';
import 'profile_button.dart';
import 'tabs.dart';

/// Корень окна: три раздела и плавающий остров внизу.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppTab _tab = AppTab.home;

  /// На главной открыта книга или глава: тогда в углу «Назад», а не профиль.
  final _bookOpen = ValueNotifier<bool>(false);

  /// Видна шапка главной: открыта сама главная, а не её раздел и не книга.
  bool get _homeHeader => _tab == AppTab.home && homeAtRoot.value && !_bookOpen.value;

  NarrationController? _narration;
  bool _asking = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = NarrationScope.read(context);
    if (identical(n, _narration)) return;
    _narration?.consentAsked.removeListener(_askConsent);
    _narration = n..consentAsked.addListener(_askConsent);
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
    _bookOpen.dispose();
    super.dispose();
  }

  void _select(AppTab tab) {
    if (tab != _tab) setState(() => _tab = tab);
  }

  static bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;

  SingleActivator _cmd(LogicalKeyboardKey key) =>
      SingleActivator(key, meta: _apple, control: !_apple);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + TabPage.windowBar;
    return CallbackShortcuts(
      bindings: {
        // ⌘1…⌘3 — разделы острова, ⌘, — профиль.
        for (final tab in AppTab.values) _cmd(tab.key): () => _select(tab),
        _cmd(LogicalKeyboardKey.keyO): () => _select(AppTab.add),
      },
      child: Focus(
        autofocus: true,
        child: TabSwitcher(
          select: _select,
          bookOpen: _bookOpen,
          child: Scaffold(
            body: AppBackground(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: IndexedStack(
                      index: _tab.index,
                      children: const [
                        LibraryScreen(),
                        AddBookScreen(),
                        VoicesScreen(),
                        SettingsScreen(),
                      ],
                    ),
                  ),
                  // Шапка раздела: стекло под часами и кружком профиля, прокрученный текст
                  // уходит под него и размывается, как под шапкой главы. В открытой книге
                  // у экрана своя шапка.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: ListenableBuilder(
                      listenable: Listenable.merge([_bookOpen, homeAtRoot]),
                      builder: (context, glass) => Visibility(
                        visible: !(_bookOpen.value && _tab == AppTab.home),
                        // Под приветствием стекло плотное на всю высоту строки.
                        child: SizedBox(
                          height:
                              top +
                              ProfileButton.top +
                              (_homeHeader ? ProfileButton.size + 24 : ProfileButton.size / 2 + 30),
                          child: glass,
                        ),
                      ),
                      child: const FadingGlass(fadeEdge: AxisDirection.down),
                    ),
                  ),
                  // Профиль — только в разделах; в открытой книге на его месте «Назад»
                  // (Брэд, 27.11.2026).
                  Positioned(
                    left: ProfileButton.left,
                    top: top + ProfileButton.top,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _bookOpen,
                      builder: (context, bookOpen, button) {
                        final hidden = bookOpen && _tab == AppTab.home;
                        return IgnorePointer(
                          ignoring: hidden,
                          child: ExcludeSemantics(
                            excluding: hidden,
                            child: AnimatedOpacity(
                              opacity: hidden ? 0 : 1,
                              duration: const Duration(milliseconds: 160),
                              child: button,
                            ),
                          ),
                        );
                      },
                      child: ProfileButton(
                        selected: _tab == AppTab.profile,
                        onTap: () => _select(AppTab.profile),
                      ),
                    ),
                  ),
                  // Шапка главной: приветствие, цель дня и поиск. В разделах главной
                  // («Книги», «Авторы», поиск) и в открытой книге её нет.
                  // Она есть всегда (прячется), чтобы остров не перестраивался.
                  Positioned(
                    left: ProfileButton.left + ProfileButton.size + 12,
                    right: ProfileButton.left,
                    top: top + ProfileButton.top,
                    height: ProfileButton.size,
                    child: ListenableBuilder(
                      listenable: Listenable.merge([_bookOpen, homeAtRoot]),
                      builder: (context, header) {
                        final hidden = !_homeHeader;
                        return IgnorePointer(
                          ignoring: hidden,
                          child: ExcludeSemantics(
                            excluding: hidden,
                            child: AnimatedOpacity(
                              opacity: hidden ? 0 : 1,
                              duration: const Duration(milliseconds: 160),
                              child: header,
                            ),
                          ),
                        );
                      },
                      child: HomeHeader(onSearch: () => librarySearchRequests.value++),
                    ),
                  ),
                  // Мини-плеер над островом, пока книга играет, на любой ширине окна
                  // (Брэд, 06.12.2026); в книге его место — плеер.
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: islandClearance(context) + MiniPlayer.gap,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _bookOpen,
                      builder: (context, bookOpen, player) {
                        final hidden = bookOpen && _tab == AppTab.home;
                        return IgnorePointer(
                          ignoring: hidden,
                          child: ExcludeSemantics(
                            excluding: hidden,
                            child: AnimatedOpacity(
                              opacity: hidden ? 0 : 1,
                              duration: const Duration(milliseconds: 200),
                              child: player,
                            ),
                          ),
                        );
                      },
                      child: const Center(child: MiniPlayer()),
                    ),
                  ),
                  // В открытой книге остров уезжает вниз, его место занимает плеер
                  // (Брэд, 27.11.2026).
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: islandBottom(context),
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _bookOpen,
                      builder: (context, bookOpen, island) {
                        final hidden = bookOpen && _tab == AppTab.home;
                        return IgnorePointer(
                          ignoring: hidden,
                          child: ExcludeSemantics(
                            excluding: hidden,
                            child: AnimatedSlide(
                              offset: hidden ? const Offset(0, 1.6) : Offset.zero,
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              child: AnimatedOpacity(
                                opacity: hidden ? 0 : 1,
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

/// Даёт экранам переключить раздел (например, «Добавить книгу» с главной)
/// и сказать окну, что на главной открыта книга.
class TabSwitcher extends InheritedWidget {
  const TabSwitcher({
    super.key,
    required this.select,
    required this.bookOpen,
    required super.child,
  });

  final ValueChanged<AppTab> select;

  /// `true`, пока на главной открыта карточка книги или текст главы.
  final ValueNotifier<bool> bookOpen;

  static ValueChanged<AppTab> of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabSwitcher>()!.select;

  static ValueNotifier<bool>? bookOpenOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabSwitcher>()?.bookOpen;

  @override
  bool updateShouldNotify(TabSwitcher oldWidget) => false;
}
