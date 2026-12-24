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
  final Color glassHighlight;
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
    background: Color(0xFF1C202B),
    text: Color(0xFFF2EEE7),
    textMuted: Color(0xFFA8B2BC),
    textFaint: Color(0xFF929DA9),
    line: Color(0xFF3D4656),
    track: Color(0xFF3D4656),
    accent: Color(0xFFC8AB8A),
    onAccent: Color(0xFF202430),
    amber: Color(0xFFC8AB8A),
    onAmber: Color(0xFF202430),
    amberSoft: Color(0x29C8AB8A),
    danger: Color(0xFFFF9088),
    sentenceMark: Color(0x24F2EEE7),
    glassFill: Color(0xFF282E3B),
    glassFillStrong: Color(0xFF374050),
    glassBorder: Color(0xFF4A5466),
    glassHighlight: Color(0x00FFFFFF),
    glassShadow: Color(0x33000000),
    hairlineFill: Color(0xFF282E3B),
    hairlineBorder: Color(0xFF3D4656),
    islandFill: Color(0xF7374050),
    islandBorder: Color(0x00FFFFFF),
    islandOn: Color(0xFF374050),
    islandOffText: Color(0xFFF2EEE7),
    panelFill: Color(0xF7282E3B),
    panelBarrier: Color(0x66000000),
    sheetFill: Color(0xFA282E3B),
    emptyArt: Color(0xFF282E3B),
  );

  static const light = Palette(
    brightness: Brightness.light,
    background: Color(0xFFF4F1EB),
    text: Color(0xFF202430),
    textMuted: Color(0xFF525B69),
    textFaint: Color(0xFF646D7A),
    line: Color(0xFFD6D0C4),
    track: Color(0xFFD0C9BC),
    accent: Color(0xFFC8AB8A),
    onAccent: Color(0xFF202430),
    amber: Color(0xFF8A6A47),
    onAmber: Color(0xFFF9F7F2),
    amberSoft: Color(0x338A6A47),
    danger: Color(0xFFB3362B),
    sentenceMark: Color(0x1A202430),
    glassFill: Color(0xFFE7E2D9),
    glassFillStrong: Color(0xFFD8D2C6),
    glassBorder: Color(0xFFC3BBAC),
    glassHighlight: Color(0x00FFFFFF),
    glassShadow: Color(0x24202430),
    hairlineFill: Color(0xFFE7E2D9),
    hairlineBorder: Color(0xFFD6D0C4),
    islandFill: Color(0xFAFFFDF9),
    islandBorder: Color(0x00FFFFFF),
    islandOn: Color(0xFFD8D2C6),
    islandOffText: Color(0xFF202430),
    panelFill: Color(0xF7F9F7F2),
    panelBarrier: Color(0x66000000),
    sheetFill: Color(0xFCF9F7F2),
    emptyArt: Color(0xFF262C39),
  );
}

/// Цвета приложения. Нейтральные: тёмно-синий, песочный, кремовый (Брэд, 23.12.2026); обложки и
/// украшения полок цветные. Стилей два, светлый и тёмный, поэтому цвета не константы:
/// они берутся из [palette], а её меняет `StyleScope`.
abstract final class Graphite {
  static Palette palette = Palette.dark;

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

  /// Тёмная картинка-карточка: открытая книга, «Ваш рассказчик», «Книга недели».
  static Color get art => isLight ? const Color(0xFF262C39) : const Color(0xFF282E3B);

  static const font = 'Geologica';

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
          color: c.glassFillStrong,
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
