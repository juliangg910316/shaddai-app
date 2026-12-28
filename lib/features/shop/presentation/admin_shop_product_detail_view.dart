import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_frame.dart';
import '../../admin/presentation/admin_navigation.dart';
import '../../services/logic/price_list_view_logic.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_catalog_logic.dart';
import '../providers/shop_provider.dart';
import 'shop_widgets.dart';

/// Vista de detalle de un producto de tienda con galería, atributos,
/// desactivación, reactivación y borrado (spec 017, RF-22 a RF-26).
class AdminShopProductDetailView extends ConsumerStatefulWidget {
  const AdminShopProductDetailView({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<AdminShopProductDetailView> createState() =>
      _AdminShopProductDetailViewState();
}

class _AdminShopProductDetailViewState
    extends ConsumerState<AdminShopProductDetailView> {
  int _galleryIndex = 0;
  bool _busy = false;
  String? _actionError;

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    final brand = context.brand;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: isError ? brand.danger : null,
          content: Text(
            message,
            style: isError
                ? AppText.sans(size: 14, color: brand.background)
                : null,
          ),
        ),
      );
  }

  void _navigateToList() {
    if (!ref.read(isWebProvider) && context.canPop()) {
      context.pop();
    } else {
      context.go('/admin/shop');
    }
  }

  Future<void> _onDeactivatePressed(ShopProductModel product) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        final brand = dialogContext.brand;
        return AlertDialog(
          key: const ValueKey('shop-deactivate-dialog'),
          title: Text(l10n.adminShopDeactivateTitle),
          content: SingleChildScrollView(
            child: Text(
              l10n.adminShopDeactivateBody(product.name, product.tagCode),
              style: AppText.sans(size: 15, color: brand.ink, height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('shop-dialog-cancel'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                l10n.cancelKeep,
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w500,
                  color: brand.inkMuted,
                ),
              ),
            ),
            ElevatedButton(
              key: const ValueKey('shop-deactivate-confirm'),
              style: ElevatedButton.styleFrom(
                backgroundColor: brand.brand,
                foregroundColor: brand.onPhoto,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.adminShopDeactivateConfirm),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    await _runDeactivate(product.id);
  }

  Future<void> _runDeactivate(String id) async {
    setState(() => _busy = true);
    final result = await ref
        .read(shopProductActionsProvider)
        .deactivateProduct(id);
    if (!mounted) return;
    setState(() => _busy = false);

    final l10n = AppLocalizations.of(context)!;
    switch (result.status) {
      case ShopActionStatus.ok:
        _showSnackBar(l10n.adminShopDeactivated);
      case ShopActionStatus.notFound:
        _showSnackBar(l10n.adminShopNotFound, isError: true);
        _navigateToList();
      case ShopActionStatus.inUse:
        _showSnackBar(l10n.adminShopDeleteInUseError, isError: true);
        ref.invalidate(shopProductByIdProvider(widget.productId));
      case ShopActionStatus.duplicateTagCode:
      case ShopActionStatus.failed:
        _showSnackBar(l10n.adminShopActionError, isError: true);
    }
  }

  Future<void> _onReactivatePressed(ShopProductModel product) async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await ref
        .read(shopProductActionsProvider)
        .reactivateProduct(product.id);
    if (!mounted) return;
    setState(() => _busy = false);

    final l10n = AppLocalizations.of(context)!;
    switch (result.status) {
      case ShopActionStatus.ok:
        _showSnackBar(l10n.adminShopReactivated);
      case ShopActionStatus.duplicateTagCode:
        _showSnackBar(l10n.adminShopReactivateConflict, isError: true);
      case ShopActionStatus.notFound:
        _showSnackBar(l10n.adminShopNotFound, isError: true);
        _navigateToList();
      case ShopActionStatus.inUse:
      case ShopActionStatus.failed:
        _showSnackBar(l10n.adminShopActionError, isError: true);
    }
  }

  Future<void> _onDeletePressed(ShopProductModel product) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        final brand = dialogContext.brand;
        return AlertDialog(
          key: const ValueKey('shop-delete-dialog'),
          title: Text(l10n.adminShopDeleteTitle),
          content: SingleChildScrollView(
            child: Text(
              l10n.adminShopDeleteBody(product.name, product.tagCode),
              style: AppText.sans(size: 15, color: brand.ink, height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('shop-dialog-cancel'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                l10n.cancelKeep,
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w500,
                  color: brand.inkMuted,
                ),
              ),
            ),
            ElevatedButton(
              key: const ValueKey('shop-delete-confirm'),
              style: ElevatedButton.styleFrom(
                backgroundColor: brand.danger,
                foregroundColor: brand.background,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.adminShopDeleteConfirm),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    await _runDelete(product);
  }

  Future<void> _runDelete(ShopProductModel product) async {
    setState(() {
      _busy = true;
      _actionError = null;
    });
    final result = await ref
        .read(shopProductActionsProvider)
        .deleteProduct(product);
    if (!mounted) return;
    setState(() => _busy = false);

    final l10n = AppLocalizations.of(context)!;
    switch (result.status) {
      case ShopActionStatus.ok:
        _showSnackBar(l10n.adminShopDeleted);
        _navigateToList();
      case ShopActionStatus.notFound:
        _showSnackBar(l10n.adminShopNotFound, isError: true);
        _navigateToList();
      case ShopActionStatus.inUse:
        setState(() => _actionError = l10n.adminShopDeleteInUseError);
        _showSnackBar(l10n.adminShopDeleteInUseError, isError: true);
        ref.invalidate(shopProductByIdProvider(widget.productId));
      case ShopActionStatus.duplicateTagCode:
      case ShopActionStatus.failed:
        _showSnackBar(l10n.adminShopActionError, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final productAsync = ref.watch(shopProductByIdProvider(widget.productId));

    return Scaffold(
      backgroundColor: brand.background,
      appBar: AppBar(title: Text(l10n.adminShopDetailTitle)),
      // En pantalla grande, arriba aunque el contenido sea corto.
      body: Align(
        alignment: AdminLayout.of(context).isLarge
            ? Alignment.topCenter
            : Alignment.center,
        child: ConstrainedBox(
          // En pantalla grande, el ancho lo limitan las columnas.
          constraints: BoxConstraints(
            maxWidth: AdminLayout.of(context).isLarge ? double.infinity : 760,
          ),
          child: productAsync.when(
            loading: () =>
                const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (err, _) {
              debugPrint('Error al cargar detalle de producto: $err');
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: AppNotice(
                    message: l10n.adminShopLoadError,
                    actions: [
                      AppNoticeButton(
                        key: const ValueKey('shop-retry'),
                        label: l10n.adminShopRetry,
                        onPressed: () => ref.invalidate(
                          shopProductByIdProvider(widget.productId),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (product) {
              if (product == null) {
                if (_busy) {
                  return const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  );
                }
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AppNotice(
                      message: l10n.adminShopNotFound,
                      actions: [
                        AppNoticeButton(
                          label: l10n.adminShopTitle,
                          onPressed: _navigateToList,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return _DetailBody(
                product: product,
                galleryIndex: _galleryIndex,
                busy: _busy,
                actionError: _actionError,
                onGalleryIndexChanged: (index) =>
                    setState(() => _galleryIndex = index),
                onEdit: () => openAdminPage(
                  context,
                  ref,
                  '/admin/shop/${product.id}/edit',
                ),
                onDeactivate: () => _onDeactivatePressed(product),
                onReactivate: () => _onReactivatePressed(product),
                onDelete: () => _onDeletePressed(product),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({
    required this.product,
    required this.galleryIndex,
    required this.busy,
    required this.actionError,
    required this.onGalleryIndexChanged,
    required this.onEdit,
    required this.onDeactivate,
    required this.onReactivate,
    required this.onDelete,
  });

  final ShopProductModel product;
  final int galleryIndex;
  final bool busy;
  final String? actionError;
  final ValueChanged<int> onGalleryIndexChanged;
  final VoidCallback onEdit;
  final VoidCallback onDeactivate;
  final VoidCallback onReactivate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final locale = l10n.localeName;
    final dateFmt = DateFormat.yMMMd(locale).add_Hm();
    final createdSalon = shopDisplayTime(product.createdAt);
    final updatedSalon = shopDisplayTime(product.updatedAt);

    final images = product.images;
    final safeIndex = images.isEmpty
        ? 0
        : galleryIndex.clamp(0, images.length - 1);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 64),
      child: AdminTwoColumns(
        gap: 20,
        first: [
          if (images.isEmpty)
            const ShopImagePlaceholder(
              height: 220,
              borderRadius: 12,
              showLabel: true,
            )
          else ...[
            ShopNetworkImage(
              url: images[safeIndex].url,
              height: 260,
              width: double.infinity,
              borderRadius: 12,
            ),
            if (images.length > 1) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    key: const ValueKey('shop-gallery-prev'),
                    tooltip: l10n.adminShopGalleryPrev,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.chevron_left),
                    onPressed: safeIndex > 0
                        ? () => onGalleryIndexChanged(safeIndex - 1)
                        : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      '${safeIndex + 1} / ${images.length}',
                      style: AppText.sans(
                        size: 14,
                        weight: FontWeight.w500,
                        color: brand.inkStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('shop-gallery-next'),
                    tooltip: l10n.adminShopGalleryNext,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.chevron_right),
                    onPressed: safeIndex < images.length - 1
                        ? () => onGalleryIndexChanged(safeIndex + 1)
                        : null,
                  ),
                ],
              ),
            ],
          ],
        ],
        second: [
          Text(
            product.name,
            style: AppText.serif(size: 26, color: brand.inkStrong),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                formatPrice(product.priceCents),
                style: AppText.sans(
                  size: 20,
                  weight: FontWeight.w600,
                  color: brand.inkStrong,
                ),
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
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: brand.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: brand.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AttributeRow(
                  label: l10n.adminShopFieldTagCode,
                  value: product.tagCode,
                ),
                _AttributeRow(
                  label: l10n.adminShopFieldStock,
                  value: product.stock.toString(),
                ),
                _AttributeRow(
                  label: l10n.adminShopFieldSize,
                  value: product.size,
                ),
                _AttributeRow(
                  label: l10n.adminShopFieldColor,
                  value: product.color,
                ),
                _AttributeRow(
                  label: l10n.adminShopFieldGender,
                  value: shopGenderLabel(l10n, product.gender),
                ),
                _AttributeRow(
                  label: l10n.adminShopFieldCategory,
                  value: product.category,
                ),
                if (product.costCents != null)
                  _AttributeRow(
                    label: l10n.adminShopFieldCost,
                    value: formatPrice(product.costCents!),
                  ),
                if (product.supplier != null &&
                    product.supplier!.trim().isNotEmpty)
                  _AttributeRow(
                    label: l10n.adminShopFieldSupplier,
                    value: product.supplier!,
                  ),
                if (product.notes != null && product.notes!.trim().isNotEmpty)
                  _AttributeRow(
                    label: l10n.adminShopFieldNotes,
                    value: product.notes!,
                  ),
                const Divider(height: 24),
                Text(
                  l10n.adminShopDetailCreatedAt(dateFmt.format(createdSalon)),
                  style: AppText.sans(size: 13, color: brand.inkMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.adminShopDetailUpdatedAt(dateFmt.format(updatedSalon)),
                  style: AppText.sans(size: 13, color: brand.inkMuted),
                ),
              ],
            ),
          ),
          if (product.hasInvoices) ...[
            const SizedBox(height: 16),
            Container(
              key: const ValueKey('shop-detail-has-invoices-note'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: brand.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: brand.hairlineStrong),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: brand.inkStrong),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.adminShopDetailHasInvoicesNote,
                      style: AppText.sans(
                        size: 14,
                        color: brand.inkStrong,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (actionError != null) ...[
            const SizedBox(height: 16),
            AppNotice(message: actionError!, actions: const []),
          ],
          if (busy) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ],
          const SizedBox(height: 20),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              ElevatedButton.icon(
                key: const ValueKey('shop-detail-edit'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: brand.brand,
                  foregroundColor: brand.onPhoto,
                  minimumSize: const Size(48, 48),
                ),
                onPressed: busy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.adminShopDetailEdit),
              ),
              if (product.isActive)
                OutlinedButton.icon(
                  key: const ValueKey('shop-detail-deactivate'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brand.inkStrong,
                    side: BorderSide(color: brand.hairlineStrong),
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: busy ? null : onDeactivate,
                  icon: const Icon(Icons.visibility_off_outlined),
                  label: Text(l10n.adminShopDetailDeactivate),
                )
              else
                OutlinedButton.icon(
                  key: const ValueKey('shop-detail-reactivate'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brand.inkStrong,
                    side: BorderSide(color: brand.hairlineStrong),
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: busy ? null : onReactivate,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(l10n.adminShopDetailReactivate),
                ),
              if (!product.hasInvoices)
                OutlinedButton.icon(
                  key: const ValueKey('shop-detail-delete'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brand.danger,
                    side: BorderSide(color: brand.danger),
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: busy ? null : onDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.adminShopDetailDelete),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AttributeRow extends StatelessWidget {
  const _AttributeRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppText.sans(
              size: 12,
              weight: FontWeight.w500,
              color: brand.inkMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppText.sans(
              size: 15,
              weight: FontWeight.w500,
              color: brand.inkStrong,
            ),
          ),
        ],
      ),
    );
  }
}
