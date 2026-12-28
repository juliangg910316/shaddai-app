import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_navigation.dart';
import '../../services/logic/price_list_view_logic.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_catalog_logic.dart';
import '../../admin/presentation/admin_frame.dart';
import '../providers/shop_provider.dart';
import 'admin_shop_invoices_tab.dart';
import 'shop_widgets.dart';

/// Pestañas disponibles en Tienda del panel de administración (spec 018, RF-1).
enum ShopTab { stock, invoices }

/// Vista principal de Tienda en el panel de administración (Stock y Facturas)
/// (specs 017 y 018, RF-1, RF-4 a RF-10, RNF-1 a RNF-4, RNF-6).
class AdminShopView extends ConsumerStatefulWidget {
  const AdminShopView({super.key, this.initialTab = ShopTab.stock});

  final ShopTab initialTab;

  @override
  ConsumerState<AdminShopView> createState() => _AdminShopViewState();
}

class _AdminShopViewState extends ConsumerState<AdminShopView> {
  late final TextEditingController _searchController;
  late ShopTab _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _searchController = TextEditingController(
      text: ref.read(shopCatalogFilterProvider).query,
    );
  }

  @override
  void didUpdateWidget(covariant AdminShopView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _activeTab = widget.initialTab;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectTab(ShopTab tab) {
    if (ref.read(isWebProvider)) {
      context.go(tab == ShopTab.stock ? '/admin/shop' : '/admin/shop/invoices');
      return;
    }
    if (_activeTab != tab) {
      setState(() => _activeTab = tab);
    }
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(shopCatalogFilterProvider.notifier).setQuery('');
  }

  void _clearAllFilters() {
    _searchController.clear();
    ref.read(shopCatalogFilterProvider.notifier).reset();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final showLabeledInvoiceAdd =
        MediaQuery.sizeOf(context).width >= 480 &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.3;

    return Scaffold(
      backgroundColor: brand.background,
      appBar: AppBar(
        automaticallyImplyLeading: !AdminLayout.of(context).isLarge,
        leading: adminSectionLeading(context),
        title: Text(
          _activeTab == ShopTab.stock
              ? l10n.adminShopTitle
              : l10n.adminShopTabInvoices,
        ),
        actions: [
          if (_activeTab == ShopTab.stock)
            IconButton(
              key: const ValueKey('shop-add-product'),
              tooltip: l10n.adminShopAddAction,
              icon: const Icon(Icons.add),
              onPressed: () => openAdminPage(context, ref, '/admin/shop/new'),
            )
          else if (showLabeledInvoiceAdd)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                key: const ValueKey('shop-invoice-add'),
                onPressed: () =>
                    openAdminPage(context, ref, '/admin/shop/invoices/new'),
                style: FilledButton.styleFrom(
                  backgroundColor: brand.brand,
                  foregroundColor: brand.onPhoto,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.post_add_outlined),
                label: Text(
                  l10n.adminShopInvoicesAddAction,
                  style: AppText.sans(
                    size: 14,
                    weight: FontWeight.w600,
                    color: brand.onPhoto,
                  ),
                ),
              ),
            )
          else
            IconButton(
              key: const ValueKey('shop-invoice-add'),
              tooltip: l10n.adminShopInvoicesAddAction,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.post_add_outlined),
              onPressed: () =>
                  openAdminPage(context, ref, '/admin/shop/invoices/new'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          // En pantalla grande, a todo el ancho (spec 020, RF-12).
          constraints: BoxConstraints(
            maxWidth: AdminLayout.of(context).isLarge ? double.infinity : 960,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ShopTabBar(activeTab: _activeTab, onSelect: _selectTab),
              Expanded(
                child: _activeTab == ShopTab.stock
                    ? _buildStockBody(context, l10n)
                    : const AdminShopInvoicesTab(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStockBody(BuildContext context, AppLocalizations l10n) {
    final allProductsAsync = ref.watch(shopProductsStreamProvider);
    final filteredAsync = ref.watch(filteredShopProductsProvider);
    final filter = ref.watch(shopCatalogFilterProvider);
    final summary = ref.watch(shopInventorySummaryProvider);

    return filteredAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      error: (err, _) {
        debugPrint('Error al cargar el stock de tienda: $err');
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: AppNotice(
              message: l10n.adminShopLoadError,
              actions: [
                AppNoticeButton(
                  key: const ValueKey('shop-retry'),
                  label: l10n.adminShopRetry,
                  onPressed: () => ref.invalidate(shopProductsStreamProvider),
                ),
              ],
            ),
          ),
        );
      },
      data: (products) {
        final allProducts = allProductsAsync.value ?? const [];
        final wantActive = filter.status == ShopStatusFilter.active;
        final hasAnyInStatus = allProducts.any((p) => p.isActive == wantActive);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverList.list(
                children: [
                  _InventorySummaryCard(summary: summary),
                  const SizedBox(height: 16),
                  _SearchField(
                    controller: _searchController,
                    query: filter.query,
                    onChanged: (value) => ref
                        .read(shopCatalogFilterProvider.notifier)
                        .setQuery(value),
                    onClear: _clearSearch,
                  ),
                  const SizedBox(height: 12),
                  _FilterBar(filter: filter),
                  const SizedBox(height: 16),
                  if (products.isEmpty)
                    _EmptyOrNoResultsState(
                      status: filter.status,
                      hasAnyInStatus: hasAnyInStatus,
                      onAddProduct: () =>
                          openAdminPage(context, ref, '/admin/shop/new'),
                      onClearFilters: _clearAllFilters,
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
              sliver: SliverAdminCardGrid(
                itemCount: products.length,
                itemBuilder: (context, i) => _ProductCard(
                  product: products[i],
                  onTap: () => openAdminPage(
                    context,
                    ref,
                    '/admin/shop/${products[i].id}',
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ShopTabBar extends StatelessWidget {
  const _ShopTabBar({required this.activeTab, required this.onSelect});

  final ShopTab activeTab;
  final ValueChanged<ShopTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _ShopTabButton(
            key: const ValueKey('shop-tab-stock'),
            label: l10n.adminShopTabStock,
            selected: activeTab == ShopTab.stock,
            brand: brand,
            onPressed: () => onSelect(ShopTab.stock),
          ),
          _ShopTabButton(
            key: const ValueKey('shop-tab-invoices'),
            label: l10n.adminShopTabInvoices,
            selected: activeTab == ShopTab.invoices,
            brand: brand,
            onPressed: () => onSelect(ShopTab.invoices),
          ),
        ],
      ),
    );
  }
}

class _ShopTabButton extends StatelessWidget {
  const _ShopTabButton({
    super.key,
    required this.label,
    required this.selected,
    required this.brand,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final BrandColors brand;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? brand.brand : brand.surface;
    final fg = selected ? brand.onPhoto : brand.inkStrong;
    final border = selected ? brand.brand : brand.hairlineStrong;

    return Semantics(
      button: true,
      selected: selected,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: border),
          ),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text(
                label,
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InventorySummaryCard extends StatelessWidget {
  const _InventorySummaryCard({required this.summary});

  final ShopInventorySummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return FlatCard(
      key: const ValueKey('shop-summary'),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [
          _SummaryMetric(
            icon: Icons.checkroom_outlined,
            label: l10n.adminShopSummaryProducts(summary.activeProducts),
          ),
          _SummaryMetric(
            icon: Icons.inventory_2_outlined,
            label: l10n.adminShopSummaryUnits(summary.totalUnits),
          ),
          _SummaryMetric(
            icon: Icons.warning_amber_outlined,
            label: l10n.adminShopSummaryOutOfStock(summary.outOfStockProducts),
            isAlert: summary.outOfStockProducts > 0,
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.icon,
    required this.label,
    this.isAlert = false,
  });

  final IconData icon;
  final String label;
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final color = isAlert ? brand.danger : brand.inkStrong;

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

class _SearchField extends StatelessWidget {
  const _SearchField({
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
      key: const ValueKey('shop-search-field'),
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: AppText.sans(size: 14, color: brand.inkStrong),
      decoration: InputDecoration(
        hintText: l10n.adminShopSearchHint,
        hintStyle: AppText.sans(size: 14, color: brand.inkMuted),
        prefixIcon: Icon(Icons.search, color: brand.inkMuted),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('shop-search-clear'),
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

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.filter});

  final ShopCatalogFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final notifier = ref.read(shopCatalogFilterProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-filter-status-active'),
              label: l10n.adminShopStatusActive,
              selected: filter.status == ShopStatusFilter.active,
              onPressed: () => notifier.setStatus(ShopStatusFilter.active),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-status-inactive'),
              label: l10n.adminShopStatusInactive,
              selected: filter.status == ShopStatusFilter.inactive,
              onPressed: () => notifier.setStatus(ShopStatusFilter.inactive),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-filter-gender-all'),
              label: l10n.adminShopFilterGenderAll,
              selected: filter.gender == null,
              onPressed: () => notifier.setGender(null),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-gender-female'),
              label: l10n.adminShopGenderFemale,
              selected: filter.gender == ShopGender.female,
              onPressed: () => notifier.setGender(ShopGender.female),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-gender-male'),
              label: l10n.adminShopGenderMale,
              selected: filter.gender == ShopGender.male,
              onPressed: () => notifier.setGender(ShopGender.male),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-gender-unisex'),
              label: l10n.adminShopGenderUnisex,
              selected: filter.gender == ShopGender.unisex,
              onPressed: () => notifier.setGender(ShopGender.unisex),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChipButton(
              key: const ValueKey('shop-filter-availability-all'),
              label: l10n.adminShopAvailabilityAll,
              selected: filter.availability == ShopAvailabilityFilter.all,
              onPressed: () =>
                  notifier.setAvailability(ShopAvailabilityFilter.all),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-availability-inStock'),
              label: l10n.adminShopAvailabilityInStock,
              selected: filter.availability == ShopAvailabilityFilter.inStock,
              onPressed: () =>
                  notifier.setAvailability(ShopAvailabilityFilter.inStock),
            ),
            _FilterChipButton(
              key: const ValueKey('shop-filter-availability-outOfStock'),
              label: l10n.adminShopAvailabilityOutOfStock,
              selected:
                  filter.availability == ShopAvailabilityFilter.outOfStock,
              onPressed: () =>
                  notifier.setAvailability(ShopAvailabilityFilter.outOfStock),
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
    required this.status,
    required this.hasAnyInStatus,
    required this.onAddProduct,
    required this.onClearFilters,
  });

  final ShopStatusFilter status;
  final bool hasAnyInStatus;
  final VoidCallback onAddProduct;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    if (!hasAnyInStatus) {
      final isActiveView = status == ShopStatusFilter.active;
      return FlatCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checkroom_outlined, size: 32, color: brand.inkMuted),
            const SizedBox(height: 12),
            Text(
              isActiveView
                  ? l10n.adminShopEmptyActive
                  : l10n.adminShopEmptyInactive,
              textAlign: TextAlign.center,
              style: AppText.sans(size: 14, color: brand.inkStrong),
            ),
            if (isActiveView) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('shop-empty-add'),
                onPressed: onAddProduct,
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
                label: Text(l10n.adminShopEmptyAddAction),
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
            l10n.adminShopNoResults,
            textAlign: TextAlign.center,
            style: AppText.sans(size: 14, color: brand.inkStrong),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            key: const ValueKey('shop-clear-filters'),
            onPressed: onClearFilters,
            style: OutlinedButton.styleFrom(
              foregroundColor: brand.inkStrong,
              side: BorderSide(color: brand.hairlineStrong),
              minimumSize: const Size(48, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            child: Text(l10n.adminShopClearFilters),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});

  final ShopProductModel product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final priceText = formatPrice(product.priceCents);
    final genderText = shopGenderLabel(l10n, product.gender);
    final stockText = l10n.adminShopStockUnits(product.stock);
    final statusParts = [
      product.name,
      product.tagCode,
      product.size,
      priceText,
      if (product.isOutOfStock) l10n.adminShopOutOfStockBadge else stockText,
      if (!product.isActive) l10n.adminShopInactiveBadge,
    ];

    return Semantics(
      container: true,
      button: true,
      label: statusParts.join(', '),
      child: Material(
        color: brand.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('shop-product-${product.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: brand.hairline),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 360;
                final imageSize = narrow ? 56.0 : 72.0;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShopNetworkImage(
                      url: product.coverUrl,
                      width: imageSize,
                      height: imageSize,
                      borderRadius: 10,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            style: AppText.sans(
                              size: 15,
                              weight: FontWeight.w600,
                              color: brand.inkStrong,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product.tagCode,
                            style: AppText.sans(
                              size: 12,
                              weight: FontWeight.w500,
                              color: brand.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${product.size} · ${product.color}',
                                style: AppText.sans(size: 13, color: brand.ink),
                              ),
                              Text(
                                '$genderText · ${product.category}',
                                style: AppText.sans(
                                  size: 13,
                                  color: brand.inkMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                priceText,
                                style: AppText.sans(
                                  size: 15,
                                  weight: FontWeight.w600,
                                  color: brand.inkStrong,
                                ),
                              ),
                              Text(
                                stockText,
                                style: AppText.sans(size: 13, color: brand.ink),
                              ),
                              if (product.isOutOfStock)
                                ShopBadge(
                                  label: l10n.adminShopOutOfStockBadge,
                                  tone: ShopBadgeTone.danger,
                                ),
                              if (!product.isActive)
                                ShopBadge(
                                  label: l10n.adminShopInactiveBadge,
                                  tone: ShopBadgeTone.neutral,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
