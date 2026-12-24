/// Свой вид книги (Брэд, 14.12.2026): обложка и корешок, один на всё приложение.
/// Цвета — ARGB-числа, картинки — имена файлов в хранилище (`BookStore.savePicture`).
library;

/// Откуда обложка: из файла книги, своя картинка или нарисованная.
enum CoverSource {
  file,
  picture,
  drawn;

  static CoverSource byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => file);
}

/// Узор нарисованной обложки.
enum CoverPattern {
  plain('Гладкая'),
  frame('Рамка'),
  stripes('Полосы'),
  dots('Горошек');

  const CoverPattern(this.title);

  final String title;

  static CoverPattern byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => plain);
}

/// Шрифт названия на обложке.
enum LookFont {
  onest('Geologica', 'Geologica'),
  literata('Literata', 'Literata'),
  ptSerif('PT Serif', 'PT Serif');

  const LookFont(this.title, this.family);

  final String title;
  final String family;

  static LookFont byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => onest);
}

/// Основа корешка: переплёт или своя картинка.
enum SpineBase {
  binding,
  picture;

  static SpineBase byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => binding);
}

/// Переплёт корешка.
enum SpineBinding {
  plain('Гладкий'),
  cloth('Ткань'),
  leather('Кожа'),
  paper('Бумага');

  const SpineBinding(this.title);

  final String title;

  static SpineBinding byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => plain);
}

/// Тиснение на корешке.
enum Emboss {
  none('Нет'),
  two('Две полосы'),
  gold('Золото');

  const Emboss(this.title);

  final String title;

  static Emboss byName(String? name) => values.firstWhere((v) => v.name == name, orElse: () => two);
}

final class BookLook {
  const BookLook({
    this.cover = CoverSource.file,
    this.coverColor,
    this.pattern = CoverPattern.plain,
    this.font = LookFont.onest,
    this.coverPicture,
    this.alignX = 0,
    this.alignY = 0,
    this.zoom = 1,
    this.titleOnPicture = true,
    this.coverCrop,
    this.spine = SpineBase.binding,
    this.binding = SpineBinding.plain,
    this.spineColor,
    this.emboss = Emboss.two,
    this.spineWidth,
    this.spineHeight,
    this.spinePicture,
    this.spineOffset = .5,
    this.spineTitle = true,
    this.spineCrop,
    this.spineTurns = 0,
    this.spineAspect,
  });

  static const none = BookLook();

  final CoverSource cover;

  /// Цвет нарисованной обложки; `null` — цвет, который приложение выбрало само.
  final int? coverColor;
  final CoverPattern pattern;
  final LookFont font;

  /// Своя картинка обложки и её кадр: сдвиг −1…1 и увеличение 1…3.
  final String? coverPicture;
  final double alignX;
  final double alignY;
  final double zoom;

  /// Название поверх своей картинки.
  final bool titleOnPicture;

  /// Рамка своей картинки обложки: левый, верхний, правый, нижний края (0…1), в точках
  /// картинки всегда 2:3. Есть рамка — сдвиг и увеличение не нужны; `null` — по ним.
  final List<double>? coverCrop;

  final SpineBase spine;
  final SpineBinding binding;

  /// Цвет корешка; `null` — как у обложки.
  final int? spineColor;
  final Emboss emboss;

  /// Толщина и высота корешка 0…1; `null` — как приложение выбрало само.
  final double? spineWidth;
  final double? spineHeight;

  /// Картинка корешка; `null` — картинка обложки. [spineOffset] — где взять полосу (0…1).
  final String? spinePicture;
  final double spineOffset;

  /// Название на корешке.
  final bool spineTitle;

  /// Кусочек картинки корешка: левый, верхний, правый, нижний края (0…1) в картинке,
  /// повёрнутой на [spineTurns] четвертей. `null` — полоса по [spineOffset].
  final List<double>? spineCrop;
  final int spineTurns;

  /// Ширина кусочка к высоте в точках картинки: из неё — толщина корешка.
  final double? spineAspect;

  bool get isDefault => this == none;

  /// Картинка, из которой режется корешок.
  String? get spineSource => spinePicture ?? coverPicture;

  /// Все картинки вида (для синхронизации).
  Set<String> get pictures => {?coverPicture, ?spinePicture};

  BookLook copyWith({
    CoverSource? cover,
    int? coverColor,
    bool clearCoverColor = false,
    CoverPattern? pattern,
    LookFont? font,
    String? coverPicture,
    double? alignX,
    double? alignY,
    double? zoom,
    bool? titleOnPicture,
    List<double>? coverCrop,
    bool clearCoverCrop = false,
    SpineBase? spine,
    SpineBinding? binding,
    int? spineColor,
    bool clearSpineColor = false,
    Emboss? emboss,
    double? spineWidth,
    double? spineHeight,
    String? spinePicture,
    bool clearSpinePicture = false,
    double? spineOffset,
    bool? spineTitle,
    List<double>? spineCrop,
    bool clearSpineCrop = false,
    int? spineTurns,
    double? spineAspect,
    bool clearSpineHeight = false,
  }) => BookLook(
    cover: cover ?? this.cover,
    coverColor: clearCoverColor ? null : (coverColor ?? this.coverColor),
    pattern: pattern ?? this.pattern,
    font: font ?? this.font,
    coverPicture: coverPicture ?? this.coverPicture,
    alignX: alignX ?? this.alignX,
    alignY: alignY ?? this.alignY,
    zoom: zoom ?? this.zoom,
    titleOnPicture: titleOnPicture ?? this.titleOnPicture,
    coverCrop: clearCoverCrop ? null : (coverCrop ?? this.coverCrop),
    spine: spine ?? this.spine,
    binding: binding ?? this.binding,
    spineColor: clearSpineColor ? null : (spineColor ?? this.spineColor),
    emboss: emboss ?? this.emboss,
    spineWidth: spineWidth ?? this.spineWidth,
    spineHeight: clearSpineHeight ? null : (spineHeight ?? this.spineHeight),
    spinePicture: clearSpinePicture ? null : (spinePicture ?? this.spinePicture),
    spineOffset: spineOffset ?? this.spineOffset,
    spineTitle: spineTitle ?? this.spineTitle,
    spineCrop: clearSpineCrop ? null : (spineCrop ?? this.spineCrop),
    spineTurns: spineTurns ?? this.spineTurns,
    spineAspect: clearSpineCrop ? null : (spineAspect ?? this.spineAspect),
  );

  /// Обложка как в файле книги, корешок не трогаем.
  BookLook coverReset() => BookLook(
    spine: spine,
    binding: binding,
    spineColor: spineColor,
    emboss: emboss,
    spineWidth: spineWidth,
    spineHeight: spineHeight,
    spinePicture: spinePicture,
    spineOffset: spineOffset,
    spineTitle: spineTitle,
    spineCrop: spineCrop,
    spineTurns: spineTurns,
    spineAspect: spineAspect,
  );

  /// Корешок как был, обложку не трогаем.
  BookLook spineReset() => BookLook(
    cover: cover,
    coverColor: coverColor,
    pattern: pattern,
    font: font,
    coverPicture: coverPicture,
    alignX: alignX,
    alignY: alignY,
    zoom: zoom,
    titleOnPicture: titleOnPicture,
    coverCrop: coverCrop,
  );

  Map<String, Object?> toJson() => {
    if (cover != CoverSource.file) 'cover': cover.name,
    'color': ?coverColor,
    if (pattern != CoverPattern.plain) 'pattern': pattern.name,
    if (font != LookFont.onest) 'font': font.name,
    'pic': ?coverPicture,
    if (alignX != 0) 'ax': alignX,
    if (alignY != 0) 'ay': alignY,
    if (zoom != 1) 'zoom': zoom,
    if (!titleOnPicture) 'titleOnPic': false,
    'ccrop': ?coverCrop,
    if (spine != SpineBase.binding) 'spine': spine.name,
    if (binding != SpineBinding.plain) 'binding': binding.name,
    'spineColor': ?spineColor,
    if (emboss != Emboss.two) 'emboss': emboss.name,
    'sw': ?spineWidth,
    'sh': ?spineHeight,
    'spinePic': ?spinePicture,
    if (spineOffset != .5) 'so': spineOffset,
    if (!spineTitle) 'spineTitle': false,
    'crop': ?spineCrop,
    if (spineTurns != 0) 'turns': spineTurns,
    'aspect': ?spineAspect,
  };

  static BookLook fromJson(Map<dynamic, dynamic> j) {
    double? d(String k) => (j[k] as num?)?.toDouble();
    return BookLook(
      cover: CoverSource.byName(j['cover'] as String?),
      coverColor: (j['color'] as num?)?.toInt(),
      pattern: CoverPattern.byName(j['pattern'] as String?),
      font: LookFont.byName(j['font'] as String?),
      coverPicture: j['pic'] as String?,
      alignX: d('ax') ?? 0,
      alignY: d('ay') ?? 0,
      zoom: d('zoom') ?? 1,
      titleOnPicture: j['titleOnPic'] as bool? ?? true,
      coverCrop: _crop(j['ccrop']),
      spine: SpineBase.byName(j['spine'] as String?),
      binding: SpineBinding.byName(j['binding'] as String?),
      spineColor: (j['spineColor'] as num?)?.toInt(),
      emboss: Emboss.byName(j['emboss'] as String?),
      spineWidth: d('sw'),
      spineHeight: d('sh'),
      spinePicture: j['spinePic'] as String?,
      spineOffset: d('so') ?? .5,
      spineTitle: j['spineTitle'] as bool? ?? true,
      spineCrop: _crop(j['crop']),
      spineTurns: (j['turns'] as num?)?.toInt() ?? 0,
      spineAspect: d('aspect'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BookLook &&
      other.cover == cover &&
      other.coverColor == coverColor &&
      other.pattern == pattern &&
      other.font == font &&
      other.coverPicture == coverPicture &&
      other.alignX == alignX &&
      other.alignY == alignY &&
      other.zoom == zoom &&
      other.titleOnPicture == titleOnPicture &&
      other.spine == spine &&
      other.binding == binding &&
      other.spineColor == spineColor &&
      other.emboss == emboss &&
      other.spineWidth == spineWidth &&
      other.spineHeight == spineHeight &&
      other.spinePicture == spinePicture &&
      other.spineOffset == spineOffset &&
      other.spineTitle == spineTitle &&
      _sameCrop(other.coverCrop, coverCrop) &&
      _sameCrop(other.spineCrop, spineCrop) &&
      other.spineTurns == spineTurns &&
      other.spineAspect == spineAspect;

  static List<double>? _crop(Object? v) =>
      v is List && v.length == 4 ? [for (final x in v) (x as num).toDouble()] : null;

  static bool _sameCrop(List<double>? a, List<double>? b) {
    if (a == null || b == null) return a == b;
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
    cover,
    coverColor,
    pattern,
    font,
    coverPicture,
    alignX,
    alignY,
    zoom,
    titleOnPicture,
    coverCrop == null ? null : Object.hashAll(coverCrop!),
    spine,
    binding,
    spineColor,
    emboss,
    spineWidth,
    spineHeight,
    spinePicture,
    spineOffset,
    spineTitle,
    ...?spineCrop,
    spineTurns,
    spineAspect,
  ]);
}
