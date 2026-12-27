import 'package:material_ui/material_ui.dart';

import '../library/widgets.dart';
import '../theme/graphite.dart';

/// «книга / книги / книг» по числу.
String books(int n) {
  final ten = n % 100;
  if (ten >= 11 && ten <= 14) return 'книг';
  return switch (n % 10) {
    1 => 'книга',
    2 || 3 || 4 => 'книги',
    _ => 'книг',
  };
}

/// Строка с переключателем и пояснением.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label, style: const TextStyle(fontSize: 16)),
            if (hint != null)
              Text(hint!, style: TextStyle(fontSize: 12, color: Graphite.textMuted)),
          ],
        ),
      ),
      Switch(
        value: value,
        onChanged: onChanged,
        activeThumbColor: Graphite.onAccent,
        activeTrackColor: Graphite.accent,
      ),
    ],
  );
}

/// Строка списка с галочкой справа.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    this.note,
    this.leading,
    this.checked,
    required this.onTap,
  });

  final String label;
  final String? note;
  final Widget? leading;

  /// `null` — без галочки (строка-действие).
  final bool? checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    checked: checked,
    label: label,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 52,
        child: Row(
          spacing: 14,
          children: [
            if (leading != null) SizedBox(width: 28, child: Center(child: leading)),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
            if (note != null)
              Text(note!, style: TextStyle(fontSize: 13, color: Graphite.textFaint)),
            if (checked != null)
              AnimatedOpacity(
                opacity: checked! ? 1 : 0,
                duration: const Duration(milliseconds: 120),
                child: const LineIcon('M5 12l5 5 9-10', size: 20),
              ),
          ],
        ),
      ),
    ),
  );
}
