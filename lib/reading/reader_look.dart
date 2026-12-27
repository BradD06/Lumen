import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../narration/prefs.dart';
import '../theme/graphite.dart';

/// Тема страницы в читалке (Брэд, 14.12.2026: как в Berry, но в нашем стиле).
/// Цвет страницы — это содержимое, как обложка, и от стиля приложения не зависит. Пока тему не
/// выбрали, она идёт за стилем: в светлом — бумага, в тёмном — графит.
enum PageTheme {
  paper('Бумага', Color(0xFFF1F2F0), Color(0xFF1B1F23), Color(0xFF5E666D)),
  dusk('Сумерки', Color(0xFF38332D), Color(0xFFE6DAC6), Color(0xFFB5A994)),
  graphite('Графит', Color(0xFF22262B), Color(0xFFEDEFF0), Color(0xFFA9B2BA)),
  ink('Чернила', Color(0xFF000000), Color(0xFFC9CBCE), Color(0xFF8D9196));

  const PageTheme(this.title, this.page, this.text, this.muted);

  final String title;
  final Color page;
  final Color text;

  /// Номер страницы и глава внизу: едва заметно.
  final Color muted;

  bool get light => this == paper;

  /// Шапка, панели и шторка над этой страницей.
  Palette get palette {
    Palette on(Palette of, int ink, int panel, int tile) => of.onPage(
      page: page,
      ink: Color(ink),
      muted: muted,
      panel: Color(panel),
      tile: Color(tile),
    );
    return switch (this) {
      paper => on(Graphite.light, 0xFF14181C, 0xB8FFFFFF, 0x14141E28),
      dusk => on(Graphite.dark, 0xFFF7F3EB, 0xB8514A41, 0x24FFFFFF),
      graphite => on(Graphite.dark, 0xFFF4F6F7, 0xB83F4750, 0x24FFFFFF),
      ink => on(Graphite.dark, 0xFFF4F6F7, 0xC22A2E33, 0x24FFFFFF),
    };
  }

  /// Плашка под предложением, которое читает голос.
  Color get sentenceMark => text.withValues(alpha: light ? .1 : .14);

  static PageTheme? byName(String? name) => values.where((t) => t.name == name).firstOrNull;

  static PageTheme get byStyle => Graphite.isLight ? paper : graphite;
}

/// Шрифт текста книги.
enum PageFont {
  literata('Literata', 'Literata'),
  ptSerif('PT Serif', 'PT Serif'),
  onest('Geologica', 'Geologica');

  const PageFont(this.title, this.family);

  final String title;
  final String family;

  static PageFont byName(String? name) =>
      values.firstWhere((f) => f.name == name, orElse: () => literata);
}

/// Сколько строк на странице: межстрочный интервал.
enum PageDensity {
  fewer('Меньше', 1.75),
  normal('Обычно', 1.55),
  more('Больше', 1.38);

  const PageDensity(this.title, this.height);

  final String title;
  final double height;

  static PageDensity byName(String? name) =>
      values.firstWhere((d) => d.name == name, orElse: () => normal);
}

/// Разворот из двух колонок на широком окне: размер страницы и поле по бокам.
class SpreadGeometry {
  const SpreadGeometry({required this.page, required this.side});

  final Size page;

  /// Поле от края окна до текста.
  final double side;

  /// Между колонками.
  static const gap = 72.0;

  /// Обе колонки вместе с промежутком.
  double get width => page.width * 2 + gap;

  /// Помещаются ли две колонки: окно ноутбука, а не телефон и не планшет стоймя.
  static bool fits(Size window) => window.width >= 900 && window.width > window.height * 1.15;
}

/// Вид текста в читалке; запоминается для всех книг.
class ReaderLook extends ChangeNotifier {
  ReaderLook(this._prefs)
    : _theme = PageTheme.byName(_prefs.getString(_themeKey)),
      _font = PageFont.byName(_prefs.getString(_fontKey)),
      _size = (_prefs.getDouble(_sizeKey) ?? defaultSize).clamp(minSize, maxSize),
      _density = PageDensity.byName(_prefs.getString(_densityKey)),
      _justify = _prefs.getBool(_justifyKey) ?? true,
      _width = (_prefs.getDouble(_widthKey) ?? .5).clamp(0.0, 1.0),
      _margin = (_prefs.getDouble(_marginKey) ?? .5).clamp(0.0, 1.0),
      _columns = _prefs.getBool(_columnsKey) ?? true,
      _light = (_prefs.getDouble(_lightKey) ?? 0).clamp(-1.0, 1.0);

  /// Один вид на все экраны чтения: одни и те же настройки.
  static ReaderLook of(Prefs prefs) => _cache[prefs] ??= ReaderLook(prefs);
  static final _cache = Expando<ReaderLook>();

  final Prefs _prefs;

  static const _themeKey = 'reader.page.theme';
  static const _fontKey = 'reader.page.font';
  static const _sizeKey = 'reader.page.size';
  static const _densityKey = 'reader.page.density';
  static const _justifyKey = 'reader.page.justify';
  static const _widthKey = 'reader.page.width';
  static const _marginKey = 'reader.page.margin';
  static const _columnsKey = 'reader.page.columns';
  static const _lightKey = 'reader.page.light';

  static const defaultSize = 18.0;
  static const minSize = 13.0;
  static const maxSize = 32.0;

  PageTheme get theme => _theme ?? PageTheme.byStyle;
  PageTheme? _theme;
  set theme(PageTheme value) {
    _theme = value;
    _prefs.setString(_themeKey, value.name);
    notifyListeners();
  }

  PageFont get font => _font;
  PageFont _font;
  set font(PageFont value) {
    _font = value;
    _prefs.setString(_fontKey, value.name);
    notifyListeners();
  }

  /// Размер текста в пунктах, по одному пункту.
  double get size => _size;
  double _size;
  set size(double value) {
    final v = value.roundToDouble().clamp(minSize, maxSize);
    if (v == _size) return;
    _size = v;
    _prefs.setDouble(_sizeKey, v);
    notifyListeners();
  }

  PageDensity get density => _density;
  PageDensity _density;
  set density(PageDensity value) {
    _density = value;
    _prefs.setString(_densityKey, value.name);
    notifyListeners();
  }

  /// По ширине или влево.
  bool get justify => _justify;
  bool _justify;
  set justify(bool value) {
    _justify = value;
    _prefs.setBool(_justifyKey, value);
    notifyListeners();
  }

  /// Ширина страницы: 0 — узкая колонка с большими полями, 1 — во всю ширину.
  double get width => _width;
  double _width;
  set width(double value) {
    _width = value.clamp(0.0, 1.0);
    _prefs.setDouble(_widthKey, _width);
    notifyListeners();
  }

  /// Поля сверху и снизу текста: 0 — узкие, 1 — широкие (Брэд, 17.12.2026).
  double get margin => _margin;
  double _margin;
  set margin(double value) {
    _margin = value.clamp(0.0, 1.0);
    _prefs.setDouble(_marginKey, _margin);
    notifyListeners();
  }

  /// На широком окне текст в две колонки, и страницами, и под голосом (Брэд, 27.12.2026).
  bool get twoColumns => _columns;
  bool _columns;
  set twoColumns(bool value) {
    _columns = value;
    _prefs.setBool(_columnsKey, value);
    notifyListeners();
  }

  /// Поле над текстом и под ним сверх места под системные полосы и подписи.
  double get marginTop => 6 + 56 * _margin;
  double get marginBottom => 28 + 24 * _margin;

  /// Свет: меньше нуля — темнее, чем позволяет экран; больше — теплее (вечером).
  double get light => _light;
  double _light;
  set light(double value) {
    _light = value.clamp(-1.0, 1.0);
    _prefs.setDouble(_lightKey, _light);
    notifyListeners();
  }

  void resetType() {
    _font = PageFont.literata;
    _size = defaultSize;
    _density = PageDensity.normal;
    _justify = true;
    for (final key in [_fontKey, _densityKey]) {
      _prefs.setString(key, '');
    }
    _prefs.setDouble(_sizeKey, defaultSize);
    _prefs.setBool(_justifyKey, true);
    notifyListeners();
  }

  void resetTheme() {
    _theme = null;
    _light = 0;
    _prefs.setString(_themeKey, '');
    _prefs.setDouble(_lightKey, 0);
    notifyListeners();
  }

  /// Поля по бокам и сверху-снизу — обычные, на широком окне две колонки.
  void resetWidth() {
    _columns = true;
    _prefs.setBool(_columnsKey, true);
    _width = .5;
    _margin = .5;
    _prefs.setDouble(_widthKey, _width);
    _prefs.setDouble(_marginKey, _margin);
    notifyListeners();
  }

  /// Ширина колонки текста на одной странице (не развороте) в окне шириной [screen].
  /// На телефоне поля от 40 до 14 pt, на широком — колонка от 520 до 820.
  double columnFor(double screen) => screen >= 700
      ? (screen - 80).clamp(0.0, 520 + 300 * _width)
      : screen - 2 * (40 - 26 * _width);

  /// Две колонки в окне [window], если они включены и помещаются; [height] — высота страницы.
  /// Текст занимает почти всё окно: поля по бокам обычно 44, у «Уже» — до 14 % окна,
  /// у «Шире» — 28; строка не длиннее 720–820.
  SpreadGeometry? spreadFor(Size window, double height) {
    if (!_columns || !SpreadGeometry.fits(window)) return null;
    final side = _width < .5
        ? lerpDouble(window.width * .14, 44, _width * 2)!
        : lerpDouble(44, 28, _width * 2 - 1)!;
    final column = ((window.width - 2 * side - SpreadGeometry.gap) / 2)
        .clamp(0.0, 620 + 200 * _width)
        .floorToDouble();
    return SpreadGeometry(
      page: Size(column, height.clamp(0.0, double.infinity).floorToDouble()),
      side: (window.width - 2 * column - SpreadGeometry.gap) / 2,
    );
  }

  /// Перечитать настройки: пришли с другого устройства.
  void reload() {
    _theme = PageTheme.byName(_prefs.getString(_themeKey));
    _font = PageFont.byName(_prefs.getString(_fontKey));
    _size = (_prefs.getDouble(_sizeKey) ?? defaultSize).clamp(minSize, maxSize);
    _density = PageDensity.byName(_prefs.getString(_densityKey));
    _justify = _prefs.getBool(_justifyKey) ?? true;
    _width = (_prefs.getDouble(_widthKey) ?? .5).clamp(0.0, 1.0);
    _margin = (_prefs.getDouble(_marginKey) ?? .5).clamp(0.0, 1.0);
    _columns = _prefs.getBool(_columnsKey) ?? true;
    _light = (_prefs.getDouble(_lightKey) ?? 0).clamp(-1.0, 1.0);
    notifyListeners();
  }

  /// Вид уже открывали: тогда его надо перечитать после синхронизации.
  static ReaderLook? existing(Prefs prefs) => _cache[prefs];

  TextStyle get textStyle => TextStyle(
    fontFamily: _font.family,
    fontSize: _size,
    height: _density.height,
    color: theme.text,
    // У Literata переменный вес: обычный текст — 400.
    fontVariations: const [FontVariation('wght', 400)],
  );
}
