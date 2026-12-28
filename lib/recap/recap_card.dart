import 'package:material_ui/material_ui.dart';

import '../library/book_look_art.dart';
import '../library/book_stats.dart';
import '../library/library_scope.dart';
import '../library/widgets.dart';
import '../theme/graphite.dart';
import 'recap_art.dart';
import 'recap_data.dart';
import 'recap_screen.dart';

/// «Ваш январь готов» на главной: первую неделю следующего месяца, если в прошлом читали.
class RecapReadyCard extends StatefulWidget {
  const RecapReadyCard({super.key, this.now});

  /// Сегодня (тесты).
  final DateTime? now;

  /// Сколько дней нового месяца карточка видна.
  static const days = 7;

  /// Месяц, итоги которого готовы; `null` — неделя прошла.
  static (int year, int month)? monthFor(DateTime now) {
    if (now.day > days) return null;
    final last = DateTime(now.year, now.month - 1);
    return (last.year, last.month);
  }

  @override
  State<RecapReadyCard> createState() => _RecapReadyCardState();
}

class _RecapReadyCardState extends State<RecapReadyCard> {
  (int, int)? _month;
  Future<RecapData>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final month = RecapReadyCard.monthFor(widget.now ?? DateTime.now());
    if (month == _month) return;
    _month = month;
    _data = month == null
        ? null
        : RecapData.load(LibraryScope.of(context).store, BookLooksScope.maybeOf(context));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<RecapData>(
    future: _data,
    builder: (context, snapshot) {
      final data = snapshot.data;
      final month = _month;
      if (data == null || month == null) return const SizedBox.shrink();
      final recap = data.source.month(month.$1, month.$2);
      if (recap.activeDays == 0) return const SizedBox.shrink();
      final title = 'Ваш ${monthNames[month.$2 - 1]} готов';
      final text = [
        RecapData.time(recap.totalSeconds),
        if (recap.finished.isNotEmpty)
          'дочитано ${plural(recap.finished.length, 'книга', 'книги', 'книг')}',
      ].join(', ');
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Semantics(
          button: true,
          label: '$title: $text',
          excludeSemantics: true,
          child: Material(
            color: Graphite.glassFill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(color: Graphite.glassRim),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => showRecap(context, month: month),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  spacing: 18,
                  children: [
                    SizedBox(
                      width: 128,
                      child: RecapMosaic(recap: recap, data: data, numbers: false),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 19,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            text,
                            style: TextStyle(fontSize: 14, height: 1.35, color: Graphite.textMuted),
                          ),
                        ],
                      ),
                    ),
                    LineIcon(Icons24.forward, size: 22, color: Graphite.textMuted),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}
