import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/shop_invoice_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_navigation.dart';
import '../../booking/logic/salon_time.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_invoice_history_logic.dart';
import '../providers/shop_invoice_provider.dart';
import 'shop_invoice_widgets.dart';

/// Pestaña del historial de facturas de tienda en el panel de administración
/// (spec 018, RF-4 a RF-10, RNF-1 a RNF-4, RNF-6).
class AdminShopInvoicesTab extends ConsumerStatefulWidget {
  const AdminShopInvoicesTab({super.key});

  @override
  ConsumerState<AdminShopInvoicesTab> createState() =>
      _AdminShopInvoicesTabState();
}

class _AdminShopInvoicesTabState extends ConsumerState<AdminShopInvoicesTab> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(shopInvoiceFilterProvider).query,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(shopInvoiceFilterProvider.notifier).setQuery('');
  }

  void _clearAllFilters() {
    _searchController.clear();
    ref.read(shopInvoiceFilterProvider.notifier).reset();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final allInvoicesAsync = ref.watch(shopInvoicesStreamProvider);
    final filteredAsync = ref.watch(filteredShopInvoicesProvider);
    final filter = ref.watch(shopInvoiceFilterProvider);
    final summary = ref.watch(shopInvoiceSummaryProvider);

    return filteredAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      error: (err, _) {
        debugPrint('Error al cargar las facturas de tienda: $err');
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: AppNotice(
              message: l10n.adminShopInvoicesLoadError,
              actions: [
                AppNoticeButton(
                  key: const ValueKey('shop-invoices-retry'),
                  label: l10n.adminShopRetry,
                  onPressed: () => ref.invalidate(shopInvoicesStreamProvider),
                ),
              ],
            ),
          ),
        );
      },
      data: (invoices) {
        final allInvoices = allInvoicesAsync.value ?? const [];
        final hasAnyInStatus = switch (filter.status) {
          ShopInvoiceStatusFilter.active => allInvoices.any((i) => i.isActive),
          ShopInvoiceStatusFilter.voided => allInvoices.any((i) => i.isVoided),
          ShopInvoiceStatusFilter.all => allInvoices.isNotEmpty,
        };
        final hasSubFilters =
            filter.query.trim().isNotEmpty ||
            filter.type != null ||
            filter.period != ShopInvoicePeriodFilter.all;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _InvoicesSummaryCard(
                summary: summary,
                statusFilter: filter.status,
              ),
              const SizedBox(height: 16),
              _InvoicesSearchField(
                controller: _searchController,
                query: filter.query,
                onChanged: (value) => ref
                    .read(shopInvoiceFilterProvider.notifier)
                    .setQuery(value),
                onClear: _clearSearch,
              ),
              const SizedBox(height: 12),
              _InvoicesFilterBar(filter: filter),
              const SizedBox(height: 16),
              if (invoices.isEmpty)
                _EmptyOrNoResultsState(
                  statusFilter: filter.status,
                  hasAnyInStatus: hasAnyInStatus,
                  hasSubFilters: hasSubFilters,
                  onAddInvoice: () =>
                      openAdminPage(context, ref, '/admin/shop/invoices/new'),
                  onClearFilters: _clearAllFilters,
                )
              else
                AdminCardGrid(
                  children: [
                    for (final invoice in invoices)
                      _InvoiceCard(
                        invoice: invoice,
                        onTap: () => openAdminPage(
                          context,
                          ref,
                          '/admin/shop/invoices/${invoice.id}',
                        ),
                      ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _InvoicesSummaryCard extends StatelessWidget {
  const _InvoicesSummaryCard({
    required this.summary,
    required this.statusFilter,
  });

  final ShopInvoiceSummary summary;
  final ShopInvoiceStatusFilter statusFilter;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final isVoidedOnly = statusFilter == ShopInvoiceStatusFilter.voided;
    final activeCount = isVoidedOnly ? 0 : summary.activeCount;
    final netCents = isVoidedOnly ? 0 : summary.netSalesAndExchangesCents;

    return FlatCard(
      key: const ValueKey('shop-invoices-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _SummaryMetric(
                icon: Icons.receipt_long_outlined,
                label: l10n.adminShopInvoicesSummaryCount(activeCount),
                color: brand.inkStrong,
              ),
              _SummaryMetric(
                icon: Icons.payments_outlined,
                label: l10n.adminShopInvoicesSummaryNet(
                  formatInvoiceMoney(netCents),
                ),
                color: netCents < 0 ? brand.danger : brand.inkStrong,
              ),
              if (!isVoidedOnly && summary.supplierReturnsCount > 0)
                _SummaryMetric(
                  icon: Icons.assignment_return_outlined,
                  label: l10n.adminShopInvoicesSummarySupplierReturns(
                    formatInvoiceMoney(summary.supplierReturnsCents),
                  ),
                  color: brand.inkStrong,
                ),
            ],
          ),
          if (isVoidedOnly) ...[
            const SizedBox(height: 8),
            Text(
              l10n.adminShopInvoicesSummaryVoidedNote,
              style: AppText.sans(size: 13, color: brand.inkMuted),
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: AppText.sans(
              size: 13,
              weight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _InvoicesSearchField extends StatelessWidget {
  const _InvoicesSearchField({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    return TextField(
      key: const ValueKey('shop-invoices-search-field'),
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppText.sans(size: 14, color: brand.inkStrong),
      decoration: InputDecoration(
        hintText: l10n.adminShopInvoicesSearchHint,
        hintStyle: AppText.sans(size: 14, color: brand.inkMuted),
        prefixIcon: Icon(Icons.search, color: brand.inkMuted),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('shop-invoices-search-clear'),
                tooltip: l10n.adminShopSearchClear,
                icon: Icon(Icons.close, color: brand.inkStrong),
                onPressed: onClear,
              ),
        filled: true,
        fillColor: brand.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: brand.hairlineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: brand.hairlineStrong),
        ),
      ),
    );
  }
}

class _InvoicesFilterBar extends ConsumerWidget {
  const _InvoicesFilterBar({required this.filter});

  final ShopInvoiceHistoryFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = ref.read(shopInvoiceFilterProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-status-active'),
              label: l10n.adminShopInvoiceStatusActive,
              selected: filter.status == ShopInvoiceStatusFilter.active,
              onPressed: () =>
                  notifier.setStatus(ShopInvoiceStatusFilter.active),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-status-voided'),
              label: l10n.adminShopInvoiceStatusVoided,
              selected: filter.status == ShopInvoiceStatusFilter.voided,
              onPressed: () =>
                  notifier.setStatus(ShopInvoiceStatusFilter.voided),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-status-all'),
              label: l10n.adminShopInvoiceStatusAll,
              selected: filter.status == ShopInvoiceStatusFilter.all,
              onPressed: () => notifier.setStatus(ShopInvoiceStatusFilter.all),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-type-all'),
              label: l10n.adminShopInvoiceTypeAll,
              selected: filter.type == null,
              onPressed: () => notifier.setType(null),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-type-sale'),
              label: l10n.adminShopInvoiceTypeSale,
              selected: filter.type == ShopInvoiceType.sale,
              onPressed: () => notifier.setType(ShopInvoiceType.sale),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-type-exchange'),
              label: l10n.adminShopInvoiceTypeExchange,
              selected: filter.type == ShopInvoiceType.exchange,
              onPressed: () => notifier.setType(ShopInvoiceType.exchange),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-type-supplier_return'),
              label: l10n.adminShopInvoiceTypeSupplierReturn,
              selected: filter.type == ShopInvoiceType.supplierReturn,
              onPressed: () => notifier.setType(ShopInvoiceType.supplierReturn),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-period-all'),
              label: l10n.adminShopInvoicePeriodAll,
              selected: filter.period == ShopInvoicePeriodFilter.all,
              onPressed: () => notifier.setPeriod(ShopInvoicePeriodFilter.all),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-period-thisMonth'),
              label: l10n.adminShopInvoicePeriodThisMonth,
              selected: filter.period == ShopInvoicePeriodFilter.thisMonth,
              onPressed: () =>
                  notifier.setPeriod(ShopInvoicePeriodFilter.thisMonth),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-period-previousMonth'),
              label: l10n.adminShopInvoicePeriodPreviousMonth,
              selected: filter.period == ShopInvoicePeriodFilter.previousMonth,
              onPressed: () =>
                  notifier.setPeriod(ShopInvoicePeriodFilter.previousMonth),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-invoices-filter-period-last30Days'),
              label: l10n.adminShopInvoicePeriodLast30Days,
              selected: filter.period == ShopInvoicePeriodFilter.last30Days,
              onPressed: () =>
                  notifier.setPeriod(ShopInvoicePeriodFilter.last30Days),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final background = selected ? brand.brand : brand.surface;
    final foreground = selected ? brand.onPhoto : brand.inkStrong;
    final border = selected ? brand.brand : brand.hairlineStrong;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          side: BorderSide(color: border),
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: const StadiumBorder(),
        ),
        child: Text(
          label,
          style: AppText.sans(
            size: 13,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
            color: foreground,
          ),
        ),
      ),
    );
  }
}

class _EmptyOrNoResultsState extends StatelessWidget {
  const _EmptyOrNoResultsState({
    required this.statusFilter,
    required this.hasAnyInStatus,
    required this.hasSubFilters,
    required this.onAddInvoice,
    required this.onClearFilters,
  });

  final ShopInvoiceStatusFilter statusFilter;
  final bool hasAnyInStatus;
  final bool hasSubFilters;
  final VoidCallback onAddInvoice;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    if (!hasAnyInStatus && !hasSubFilters) {
      final isVoided = statusFilter == ShopInvoiceStatusFilter.voided;
      return FlatCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long_outlined, size: 32, color: brand.inkMuted),
            const SizedBox(height: 12),
            Text(
              isVoided
                  ? l10n.adminShopInvoicesEmptyVoided
                  : l10n.adminShopInvoicesEmpty,
              textAlign: TextAlign.center,
              style: AppText.sans(size: 14, color: brand.inkStrong),
            ),
            if (!isVoided) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('shop-invoices-empty-add'),
                onPressed: onAddInvoice,
                style: FilledButton.styleFrom(
                  backgroundColor: brand.brand,
                  foregroundColor: brand.onPhoto,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
                icon: const Icon(Icons.add),
                label: Text(l10n.adminShopInvoicesEmptyAddAction),
              ),
            ],
          ],
        ),
      );
    }

    return FlatCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_outlined, size: 32, color: brand.inkMuted),
          const SizedBox(height: 12),
          Text(
            l10n.adminShopInvoicesNoResults,
            textAlign: TextAlign.center,
            style: AppText.sans(size: 14, color: brand.inkStrong),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const ValueKey('shop-invoices-clear-filters'),
            onPressed: onClearFilters,
            style: OutlinedButton.styleFrom(
              foregroundColor: brand.inkStrong,
              side: BorderSide(color: brand.hairlineStrong),
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            icon: const Icon(Icons.filter_alt_off_outlined),
            label: Text(l10n.adminShopClearFilters),
          ),
        ],
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.invoice, required this.onTap});

  final ShopInvoiceModel invoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final typeLabel = shopInvoiceTypeLabel(l10n, invoice.type);
    final dateText = DateFormat(
      'dd/MM/yyyy',
      l10n.localeName,
    ).format(toSalon(invoice.invoiceDate));
    final party = _partyLabel(invoice);
    final itemsSummary = _itemsSummary(l10n, invoice);
    final totalText = formatInvoiceMoney(invoice.finalTotalCents);
    final exchangeLabel = invoice.type == ShopInvoiceType.exchange
        ? _exchangeLabel(l10n, invoice.finalTotalCents)
        : null;
    final paymentLabel = invoice.paymentMethod == null
        ? null
        : shopPaymentMethodLabel(l10n, invoice.paymentMethod!);

    final semanticsParts = [
      typeLabel,
      dateText,
      ?party,
      totalText,
      ?exchangeLabel,
      if (invoice.isVoided) shopInvoiceStatusLabel(l10n, invoice.status),
    ];

    return Semantics(
      container: true,
      button: true,
      label: semanticsParts.join(' · '),
      child: FlatCard(
        key: ValueKey('shop-invoice-${invoice.id}'),
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ShopInvoiceBadge(
                        label: typeLabel,
                        tone: ShopInvoiceBadgeTone.brand,
                      ),
                      if (invoice.isVoided)
                        ShopInvoiceBadge(
                          label: shopInvoiceStatusLabel(l10n, invoice.status),
                          tone: ShopInvoiceBadgeTone.danger,
                        ),
                      Text(
                        dateText,
                        style: AppText.sans(size: 12, color: brand.inkMuted),
                      ),
                    ],
                  ),
                  if (party != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      party,
                      style: AppText.sans(
                        size: 15,
                        weight: FontWeight.w600,
                        color: brand.inkStrong,
                      ),
                    ),
                  ],
                  if (itemsSummary.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      itemsSummary,
                      style: AppText.sans(size: 13, color: brand.ink),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        totalText,
                        style: AppText.sans(
                          size: 16,
                          weight: FontWeight.w700,
                          color: invoice.finalTotalCents < 0
                              ? brand.danger
                              : brand.inkStrong,
                        ),
                      ),
                      if (exchangeLabel != null)
                        ShopInvoiceBadge(
                          label: exchangeLabel,
                          tone: invoice.finalTotalCents < 0
                              ? ShopInvoiceBadgeTone.danger
                              : ShopInvoiceBadgeTone.neutral,
                        ),
                      if (paymentLabel != null)
                        ShopInvoiceBadge(
                          label: paymentLabel,
                          tone: ShopInvoiceBadgeTone.neutral,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String? _partyLabel(ShopInvoiceModel invoice) {
    if (invoice.type == ShopInvoiceType.supplierReturn) {
      final s = invoice.supplier?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }
    final name = invoice.clientName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final phone = invoice.clientPhone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return null;
  }

  String _itemsSummary(AppLocalizations l10n, ShopInvoiceModel invoice) {
    var totalUnits = 0;
    for (final line in invoice.returnedItems) {
      totalUnits += line.quantity;
    }
    for (final line in invoice.items) {
      totalUnits += line.quantity;
    }
    if (totalUnits == 0) return '';
    final firstName = invoice.items.isNotEmpty
        ? invoice.items.first.name
        : invoice.returnedItems.first.name;
    final unitsText = l10n.adminShopInvoiceUnitsCount(totalUnits);
    return '$firstName · $unitsText';
  }

  String _exchangeLabel(AppLocalizations l10n, int finalTotalCents) {
    if (finalTotalCents > 0) return l10n.adminShopInvoiceExchangeToCollect;
    if (finalTotalCents < 0) return l10n.adminShopInvoiceExchangeClientFavor;
    return l10n.adminShopInvoiceExchangeEven;
  }
}
