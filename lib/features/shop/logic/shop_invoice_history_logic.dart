/// Lógica pura del historial, resumen, búsqueda y filtros de facturas de
/// tienda (spec 018, RF-4 a RF-8; plan § 3 y § 10.3).
/// Sin imports de Flutter ni Firebase.
library;

import '../../../data/models/shop_invoice_model.dart';
import '../../booking/logic/recipient.dart';
import '../../booking/logic/salon_time.dart';
import '../../services/logic/price_list_view_logic.dart';

enum ShopInvoiceStatusFilter { active, voided, all }

enum ShopInvoicePeriodFilter { all, thisMonth, previousMonth, last30Days }

class ShopInvoiceHistoryFilter {
  const ShopInvoiceHistoryFilter({
    this.query = '',
    this.type,
    this.status = ShopInvoiceStatusFilter.active,
    this.period = ShopInvoicePeriodFilter.all,
  });

  final String query;
  final ShopInvoiceType? type;
  final ShopInvoiceStatusFilter status;
  final ShopInvoicePeriodFilter period;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      type != null ||
      status != ShopInvoiceStatusFilter.active ||
      period != ShopInvoicePeriodFilter.all;

  ShopInvoiceHistoryFilter copyWith({
    String? query,
    ShopInvoiceType? Function()? type,
    ShopInvoiceStatusFilter? status,
    ShopInvoicePeriodFilter? period,
  }) => ShopInvoiceHistoryFilter(
    query: query ?? this.query,
    type: type != null ? type() : this.type,
    status: status ?? this.status,
    period: period ?? this.period,
  );

  @override
  bool operator ==(Object other) =>
      other is ShopInvoiceHistoryFilter &&
      other.query == query &&
      other.type == type &&
      other.status == status &&
      other.period == period;

  @override
  int get hashCode => Object.hash(query, type, status, period);
}

class ShopInvoiceSummary {
  const ShopInvoiceSummary({
    required this.activeCount,
    required this.netSalesAndExchangesCents,
    required this.supplierReturnsCents,
    required this.supplierReturnsCount,
  });

  final int activeCount;
  final int netSalesAndExchangesCents;
  final int supplierReturnsCents;
  final int supplierReturnsCount;

  @override
  bool operator ==(Object other) =>
      other is ShopInvoiceSummary &&
      other.activeCount == activeCount &&
      other.netSalesAndExchangesCents == netSalesAndExchangesCents &&
      other.supplierReturnsCents == supplierReturnsCents &&
      other.supplierReturnsCount == supplierReturnsCount;

  @override
  int get hashCode => Object.hash(
    activeCount,
    netSalesAndExchangesCents,
    supplierReturnsCents,
    supplierReturnsCount,
  );
}

/// Filtra por estado, tipo, período (en hora del salón) y búsqueda sin
/// acentos ni mayúsculas, y ordena por `invoiceDate` descendente (desempatando
/// por `createdAt` descendente e `id` ascendente) (RF-4, RF-7, RF-8).
List<ShopInvoiceModel> filterAndSortShopInvoices(
  Iterable<ShopInvoiceModel> invoices,
  ShopInvoiceHistoryFilter filter,
  DateTime now,
) {
  final foldedQuery = foldText(filter.query.trim());
  final todaySalon = salonDay(toSalon(now));

  final result = [
    for (final invoice in invoices)
      if (_matches(invoice, filter, foldedQuery, todaySalon)) invoice,
  ];

  result.sort((a, b) {
    final byDate = b.invoiceDate.toUtc().compareTo(a.invoiceDate.toUtc());
    if (byDate != 0) return byDate;
    final byCreated = b.createdAt.toUtc().compareTo(a.createdAt.toUtc());
    if (byCreated != 0) return byCreated;
    return a.id.compareTo(b.id);
  });

  return result;
}

bool _matches(
  ShopInvoiceModel invoice,
  ShopInvoiceHistoryFilter filter,
  String foldedQuery,
  DateTime todaySalon,
) {
  switch (filter.status) {
    case ShopInvoiceStatusFilter.active:
      if (!invoice.isActive) return false;
    case ShopInvoiceStatusFilter.voided:
      if (!invoice.isVoided) return false;
    case ShopInvoiceStatusFilter.all:
      break;
  }

  if (filter.type != null && invoice.type != filter.type) return false;

  if (filter.period != ShopInvoicePeriodFilter.all) {
    final invoiceDay = salonDay(toSalon(invoice.invoiceDate));
    switch (filter.period) {
      case ShopInvoicePeriodFilter.all:
        break;
      case ShopInvoicePeriodFilter.thisMonth:
        if (invoiceDay.year != todaySalon.year ||
            invoiceDay.month != todaySalon.month) {
          return false;
        }
      case ShopInvoicePeriodFilter.previousMonth:
        final prevYear = todaySalon.month == 1
            ? todaySalon.year - 1
            : todaySalon.year;
        final prevMonth = todaySalon.month == 1 ? 12 : todaySalon.month - 1;
        if (invoiceDay.year != prevYear || invoiceDay.month != prevMonth) {
          return false;
        }
      case ShopInvoicePeriodFilter.last30Days:
        final start = DateTime.utc(
          todaySalon.year,
          todaySalon.month,
          todaySalon.day - 29,
        );
        if (invoiceDay.isBefore(start) || invoiceDay.isAfter(todaySalon)) {
          return false;
        }
    }
  }

  if (foldedQuery.isNotEmpty) {
    final matchesClient =
        (invoice.clientName != null &&
            foldText(invoice.clientName!).contains(foldedQuery)) ||
        (invoice.clientPhone != null &&
            foldText(invoice.clientPhone!).contains(foldedQuery));
    final matchesSupplier =
        invoice.supplier != null &&
        foldText(invoice.supplier!).contains(foldedQuery);
    final matchesLine =
        invoice.items.any((l) => _lineMatches(l, foldedQuery)) ||
        invoice.returnedItems.any((l) => _lineMatches(l, foldedQuery));
    if (!matchesClient && !matchesSupplier && !matchesLine) return false;
  }

  return true;
}

bool _lineMatches(ShopInvoiceLineModel line, String foldedQuery) =>
    foldText(line.name).contains(foldedQuery) ||
    foldText(line.tagCode).contains(foldedQuery);

/// Resume las facturas activas: cantidad, neto de ventas y trocas (con signo)
/// y devoluciones al proveedor aparte (RF-4).
ShopInvoiceSummary summarizeActiveInvoices(
  Iterable<ShopInvoiceModel> invoices,
) {
  var activeCount = 0;
  var netSalesAndExchangesCents = 0;
  var supplierReturnsCents = 0;
  var supplierReturnsCount = 0;

  for (final invoice in invoices) {
    if (!invoice.isActive) continue;
    activeCount++;
    switch (invoice.type) {
      case ShopInvoiceType.sale:
      case ShopInvoiceType.exchange:
        netSalesAndExchangesCents += invoice.finalTotalCents;
      case ShopInvoiceType.supplierReturn:
        supplierReturnsCents += invoice.finalTotalCents;
        supplierReturnsCount++;
    }
  }

  return ShopInvoiceSummary(
    activeCount: activeCount,
    netSalesAndExchangesCents: netSalesAndExchangesCents,
    supplierReturnsCents: supplierReturnsCents,
    supplierReturnsCount: supplierReturnsCount,
  );
}

/// Formatea un importe en céntimos con signo negativo si aplica (`-R$ 20`).
String formatSignedPrice(int cents) {
  if (cents < 0) return '-${formatPrice(-cents)}';
  return formatPrice(cents);
}
