import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/error_reporting.dart';
import '../../../data/models/shop_invoice_model.dart';
import '../../../data/repositories/shop_invoice_functions.dart';
import '../../../data/repositories/shop_invoice_repository.dart';
import '../../booking/providers/booking_provider.dart';
import '../logic/shop_invoice_history_logic.dart';
import '../logic/shop_invoice_rules.dart';

/// Repositorio de facturas de tienda en Firestore (spec 018).
final shopInvoiceRepositoryProvider = Provider<ShopInvoiceRepository>(
  (ref) => ShopInvoiceRepository(),
);

/// Cliente de las Cloud Functions de facturas de tienda (spec 018).
final shopInvoiceFunctionsProvider = Provider<ShopInvoiceFunctions>(
  (ref) => ShopInvoiceFunctions(errorReporter: ref.read(errorReporterProvider)),
);

/// Todas las facturas de tienda en tiempo real (activas y anuladas) (RF-4,
/// RF-10).
final shopInvoicesStreamProvider = StreamProvider<List<ShopInvoiceModel>>(
  (ref) => ref.watch(shopInvoiceRepositoryProvider).watchAll(),
  retry: (_, _) => null,
);

/// Una factura concreta en tiempo real, o `null` si no existe (RF-21).
final shopInvoiceByIdProvider =
    StreamProvider.family<ShopInvoiceModel?, String>(
      (ref, id) => ref.watch(shopInvoiceRepositoryProvider).watchById(id),
      retry: (_, _) => null,
    );

/// Estado de búsqueda y filtros del historial de facturas de tienda (RF-7,
/// RF-8).
class ShopInvoiceFilterController extends Notifier<ShopInvoiceHistoryFilter> {
  @override
  ShopInvoiceHistoryFilter build() => const ShopInvoiceHistoryFilter();

  void setQuery(String query) => state = state.copyWith(query: query);

  void setType(ShopInvoiceType? type) =>
      state = state.copyWith(type: () => type);

  void setStatus(ShopInvoiceStatusFilter status) =>
      state = state.copyWith(status: status);

  void setPeriod(ShopInvoicePeriodFilter period) =>
      state = state.copyWith(period: period);

  void reset() => state = const ShopInvoiceHistoryFilter();
}

final shopInvoiceFilterProvider =
    NotifierProvider<ShopInvoiceFilterController, ShopInvoiceHistoryFilter>(
      ShopInvoiceFilterController.new,
    );

/// Facturas filtradas y ordenadas según [shopInvoiceFilterProvider] (RF-4,
/// RF-7, RF-8).
final filteredShopInvoicesProvider =
    Provider<AsyncValue<List<ShopInvoiceModel>>>((ref) {
      final invoicesAsync = ref.watch(shopInvoicesStreamProvider);
      final filter = ref.watch(shopInvoiceFilterProvider);
      final now = ref.watch(clockProvider)();
      return invoicesAsync.whenData(
        (invoices) => filterAndSortShopInvoices(invoices, filter, now),
      );
    });

/// Resumen de las facturas activas que coinciden con la búsqueda y filtros
/// actuales (RF-4).
final shopInvoiceSummaryProvider = Provider<ShopInvoiceSummary>((ref) {
  final filtered = ref.watch(filteredShopInvoicesProvider).value ?? const [];
  return summarizeActiveInvoices(filtered);
});

/// Controlador de acciones atómicas de creación y anulación de facturas de
/// tienda (spec 018, RF-17, RF-20, RF-23, RF-25).
class ShopInvoiceActions {
  ShopInvoiceActions(this._ref, {String Function()? newId})
    : _newId = newId ?? const Uuid().v4;

  final Ref _ref;
  final String Function() _newId;

  /// Crea una factura inmutable en el servidor actualizando el stock de forma
  /// atómica. Reporta a [ErrorReporter] solo ante fallos inesperados, nunca
  /// ante rechazos de negocio (RF-17, RF-20).
  Future<ShopInvoiceWriteResult> createInvoice(
    ValidatedShopInvoiceData data, {
    String? invoiceId,
  }) async {
    final id = invoiceId ?? _newId();
    final functions = _ref.read(shopInvoiceFunctionsProvider);
    final request = ShopInvoiceCreateRequest(
      id: id,
      type: data.type,
      invoiceDate: data.invoiceDate,
      items: data.items,
      returnedItems: data.returnedItems,
      discountCents: data.discountCents,
      paymentMethod: data.paymentMethod,
      clientId: data.clientId,
      clientName: data.clientName,
      clientPhone: data.clientPhone,
      supplier: data.supplier,
      notes: data.notes,
    );
    try {
      return await functions.createInvoice(request).timeout(functions.timeout);
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo crear la factura');
      return const ShopInvoiceWriteResult.rejected(ShopInvoiceRejection.failed);
    }
  }

  /// Anula una factura activa en el servidor revirtiendo el stock de forma
  /// atómica. Reporta a [ErrorReporter] solo ante fallos inesperados, nunca
  /// ante rechazos de negocio (RF-23, RF-25).
  Future<ShopInvoiceWriteResult> voidInvoice(
    String id, {
    String? reason,
  }) async {
    final trimmed = reason?.trim();
    final normalizedReason = (trimmed == null || trimmed.isEmpty)
        ? null
        : trimmed;
    final functions = _ref.read(shopInvoiceFunctionsProvider);
    try {
      return await functions
          .voidInvoice(id: id, reason: normalizedReason)
          .timeout(functions.timeout);
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo anular la factura');
      return const ShopInvoiceWriteResult.rejected(ShopInvoiceRejection.failed);
    }
  }
}

final shopInvoiceActionsProvider = Provider<ShopInvoiceActions>(
  ShopInvoiceActions.new,
);
