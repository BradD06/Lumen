import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'tabs.dart';

/// Размеры острова (макет «Экран», Брэд, 23.12.2026).
abstract final class IslandMetrics {
  static const buttonHeight = 58.0;
  static const padding = 5.0;
  static const height = buttonHeight + padding * 2;
  static const maxWidth = 520.0;

  static const move = Duration(milliseconds: 360);

  /// Доли ширины кнопок: у длинной подписи места больше.
  static const _shares = {
    AppTab.home: 1.05,
    AppTab.catalog: 1.0,
    AppTab.library: 1.3,
    AppTab.add: 1.1,
    AppTab.voices: .95,
  };

  /// Место кнопки раздела в острове шириной [width]: левый край и ширина.
  static (double, double) slot(AppTab tab, double width) {
    final unit = (width - padding * 2) / _shares.values.fold(0.0, (a, b) => a + b);
    var left = padding;
    for (final t in AppTab.island) {
      if (t == tab) break;
      left += _shares[t]! * unit;
    }
    return (left, _shares[tab]! * unit);
  }
}

/// Плавающий остров внизу по центру — на всех системах, без бокового меню. Открытый раздел
/// лежит на песочной плашке, она переезжает к новому. В профиле плашки нет.
class NavIsland extends StatelessWidget {
  const NavIsland({super.key, required this.selected, required this.onSelect});

  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: IslandMetrics.maxWidth),
    child: Glass(
      radius: IslandMetrics.height / 2,
      fill: Graphite.islandFill,
      border: Graphite.islandBorder,
      child: SizedBox(
        height: IslandMetrics.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              children: [
                _Pill(selected: selected, width: width),
                for (final tab in AppTab.island)
                  Positioned(
                    left: IslandMetrics.slot(tab, width).$1,
                    top: IslandMetrics.padding,
                    width: IslandMetrics.slot(tab, width).$2,
                    height: IslandMetrics.buttonHeight,
                    child: _IslandButton(
                      tab: tab,
                      selected: tab == selected,
                      onTap: () => onSelect(tab),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _Pill extends StatefulWidget {
  const _Pill({required this.selected, required this.width});

  final AppTab selected;
  final double width;

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  /// Последний раздел острова: пока открыт профиль, плашка прячется на его месте.
  late var _shown = widget.selected.inIsland ? widget.selected : AppTab.home;
  var _jump = false;

  @override
  void didUpdateWidget(_Pill old) {
    super.didUpdateWidget(old);
    // Из профиля плашка появляется сразу на месте раздела, а не едет от прошлого.
    _jump = !old.selected.inIsland || old.width != widget.width;
    if (widget.selected.inIsland) _shown = widget.selected;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final (left, width) = IslandMetrics.slot(_shown, widget.width);
    return AnimatedPositioned(
      duration: still || _jump ? Duration.zero : IslandMetrics.move,
      curve: Curves.easeInOutCubicEmphasized,
      left: left,
      width: width,
      top: IslandMetrics.padding,
      height: IslandMetrics.buttonHeight,
      child: AnimatedOpacity(
        key: const Key('island-pill'),
        opacity: widget.selected.inIsland ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: DecoratedBox(
          decoration: ShapeDecoration(shape: const StadiumBorder(), color: Graphite.accent),
        ),
      ),
    );
  }
}

class _IslandButton extends StatefulWidget {
  const _IslandButton({required this.tab, required this.selected, required this.onTap});

  final AppTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_IslandButton> createState() => _IslandButtonState();
}

class _IslandButtonState extends State<_IslandButton> {
  bool _focused = false;

  static bool get _apple =>
      defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final tab = widget.tab;
    final on = widget.selected;
    final color = on ? Graphite.onAccent : Graphite.islandOffText;
    return Tooltip(
      message: '${tab.label}  ${_apple ? '⌘' : 'Ctrl+'}${tab.keyLabel}',
      child: Semantics(
        selected: on,
        button: true,
        label: tab.label,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (f) => setState(() => _focused = f),
            customBorder: const StadiumBorder(),
            focusColor: Colors.transparent,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: StadiumBorder(
                  // Фокус клавиатуры — рамка.
                  side: _focused ? BorderSide(color: Graphite.text, width: 1.5) : BorderSide.none,
                ),
              ),
              child: TweenAnimationBuilder<Color?>(
                duration: const Duration(milliseconds: 240),
                tween: ColorTween(end: color),
                builder: (context, color, _) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    SvgPicture.string(
                      tab.iconSvg,
                      width: 22,
                      height: 22,
                      colorFilter: ColorFilter.mode(color!, BlendMode.srcIn),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.15,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            tab.label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.15,
                              fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                              color: color,
                            ),
                          ),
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
