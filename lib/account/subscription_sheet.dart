import 'package:flutter/services.dart';
import 'package:lumen_voice/lumen_voice.dart' show VoiceErrorKind;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../catalog/plans_sheet.dart';
import '../narration/narration_controller.dart';
import '../narration/narration_scope.dart';
import '../screens/tab_page.dart';
import '../theme/glass.dart';
import '../theme/graphite.dart';
import 'account_client.dart';
import 'account_controller.dart';
import 'lumen_service.dart';

const _months = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', //
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
];

/// «23 января», в другом году — «23 января 2028».
String dayLabel(DateTime day, {DateTime? now}) {
  final text = '${day.day} ${_months[day.month - 1]}';
  return day.year == (now ?? DateTime.now()).year ? text : '$text ${day.year}';
}

/// «2 ч 10 мин», «45 мин».
String hoursLabel(Duration d) {
  final minutes = d.inMinutes;
  if (minutes < 60) return '$minutes мин';
  return minutes % 60 == 0 ? '${minutes ~/ 60} ч' : '${minutes ~/ 60} ч ${minutes % 60} мин';
}

/// Подпись строки «Часы озвучки» в профиле.
String accountSummary(LumenAccount? account) => switch (account) {
  null => 'нет связи',
  LumenAccount(plan: Plan.lifetime) => 'без лимита навсегда',
  LumenAccount(plan: Plan.free, :final left) => 'осталось ${hoursLabel(left)}',
  LumenAccount(:final until) => 'без лимита до ${dayLabel(until!)}',
};

const renewalNote =
    'Подписка продлевается сама каждый месяц, пока вы её не отмените. Отменить можно '
    'в настройках магазина не позже чем за сутки до продления.';

/// Окно «Подписка»: сколько часов осталось, что даёт подписка, купить, восстановить, ключ.
Future<void> showSubscriptionSheet(BuildContext context) => showGlassDialog<void>(
  context,
  maxHeight: 680,
  builder: (_) =>
      AccountScope(controller: AccountScope.of(context), child: const SubscriptionPanel()),
);

class SubscriptionPanel extends StatelessWidget {
  const SubscriptionPanel({super.key});

  static TextStyle get _muted => TextStyle(fontSize: 14, height: 1.4, color: Graphite.textMuted);

  @override
  Widget build(BuildContext context) {
    final c = AccountScope.of(context);
    if (c == null) return const SizedBox.shrink();
    final account = c.account;
    final plan = account?.plan ?? Plan.free;
    // Время по ключу кончится — подписку можно оформить и заранее.
    final canBuy = plan == Plan.free || plan == Plan.gift;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Text(
            account?.exhausted ?? false ? 'Бесплатные часы закончились' : 'Lumen без лимита',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          if (account == null)
            Text('Нет связи с Lumen. Окно обновится, когда появится интернет.', style: _muted)
          else
            _Usage(account: account),
          if (canBuy) ...[
            for (final line in const [
              'Голос Lumen читает ваши книги сколько угодно',
              'Все готовые книги каталога',
              'Отменить можно в любой момент',
            ])
              Row(
                spacing: 10,
                children: [
                  Icon(Icons.check_rounded, size: 18, color: Graphite.text),
                  Expanded(child: Text(line, style: const TextStyle(fontSize: 15))),
                ],
              ),
            _Buy(controller: c),
          ],
          if (plan == Plan.subscription && c.purchases.supported)
            QuietButton(label: 'Управлять подпиской', onPressed: c.purchases.manage),
          if (c.storeMessage case final message?)
            Text(message, style: _muted.copyWith(color: Graphite.text)),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (c.giftKeys && plan != Plan.lifetime)
                QuietButton(label: 'Подарочный ключ', onPressed: () => showGiftKeySheet(context)),
              if (!c.giftKeys && canBuy)
                QuietButton(label: 'Ввести код', onPressed: c.purchases.redeemStoreCode),
              if (c.purchases.supported && canBuy)
                QuietButton(label: 'Восстановить покупки', onPressed: c.buying ? null : c.restore),
            ],
          ),
          if (canBuy && c.purchases.supported)
            Text(
              renewalNote,
              style: TextStyle(fontSize: 12, height: 1.4, color: Graphite.textFaint),
            ),
          const StoreLinks(),
        ],
      ),
    );
  }
}

/// Сколько озвучено за месяц и когда часы вернутся; с подпиской — до какого она числа.
class _Usage extends StatelessWidget {
  const _Usage({required this.account});

  final LumenAccount account;

  @override
  Widget build(BuildContext context) {
    final a = account;
    final (title, note) = switch (a.plan) {
      Plan.lifetime => ('Без лимита навсегда', 'Слушайте сколько угодно.'),
      Plan.subscription => ('Подписка до ${dayLabel(a.until!)}', 'Слушайте сколько угодно.'),
      Plan.gift => ('Подарок до ${dayLabel(a.until!)}', 'Слушайте сколько угодно.'),
      Plan.free => (
        'Осталось ${hoursLabel(a.left)} из ${hoursLabel(a.limit)}',
        'Часы вернутся ${dayLabel(a.resets)}. Читать глазами можно без лимита.',
      ),
    };
    return Glass(
      radius: 16,
      shadow: false,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          if (a.plan == Plan.free)
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (a.used.inSeconds / a.limit.inSeconds).clamp(0, 1),
                minHeight: 6,
                backgroundColor: Graphite.track,
                color: Graphite.amber,
              ),
            ),
          Text(note, style: SubscriptionPanel._muted),
        ],
      ),
    );
  }
}

/// На компьютере магазина нет: где оформить подписку.
const buyElsewhere =
    'Подписка оформляется в Lumen на iPhone или Android. Войдите там и здесь через один '
    'Google («Синхронизация»), и она заработает на этом устройстве.';

class _Buy extends StatelessWidget {
  const _Buy({required this.controller});

  final AccountController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (!c.purchases.supported) {
      return Text(buyElsewhere, style: SubscriptionPanel._muted);
    }
    final price = c.price;
    return AccentButton(
      label: c.buying
          ? 'Жду магазин…'
          : price == null
          ? 'Подписка скоро появится'
          : '$price в месяц',
      onPressed: price == null || c.buying ? null : c.buy,
    );
  }
}

/// Условия и конфиденциальность: магазины требуют их рядом с любой покупкой.
class StoreLinks extends StatelessWidget {
  const StoreLinks({super.key});

  @override
  Widget build(BuildContext context) => const Wrap(
    spacing: 18,
    children: [
      _Link('Условия использования', LumenService.terms),
      _Link('Конфиденциальность', LumenService.privacy),
    ],
  );
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.url);

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: Graphite.textMuted,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    ),
  );
}

/// Окно «Подарочный ключ»: вставить или набрать ключ.
Future<void> showGiftKeySheet(BuildContext context) => showGlassDialog<void>(
  context,
  builder: (_) => AccountScope(controller: AccountScope.of(context), child: const GiftKeyPanel()),
);

class GiftKeyPanel extends StatefulWidget {
  const GiftKeyPanel({super.key});

  @override
  State<GiftKeyPanel> createState() => _GiftKeyPanelState();
}

class _GiftKeyPanelState extends State<GiftKeyPanel> {
  final _field = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _activate(AccountController c) async {
    if (_field.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await c.redeem(_field.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      _done = error == null;
    });
  }

  Future<void> _paste(AccountController c) async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
    if (text == null || text.isEmpty) return;
    _field.text = text;
    await _activate(c);
  }

  @override
  Widget build(BuildContext context) {
    final c = AccountScope.of(context);
    if (c == null) return const SizedBox.shrink();
    const title = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: _done
            ? [
                const Text('Ключ активирован', style: title),
                if (c.account case final account?) _Usage(account: account),
                AccentButton(label: 'Готово', onPressed: () => Navigator.of(context).pop()),
              ]
            : [
                const Text('Подарочный ключ', style: title),
                Text(
                  'Ключ даёт время подписки: голос Lumen читает без лимита.',
                  style: SubscriptionPanel._muted,
                ),
                TextField(
                  controller: _field,
                  autofocus: true,
                  enabled: !_busy,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _activate(c),
                  decoration: InputDecoration(
                    hintText: 'LUMEN-XXXXX-XXXXX-XXXXX-XXXXX',
                    hintStyle: TextStyle(color: Graphite.textFaint),
                    filled: true,
                    fillColor: Graphite.glassFillStrong,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Graphite.glassBorder),
                    ),
                  ),
                ),
                if (_error case final error?) Text(error, style: const TextStyle(fontSize: 14)),
                AccentButton(
                  label: _busy ? 'Проверяю…' : 'Активировать',
                  onPressed: _busy ? null : () => _activate(c),
                ),
                QuietButton(label: 'Вставить', onPressed: _busy ? null : () => _paste(c)),
              ],
      ),
    );
  }
}

/// Группа «Подписка» в профиле: остаток часов, ключ, удаление аккаунта.
class AccountGroup extends StatelessWidget {
  const AccountGroup({super.key, required this.controller});

  final AccountController controller;

  Future<void> _delete(BuildContext context) async {
    final sure = await showGlassDialog<bool>(
      context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            const Text(
              'Удалить аккаунт Lumen?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              'С сервера сотрутся ваши часы, подарочное время и связь с Google. Время по ключу '
              'пропадёт. Книги на устройстве останутся. Подписку из магазина это не отменяет: '
              'её отменяют в настройках магазина, а вернуть сюда можно кнопкой '
              '«Восстановить покупки».',
              style: SubscriptionPanel._muted,
            ),
            Wrap(
              spacing: 10,
              children: [
                AccentButton(label: 'Удалить', onPressed: () => Navigator.of(context).pop(true)),
                QuietButton(label: 'Отмена', onPressed: () => Navigator.of(context).pop(false)),
              ],
            ),
          ],
        ),
      ),
    );
    if (sure != true) return;
    final error = await controller.delete();
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(error ?? 'Аккаунт Lumen удалён')));
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      if (controller.account case final account? when account.plan == Plan.free)
        _HoursCard(account: account),
      _rows(context),
    ],
  );

  Widget _rows(BuildContext context) => SettingsGroup(
    title: 'Подписка',
    rows: [
      SettingsRow(
        label: 'Часы озвучки',
        value: accountSummary(controller.account),
        onTap: () => showSubscriptionSheet(context),
      ),
      if (controller.giftKeys && controller.account?.plan != Plan.lifetime)
        SettingsRow(label: 'Подарочный ключ', value: '', onTap: () => showGiftKeySheet(context)),
      SettingsRow(
        label: 'Удалить аккаунт Lumen',
        value: '',
        onTap: () => _delete(context),
        last: true,
      ),
    ],
  );
}

/// «Озвучка своих книг»: сколько часов месяца уже прослушано.
class _HoursCard extends StatelessWidget {
  const _HoursCard({required this.account});

  final LumenAccount account;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
    decoration: BoxDecoration(color: Graphite.glassFill, borderRadius: BorderRadius.circular(22)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            const Text(
              'Озвучка своих книг',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              '${hoursLabel(account.used)} из ${hoursLabel(account.limit)}',
              style: TextStyle(fontSize: 15, color: Graphite.textMuted),
            ),
          ],
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: (account.used.inSeconds / account.limit.inSeconds).clamp(0, 1),
            minHeight: 5,
            color: Graphite.amber,
            backgroundColor: Graphite.track,
          ),
        ),
      ],
    ),
  );
}

/// Часы или подписка кончились прямо во время чтения: один раз показать, что делать дальше.
class LimitWatcher extends StatefulWidget {
  const LimitWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<LimitWatcher> createState() => _LimitWatcherState();
}

class _LimitWatcherState extends State<LimitWatcher> {
  NarrationController? _narration;
  bool _limited = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final n = NarrationScope.read(context);
    if (identical(n, _narration)) return;
    _narration?.removeListener(_check);
    _narration = n..addListener(_check);
  }

  void _check() {
    final kind = _narration!.state.fallback?.kind;
    final limited = kind == VoiceErrorKind.limit || kind == VoiceErrorKind.book;
    if (limited == _limited) return;
    _limited = limited;
    if (!limited || context.getInheritedWidgetOfExactType<AccountScope>()?.notifier == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_limited) return;
      // Готовая книга закрылась вместе с подпиской: её можно и купить.
      final book = _narration!.book?.catalog?.id;
      kind == VoiceErrorKind.book && book != null
          ? showPlans(context, book)
          : showSubscriptionSheet(context);
    });
  }

  @override
  void dispose() {
    _narration?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
