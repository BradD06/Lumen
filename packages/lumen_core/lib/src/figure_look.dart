import 'dart:math' as math;

// Вид своей фигурки (Брэд, 02.01.2027): свечение частей, цвет, контур, тень. Сама картинка
// не меняется, поэтому всё можно поправить или вернуть когда угодно.

/// Как горит свет.
enum GlowMotion {
  steady('Ровно'),
  breathe('Дышит'),
  flicker('Мерцает'),
  blink('Мигает');

  const GlowMotion(this.title);

  final String title;

  static GlowMotion byName(Object? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => steady);
}

/// Чем отмечена часть фигурки: кисть, ластик или деталь, найденная нажатием.
enum GlowPen { brush, erase, area }

/// Отметка на картинке. Точки — `x, y, x, y…` в долях всей картинки (без обрезки), умноженных
/// на [unit]; у детали каждый список — замкнутый край, дырки внутри не светятся.
final class GlowMark {
  const GlowMark({required this.pen, this.width = 0, required this.lines});

  static const unit = 4000;

  final GlowPen pen;

  /// Толщина мазка — доля высоты картинки.
  final double width;
  final List<List<int>> lines;

  /// Та же отметка, когда от картинки осталась часть [l], [t], [w], [h] (доли прежней).
  GlowMark inside(double l, double t, double w, double h) => GlowMark(
    pen: pen,
    width: width / h,
    lines: [
      for (final line in lines)
        [
          for (final (i, v) in line.indexed)
            i.isEven ? ((v - l * unit) / w).round() : ((v - t * unit) / h).round(),
        ],
    ],
  );

  Map<String, Object?> toJson() => {
    'pen': pen.name,
    if (width != 0) 'w': double.parse(width.toStringAsFixed(4)),
    'at': lines,
  };

  static GlowMark? fromJson(Object? json) {
    if (json is! Map) return null;
    final pen = GlowPen.values.where((p) => p.name == json['pen']).firstOrNull;
    final at = json['at'];
    if (pen == null || at is! List) return null;
    final lines = [
      for (final line in at)
        if (line is List && line.length >= 2 && line.length.isEven && line.every((v) => v is num))
          [for (final v in line) (v as num).round()],
    ];
    if (lines.isEmpty) return null;
    return GlowMark(pen: pen, width: _number(json['w'], 0, 0, 2), lines: lines);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! GlowMark || other.pen != pen || other.width != width) return false;
    if (other.lines.length != lines.length) return false;
    for (var i = 0; i < lines.length; i++) {
      final a = lines[i], b = other.lines[i];
      if (a.length != b.length) return false;
      for (var j = 0; j < a.length; j++) {
        if (a[j] != b[j]) return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(pen, width, Object.hashAll([for (final l in lines) l.length]));
}

/// Свет фигурки: всей целиком ([marks] — `null`) или отмеченных частей.
final class FigureGlow {
  const FigureGlow({
    this.marks,
    this.color = 0xFFFFC46B,
    this.strength = .7,
    this.spread = .35,
    this.core = .6,
    this.motion = GlowMotion.steady,
    this.speed = .4,
  });

  /// Свет вокруг всей фигурки: сама она при этом не подкрашена.
  const FigureGlow.whole({this.color = 0xFFFFC46B})
    : marks = null,
      strength = .7,
      spread = .35,
      core = 0,
      motion = GlowMotion.steady,
      speed = .4;

  final List<GlowMark>? marks;
  final int color;

  /// Сила, размах ореола, яркость самой детали и скорость — 0…1.
  final double strength;
  final double spread;
  final double core;
  final GlowMotion motion;
  final double speed;

  bool get whole => marks == null;

  FigureGlow copyWith({
    List<GlowMark>? marks,
    int? color,
    double? strength,
    double? spread,
    double? core,
    GlowMotion? motion,
    double? speed,
  }) => FigureGlow(
    marks: marks ?? this.marks,
    color: color ?? this.color,
    strength: strength ?? this.strength,
    spread: spread ?? this.spread,
    core: core ?? this.core,
    motion: motion ?? this.motion,
    speed: speed ?? this.speed,
  );

  Map<String, Object?> toJson() => {
    if (marks case final m?) 'marks': [for (final x in m) x.toJson()],
    'color': color,
    'strength': strength,
    'spread': spread,
    'core': core,
    if (motion != GlowMotion.steady) 'motion': motion.name,
    'speed': speed,
  };

  static FigureGlow? fromJson(Object? json) {
    if (json is! Map) return null;
    final marks = json['marks'];
    return FigureGlow(
      marks: marks is List ? [for (final m in marks) ?GlowMark.fromJson(m)] : null,
      color: (json['color'] as num?)?.toInt() ?? 0xFFFFC46B,
      strength: _number(json['strength'], .7, 0, 1),
      spread: _number(json['spread'], .35, 0, 1),
      core: _number(json['core'], .6, 0, 1),
      motion: GlowMotion.byName(json['motion']),
      speed: _number(json['speed'], .4, 0, 1),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FigureGlow &&
      _same(other.marks, marks) &&
      other.color == color &&
      other.strength == strength &&
      other.spread == spread &&
      other.core == core &&
      other.motion == motion &&
      other.speed == speed;

  @override
  int get hashCode => Object.hash(
    marks == null ? null : Object.hashAll(marks!),
    color,
    strength,
    spread,
    core,
    motion,
    speed,
  );
}

/// Вид фигурки. Пока ничего не меняли — [FigureLook.plain].
final class FigureLook {
  const FigureLook({
    this.light = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.warmth = 0,
    this.hue = 0,
    this.tint,
    this.tintAmount = 1,
    this.opacity = 1,
    this.shadow = .5,
    this.outline = 0,
    this.outlineColor = 0xFFFFFFFF,
    this.glows = const [],
  });

  static const plain = FigureLook();

  /// Сколько светов может быть у одной фигурки.
  static const glowsMax = 8;

  /// Бледнее всего украшение: совсем невидимое на полке не найти.
  static const opacityMin = .15;

  /// Яркость, контраст, насыщенность, теплота и оттенок: −1…1, 0 — как на фото.
  final double light;
  final double contrast;
  final double saturation;
  final double warmth;
  final double hue;

  /// Перекраска в один цвет (под золото, бронзу, мрамор) и насколько сильно.
  final int? tint;
  final double tintAmount;

  final double opacity;
  final double shadow;

  /// Толщина контура вокруг фигурки, 0 — без него.
  final double outline;
  final int outlineColor;
  final List<FigureGlow> glows;

  bool get recolored =>
      light != 0 ||
      contrast != 0 ||
      saturation != 0 ||
      warmth != 0 ||
      hue != 0 ||
      (tint != null && tintAmount > 0);

  /// Матрица цвета 4×5 для фильтра.
  List<double> get colorMatrix {
    var m = _identity;
    if (hue != 0) m = _times(_hueTurn(hue * math.pi), m);
    if (saturation != 0) {
      final s = saturation < 0 ? 1 + saturation : 1 + saturation * 1.5;
      m = _times(_grayMix(1 - s), m);
    }
    if (warmth != 0) {
      m = _times(_scale(1 + .22 * warmth, 1 + .04 * warmth, 1 - .28 * warmth), m);
    }
    if (contrast != 0) {
      final c = contrast < 0 ? 1 + contrast * .7 : 1 + contrast;
      m = _times(_scale(c, c, c, 127.5 * (1 - c)), m);
    }
    if (light != 0) {
      final k = light < 0 ? 1 + light * .75 : 1 + light * .6;
      m = _times(_scale(k, k, k, light > 0 ? light * 38 : 0), m);
    }
    if (tint case final color?) {
      // Яркость считается почти поровну по цветам: красная игрушка не должна стать чёрной.
      double part(int shift) => (color >> shift & 255) / 255 * 1.5;
      final to = _times(_scale(part(16), part(8), part(0)), const [
        .5, .35, .15, 0, 30, //
        .5, .35, .15, 0, 30,
        .5, .35, .15, 0, 30,
        0, 0, 0, 1, 0,
      ]);
      m = _times([for (var i = 0; i < 20; i++) _mix(_identity[i], to[i], tintAmount)], m);
    }
    return m;
  }

  FigureLook copyWith({
    double? light,
    double? contrast,
    double? saturation,
    double? warmth,
    double? hue,
    int? tint,
    bool clearTint = false,
    double? tintAmount,
    double? opacity,
    double? shadow,
    double? outline,
    int? outlineColor,
    List<FigureGlow>? glows,
  }) => FigureLook(
    light: light ?? this.light,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    warmth: warmth ?? this.warmth,
    hue: hue ?? this.hue,
    tint: clearTint ? null : (tint ?? this.tint),
    tintAmount: tintAmount ?? this.tintAmount,
    opacity: opacity ?? this.opacity,
    shadow: shadow ?? this.shadow,
    outline: outline ?? this.outline,
    outlineColor: outlineColor ?? this.outlineColor,
    glows: glows ?? this.glows,
  );

  /// Отметки света после того, как у картинки срезали края (см. [GlowMark.inside]).
  FigureLook inside(double l, double t, double w, double h) => copyWith(
    glows: [
      for (final g in glows)
        g.whole ? g : g.copyWith(marks: [for (final m in g.marks!) m.inside(l, t, w, h)]),
    ],
  );

  /// Вид для другой картинки: отмеченные части остались на прежней.
  FigureLook get withoutParts => copyWith(glows: [...glows.where((g) => g.whole)]);

  Map<String, Object?> toJson() => {
    if (light != 0) 'light': light,
    if (contrast != 0) 'contrast': contrast,
    if (saturation != 0) 'saturation': saturation,
    if (warmth != 0) 'warmth': warmth,
    if (hue != 0) 'hue': hue,
    'tint': ?tint,
    if (tintAmount != 1) 'tintAmount': tintAmount,
    if (opacity != 1) 'opacity': opacity,
    if (shadow != .5) 'shadow': shadow,
    if (outline != 0) 'outline': outline,
    if (outlineColor != 0xFFFFFFFF) 'outlineColor': outlineColor,
    if (glows.isNotEmpty) 'glows': [for (final g in glows) g.toJson()],
  };

  static FigureLook fromJson(Object? json) {
    if (json is! Map) return plain;
    double signed(String key) => _number(json[key], 0, -1, 1);
    final glows = json['glows'];
    return FigureLook(
      light: signed('light'),
      contrast: signed('contrast'),
      saturation: signed('saturation'),
      warmth: signed('warmth'),
      hue: signed('hue'),
      tint: (json['tint'] as num?)?.toInt(),
      tintAmount: _number(json['tintAmount'], 1, 0, 1),
      opacity: _number(json['opacity'], 1, opacityMin, 1),
      shadow: _number(json['shadow'], .5, 0, 1),
      outline: _number(json['outline'], 0, 0, 1),
      outlineColor: (json['outlineColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      glows: glows is List
          ? [for (final g in glows.take(glowsMax)) ?FigureGlow.fromJson(g)]
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FigureLook &&
      other.light == light &&
      other.contrast == contrast &&
      other.saturation == saturation &&
      other.warmth == warmth &&
      other.hue == hue &&
      other.tint == tint &&
      other.tintAmount == tintAmount &&
      other.opacity == opacity &&
      other.shadow == shadow &&
      other.outline == outline &&
      other.outlineColor == outlineColor &&
      _same(other.glows, glows);

  @override
  int get hashCode => Object.hash(
    light,
    contrast,
    saturation,
    warmth,
    hue,
    tint,
    tintAmount,
    opacity,
    shadow,
    outline,
    outlineColor,
    Object.hashAll(glows),
  );
}

double _number(Object? v, double or, double min, double max) =>
    v is num && v.isFinite ? v.toDouble().clamp(min, max) : or;

bool _same(List<Object>? a, List<Object>? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

double _mix(double a, double b, double t) => a + (b - a) * t;

const _identity = <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];

List<double> _scale(double r, double g, double b, [double add = 0]) => [
  r, 0, 0, 0, add, //
  0, g, 0, 0, add,
  0, 0, b, 0, add,
  0, 0, 0, 1, 0,
];

const _lr = .2126, _lg = .7152, _lb = .0722;

/// Насколько цвет стал серым: 0 — как был, 1 — совсем, меньше 0 — ярче.
List<double> _grayMix(double t) => [
  1 - t + t * _lr, t * _lg, t * _lb, 0, 0, //
  t * _lr, 1 - t + t * _lg, t * _lb, 0, 0,
  t * _lr, t * _lg, 1 - t + t * _lb, 0, 0,
  0, 0, 0, 1, 0,
];

/// Поворот оттенка на [a] радиан с той же яркостью.
List<double> _hueTurn(double a) {
  final c = math.cos(a), s = math.sin(a);
  return [
    _lr + c * (1 - _lr) - s * _lr, _lg - c * _lg - s * _lg, _lb - c * _lb + s * (1 - _lb), 0, 0, //
    _lr - c * _lr + s * .143, _lg + c * (1 - _lg) + s * .14, _lb - c * _lb - s * .283, 0, 0,
    _lr - c * _lr - s * (1 - _lr), _lg - c * _lg + s * _lg, _lb + c * (1 - _lb) + s * _lb, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

/// Сначала [b], потом [a].
List<double> _times(List<double> a, List<double> b) => [
  for (var row = 0; row < 4; row++)
    for (var col = 0; col < 5; col++)
      a[row * 5] * b[col] +
          a[row * 5 + 1] * b[5 + col] +
          a[row * 5 + 2] * b[10 + col] +
          a[row * 5 + 3] * b[15 + col] +
          (col == 4 ? a[row * 5 + 4] : 0),
];
