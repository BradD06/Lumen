import 'dart:async';

import 'package:lumen_core/lumen_core.dart';
import 'package:lumen_storage/lumen_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../recap/calendar_screen.dart';
import '../theme/graphite.dart';

/// Цель дня (30 минут чтения или слушания): кольцо, дни подряд и неделя точками.
/// Нажатие открывает календарь чтения.
class GoalCard extends StatefulWidget {
  const GoalCard({super.key, required this.store});

  final BookStore store;

  static const goalMinutes = 30;

  @override
  State<GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<GoalCard> {
  Future<ReadingDays>? _days;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _days = widget.store.readingDays();
    // Минуты добавляются, пока книга играет или листается: обновляем раз в полминуты.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {
          _days = widget.store.readingDays();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ReadingDays>(
    future: _days,
    builder: (context, snapshot) {
      final days = snapshot.data ?? ReadingDays.empty;
      final today = DateTime.now();
      final minutes = days.minutesOn(today);
      final streak = days.streak(today);
      final monday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
      const names = ['П', 'В', 'С', 'Ч', 'П', 'С', 'В'];
      return Semantics(
        container: true,
        label: 'Цель дня: $minutes из ${GoalCard.goalMinutes} минут, дней подряд: $streak',
        button: true,
        hint: 'Открыть календарь чтения',
        onTap: () => showCalendar(context),
        excludeSemantics: true,
        child: Material(
          color: Graphite.glassFill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: Graphite.hairlineBorder),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => showCalendar(context),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                spacing: 16,
                children: [
                  SizedBox.square(
                    dimension: 64,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: (minutes / GoalCard.goalMinutes).clamp(0.0, 1.0),
                          strokeWidth: 6,
                          strokeCap: StrokeCap.round,
                          color: Graphite.amber,
                          backgroundColor: Graphite.track,
                        ),
                        Center(
                          child: Text(
                            '$minutes',
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          minutes >= GoalCard.goalMinutes
                              ? 'Цель дня выполнена'
                              : '$minutes из ${GoalCard.goalMinutes} мин сегодня',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          streak == 0
                              ? 'Читайте или слушайте каждый день: откроются новые предметы для полок'
                              : 'Дней подряд: $streak',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: Graphite.textMuted),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          spacing: 8,
                          children: [
                            for (var i = 0; i < 7; i++)
                              () {
                                final day = DateTime(monday.year, monday.month, monday.day + i);
                                final read = days.read(day);
                                final isToday = i == today.weekday - 1;
                                return Column(
                                  spacing: 3,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: read ? Graphite.amber : Graphite.track,
                                        border: isToday
                                            ? Border.all(color: Graphite.text, width: 1.5)
                                            : null,
                                      ),
                                    ),
                                    Text(
                                      names[i],
                                      style: TextStyle(fontSize: 10, color: Graphite.textFaint),
                                    ),
                                  ],
                                );
                              }(),
                          ],
                        ),
                      ],
                    ),
                  ),
                  LineIcon(Icons24.forward, size: 20, color: Graphite.textMuted),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
