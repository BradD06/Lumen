import 'package:lumen_core/lumen_core.dart';
import 'package:material_ui/material_ui.dart';

import '../library/book_look_sheet.dart' show Swatches;
import '../library/widgets.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';
import 'figure.dart' show Pills;
import 'hang_art.dart';

/// Плитка украшения для края полки в шторке «Украсить».
class HangTile extends StatelessWidget {
  const HangTile({super.key, required this.kind, required this.onTap});

  final HangKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const scale = .55;
    const inner = 76.0;
    var hang = ShelfHang.create('tile-${kind.name}', kind);
    hang = kind.span ? hang.copyWith(x: 0, length: 1) : hang.copyWith(x: .5, length: .35);
    final rect = hangRect(hang, inner, scale).shift(const Offset(0, 6));
    return Semantics(
      button: true,
      label: kind.title,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 92,
          height: 112,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Graphite.glassFill,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Graphite.glassBorder),
          ),
          child: Column(
            spacing: 6,
            children: [
              Expanded(
                child: ClipRect(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 6,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF45464C),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Positioned.fromRect(
                        rect: rect,
                        child: CustomPaint(
                          painter: HangPainter(hang: hang, scale: scale),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Text(
                kind.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Graphite.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Настройка украшения на краю (Брэд, 14.12.2026: нажали на гирлянду — длина, сила
/// провисания, цвет). Меняется сразу на полке над шторкой; место и длину с 17.12.2026
/// задают пальцем на самой полке, а не ползунком.
class HangPanel extends StatelessWidget {
  const HangPanel({
    super.key,
    required this.hang,
    required this.shelf,
    required this.rows,
    required this.onChanged,
    required this.onTop,
    required this.onRemove,
    required this.onDone,
  });

  final ShelfHang hang;
  final Shelf shelf;

  /// Рядов книг на полке.
  final int rows;
  final ValueChanged<ShelfHang> onChanged;

  /// Повесить поверх остальных.
  final VoidCallback onTop;
  final VoidCallback onRemove;
  final VoidCallback onDone;

  /// Как называется «провисание» у разных украшений.
  static String? sagLabel(HangKind kind) => switch (kind) {
    HangKind.lights || HangKind.rainbow || HangKind.bunting => 'Провисание',
    HangKind.icicles => 'Длина сосулек',
    HangKind.snow => 'Сколько снега',
    HangKind.ivy => 'Как низко свисает',
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final kind = hang.kind;
    final sag = sagLabel(kind);
    final last = shelf.hangs.isNotEmpty && shelf.hangs.last.id == hang.id;
    final row = hang.row < 0 && !shelf.crown ? 0 : hang.row.clamp(-1, rows - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                kind.title,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
            SizedBox(
              height: 36,
              child: QuietButton(label: 'Готово', onPressed: onDone),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              // Место и длину задают пальцем на самой полке (Брэд, 17.12.2026).
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  kind.span
                      ? 'Двигайте пальцем по полке, вверх-вниз — на другую доску. '
                            'Кружки на концах растягивают.'
                      : 'Двигайте пальцем по полке, вверх-вниз — на другую доску. '
                            'Кружок снизу меняет длину нитки.',
                  style: const TextStyle(fontSize: 13, height: 1.35, color: Graphite.textMuted),
                ),
              ),
              if (sag != null) ...[
                const SizedBox(height: 6),
                _Caption(sag),
                ThickSlider(
                  value: hang.sag.clamp(0.0, 1.0),
                  label: sag,
                  onChanged: (v) => onChanged(hang.copyWith(sag: v)),
                ),
              ],
              if (kind.colored) ...[
                const SizedBox(height: 12),
                Text(
                  kind == HangKind.pot ? 'Цвет цветов' : 'Цвет',
                  style: const TextStyle(fontSize: 13, color: Graphite.textMuted),
                ),
                const SizedBox(height: 8),
                Swatches(
                  colors: hangColors,
                  value: hangColorOf(hang),
                  onChanged: (c) => onChanged(hang.copyWith(color: c)),
                ),
              ],
              const SizedBox(height: 12),
              const Text('Доска', style: TextStyle(fontSize: 13, color: Graphite.textMuted)),
              const SizedBox(height: 8),
              Pills<int>(
                values: [
                  if (shelf.crown) (-1, 'Верхняя'),
                  for (var i = 0; i < rows; i++) (i, rows == 1 ? 'Под книгами' : '${i + 1}-я'),
                ],
                value: row,
                onChanged: (r) => onChanged(hang.copyWith(row: r)),
              ),
              const SizedBox(height: 12),
              Row(
                spacing: 10,
                children: [
                  if (!last)
                    Expanded(
                      child: QuietButton(label: 'Поверх остальных', onPressed: onTop),
                    ),
                  Expanded(
                    child: OutlineButton(label: 'Снять', onPressed: onRemove),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Подпись над ползунком.
class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ExcludeSemantics(
      child: Text(text, style: const TextStyle(fontSize: 13, color: Graphite.textMuted)),
    ),
  );
}
