import 'package:material_ui/material_ui.dart';

import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../sync/sync_scope.dart';
import '../theme/graphite.dart';
import 'avatar_controller.dart';

/// Даёт экранам аватарку: одна на всё приложение.
class AvatarScope extends StatefulWidget {
  const AvatarScope({super.key, this.fetch, required this.child});

  /// Чем качать фото Google; `null` — из сети.
  final PhotoFetcher? fetch;
  final Widget child;

  static AvatarController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AvatarInherited>()!.notifier!;

  @override
  State<AvatarScope> createState() => _AvatarScopeState();
}

class _AvatarScopeState extends State<AvatarScope> {
  AvatarController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Библиотека, настройки и синхронизация живут всё время работы приложения.
    _controller ??= AvatarController(
      store: LibraryScope.of(context).store,
      prefs: NarrationScope.read(context).prefs,
      sync: SyncScope.of(context),
      fetch: widget.fetch,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _AvatarInherited(notifier: _controller, child: widget.child);
}

class _AvatarInherited extends InheritedNotifier<AvatarController> {
  const _AvatarInherited({required super.notifier, required super.child});
}

/// Кружок аватарки: фото, первая буква имени или значок человека.
class AvatarCircle extends StatelessWidget {
  const AvatarCircle({super.key, required this.size, this.photo, this.letter});

  final double size;
  final ImageProvider? photo;
  final String? letter;

  @override
  Widget build(BuildContext context) {
    final mark = Center(
      child: letter == null
          ? LineIcon(Icons24.person, size: size * .48)
          : Text(
              letter!,
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: size * .42, height: 1, fontWeight: FontWeight.w600),
            ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Graphite.track),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Graphite.islandBorder),
      ),
      child: photo == null
          ? mark
          : Image(
              image: photo!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => mark,
            ),
    );
  }
}
