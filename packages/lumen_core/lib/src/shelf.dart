/// Свои полки читателя (Брэд, 14.12.2026): подборки книг, которые выглядят как настоящая
/// полка — корешки, обложки и предметы между книгами. Полку можно украсить.
library;

import 'dart:math' as math;

import 'book.dart';
import 'figure_look.dart';

/// Дерево полки.
enum ShelfWood {
  walnut('Орех'),
  oak('Дуб'),
  graphite('Графит'),
  glass('Стекло');

  const ShelfWood(this.title);

  final String title;

  static ShelfWood byName(String? name) =>
      values.firstWhere((w) => w.name == name, orElse: () => walnut);
}

/// Цвет стены за полкой: ровный, без бликов, как фон приложения.
enum ShelfWall {
  graphite('Графит'),
  warm('Тёплый'),
  night('Ночь'),
  moss('Мох'),
  black('Чёрный');

  const ShelfWall(this.title);

  final String title;

  static ShelfWall byName(String? name) =>
      values.firstWhere((w) => w.name == name, orElse: () => graphite);
}

/// Полка, которая собирается сама.
enum ShelfRule {
  /// Дочитанные (или дослушанные) книги.
  finished('Дочитанные');

  const ShelfRule(this.title);

  final String title;

  static ShelfRule? byName(String? name) {
    for (final r in values) {
      if (r.name == name) return r;
    }
    return null;
  }
}

/// Предмет на полке. Новые открываются за дни чтения ([unlockDays]); гирлянда — только зимой.
enum Decor {
  plant('Растение', 0),
  lamp('Лампа', 0),
  candle('Свеча', 0),
  bookend('Подставка', 0),
  cat('Кот', 3),
  globe('Глобус', 5),
  frame('Картина', 7),
  hourglass('Часы', 10),

  /// Старая гирлянда между книгами: теперь она висит на краю полки ([HangKind.lights]),
  /// значение осталось, чтобы читать старые полки.
  garland('Гирлянда', 0);

  const Decor(this.title, this.unlockDays);

  final String title;

  /// Сколько дней чтения нужно, чтобы предмет открылся.
  final int unlockDays;

  /// Предмет только на время года (гирлянда — с декабря по февраль).
  bool get seasonal => this == garland;

  /// Можно ли поставить предмет: хватает дней чтения и подходит время года.
  bool available({required int readingDays, required DateTime today}) {
    if (seasonal && !(today.month == 12 || today.month <= 2)) return false;
    return readingDays >= unlockDays;
  }

  static Decor? byName(String? name) {
    for (final d in values) {
      if (d.name == name) return d;
    }
    return null;
  }
}

/// Рамка своей фигурки (Брэд, 14.12.2026): готовая или своя картинка рамки.
enum FrameStyle {
  wood('Дерево'),
  gold('Золото'),
  mat('Паспарту'),
  black('Чёрная'),
  own('Своя');

  const FrameStyle(this.title);

  final String title;

  static FrameStyle byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => wood);
}

/// Рамка вокруг фото: вид, толщина и (у своей рамки) какая часть её картинки — край.
final class FigureFrame {
  const FigureFrame({this.style = FrameStyle.wood, this.picture, this.width = .4, this.edge = .18});

  final FrameStyle style;

  /// Картинка своей рамки (`BookStore.savePicture`).
  final String? picture;

  /// Толщина рамки 0…1.
  final double width;

  /// Своя рамка: доля короткой стороны её картинки, которая занята краем (окно — внутри).
  /// По ней картинка рамки режется на углы, края и середину и растягивается под фото.
  final double edge;

  /// Толщина рамки в точках у фигурки высотой [height].
  double border(double height) => height * (.025 + .1 * width.clamp(0.0, 1.0));

  FigureFrame copyWith({FrameStyle? style, String? picture, double? width, double? edge}) =>
      FigureFrame(
        style: style ?? this.style,
        picture: picture ?? this.picture,
        width: width ?? this.width,
        edge: edge ?? this.edge,
      );

  Map<String, Object?> toJson() => {
    'style': style.name,
    'pic': ?picture,
    'width': width,
    'edge': edge,
  };

  static FigureFrame? fromJson(Object? json) {
    if (json is! Map) return null;
    return FigureFrame(
      style: FrameStyle.byName(json['style'] as String?),
      picture: json['pic'] as String?,
      width: (json['width'] as num?)?.toDouble() ?? .4,
      edge: (json['edge'] as num?)?.toDouble() ?? .18,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FigureFrame &&
      other.style == style &&
      other.picture == picture &&
      other.width == width &&
      other.edge == edge;

  @override
  int get hashCode => Object.hash(style, picture, width, edge);
}

/// Своя фигурка на полке: картинка читателя (PNG с прозрачным фоном выглядит как
/// настоящая фигурка), стоит среди книг и предметов. Фото можно обрезать рамкой любой
/// ширины и высоты (из горизонтального — вертикальное) и вставить в рамку.
final class Figure {
  const Figure({
    required this.picture,
    this.aspect = 1,
    this.size = .5,
    this.crop,
    this.frame,
    this.stretch = 1,
    this.look = FigureLook.plain,
  });

  /// Насколько фигурку можно сузить и расширить.
  static const stretchMin = .4;
  static const stretchMax = 2.5;

  /// Имя картинки в хранилище (`BookStore.savePicture`).
  final String picture;

  /// Ширина картинки к высоте (всей, без обрезки).
  final double aspect;

  /// Размер 0…1: от трети высоты ряда до полной.
  final double size;

  /// Что видно от картинки: `[лево, верх, право, низ]` долями; `null` — вся.
  final List<double>? crop;

  /// Рамка вокруг фото; `null` — без рамки.
  final FigureFrame? frame;

  /// Во сколько раз фигурка шире, чем на картинке.
  final double stretch;

  /// Свечение, цвет, контур, тень.
  final FigureLook look;

  /// Высота фигурки — доля высоты ряда полки.
  double get height => .35 + .65 * size.clamp(0.0, 1.0);

  /// Ширина к высоте того, что видно (с обрезкой).
  double get shownAspect {
    final c = crop;
    if (c == null || c.length != 4) return aspect;
    final w = (c[2] - c[0]).clamp(.01, 1.0);
    final h = (c[3] - c[1]).clamp(.01, 1.0);
    return aspect * w / h;
  }

  /// Ширина фигурки высотой [height] в точках: фото и рамка вокруг.
  double widthFor(double height) {
    final b = frame?.border(height) ?? 0;
    return (height - 2 * b) * shownAspect * stretch + 2 * b;
  }

  /// Картинки фигурки (фото и своя рамка) — для синхронизации.
  Set<String> get pictures => {picture, ?frame?.picture};

  Figure copyWith({
    String? picture,
    double? aspect,
    double? size,
    List<double>? crop,
    bool clearCrop = false,
    FigureFrame? frame,
    bool clearFrame = false,
    double? stretch,
    FigureLook? look,
  }) => Figure(
    picture: picture ?? this.picture,
    aspect: aspect ?? this.aspect,
    size: size ?? this.size,
    crop: clearCrop ? null : (crop ?? this.crop),
    frame: clearFrame ? null : (frame ?? this.frame),
    stretch: (stretch ?? this.stretch).clamp(stretchMin, stretchMax),
    look: look ?? this.look,
  );

  Map<String, Object?> toJson() => {
    'pic': picture,
    'aspect': aspect,
    'size': size,
    'crop': ?crop,
    'frame': ?frame?.toJson(),
    if (stretch != 1) 'stretch': stretch,
    if (look != FigureLook.plain) 'look': look.toJson(),
  };

  static Figure? fromJson(Object? json) {
    if (json is! Map || json['pic'] is! String) return null;
    final crop = json['crop'];
    return Figure(
      picture: json['pic'] as String,
      aspect: (json['aspect'] as num?)?.toDouble() ?? 1,
      size: (json['size'] as num?)?.toDouble() ?? .5,
      crop: crop is List && crop.length == 4 ? [for (final v in crop) (v as num).toDouble()] : null,
      frame: FigureFrame.fromJson(json['frame']),
      stretch: ((json['stretch'] as num?)?.toDouble() ?? 1).clamp(stretchMin, stretchMax),
      look: FigureLook.fromJson(json['look']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Figure &&
      other.picture == picture &&
      other.aspect == aspect &&
      other.size == size &&
      _sameList(other.crop, crop) &&
      other.frame == frame &&
      other.stretch == stretch &&
      other.look == look;

  @override
  int get hashCode => Object.hash(
    picture,
    aspect,
    size,
    crop == null ? null : Object.hashAll(crop!),
    frame,
    stretch,
    look,
  );
}

bool _sameList(List<double>? a, List<double>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Что вешают на край полки (Брэд, 14.12.2026): не между книгами, а на саму доску.
/// Длинное ([span]) висит от `x` на `length` ширины полки, остальное — на нитке длиной `length`.
enum HangKind {
  lights('Гирлянда', span: true, colored: true, glows: true),
  rainbow('Разноцветная', span: true, glows: true),
  icicles('Сосульки', span: true, seasonal: true),
  snow('Снег', span: true, seasonal: true),
  bunting('Флажки', span: true),
  ivy('Плющ', span: true),
  pot('Горшок', colored: true),
  star('Звезда', colored: true, glows: true);

  const HangKind(
    this.title, {
    this.span = false,
    this.colored = false,
    this.glows = false,
    this.seasonal = false,
  });

  final String title;

  /// Тянется вдоль полки (гирлянда, сосульки), а не висит в одной точке.
  final bool span;

  /// Можно выбрать цвет (у горшка — цвет цветов).
  final bool colored;

  /// Светится и подсвечивает книги под собой.
  final bool glows;

  /// Только зимой (с декабря по февраль).
  final bool seasonal;

  bool available(DateTime today) => !seasonal || today.month == 12 || today.month <= 2;

  static HangKind? byName(String? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

/// Украшение на краю полки. Висят по порядку: следующее — поверх предыдущего
/// (горшок поверх гирлянды).
final class ShelfHang {
  const ShelfHang({
    required this.id,
    required this.kind,
    this.row = -1,
    this.x = .1,
    this.length = .8,
    this.sag = .5,
    this.color,
  });

  /// Новое украшение с видом по умолчанию.
  factory ShelfHang.create(String id, HangKind kind, {int row = -1}) => switch (kind) {
    HangKind.lights => ShelfHang(id: id, kind: kind, row: row, color: 0xFFFFC46B),
    HangKind.rainbow => ShelfHang(id: id, kind: kind, row: row),
    HangKind.icicles => ShelfHang(id: id, kind: kind, row: row, x: 0, length: 1, sag: .45),
    HangKind.snow => ShelfHang(id: id, kind: kind, row: row, x: 0, length: 1, sag: .4),
    HangKind.bunting => ShelfHang(id: id, kind: kind, row: row, x: .05, length: .6, sag: .35),
    HangKind.ivy => ShelfHang(id: id, kind: kind, row: row, x: .6, length: .35, sag: .6),
    HangKind.pot => ShelfHang(id: id, kind: kind, row: row, x: .72, length: .4, color: 0xFFE58FA6),
    HangKind.star => ShelfHang(id: id, kind: kind, row: row, x: .3, length: .3, color: 0xFFFFD98A),
  };

  final String id;
  final HangKind kind;

  /// На какой доске: −1 — верхняя полка без книг, 0 — доска под первым рядом книг…
  final int row;

  /// Где: у длинного — левый край, у остального — середина (доля ширины полки).
  final double x;

  /// Длинное — доля ширины полки; горшок и звезда — длина нитки (доля высоты ряда).
  final double length;

  /// Сила провисания (у сосулек — их длина, у снега — пышность, у плюща — как низко свисает).
  final double sag;

  /// Цвет (ARGB); `null` — цвет по умолчанию.
  final int? color;

  ShelfHang copyWith({int? row, double? x, double? length, double? sag, int? color}) => ShelfHang(
    id: id,
    kind: kind,
    row: row ?? this.row,
    x: x ?? this.x,
    length: length ?? this.length,
    sag: sag ?? this.sag,
    color: color ?? this.color,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'row': row,
    'x': x,
    'len': length,
    'sag': sag,
    'color': ?color,
  };

  static ShelfHang? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    final kind = HangKind.byName(json['kind'] as String?);
    if (kind == null) return null;
    return ShelfHang(
      id: json['id'] as String,
      kind: kind,
      row: (json['row'] as num?)?.toInt() ?? -1,
      x: (json['x'] as num?)?.toDouble() ?? .1,
      length: (json['len'] as num?)?.toDouble() ?? .8,
      sag: (json['sag'] as num?)?.toDouble() ?? .5,
      color: (json['color'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShelfHang &&
      other.id == id &&
      other.kind == kind &&
      other.row == row &&
      other.x == x &&
      other.length == length &&
      other.sag == sag &&
      other.color == color;

  @override
  int get hashCode => Object.hash(id, kind, row, x, length, sag, color);
}

/// Своё украшение поверх полки (Брэд, 02.01.2027): стоит, сидит или висит где угодно, не
/// глядя на доски и книги, — игрушку можно посадить на край доски или на стопку книг.
///
/// Место запоминается от ближайшей книги: на другом экране книги переходят на другие доски,
/// а игрушка остаётся сидеть там же. Если этой книги больше нет — от доски ([row], [x], [y]).
final class ShelfToy {
  const ShelfToy({
    required this.id,
    required this.figure,
    this.size = .7,
    this.tilt = 0,
    this.flip = false,
    this.book,
    this.dx = 0,
    this.dy = 0,
    this.row = 0,
    this.x = .5,
    this.y = 0,
  });

  /// Самое маленькое и самое большое украшение, в высотах ряда.
  static const sizeMin = .15;
  static const sizeMax = 2.0;

  /// Насколько его можно наклонить в каждую сторону, градусы.
  static const tiltMax = 180.0;

  final String id;

  /// Картинка, обрезка и рамка; размер — [size], а не `figure.size`.
  final Figure figure;

  /// Высота в высотах ряда.
  final double size;

  /// Наклон по часовой стрелке, градусы.
  final double tilt;

  /// Отражено зеркально.
  final bool flip;

  /// Ближайшая книга; [dx], [dy] — от середины её низа до середины украшения, в высотах ряда.
  final String? book;
  final double dx;
  final double dy;

  /// Запасное место: доска, доля ширины полки и середина украшения от верха доски
  /// в высотах ряда (меньше нуля — выше доски).
  final int row;
  final double x;
  final double y;

  ShelfToy copyWith({Figure? figure, double? size, double? tilt, bool? flip}) => ShelfToy(
    id: id,
    figure: figure ?? this.figure,
    size: (size ?? this.size).clamp(sizeMin, sizeMax),
    tilt: (tilt ?? this.tilt).clamp(-tiltMax, tiltMax),
    flip: flip ?? this.flip,
    book: book,
    dx: dx,
    dy: dy,
    row: row,
    x: x,
    y: y,
  );

  /// То же украшение на другом месте.
  ShelfToy placed({
    String? book,
    double dx = 0,
    double dy = 0,
    required int row,
    required double x,
    required double y,
  }) => ShelfToy(
    id: id,
    figure: figure,
    size: size,
    tilt: tilt,
    flip: flip,
    book: book,
    dx: dx,
    dy: dy,
    row: row,
    x: x,
    y: y,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'figure': figure.toJson(),
    'size': size,
    if (tilt != 0) 'tilt': tilt,
    if (flip) 'flip': true,
    'book': ?book,
    'dx': dx,
    'dy': dy,
    'row': row,
    'x': x,
    'y': y,
  };

  static ShelfToy? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    final figure = Figure.fromJson(json['figure']);
    if (figure == null) return null;
    double number(String key, double or) => (json[key] as num?)?.toDouble() ?? or;
    return ShelfToy(
      id: json['id'] as String,
      figure: figure,
      size: number('size', .7).clamp(sizeMin, sizeMax),
      tilt: number('tilt', 0).clamp(-tiltMax, tiltMax),
      flip: json['flip'] == true,
      book: json['book'] as String?,
      dx: number('dx', 0),
      dy: number('dy', 0),
      row: (json['row'] as num?)?.toInt() ?? 0,
      x: number('x', .5),
      y: number('y', 0),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShelfToy &&
      other.id == id &&
      other.figure == figure &&
      other.size == size &&
      other.tilt == tilt &&
      other.flip == flip &&
      other.book == book &&
      other.dx == dx &&
      other.dy == dy &&
      other.row == row &&
      other.x == x &&
      other.y == y;

  @override
  int get hashCode => Object.hash(id, figure, size, tilt, flip, book, dx, dy, row, x, y);
}

/// Как книга стоит на полке.
enum BookPose {
  spine('Поставить корешком'),
  front('Повернуть обложкой'),
  lying('Положить на бок');

  const BookPose(this.action);

  /// Подпись кнопки, которая так ставит книгу.
  final String action;

  /// Следующее положение по кругу (нажатие на книгу в «Украсить»).
  BookPose get next => values[(index + 1) % values.length];
}

/// Что стоит на полке: книга (корешком или обложкой), предмет, своя фигурка или пустое место.
final class ShelfItem {
  const ShelfItem.book(String this.bookId, {this.front = false, this.lying = false, this.group})
    : assert(!front || !lying),
      decor = null,
      figure = null,
      gap = null;
  const ShelfItem.decor(Decor this.decor, {this.group})
    : bookId = null,
      front = false,
      lying = false,
      figure = null,
      gap = null;
  const ShelfItem.figure(Figure this.figure, {this.group})
    : bookId = null,
      decor = null,
      front = false,
      lying = false,
      gap = null;

  /// Пустое место (Брэд, 29.12.2026): невидимая «книга» шириной [gap].
  const ShelfItem.gap(double this.gap, {this.group})
    : bookId = null,
      decor = null,
      front = false,
      lying = false,
      figure = null;

  /// Самое узкое пустое место и новое, шириной примерно в две книги.
  static const gapMin = .08;
  static const gapNew = .35;

  final String? bookId;
  final Decor? decor;
  final Figure? figure;

  /// Ширина пустого места в высотах ряда: на телефоне и компьютере оно одинаковое рядом
  /// с книгами. Шире доски не рисуется.
  final double? gap;

  /// Книга стоит обложкой к читателю, а не корешком.
  final bool front;

  /// Книга лежит на боку (Брэд, 28.12.2026); соседние лежащие книги складываются в стопку.
  final bool lying;

  /// Группа ([ShelfGroup.id]), в которой стоит вещь; `null` — без группы.
  final String? group;

  bool get isBook => bookId != null;

  BookPose get pose => front
      ? BookPose.front
      : lying
      ? BookPose.lying
      : BookPose.spine;

  ShelfItem posed(BookPose pose) => ShelfItem.book(
    bookId!,
    front: pose == BookPose.front,
    lying: pose == BookPose.lying,
    group: group,
  );

  /// Та же вещь в группе [id] (`null` — вне группы).
  ShelfItem inGroup(String? id) => isBook
      ? ShelfItem.book(bookId!, front: front, lying: lying, group: id)
      : figure != null
      ? ShelfItem.figure(figure!, group: id)
      : gap != null
      ? ShelfItem.gap(gap!, group: id)
      : ShelfItem.decor(decor!, group: id);

  @override
  bool operator ==(Object other) =>
      other is ShelfItem &&
      other.bookId == bookId &&
      other.decor == decor &&
      other.figure == figure &&
      other.gap == gap &&
      other.front == front &&
      other.lying == lying &&
      other.group == group;

  @override
  int get hashCode => Object.hash(bookId, decor, figure, gap, front, lying, group);

  @override
  String toString() => isBook
      ? 'book($bookId${front ? ', front' : ''}${lying ? ', lying' : ''})'
      : figure != null
      ? 'figure(${figure!.picture})'
      : gap != null
      ? 'gap($gap)'
      : 'decor(${decor!.name})';
}

/// Вид таблички под группой.
enum PlaqueStyle {
  brass('Латунь'),
  wood('Дерево'),
  chalk('Мел'),
  paper('Ярлык'),
  glow('Подсветка');

  const PlaqueStyle(this.title);

  final String title;

  static PlaqueStyle byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => brass);
}

/// Где висит табличка.
enum PlaquePlace {
  under('Снизу'),
  over('Сверху'),
  none('Без таблички');

  const PlaquePlace(this.title);

  final String title;

  static PlaquePlace byName(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => under);
}

/// Группа книг на полке (Брэд, 14.12.2026): вещи стоят рядом, под ними табличка.
final class ShelfGroup {
  const ShelfGroup({
    required this.id,
    required this.name,
    this.style = PlaqueStyle.brass,
    this.color,
    this.place = PlaquePlace.under,
    this.size = .5,
  });

  final String id;
  final String name;
  final PlaqueStyle style;

  /// Цвет таблички (ARGB); `null` — цвет её вида.
  final int? color;
  final PlaquePlace place;

  /// Размер таблички 0…1.
  final double size;

  ShelfGroup copyWith({
    String? name,
    PlaqueStyle? style,
    int? color,
    bool clearColor = false,
    PlaquePlace? place,
    double? size,
  }) => ShelfGroup(
    id: id,
    name: name ?? this.name,
    style: style ?? this.style,
    color: clearColor ? null : (color ?? this.color),
    place: place ?? this.place,
    size: size ?? this.size,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'style': style.name,
    'color': ?color,
    'place': place.name,
    'size': size,
  };

  static ShelfGroup fromJson(Map<dynamic, dynamic> j) => ShelfGroup(
    id: j['id'] as String,
    name: j['name'] as String? ?? '',
    style: PlaqueStyle.byName(j['style'] as String?),
    color: (j['color'] as num?)?.toInt(),
    place: PlaquePlace.byName(j['place'] as String?),
    size: (j['size'] as num?)?.toDouble() ?? .5,
  );

  @override
  bool operator ==(Object other) =>
      other is ShelfGroup &&
      other.id == id &&
      other.name == name &&
      other.style == style &&
      other.color == color &&
      other.place == place &&
      other.size == size;

  @override
  int get hashCode => Object.hash(id, name, style, color, place, size);
}

/// Полка: название, как выглядит и что на ней стоит по порядку.
final class Shelf {
  const Shelf({
    required this.id,
    required this.name,
    this.wood = ShelfWood.walnut,
    this.wall = ShelfWall.graphite,
    this.lit = true,
    this.onHome = false,
    this.rule,
    this.items = const [],
    this.position = 0,
    this.createdAt,
    this.groups = const [],
    this.hangs = const [],
    this.crown = true,
    this.toys = const [],
  });

  /// Общая полка библиотеки: на ней все книги (Брэд, 27.12.2026). У всех устройств один id,
  /// чтобы порядок книг и украшения синхронизировались.
  static const commonId = 'library';

  /// Общая полка из сохранённых [shelves] и всех [books]. Пока её не меняли, книги и вещи
  /// стоят в порядке прежних своих полок (первой — «Первая в библиотеке»), дерево, свет и
  /// украшения на краю — от первой из них. Книги, которых на полке ещё нет, — в конце,
  /// новые последними. Групп нет. Прежние полки в базе не меняются.
  static Shelf common(List<Shelf> shelves, Iterable<Book> books) {
    var shelf = shelves.where((s) => s.id == commonId).firstOrNull;
    if (shelf == null) {
      final old = [...shelves.where((s) => s.onHome), ...shelves.where((s) => !s.onHome)];
      final first = old.firstOrNull;
      final seen = <String>{};
      shelf = Shelf(
        id: commonId,
        name: 'Библиотека',
        wood: first?.wood ?? ShelfWood.glass,
        lit: first?.lit ?? true,
        crown: first?.crown ?? true,
        toys: first?.toys ?? const [],
        hangs: first?.hangs ?? const [],
        items: [
          for (final s in old)
            for (final i in s.items)
              if (!i.isBook || seen.add(i.bookId!)) i.inGroup(null),
        ],
      );
    }
    final have = shelf.bookIds.toSet();
    final epoch = DateTime(0);
    final rest = [
      for (final b in books)
        if (!have.contains(b.id)) b,
    ]..sort((a, b) => (a.addedAt ?? epoch).compareTo(b.addedAt ?? epoch));
    return shelf.copyWith(items: [...shelf.items, for (final b in rest) ShelfItem.book(b.id)]);
  }

  final String id;
  final String name;
  final ShelfWood wood;
  final ShelfWall wall;

  /// Тёплый свет над полкой.
  final bool lit;

  /// Показывать на главной («Моя полка»).
  final bool onHome;

  /// Полка собирается сама; `null` — книги кладёт читатель.
  final ShelfRule? rule;

  /// Книги и предметы слева направо. У полки по правилу здесь только предметы
  /// и книги, которые читатель развернул обложкой.
  final List<ShelfItem> items;

  /// Место полки в списке.
  final int position;
  final DateTime? createdAt;

  /// Группы книг с табличками; вещи группы стоят подряд (`ShelfItem.group`).
  final List<ShelfGroup> groups;

  /// Украшения на краях досок (гирлянды, сосульки, горшки…), по порядку слоёв.
  final List<ShelfHang> hangs;

  /// Над первым рядом — ещё одна доска без книг, только для украшений.
  final bool crown;

  /// Свои украшения поверх полки, по порядку слоёв.
  final List<ShelfToy> toys;

  /// Поставить украшение [toy] (или поменять, если такое уже есть); новое — поверх всех.
  Shelf withToy(ShelfToy toy) => copyWith(
    toys: toys.any((t) => t.id == toy.id)
        ? [for (final t in toys) t.id == toy.id ? toy : t]
        : [...toys, toy],
  );

  Shelf withoutToy(String id) => copyWith(
    toys: [
      for (final t in toys)
        if (t.id != id) t,
    ],
  );

  /// Повесить [hang] (или поменять, если такое уже висит); новое — поверх всех.
  Shelf withHang(ShelfHang hang) => copyWith(
    hangs: hangs.any((h) => h.id == hang.id)
        ? [for (final h in hangs) h.id == hang.id ? hang : h]
        : [...hangs, hang],
  );

  Shelf withoutHang(String id) => copyWith(
    hangs: [
      for (final h in hangs)
        if (h.id != id) h,
    ],
  );

  /// Гирлянды, которые раньше стояли между книгами, висят на верхней доске.
  Shelf hungGarlands() {
    if (!items.any((i) => i.decor == Decor.garland)) return this;
    var n = 0;
    return _withGroups([
      for (final i in items)
        if (i.decor != Decor.garland) i,
    ], groups).copyWith(
      hangs: [
        ...hangs,
        for (final i in items)
          if (i.decor == Decor.garland) ShelfHang.create('garland-${n++}', HangKind.lights),
      ],
    );
  }

  ShelfGroup? groupById(String? id) {
    if (id == null) return null;
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Собрать вещи с местами [indexes] в группу [group]: они встают подряд
  /// туда, где стоит первая из них.
  Shelf grouped(Set<int> indexes, ShelfGroup group) {
    final picked = indexes.where((i) => i >= 0 && i < items.length).toList()..sort();
    if (picked.isEmpty) return this;
    final at = picked.first;
    final moving = [for (final i in picked) items[i].inGroup(group.id)];
    final rest = [
      for (final (i, item) in items.indexed)
        if (!picked.contains(i)) item,
    ];
    final before = rest.take(at).length;
    rest.insertAll(before.clamp(0, rest.length), moving);
    return _withGroups(rest, [...groups.where((g) => g.id != group.id), group]);
  }

  /// Распустить группу: вещи остаются на местах, табличка уходит.
  Shelf ungrouped(String id) => _withGroups(
    [for (final i in items) i.group == id ? i.inGroup(null) : i],
    [
      for (final g in groups)
        if (g.id != id) g,
    ],
  );

  /// Книги группы [id] по порядку.
  List<String> groupBookIds(String id) => [
    for (final i in items)
      if (i.group == id && i.bookId != null) i.bookId!,
  ];

  /// Состав группы [id] — ровно книги [bookIds] (Брэд, 15.12.2026). Новые встают в конец
  /// группы (книга не с этой полки ставится на полку, из другой группы — уходит из неё),
  /// убранные остаются на полке сразу за группой. Предметы группы остаются в ней; группа
  /// без вещей пропадает вместе с табличкой.
  Shelf withGroupBooks(String id, Set<String> bookIds) {
    if (groupById(id) == null) return this;
    final run = <ShelfItem>[];
    final joining = <ShelfItem>[];
    final out = <ShelfItem>[];
    final rest = <ShelfItem>[];
    int? at;
    for (final item in items) {
      if (item.group == id) {
        at ??= rest.length;
        if (item.isBook && !bookIds.contains(item.bookId)) {
          out.add(item.inGroup(null));
        } else {
          run.add(item);
        }
      } else if (item.isBook && bookIds.contains(item.bookId)) {
        joining.add(item.inGroup(id));
      } else {
        rest.add(item);
      }
    }
    final have = {for (final i in items) ?i.bookId};
    for (final b in bookIds) {
      if (!have.contains(b)) joining.add(ShelfItem.book(b, group: id));
    }
    rest.insertAll(at ?? rest.length, [...run, ...joining, ...out]);
    return _withGroups(rest, groups);
  }

  /// Убрать книгу [bookId] из её группы; на полке она остаётся сразу за группой.
  Shelf outOfGroup(String bookId) {
    final id = items.where((i) => i.bookId == bookId).firstOrNull?.group;
    if (id == null) return this;
    return withGroupBooks(id, {...groupBookIds(id)}..remove(bookId));
  }

  /// Поменять табличку группы.
  Shelf withGroup(ShelfGroup group) =>
      copyWith(groups: [for (final g in groups) g.id == group.id ? group : g]);

  /// Переставить группу целиком перед вещью [to] (номер до перестановки).
  Shelf movedGroup(String id, int to) {
    final run = [
      for (final i in items)
        if (i.group == id) i,
    ];
    if (run.isEmpty) return this;
    var at = 0;
    final rest = <ShelfItem>[];
    for (final (i, item) in items.indexed) {
      if (i == to) at = rest.length;
      if (item.group != id) rest.add(item);
    }
    if (to >= items.length) at = rest.length;
    rest.insertAll(at, run);
    return copyWith(items: rest);
  }

  /// Оставить группы, в которых что-то стоит; вещи без своей группы — вне групп.
  Shelf _withGroups(List<ShelfItem> list, List<ShelfGroup> all) {
    final used = {for (final i in list) ?i.group};
    final kept = [
      for (final g in all)
        if (used.contains(g.id)) g,
    ];
    final ids = {for (final g in kept) g.id};
    return copyWith(
      items: [for (final i in list) i.group == null || ids.contains(i.group) ? i : i.inGroup(null)],
      groups: kept,
    );
  }

  /// Вещи на тех же местах, но без групп и табличек.
  Shelf withoutGroups() =>
      copyWith(items: [for (final i in items) i.inGroup(null)], groups: const []);

  /// Книги полки по порядку.
  List<String> get bookIds => [
    for (final i in items)
      if (i.bookId != null) i.bookId!,
  ];

  /// Картинки своих фигурок и украшений (для синхронизации).
  Set<String> get pictures => {
    for (final i in items) ...?i.figure?.pictures,
    for (final t in toys) ...t.figure.pictures,
  };

  bool contains(String bookId) => items.any((i) => i.bookId == bookId);

  /// Положить книгу в конец полки (если её там ещё нет).
  Shelf withBook(String bookId) =>
      contains(bookId) ? this : copyWith(items: [...items, ShelfItem.book(bookId)]);

  Shelf withoutBook(String bookId) => _withGroups([
    for (final i in items)
      if (i.bookId != bookId) i,
  ], groups);

  /// Поставить книгу на месте [index] корешком, обложкой или положить на бок.
  Shelf posed(int index, BookPose pose) => copyWith(
    items: [for (final (i, item) in items.indexed) i == index ? item.posed(pose) : item],
  );

  /// Переставить вещи [what] (номера) вместе, в том же порядке, перед вещью [to]
  /// (номер до перестановки; длина полки — в конец).
  Shelf movedAll(Set<int> what, int to) {
    final before = <ShelfItem>[];
    final run = <ShelfItem>[];
    final after = <ShelfItem>[];
    for (final (i, item) in items.indexed) {
      (what.contains(i)
              ? run
              : i < to
              ? before
              : after)
          .add(item);
    }
    return copyWith(items: [...before, ...run, ...after]);
  }

  /// Сделать пустое место [index] шириной [gap]; там уже не оно — ничего не менять.
  Shelf withGap(int index, double gap) => index >= items.length || items[index].gap == null
      ? this
      : copyWith(
          items: [
            for (final (i, item) in items.indexed)
              i == index ? ShelfItem.gap(math.max(ShelfItem.gapMin, gap), group: item.group) : item,
          ],
        );

  /// Убрать вещь с места [index].
  Shelf without(int index) => _withGroups([...items]..removeAt(index), groups);

  /// Переставить вещь с места [from] на место [to] (номера до перестановки).
  /// Поставленная внутрь группы вещь входит в неё, вынесенная из группы — выходит.
  Shelf moved(int from, int to) {
    if (from < 0 || from >= items.length) return this;
    final list = [...items];
    var item = list.removeAt(from);
    final at = (to > from ? to - 1 : to).clamp(0, list.length);
    final left = at > 0 ? list[at - 1].group : null;
    final right = at < list.length ? list[at].group : null;
    final String? group;
    if (left != null && left == right) {
      group = left;
    } else if (item.group != null && (left == item.group || right == item.group)) {
      group = item.group;
    } else {
      group = null;
    }
    item = item.inGroup(group);
    list.insert(at, item);
    return _withGroups(list, groups);
  }

  Shelf copyWith({
    String? name,
    ShelfWood? wood,
    ShelfWall? wall,
    bool? lit,
    bool? onHome,
    ShelfRule? rule,
    bool clearRule = false,
    List<ShelfItem>? items,
    int? position,
    List<ShelfGroup>? groups,
    List<ShelfHang>? hangs,
    bool? crown,
    List<ShelfToy>? toys,
  }) => Shelf(
    id: id,
    name: name ?? this.name,
    wood: wood ?? this.wood,
    wall: wall ?? this.wall,
    lit: lit ?? this.lit,
    onHome: onHome ?? this.onHome,
    rule: clearRule ? null : (rule ?? this.rule),
    items: items ?? this.items,
    position: position ?? this.position,
    createdAt: createdAt,
    groups: groups ?? this.groups,
    hangs: hangs ?? this.hangs,
    crown: crown ?? this.crown,
    toys: toys ?? this.toys,
  );

  /// Что видно на полке: у полки по правилу книги берутся из [ruleBooks] (новые в конце),
  /// а предметы и развёрнутые книги стоят там, где их поставили.
  List<ShelfItem> shown(List<String> ruleBooks) {
    if (rule == null) return items;
    final wanted = ruleBooks.toSet();
    final kept = [
      for (final i in items)
        if (!i.isBook || wanted.contains(i.bookId)) i,
    ];
    final have = {for (final i in kept) i.bookId};
    return [
      ...kept,
      for (final id in ruleBooks)
        if (!have.contains(id)) ShelfItem.book(id),
    ];
  }
}

/// Минуты чтения и слушания по дням: цель на день и сколько дней подряд.
final class ReadingDays {
  const ReadingDays(this.seconds);

  static const empty = ReadingDays({});

  /// День `ГГГГ-ММ-ДД` → секунды чтения и слушания.
  final Map<String, int> seconds;

  /// День, засчитанный в серию: хотя бы минута.
  static const minimum = 60;

  static String key(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  int secondsOn(DateTime day) => seconds[key(day)] ?? 0;

  int minutesOn(DateTime day) => secondsOn(day) ~/ 60;

  bool read(DateTime day) => secondsOn(day) >= minimum;

  /// Сколько всего дней читали (открывает предметы для полок).
  int get total => seconds.values.where((s) => s >= minimum).length;

  /// Самая длинная серия дней подряд за всё время.
  int get longestStreak {
    final days = [
      for (final MapEntry(:key, :value) in seconds.entries)
        if (value >= minimum) DateTime.parse(key),
    ]..sort();
    var best = 0, run = 0;
    DateTime? next;
    for (final d in days) {
      run = d == next ? run + 1 : 1;
      if (run > best) best = run;
      next = DateTime(d.year, d.month, d.day + 1);
    }
    return best;
  }

  /// Дней подряд до сегодня; сегодня ещё не читали — серия не прервана, считаем со вчера.
  int streak(DateTime today) {
    var day = DateTime(today.year, today.month, today.day);
    if (!read(day)) day = DateTime(day.year, day.month, day.day - 1);
    var n = 0;
    while (read(day)) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }
}
