import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:url_launcher/url_launcher.dart';

/// Покупка из магазина, которую надо подтвердить у посредника.
final class StorePurchase {
  const StorePurchase({required this.apple, required this.proof, required this.finish});

  final bool apple;

  /// Подписанная покупка App Store или токен Google Play.
  final String proof;

  /// Сказать магазину, что подписка выдана. До этого он присылает покупку снова.
  final Future<void> Function() finish;
}

/// Магазин приложений: подписка «Lumen без лимита». В тестах — подставной.
abstract interface class Purchases {
  /// На этом устройстве подписку можно оформить (iPhone, iPad, Android).
  bool get supported;

  /// Слушать магазин: [onPurchase] — покупка, продление или восстановление, [onError] — отказ
  /// (`null` — человек сам передумал).
  void listen(void Function(StorePurchase) onPurchase, void Function(String?) onError);

  /// Цена, как её показывает магазин; `null` — подписки в магазине ещё нет.
  Future<String?> price();
  Future<void> buy();
  Future<void> restore();

  /// Окно «Коды предложений» App Store.
  Future<void> redeemStoreCode();

  /// Управление подпиской в магазине.
  Future<void> manage();
}

final class AppStorePurchases implements Purchases {
  static const product = 'lumen_monthly';

  InAppPurchase get _store => InAppPurchase.instance;
  ProductDetails? _details;

  @override
  bool get supported => Platform.isIOS || Platform.isAndroid;

  @override
  void listen(void Function(StorePurchase) onPurchase, void Function(String?) onError) {
    // Подписка на поток живёт столько же, сколько приложение: продления приходят в любой момент.
    _store.purchaseStream.listen((list) {
      for (final p in list) {
        switch (p.status) {
          case PurchaseStatus.pending:
            break;
          case PurchaseStatus.purchased || PurchaseStatus.restored:
            onPurchase(
              StorePurchase(
                apple: Platform.isIOS,
                proof: p.verificationData.serverVerificationData,
                finish: () async {
                  if (p.pendingCompletePurchase) await _store.completePurchase(p);
                },
              ),
            );
          case PurchaseStatus.canceled || PurchaseStatus.error:
            if (p.pendingCompletePurchase) unawaited(_store.completePurchase(p));
            onError(p.status == PurchaseStatus.canceled ? null : 'Магазин не провёл покупку');
        }
      }
    }, onError: (Object e) => debugPrint('Магазин: $e'));
  }

  @override
  Future<String?> price() async {
    try {
      if (!await _store.isAvailable()) return null;
      final answer = await _store.queryProductDetails({product});
      return (_details = answer.productDetails.firstOrNull)?.price;
    } on Object catch (e) {
      debugPrint('Магазин: $e');
      return null;
    }
  }

  @override
  Future<void> buy() async {
    final details = _details;
    if (details == null) return;
    await _store.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: details));
  }

  @override
  Future<void> restore() => _store.restorePurchases();

  @override
  Future<void> redeemStoreCode() => _store
      .getPlatformAddition<InAppPurchaseStoreKitPlatformAddition>()
      .presentCodeRedemptionSheet();

  @override
  Future<void> manage() => launchUrl(
    Uri.parse(
      Platform.isIOS
          ? 'https://apps.apple.com/account/subscriptions'
          : 'https://play.google.com/store/account/subscriptions'
                '?sku=$product&package=io.github.bradd06.lumen',
    ),
    mode: LaunchMode.externalApplication,
  );
}
