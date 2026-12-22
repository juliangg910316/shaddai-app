import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../error_reporter.dart';
import 'shop_invoice_rejection.dart';

export 'shop_invoice_rejection.dart';

const _reasons = {
  'already_exists': ShopInvoiceRejection.alreadyExists,
  'product_not_found': ShopInvoiceRejection.productNotFound,
  'product_inactive': ShopInvoiceRejection.productInactive,
  'insufficient_stock': ShopInvoiceRejection.insufficientStock,
  'stock_overflow': ShopInvoiceRejection.stockOverflow,
  'duplicate_tag_code': ShopInvoiceRejection.duplicateTagCode,
  'not_found': ShopInvoiceRejection.notFound,
  'already_voided': ShopInvoiceRejection.alreadyVoided,
};

/// Cliente de las Cloud Functions callables de facturas de tienda
/// (`createShopInvoice` y `voidShopInvoice` en `southamerica-east1`).
class ShopInvoiceFunctions {
  ShopInvoiceFunctions({
    FirebaseFunctions? functions,
    this.timeout = const Duration(seconds: 15),
    ErrorReporter errorReporter = const DebugErrorReporter(),
  }) : _functions =
           functions ??
           FirebaseFunctions.instanceFor(region: 'southamerica-east1'),
       _reporter = errorReporter;

  final FirebaseFunctions _functions;
  final Duration timeout;
  final ErrorReporter _reporter;

  Future<ShopInvoiceWriteResult> createInvoice(
    ShopInvoiceCreateRequest request,
  ) => _call('createShopInvoice', request.toMap());

  Future<ShopInvoiceWriteResult> voidInvoice({
    required String id,
    String? reason,
  }) => _call('voidShopInvoice', {'id': id, 'reason': reason});

  Future<ShopInvoiceWriteResult> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    try {
      final result = await _functions
          .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
          .call<Object?>(data)
          .timeout(timeout);
      final response = result.data;
      final id = response is Map ? response['id'] : null;
      return ShopInvoiceWriteResult.ok(id is String ? id : '');
    } on TimeoutException {
      rethrow;
    } on FirebaseFunctionsException catch (error, stack) {
      if (error.code == 'deadline-exceeded') {
        debugPrint('Error en $name: ${error.code}');
        throw TimeoutException('$name no respondió', timeout);
      }
      final result = _rejection(error);
      if (result.rejection == ShopInvoiceRejection.failed) {
        _reporter.record(error, stack, reason: 'Error en $name');
      } else {
        debugPrint('Error en $name: ${error.code} ${error.message}');
      }
      return result;
    } catch (error, stack) {
      _reporter.record(error, stack, reason: 'Error en $name');
      return const ShopInvoiceWriteResult.rejected(ShopInvoiceRejection.failed);
    }
  }

  static ShopInvoiceWriteResult _rejection(FirebaseFunctionsException error) {
    final details = error.details;
    final reason = details is Map ? details['reason'] : null;
    switch (error.code) {
      case 'permission-denied':
      case 'unauthenticated':
        return const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.notAllowed,
        );
      case 'invalid-argument':
        return const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.invalid,
        );
      case 'failed-precondition':
        final rejection = _reasons[reason];
        if (rejection == null) break;
        final productId = details is Map ? details['productId'] : null;
        final productName = details is Map ? details['productName'] : null;
        final tagCode = details is Map ? details['tagCode'] : null;
        final availableStock = details is Map
            ? details['availableStock']
            : null;
        return ShopInvoiceWriteResult.rejected(
          rejection,
          productId: productId is String ? productId : null,
          productName: productName is String ? productName : null,
          tagCode: tagCode is String ? tagCode : null,
          availableStock: availableStock is num ? availableStock.toInt() : null,
        );
    }
    return const ShopInvoiceWriteResult.rejected(ShopInvoiceRejection.failed);
  }
}
