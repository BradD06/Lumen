import 'package:lumen_core/lumen_core.dart' show Book;
import 'package:material_ui/material_ui.dart';

import '../screens/book_screen.dart' show BookMode, bookRoute;
import '../screens/catalog_book_screen.dart';

/// Стек экранов поверх разделов: книга, полка, страница книги каталога. Остров, профиль и
/// мини-плеер лежат над ним и прячутся, пока в стеке открыт экран.
final appNavigator = GlobalKey<NavigatorState>(debugLabel: 'Экраны');

/// Открыть книгу на главе [chapter] (нажатие на мини-плеер); без главы — с места, где
/// читатель остановился. Экраны, открытые раньше, закрываются.
void openBook(Book book, [int? chapter, BookMode? mode]) =>
    _openAlone(bookRoute(book, chapter: chapter, mode: mode));

/// Страница книги каталога (нажатие на мини-плеер, пока играет отрывок).
void openCatalogBook(String id) => _openAlone(catalogBookRoute(id));

void _openAlone(Route<void> route) => appNavigator.currentState
  ?..popUntil((route) => route.isFirst)
  ..push(route);

class AppNavigator extends StatefulWidget {
  const AppNavigator({super.key, required this.open, required this.child});

  /// Становится `true`, пока поверх разделов что-то открыто.
  final ValueNotifier<bool> open;

  /// Разделы.
  final Widget child;

  @override
  State<AppNavigator> createState() => _AppNavigatorState();
}

class _AppNavigatorState extends State<AppNavigator> {
  /// Свой контроллер перелётов обложки: вложенному навигатору нужен отдельный.
  final _heroes = MaterialApp.createMaterialHeroController();
  late final _depth = _DepthObserver(() {
    if (mounted) widget.open.value = appNavigator.currentState?.canPop() ?? false;
  });

  @override
  void dispose() {
    _heroes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => NavigatorPopHandler(
    onPopWithResult: (_) => appNavigator.currentState?.maybePop(),
    child: HeroControllerScope(
      controller: _heroes,
      child: Navigator(
        key: appNavigator,
        // Фокус остаётся у окна, иначе ⌘1…⌘5 перестают работать.
        requestFocus: false,
        observers: [_depth],
        onGenerateRoute: (_) => PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => widget.child,
          transitionDuration: Duration.zero,
        ),
      ),
    ),
  );
}

/// Сообщает о каждом переходе в стеке.
class _DepthObserver extends NavigatorObserver {
  _DepthObserver(this.changed);

  final VoidCallback changed;

  // Во время перехода Navigator занят: проверяем глубину после кадра.
  void _later() => WidgetsBinding.instance.addPostFrameCallback((_) => changed());

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _later();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _later();
}
