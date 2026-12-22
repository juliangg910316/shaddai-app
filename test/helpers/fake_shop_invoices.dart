import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/data/repositories/shop_invoice_repository.dart';
import 'package:shaddai/data/repositories/user_repository.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_rules.dart';
import 'package:shaddai/features/shop/providers/shop_invoice_provider.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';

import 'fake_shop.dart';

/// Repositorio en memoria de facturas de tienda para tests (spec 018, § 10.7).
class FakeShopInvoiceRepository implements ShopInvoiceRepository {
  FakeShopInvoiceRepository({List<ShopInvoiceModel>? initial})
    : _invoices = List.of(initial ?? const []);

  final List<ShopInvoiceModel> _invoices;
  final _listeners = <StreamController<List<ShopInvoiceModel>>>[];

  Object? loadError;

  List<ShopInvoiceModel> get currentInvoices => List.unmodifiable(_invoices);

  void emit(List<ShopInvoiceModel> invoices) {
    _invoices
      ..clear()
      ..addAll(invoices);
    loadError = null;
    for (final listener in List.of(_listeners)) {
      listener.add(List.unmodifiable(_invoices));
    }
  }

  void emitError(Object error) {
    loadError = error;
    for (final listener in List.of(_listeners)) {
      listener.addError(error);
    }
  }

  void upsert(ShopInvoiceModel invoice) {
    final index = _invoices.indexWhere((item) => item.id == invoice.id);
    if (index >= 0) {
      _invoices[index] = invoice;
    } else {
      _invoices.add(invoice);
    }
    emit(List.of(_invoices));
  }

  @override
  Stream<List<ShopInvoiceModel>> watchAll() {
    late final StreamController<List<ShopInvoiceModel>> controller;
    controller = StreamController<List<ShopInvoiceModel>>(
      onListen: () {
        if (loadError != null) {
          controller.addError(loadError!);
        } else {
          controller.add(List.unmodifiable(_invoices));
        }
      },
      onCancel: () => _listeners.remove(controller),
    );
    _listeners.add(controller);
    return controller.stream;
  }

  @override
  Stream<ShopInvoiceModel?> watchById(String id) => watchAll().map((list) {
    for (final item in list) {
      if (item.id == id) return item;
    }
    return null;
  });

  @override
  Future<ShopInvoiceModel?> fetchById(String id) async {
    for (final item in _invoices) {
      if (item.id == id) return item;
    }
    return null;
  }
}

/// Funciones de facturas de tienda en memoria para tests (spec 018, § 10.7).
///
/// Registra las llamadas, respeta [createResult], [voidResult],
/// [createCompleter] y [voidCompleter], y cuando está enlazado (`linked`)
/// ejecuta las reglas puras compartidas sobre [FakeShopProductRepository] y
/// [FakeShopInvoiceRepository].
class FakeShopInvoiceFunctions implements ShopInvoiceFunctions {
  FakeShopInvoiceFunctions({
    FakeShopProductRepository? products,
    FakeShopInvoiceRepository? invoices,
    UserRepository? users,
    DateTime Function()? now,
  }) : _products = (() => products),
       _invoices = (() => invoices),
       _users = (() => users),
       _now = now ?? DateTime.now;

  /// Enlazado a los providers de [ref] (`shopProductRepositoryProvider`,
  /// `shopInvoiceRepositoryProvider`, `userRepositoryProvider`, `clockProvider`).
  factory FakeShopInvoiceFunctions.linked(Ref ref) =>
      FakeShopInvoiceFunctions._(
        products: () => _tryRead(() => ref.read(shopProductRepositoryProvider)),
        invoices: () => _tryRead(() => ref.read(shopInvoiceRepositoryProvider)),
        users: () => _tryRead(() => ref.read(userRepositoryProvider)),
        now: () => ref.read(clockProvider)(),
      );

  FakeShopInvoiceFunctions._({
    required this._products,
    required this._invoices,
    required this._users,
    required this._now,
  });

  static T? _tryRead<T>(Object? Function() read) {
    try {
      final value = read();
      return value is T ? value : null;
    } catch (_) {
      return null;
    }
  }

  final FakeShopProductRepository? Function() _products;
  final FakeShopInvoiceRepository? Function() _invoices;
  final UserRepository? Function() _users;
  final DateTime Function() _now;

  @override
  Duration get timeout => const Duration(seconds: 15);

  ShopInvoiceWriteResult? createResult;
  ShopInvoiceWriteResult? voidResult;
  Completer<void>? createCompleter;
  Completer<void>? voidCompleter;
  final List<ShopInvoiceCreateRequest> createdCalls = [];
  final List<({String id, String? reason})> voidCalls = [];

  @override
  Future<ShopInvoiceWriteResult> createInvoice(
    ShopInvoiceCreateRequest request,
  ) async {
    createdCalls.add(request);
    if (createCompleter != null) await createCompleter!.future;
    if (createResult != null) return createResult!;

    final productsRepo = _products();
    final invoicesRepo = _invoices();
    if (productsRepo == null || invoicesRepo == null) {
      return ShopInvoiceWriteResult.ok(request.id);
    }

    final trimmedId = request.id.trim();
    if (trimmedId.isNotEmpty &&
        await invoicesRepo.fetchById(trimmedId) != null) {
      return const ShopInvoiceWriteResult.rejected(
        ShopInvoiceRejection.alreadyExists,
      );
    }

    var effectiveRequest = request;
    final clientId = request.clientId?.trim();
    if (request.type != ShopInvoiceType.supplierReturn &&
        clientId != null &&
        clientId.isNotEmpty) {
      final usersRepo = _users();
      if (usersRepo != null) {
        final user =
            await usersRepo.fetchUser(clientId) ??
            await usersRepo.getUser(clientId);
        if (user == null) {
          return const ShopInvoiceWriteResult.rejected(
            ShopInvoiceRejection.invalid,
          );
        }
        final profileName = user.displayName.trim();
        final profilePhone = (user.phoneNumber ?? '').trim();
        effectiveRequest = ShopInvoiceCreateRequest(
          id: request.id,
          type: request.type,
          invoiceDate: request.invoiceDate,
          items: request.items,
          returnedItems: request.returnedItems,
          discountCents: request.discountCents,
          paymentMethod: request.paymentMethod,
          clientId: clientId,
          clientName: profileName.isNotEmpty ? profileName : request.clientName,
          clientPhone: profilePhone.isNotEmpty
              ? profilePhone
              : request.clientPhone,
          supplier: request.supplier,
          notes: request.notes,
        );
      }
    }

    final productsById = {
      for (final product in productsRepo.currentProducts) product.id: product,
    };
    final duplicateTagProductIds = <String>{};
    if (effectiveRequest.type == ShopInvoiceType.exchange) {
      for (final line in effectiveRequest.returnedItems) {
        final product = productsById[line.productId];
        if (product != null && !product.isActive) {
          final hasConflict = productsRepo.currentProducts.any(
            (other) =>
                other.isActive &&
                other.id != product.id &&
                other.tagCodeNormalized == product.tagCodeNormalized,
          );
          if (hasConflict) {
            duplicateTagProductIds.add(product.id);
          }
        }
      }
    }

    final now = _now();
    final evaluation = evaluateInvoiceCreation(
      request: effectiveRequest,
      productsById: productsById,
      duplicateTagProductIds: duplicateTagProductIds,
      now: now,
    );
    if (!evaluation.isOk) {
      return ShopInvoiceWriteResult.rejected(
        evaluation.rejection!,
        productId: evaluation.productId,
        productName: evaluation.productName,
        tagCode: evaluation.tagCode,
        availableStock: evaluation.availableStock,
      );
    }

    for (final entry in evaluation.productUpdates.entries) {
      productsRepo.applyServerProductUpdate(
        entry.key,
        stock: entry.value.stock,
        isActive: entry.value.reactivate ? true : null,
        hasInvoices: true,
        updatedAt: now,
      );
    }
    final invoice = evaluation.invoice!;
    invoicesRepo.upsert(invoice);
    return ShopInvoiceWriteResult.ok(invoice.id);
  }

  @override
  Future<ShopInvoiceWriteResult> voidInvoice({
    required String id,
    String? reason,
  }) async {
    voidCalls.add((id: id, reason: reason));
    if (voidCompleter != null) await voidCompleter!.future;
    if (voidResult != null) return voidResult!;

    final productsRepo = _products();
    final invoicesRepo = _invoices();
    if (productsRepo == null || invoicesRepo == null) {
      return ShopInvoiceWriteResult.ok(id);
    }

    final trimmedId = id.trim();
    if (trimmedId.isEmpty ||
        trimmedId.length > 128 ||
        trimmedId.contains('/')) {
      return const ShopInvoiceWriteResult.rejected(
        ShopInvoiceRejection.invalid,
      );
    }

    final invoice = await invoicesRepo.fetchById(trimmedId);
    if (invoice == null) {
      return const ShopInvoiceWriteResult.rejected(
        ShopInvoiceRejection.notFound,
      );
    }

    final productsById = {
      for (final product in productsRepo.currentProducts) product.id: product,
    };
    final now = _now();
    final evaluation = evaluateInvoiceVoid(
      invoice: invoice,
      productsById: productsById,
      reason: reason,
      now: now,
    );
    if (!evaluation.isOk) {
      return ShopInvoiceWriteResult.rejected(
        evaluation.rejection!,
        productId: evaluation.productId,
        productName: evaluation.productName,
        tagCode: evaluation.tagCode,
        availableStock: evaluation.availableStock,
      );
    }

    for (final entry in evaluation.productUpdates.entries) {
      productsRepo.applyServerProductUpdate(
        entry.key,
        stock: entry.value,
        updatedAt: now,
      );
    }
    invoicesRepo.upsert(
      invoice.copyWith(
        status: ShopInvoiceStatus.voided,
        voidedAt: () => evaluation.voidedAt,
        voidReason: () => evaluation.voidReason,
      ),
    );
    return ShopInvoiceWriteResult.ok(invoice.id);
  }
}
