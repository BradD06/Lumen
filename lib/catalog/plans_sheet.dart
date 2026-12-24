import 'package:material_ui/material_ui.dart';

import '../account/account_client.dart';
import '../account/account_controller.dart';
import '../account/subscription_sheet.dart';
import '../library/widgets.dart';
import '../narration/narration_scope.dart';
import '../screens/tab_page.dart';
import '../theme/graphite.dart';

/// «Как слушать» книгу каталога [bookId]: подписка на всё или только эта книга навсегда.
/// [book] — сначала выбрана покупка книги. На телефоне выезжает снизу, на широком окне —
/// посередине.
Future<void> showPlans(BuildContext context, String bookId, {bool book = false}) {
  final panel = PlansPanel(bookId: bookId, book: book);
  if (MediaQuery.sizeOf(context).width >= 700) {
    return showDialog<void>(
      context: context,
      barrierColor: Graphite.panelBarrier,
      builder: (_) => Dialog(
        backgroundColor: Graphite.sheetFill.withValues(alpha: 1),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460), child: panel),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Graphite.sheetFill.withValues(alpha: 1),
    barrierColor: Graphite.panelBarrier,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (_) => SafeArea(top: false, child: panel),
  );
}

class PlansPanel extends StatefulWidget {
  const PlansPanel({super.key, required this.bookId, this.book = false});

  final String bookId;
  final bool book;

  @override
  State<PlansPanel> createState() => _PlansPanelState();
}

class _PlansPanelState extends State<PlansPanel> {
  late var _book = widget.book;
  var _closing = false;

  @override
  Widget build(BuildContext context) {
    final account = AccountScope.of(context);
    final catalog = NarrationScope.read(context).catalog;
    return ListenableBuilder(
      listenable: catalog,
      builder: (context, _) {
        // Оплата прошла, и книга открылась: окно больше не нужно.
        if (catalog.list.open(widget.bookId) && !_closing) {
          _closing = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).pop();
          });
        }
        final bookPrice = account?.bookPrice(widget.bookId);
        final book = _book && bookPrice != null;
        final supported = account?.purchases.supported ?? false;
        final price = account?.price;
        final chosen = book ? bookPrice : price;
        final buying = account?.buying ?? false;
        final limit = account?.account?.limit;
        final muted = TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Как слушать',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                    ),
                  ),
                  GlassIconButton(
                    icon: Icons24.close,
                    label: 'Закрыть',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              _PlanCard(
                title: 'Подписка',
                price: price == null ? null : '$price в месяц',
                text:
                    'Весь каталог и озвучка своих книг без ограничения по часам. '
                    'Отменить можно когда угодно.',
                selected: !book,
                onTap: () => setState(() => _book = false),
              ),
              if (bookPrice != null)
                _PlanCard(
                  title: 'Только эта книга',
                  price: bookPrice,
                  text: 'Навсегда ваша, на всех устройствах.',
                  selected: book,
                  onTap: () => setState(() => _book = true),
                ),
              if (!supported)
                Text(buyElsewhere, style: muted)
              else
                AccentButton(
                  label: buying
                      ? 'Жду магазин…'
                      : chosen == null
                      ? 'Подписка скоро появится'
                      : book
                      ? 'Купить за $bookPrice'
                      : 'Оформить подписку',
                  onPressed: chosen == null || buying
                      ? null
                      : () => book ? account!.buyBook(widget.bookId) : account!.buy(),
                ),
              if (account?.storeMessage case final message?)
                Text(message, style: muted.copyWith(color: Graphite.text)),
              if (limit != null && account?.account?.plan == Plan.free)
                Text(
                  'Без подписки: ${hoursLabel(limit)} озвучки своих книг в месяц',
                  textAlign: TextAlign.center,
                  style: muted,
                ),
              if (supported) ...[
                TextButton(
                  onPressed: buying ? null : account!.restore,
                  style: TextButton.styleFrom(
                    foregroundColor: Graphite.text,
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Восстановить покупки'),
                ),
                if (!book)
                  Text(
                    renewalNote,
                    style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textMuted),
                  ),
              ],
              const StoreLinks(),
            ],
          ),
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? price;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: Graphite.isLight ? Graphite.glassFill : Graphite.glassFillStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: selected ? Graphite.amber : Colors.transparent, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (price != null)
                    Text(price!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ],
              ),
              Text(text, style: TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted)),
            ],
          ),
        ),
      ),
    ),
  );
}
