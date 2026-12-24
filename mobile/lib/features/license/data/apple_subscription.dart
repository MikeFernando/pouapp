import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../core/config/api_config.dart';
import '../../../core/error/exceptions.dart';
import '../../../core/network/api_client.dart';
import 'datasources/license_remote_data_source.dart';

/// Buys and restores the App Store subscription, then asks the API to unlock.
class AppleSubscription {
  AppleSubscription({required this.remote});

  final LicenseRemoteDataSource remote;
  final InAppPurchase _store = InAppPurchase.instance;

  bool get supported => !kIsWeb && Platform.isIOS;

  Future<String?> subscribe(String userId) {
    return _run(userId, restore: false);
  }

  Future<String?> restore(String userId) {
    return _run(userId, restore: true);
  }

  /// Localized App Store price, when the subscription product is available.
  Future<String?> offerPrice() async {
    if (!supported || !await _store.isAvailable()) return null;
    final response = await _store.queryProductDetails({
      ApiConfig.appleSubscriptionProductId,
    });
    if (response.productDetails.isEmpty) return null;
    return response.productDetails.first.price;
  }

  Future<String?> _run(String userId, {required bool restore}) async {
    if (!supported) {
      return 'A assinatura é feita pela Apple no iPhone.';
    }
    if (!await _store.isAvailable()) {
      return 'A App Store não está disponível neste aparelho.';
    }

    final done = Completer<String?>();
    late final StreamSubscription<List<PurchaseDetails>> subscription;
    subscription = _store.purchaseStream.listen(
      (purchases) async {
        for (final purchase in purchases) {
          if (purchase.productID != ApiConfig.appleSubscriptionProductId) {
            continue;
          }
          if (purchase.status == PurchaseStatus.pending) continue;
          if (purchase.status == PurchaseStatus.canceled) {
            if (!done.isCompleted) done.complete(null);
            continue;
          }
          if (purchase.status == PurchaseStatus.error) {
            if (!done.isCompleted) {
              done.complete(
                purchase.error?.message ??
                    'Não foi possível concluir a compra na Apple.',
              );
            }
            continue;
          }
          if (purchase.status == PurchaseStatus.purchased ||
              purchase.status == PurchaseStatus.restored) {
            final error = await _confirm(purchase);
            if (!done.isCompleted) done.complete(error);
          }
        }
      },
      onError: (Object error) {
        if (!done.isCompleted) {
          done.complete('Não foi possível falar com a App Store.');
        }
      },
    );

    try {
      if (restore) {
        await _store.restorePurchases(applicationUserName: userId);
      } else {
        final response = await _store.queryProductDetails({
          ApiConfig.appleSubscriptionProductId,
        });
        if (response.productDetails.isEmpty) {
          return 'A assinatura ainda não está disponível na App Store.';
        }
        final started = await _store.buyNonConsumable(
          purchaseParam: PurchaseParam(
            productDetails: response.productDetails.first,
            applicationUserName: userId,
          ),
        );
        if (!started) {
          return 'Não foi possível abrir a compra da Apple.';
        }
      }

      return await done.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => restore
            ? 'Nenhuma assinatura da Apple foi encontrada para restaurar.'
            : 'A compra da Apple não foi concluída.',
      );
    } on NetworkException {
      return 'Sem conexão. Não foi possível confirmar a assinatura.';
    } finally {
      await subscription.cancel();
    }
  }

  Future<String?> _confirm(PurchaseDetails purchase) async {
    final signed = purchase.verificationData.serverVerificationData;
    if (signed.isEmpty) {
      return 'A Apple não enviou o comprovante da compra.';
    }
    try {
      final license = await remote.confirmApplePurchase(signed);
      if (purchase.pendingCompletePurchase) {
        await _store.completePurchase(purchase);
      }
      if (!license.active) {
        return 'A Apple confirmou a compra, mas o acesso ainda não foi liberado.';
      }
      return null;
    } on NetworkException {
      return 'Sem conexão. Não foi possível confirmar a assinatura.';
    } on ConflictException catch (error) {
      return error.message ?? 'Esta assinatura já está em outra conta.';
    } on BadRequestException catch (error) {
      return error.message ??
          'Não foi possível confirmar a compra com a Apple.';
    } on ServerException catch (error) {
      return error.message ?? 'Não foi possível liberar o acesso.';
    }
  }
}
