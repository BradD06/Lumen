import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Набор цветов одного стиля приложения (docs/DESIGN.md).
class Palette {
  const Palette({
    required this.brightness,
    required this.background,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.line,
    required this.track,
    required this.accent,
    required this.onAccent,
    required this.amber,
    required this.onAmber,
    required this.amberSoft,
    required this.danger,
    required this.sentenceMark,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorder,
    required this.glassHighlight,
    required this.glassRim,
    required this.glassShadow,
    required this.hairlineFill,
    required this.hairlineBorder,
    required this.islandFill,
    required this.islandBorder,
    required this.islandOn,
    required this.islandOffText,
    required this.panelFill,
    required this.panelBarrier,
    required this.sheetFill,
    required this.emptyArt,
  });

  final Brightness brightness;

  /// Фон экрана.
  final Color background;
  final Color text;
  final Color textMuted;
  final Color textFaint;

  /// Тонкие линии.
  final Color line;

  /// Пустая часть полосы прогресса.
  final Color track;

  /// Главная кнопка и выбранное.
  final Color accent;

  /// Текст на акценте.
  final Color onAccent;

  /// Прогресс и мелкие значки в цвет акцента: читается на фоне.
  final Color amber;
  final Color onAmber;
  final Color amberSoft;

  /// Только удаление.
  final Color danger;

  /// Предложение под голосом.
  final Color sentenceMark;

  /// Карточка.
  final Color glassFill;

  /// Кнопка на карточке.
  final Color glassFillStrong;

  /// Рамка невыбранного.
  final Color glassBorder;

  /// Свет на верхней кромке стекла и тонкий край по бокам.
  final Color glassHighlight;
  final Color glassRim;
  final Color glassShadow;
  final Color hairlineFill;
  final Color hairlineBorder;
  final Color islandFill;
  final Color islandBorder;
  final Color islandOn;
  final Color islandOffText;

  /// Всплывающие окна.
  final Color panelFill;
  final Color panelBarrier;

  /// Окна снизу и по центру.
  final Color sheetFill;

  /// Пластинка и пустая обложка.
  final Color emptyArt;

  /// Те же цвета на странице книги: у неё своя тема, и кнопки читалки идут за ней.
  Palette onPage({
    required Color page,
    required Color ink,
    required Color muted,
    required Color panel,
    required Color tile,
  }) => Palette(
    brightness: brightness,
    background: page,
    text: ink,
    textMuted: muted,
    textFaint: muted,
    line: tile,
    track: tile,
    accent: accent,
    onAccent: onAccent,
    amber: amber,
    onAmber: onAmber,
    amberSoft: amberSoft,
    danger: danger,
    sentenceMark: sentenceMark,
    glassFill: tile,
    glassFillStrong: tile,
    glassBorder: tile,
    glassHighlight: glassHighlight,
    glassRim: glassRim,
    glassShadow: glassShadow,
    hairlineFill: panel,
    hairlineBorder: panel,
    islandFill: panel,
    islandBorder: islandBorder,
    islandOn: tile,
    islandOffText: ink,
    panelFill: panel,
    panelBarrier: panelBarrier,
    sheetFill: panel,
    emptyArt: emptyArt,
  );

  static const dark = Palette(
    brightness: Brightness.dark,
    background: Color(0xFF22262B),
    text: Color(0xFFF4F6F7),
    textMuted: Color(0xFFA9B2BA),
    textFaint: Color(0xFF95A0A9),
    line: Color(0x24FFFFFF),
    track: Color(0x2EFFFFFF),
    accent: Color(0xFFB4DDE8),
    onAccent: Color(0xFF10181B),
    amber: Color(0xFFB4DDE8),
    onAmber: Color(0xFF10181B),
    amberSoft: Color(0x29B4DDE8),
    danger: Color(0xFFFF9C92),
    sentenceMark: Color(0x1AFFFFFF),
    glassFill: Color(0x13FFFFFF),
    glassFillStrong: Color(0x24FFFFFF),
    glassBorder: Color(0x42FFFFFF),
    glassHighlight: Color(0x57FFFFFF),
    glassRim: Color(0x17FFFFFF),
    glassShadow: Color(0x5C04080C),
    hairlineFill: Color(0x943E464F),
    hairlineBorder: Color(0x24FFFFFF),
    islandFill: Color(0x99424B55),
    islandBorder: Color(0x24FFFFFF),
    islandOn: Color(0x24FFFFFF),
    islandOffText: Color(0xFFF4F6F7),
    panelFill: Color(0xC7343B43),
    panelBarrier: Color(0x66000000),
    sheetFill: Color(0xE0333A42),
    emptyArt: Color(0xFF333A42),
  );

  static const light = Palette(
    brightness: Brightness.light,
    background: Color(0xFFE3E8EB),
    text: Color(0xFF14181C),
    textMuted: Color(0xFF4F5962),
    textFaint: Color(0xFF5B656E),
    line: Color(0x21141E28),
    track: Color(0x2E141E28),
    accent: Color(0xFF1F5264),
    onAccent: Color(0xFFFFFFFF),
    amber: Color(0xFF1F5264),
    onAmber: Color(0xFFFFFFFF),
    amberSoft: Color(0x291F5264),
    danger: Color(0xFFB3261E),
    sentenceMark: Color(0x1414283C),
    glassFill: Color(0x8CFFFFFF),
    glassFillStrong: Color(0x14142028),
    glassBorder: Color(0x33141E28),
    glassHighlight: Color(0xF2FFFFFF),
    glassRim: Color(0x8CFFFFFF),
    glassShadow: Color(0x33283846),
    hairlineFill: Color(0x9EFFFFFF),
    hairlineBorder: Color(0x21141E28),
    islandFill: Color(0xA3FFFFFF),
    islandBorder: Color(0xE6FFFFFF),
    islandOn: Color(0x14142028),
    islandOffText: Color(0xFF14181C),
    panelFill: Color(0xCCF6F9FA),
    panelBarrier: Color(0x4D14181C),
    sheetFill: Color(0xEBF3F6F7),
    emptyArt: Color(0xFF333A42),
  );

  /// Те же цвета с акцентом нынешней книги. [seed] — главный цвет её обложки: оттенок остаётся
  /// её, а светлота подбирается, чтобы кнопки и подписи читались на фоне стиля.
  Palette tinted(Color? seed) {
    if (seed == null) return this;
    final hsl = HSLColor.fromColor(seed);
    final dark = brightness == Brightness.dark;
    // Почти серая обложка даёт спокойный серый акцент, без придуманного цвета.
    final saturation = hsl.saturation < .1 ? hsl.saturation : hsl.saturation.clamp(.45, .85);
    final want = dark ? 9.0 : 5.6;
    var lightness = dark ? .6 : .46;
    Color at(double l) => HSLColor.fromAHSL(1, hsl.hue, saturation, l).toColor();
    while (lightness > .1 && lightness < .92 && contrastOf(at(lightness), background) < want) {
      lightness += dark ? .01 : -.01;
    }
    return _withAccent(at(lightness));
  }

  Palette _withAccent(Color accent) => Palette(
    accent: accent,
    amber: accent,
    amberSoft: accent.withValues(alpha: .16),
    brightness: brightness,
    background: background,
    text: text,
    textMuted: textMuted,
    textFaint: textFaint,
    line: line,
    track: track,
    onAccent: onAccent,
    onAmber: onAmber,
    danger: danger,
    sentenceMark: sentenceMark,
    glassFill: glassFill,
    glassFillStrong: glassFillStrong,
    glassBorder: glassBorder,
    glassHighlight: glassHighlight,
    glassRim: glassRim,
    glassShadow: glassShadow,
    hairlineFill: hairlineFill,
    hairlineBorder: hairlineBorder,
    islandFill: islandFill,
    islandBorder: islandBorder,
    islandOn: islandOn,
    islandOffText: islandOffText,
    panelFill: panelFill,
    panelBarrier: panelBarrier,
    sheetFill: sheetFill,
    emptyArt: emptyArt,
  );
}

/// Контраст двух цветов: 1 — одинаковые, 21 — чёрный на белом.
double contrastOf(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// Цвета приложения «Стекло» (Брэд, 26.12.2026): нейтральное стекло на ровном фоне, а акцент —
/// из обложки книги, которую слушают. Стилей два, светлый и тёмный, поэтому цвета не константы:
/// они берутся из [palette], а её меняет `StyleScope`.
abstract final class Graphite {
  static Palette palette = Palette.dark;

  /// Главный цвет обложки нынешней книги; `null` — книг ещё нет.
  static Color? get seed => _seed;
  static Color? _seed;
  static set seed(Color? value) {
    if (value == _seed) return;
    _seed = value;
    dark = Palette.dark.tinted(value);
    light = Palette.light.tinted(value);
  }

  /// Тёмный и светлый наборы с акцентом нынешней книги: страницы книг и то, что лежит на картинке.
  static Palette dark = Palette.dark;
  static Palette light = Palette.light;

  static bool get isLight => palette.brightness == Brightness.light;

  static Color get background => palette.background;
  static Color get text => palette.text;
  static Color get textMuted => palette.textMuted;
  static Color get textFaint => palette.textFaint;
  static Color get line => palette.line;
  static Color get track => palette.track;
  static Color get accent => palette.accent;
  static Color get onAccent => palette.onAccent;
  static Color get amber => palette.amber;
  static Color get onAmber => palette.onAmber;
  static Color get amberSoft => palette.amberSoft;
  static Color get danger => palette.danger;
  static Color get sentenceMark => palette.sentenceMark;
  static Color get glassFill => palette.glassFill;
  static Color get glassFillStrong => palette.glassFillStrong;
  static Color get glassBorder => palette.glassBorder;
  static Color get glassHighlight => palette.glassHighlight;
  static Color get glassRim => palette.glassRim;
  static Color get glassShadow => palette.glassShadow;
  static Color get hairlineFill => palette.hairlineFill;
  static Color get hairlineBorder => palette.hairlineBorder;
  static Color get islandFill => palette.islandFill;
  static Color get islandBorder => palette.islandBorder;
  static Color get islandOn => palette.islandOn;
  static Color get islandOffText => palette.islandOffText;
  static Color get panelFill => palette.panelFill;
  static Color get panelBarrier => palette.panelBarrier;
  static Color get sheetFill => palette.sheetFill;
  static Color get emptyArt => palette.emptyArt;

  static const font = 'Wix Madefor Display';

  /// Оформление Material в цветах [of]; без него — в цветах стиля приложения.
  static ThemeData theme([Palette? of]) {
    final c = of ?? palette;
    final base = ThemeData(
      brightness: c.brightness,
      fontFamily: font,
      scaffoldBackgroundColor: c.background,
      colorScheme: ColorScheme(
        brightness: c.brightness,
        error: c.danger,
        onError: c.background,
        primary: c.accent,
        onPrimary: c.onAccent,
        secondary: c.accent,
        onSecondary: c.onAccent,
        surface: c.background,
        onSurface: c.text,
        outline: c.line,
      ),
      // Смена экрана как на Windows на всех системах: новый экран чуть
      // увеличивается и проявляется на месте. Переход Mac и iPhone сдвигал
      // текст вбок (Брэд, 27.11.2026).
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values) platform: ZoomPageTransitionsBuilder(),
        },
      ),
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      focusColor: c.text.withValues(alpha: .2),
      hoverColor: c.text.withValues(alpha: .06),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.sheetFill,
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        textStyle: TextStyle(fontFamily: font, color: c.text, fontSize: 12),
        waitDuration: Duration(milliseconds: 400),
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: c.text, displayColor: c.text, fontFamily: font),
    );
  }
}

/// Цвета части экрана, которая не идёт за стилем приложения: у страницы книги своя тема.
class Shade extends InheritedWidget {
  const Shade._(this.palette, {required super.child});

  final Palette palette;

  /// Цвета здесь: темы страницы или стиля приложения.
  static Palette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Shade>()?.palette ?? Graphite.palette;

  static Widget over(Palette palette, {required Widget child}) => Shade._(
    palette,
    child: Theme(
      data: Graphite.theme(palette),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: palette.text),
        child: child,
      ),
    ),
  );

  @override
  bool updateShouldNotify(Shade old) => old.palette != palette;
}
