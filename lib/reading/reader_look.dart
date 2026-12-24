import 'package:material_ui/material_ui.dart';

import '../narration/prefs.dart';
import '../theme/graphite.dart';

/// Тема страницы в читалке (Брэд, 14.12.2026: как в Berry, но в нашем стиле).
/// Цвет страницы — это содержимое, как обложка, и от стиля приложения не зависит. Пока тему не
/// выбрали, она идёт за стилем: в светлом — бумага, в тёмном — графит.
enum PageTheme {
  paper('Бумага', Color(0xFFF4F1EA), Color(0xFF2A2622), Color(0xFF6E675D)),
  dusk('Сумерки', Color(0xFF2A2622), Color(0xFFD9CDB8), Color(0xFFA89C88)),
  graphite('Графит', Color(0xFF1C202B), Color(0xFFE6E2DB), Color(0xFF9DA7B2)),
  ink('Чернила', Color(0xFF000000), Color(0xFFBDBDC2), Color(0xFF8D8D96));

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
      paper => on(Palette.light, 0xFF1C202B, 0xFFFFFDF9, 0xFFE7E2D9),
      dusk => on(Palette.dark, 0xFFF5F6F7, 0xFF3A342D, 0xFF4D453B),
      graphite => on(Palette.dark, 0xFFF5F6F7, 0xFF2F3645, 0xFF414B5C),
      ink => on(Palette.dark, 0xFFF5F6F7, 0xFF15181F, 0xFF262A33),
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
  onest('Geologica', Graphite.font);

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

  /// Поля по бокам и сверху-снизу — обычные.
  void resetWidth() {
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

  /// Перечитать настройки: пришли с другого устройства.
  void reload() {
    _theme = PageTheme.byName(_prefs.getString(_themeKey));
    _font = PageFont.byName(_prefs.getString(_fontKey));
    _size = (_prefs.getDouble(_sizeKey) ?? defaultSize).clamp(minSize, maxSize);
    _density = PageDensity.byName(_prefs.getString(_densityKey));
    _justify = _prefs.getBool(_justifyKey) ?? true;
    _width = (_prefs.getDouble(_widthKey) ?? .5).clamp(0.0, 1.0);
    _margin = (_prefs.getDouble(_marginKey) ?? .5).clamp(0.0, 1.0);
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
