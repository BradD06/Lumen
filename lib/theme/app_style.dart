import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../narration/prefs.dart';
import 'app_icon.dart';
import 'graphite.dart';

/// Стиль приложения (Брэд, 23.12.2026): светлый, тёмный или как в системе.
enum AppStyle {
  light('Светлый'),
  dark('Тёмный'),
  system('Как в системе');

  const AppStyle(this.title);

  final String title;

  static AppStyle byName(String? name) =>
      values.firstWhere((s) => s.name == name, orElse: () => system);
}

/// Держит [Graphite.palette] в цветах выбранного стиля и перекрашивает всё приложение, когда
/// стиль меняется. Выбор — свой на каждом устройстве.
class StyleScope extends StatefulWidget {
  const StyleScope({super.key, required this.prefs, required this.builder});

  /// `null` — тёмный без выбора (тесты).
  final Prefs? prefs;
  final WidgetBuilder builder;

  static StyleScopeState of(BuildContext context) =>
      context.findAncestorStateOfType<StyleScopeState>()!;

  @override
  State<StyleScope> createState() => StyleScopeState();
}

class StyleScopeState extends State<StyleScope> with WidgetsBindingObserver {
  static const _key = 'app.style';

  late AppStyle _style = widget.prefs == null
      ? AppStyle.dark
      : AppStyle.byName(widget.prefs!.getString(_key));

  AppStyle get style => _style;
  set style(AppStyle value) {
    if (value == _style) return;
    _style = value;
    widget.prefs?.setString(_key, value.name);
    _apply();
  }

  Palette get _wanted => switch (_style) {
    AppStyle.light => Palette.light,
    AppStyle.dark => Palette.dark,
    AppStyle.system =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.light
          ? Palette.light
          : Palette.dark,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Graphite.palette = _wanted;
    if (widget.prefs != null) _followIcon();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _apply();

  void _followIcon() =>
      unawaited(AppIcon.follow(light: Graphite.isLight, chosen: _style != AppStyle.system));

  void _apply() {
    if (Graphite.palette != _wanted) {
      Graphite.palette = _wanted;
      _repaint(context as Element);
    }
    setState(() {});
    _followIcon();
  }

  /// Цвета берутся из [Graphite] напрямую, поэтому перестроить нужно всё дерево, вместе с
  /// `const`-виджетами и рисунками. Состояние экранов при этом остаётся.
  static void _repaint(Element element) {
    element.markNeedsBuild();
    if (element is RenderObjectElement) element.renderObject.markNeedsPaint();
    element.visitChildren(_repaint);
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: (Graphite.isLight ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(
      systemNavigationBarColor: Colors.transparent,
    ),
    child: widget.builder(context),
  );
}
