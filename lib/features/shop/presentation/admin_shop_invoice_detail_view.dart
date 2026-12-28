import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../data/models/shop_invoice_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../booking/logic/salon_time.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_frame.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_invoice_rules.dart';
import '../providers/shop_invoice_provider.dart';
import 'shop_invoice_widgets.dart';

/// Detalle de una factura de tienda en modo solo lectura con anulación atómica
/// (spec 018, RF-21 a RF-25, RNF-1 a RNF-4, RNF-6).
class AdminShopInvoiceDetailView extends ConsumerStatefulWidget {
  const AdminShopInvoiceDetailView({super.key, required this.invoiceId});

  final String invoiceId;

  @override
  ConsumerState<AdminShopInvoiceDetailView> createState() =>
      _AdminShopInvoiceDetailViewState();
}

class _AdminShopInvoiceDetailViewState
    extends ConsumerState<AdminShopInvoiceDetailView> {
  bool _busy = false;
  String? _voidError;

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

  void _navigateToInvoices() {
    if (!ref.read(isWebProvider) && context.canPop()) {
      context.pop();
    } else {
      context.go('/admin/shop/invoices');
    }
  }

  Future<void> _onVoidPressed(ShopInvoiceModel invoice) async {
    if (_busy || invoice.isVoided) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _VoidInvoiceDialog(),
    );

    if (reason == null || !mounted) return;
    await _runVoid(invoice.id, reason);
  }

  Future<void> _runVoid(String id, String reason) async {
    setState(() {
      _busy = true;
      _voidError = null;
    });
    final result = await ref
        .read(shopInvoiceActionsProvider)
        .voidInvoice(id, reason: reason);
    if (!mounted) return;

    final l10n = AppLocalizations.of(context)!;
    if (result.isOk) {
      setState(() => _busy = false);
      _showSnackBar(l10n.adminShopInvoiceVoidedSuccess);
    } else {
      final message = shopInvoiceRejectionText(l10n, result, forVoid: true);
      setState(() {
        _busy = false;
        _voidError = message;
      });
      _showSnackBar(message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final invoiceAsync = ref.watch(shopInvoiceByIdProvider(widget.invoiceId));

    return Scaffold(
      backgroundColor: brand.background,
      appBar: AppBar(title: Text(l10n.adminShopInvoiceDetailTitle)),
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
          child: invoiceAsync.when(
            loading: () =>
                const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            error: (err, _) {
              debugPrint('Error al cargar detalle de factura: $err');
              return Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: AppNotice(
                    message: l10n.adminShopInvoicesLoadError,
                    actions: [
                      AppNoticeButton(
                        key: const ValueKey('shop-invoice-detail-retry'),
                        label: l10n.adminShopRetry,
                        onPressed: () => ref.invalidate(
                          shopInvoiceByIdProvider(widget.invoiceId),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
            data: (invoice) {
              if (invoice == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: AppNotice(
                      message: l10n.adminShopInvoiceDetailNotFound,
                      actions: [
                        AppNoticeButton(
                          label: l10n.adminShopTabInvoices,
                          onPressed: _navigateToInvoices,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return _InvoiceDetailBody(
                invoice: invoice,
                busy: _busy,
                voidError: _voidError,
                onVoid: () => _onVoidPressed(invoice),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _VoidInvoiceDialog extends StatefulWidget {
  const _VoidInvoiceDialog();

  @override
  State<_VoidInvoiceDialog> createState() => _VoidInvoiceDialogState();
}

class _VoidInvoiceDialogState extends State<_VoidInvoiceDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final cancelLabel = MaterialLocalizations.of(context).cancelButtonLabel;
    return AlertDialog(
      key: const ValueKey('shop-invoice-void-dialog'),
      title: Text(l10n.adminShopInvoiceVoidTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.adminShopInvoiceVoidBody,
              style: AppText.sans(size: 15, color: brand.ink, height: 1.5),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('shop-invoice-void-reason'),
              controller: _reasonController,
              maxLength: shopInvoiceMaxVoidReasonLength,
              maxLines: 3,
              minLines: 2,
              decoration: InputDecoration(
                labelText: l10n.adminShopInvoiceVoidReasonLabel,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('shop-dialog-cancel'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            cancelLabel,
            style: AppText.sans(
              size: 14,
              weight: FontWeight.w500,
              color: brand.inkMuted,
            ),
          ),
        ),
        ElevatedButton(
          key: const ValueKey('shop-invoice-void-confirm'),
          style: ElevatedButton.styleFrom(
            backgroundColor: brand.danger,
            foregroundColor: brand.background,
            minimumSize: const Size(48, 48),
          ),
          onPressed: () => Navigator.of(context).pop(_reasonController.text),
          child: Text(l10n.adminShopInvoiceVoidConfirm),
        ),
      ],
    );
  }
}

class _InvoiceDetailBody extends StatelessWidget {
  const _InvoiceDetailBody({
    required this.invoice,
    required this.busy,
    required this.voidError,
    required this.onVoid,
  });

  final ShopInvoiceModel invoice;
  final bool busy;
  final String? voidError;
  final VoidCallback onVoid;

  String? _clientDisplay() {
    final parts = [
      if (invoice.clientName != null) invoice.clientName!,
      if (invoice.clientPhone != null) invoice.clientPhone!,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm', l10n.localeName);
    final invoiceSalon = toSalon(invoice.invoiceDate);
    final createdSalon = toSalon(invoice.createdAt);
    final clientDisplay = _clientDisplay();
    final hasMetadata =
        clientDisplay != null ||
        invoice.supplier != null ||
        invoice.paymentMethod != null ||
        invoice.notes != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 64),
      child: AdminTwoColumns(
        gap: 20,
        first: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ShopInvoiceBadge(
                label: shopInvoiceTypeLabel(l10n, invoice.type),
                tone: ShopInvoiceBadgeTone.brand,
              ),
              ShopInvoiceBadge(
                label: shopInvoiceStatusLabel(l10n, invoice.status),
                tone: invoice.isVoided
                    ? ShopInvoiceBadgeTone.danger
                    : ShopInvoiceBadgeTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            l10n.adminShopInvoiceDetailInvoiceDate(
              dateTimeFmt.format(invoiceSalon),
            ),
            style: AppText.sans(
              size: 15,
              weight: FontWeight.w500,
              color: brand.inkStrong,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.adminShopInvoiceDetailCreatedAt(
              dateTimeFmt.format(createdSalon),
            ),
            style: AppText.sans(size: 13, color: brand.inkMuted),
          ),
          if (invoice.isVoided) ...[
            const SizedBox(height: 16),
            _VoidedInfoBox(invoice: invoice, dateTimeFmt: dateTimeFmt),
          ],
          if (hasMetadata) ...[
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
                  if (clientDisplay != null)
                    _DetailAttributeRow(
                      label: l10n.adminShopInvoiceClientSection,
                      value: clientDisplay,
                    ),
                  if (invoice.supplier != null)
                    _DetailAttributeRow(
                      label: l10n.adminShopFieldSupplier,
                      value: invoice.supplier!,
                    ),
                  if (invoice.paymentMethod != null)
                    _DetailAttributeRow(
                      label: l10n.adminShopPaymentMethodTitle,
                      value: shopPaymentMethodLabel(
                        l10n,
                        invoice.paymentMethod!,
                      ),
                    ),
                  if (invoice.notes != null)
                    _DetailAttributeRow(
                      label: l10n.adminShopFieldNotes,
                      value: invoice.notes!,
                    ),
                ],
              ),
            ),
          ],
        ],
        second: [
          if (invoice.type == ShopInvoiceType.exchange) ...[
            _LinesSection(
              title: l10n.adminShopInvoiceReturnedTitle,
              lines: invoice.returnedItems,
            ),
            const SizedBox(height: 16),
            _LinesSection(
              title: l10n.adminShopInvoiceTakenTitle,
              lines: invoice.items,
              emptyText: l10n.adminShopInvoiceNoTakenItems,
            ),
          ] else
            _LinesSection(
              title: l10n.adminShopInvoiceItemsTitle,
              lines: invoice.items,
            ),
          const SizedBox(height: 20),
          _TotalsSection(invoice: invoice),
          if (voidError != null) ...[
            const SizedBox(height: 16),
            AppNotice(message: voidError!, actions: const []),
          ],
          if (invoice.isActive) ...[
            if (busy) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ],
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('shop-invoice-detail-void-button'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: brand.danger,
                  side: BorderSide(color: brand.danger),
                  minimumSize: const Size(48, 48),
                ),
                onPressed: busy ? null : onVoid,
                icon: const Icon(Icons.cancel_outlined),
                label: Text(l10n.adminShopInvoiceVoidAction),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _VoidedInfoBox extends StatelessWidget {
  const _VoidedInfoBox({required this.invoice, required this.dateTimeFmt});

  final ShopInvoiceModel invoice;
  final DateFormat dateTimeFmt;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: brand.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.danger),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (invoice.voidedAt != null)
            Text(
              l10n.adminShopInvoiceDetailVoidedAt(
                dateTimeFmt.format(toSalon(invoice.voidedAt!)),
              ),
              style: AppText.sans(
                size: 14,
                weight: FontWeight.w600,
                color: brand.danger,
              ),
            ),
          if (invoice.voidReason != null) ...[
            if (invoice.voidedAt != null) const SizedBox(height: 4),
            Text(
              l10n.adminShopInvoiceDetailVoidReason(invoice.voidReason!),
              style: AppText.sans(size: 14, color: brand.inkStrong),
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailAttributeRow extends StatelessWidget {
  const _DetailAttributeRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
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

class _LinesSection extends StatelessWidget {
  const _LinesSection({
    required this.title,
    required this.lines,
    this.emptyText,
  });

  final String title;
  final List<ShopInvoiceLineModel> lines;
  final String? emptyText;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: brand.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AppText.sans(
              size: 16,
              weight: FontWeight.w600,
              color: brand.inkStrong,
            ),
          ),
          const SizedBox(height: 10),
          if (lines.isEmpty)
            Text(
              emptyText ?? '',
              style: AppText.sans(size: 14, color: brand.inkMuted),
            )
          else
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const Divider(height: 20),
              _SnapshotLineTile(line: lines[i]),
            ],
        ],
      ),
    );
  }
}

class _SnapshotLineTile extends StatelessWidget {
  const _SnapshotLineTile({required this.line});

  final ShopInvoiceLineModel line;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final meta = [
      if (line.tagCode.isNotEmpty) line.tagCode,
      if (line.size.isNotEmpty) line.size,
      if (line.color.isNotEmpty) line.color,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line.name,
          style: AppText.sans(
            size: 15,
            weight: FontWeight.w600,
            color: brand.inkStrong,
          ),
        ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(meta, style: AppText.sans(size: 13, color: brand.inkMuted)),
        ],
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              '${line.quantity} × ${formatInvoiceMoney(line.unitPriceCents)}',
              style: AppText.sans(size: 14, color: brand.ink),
            ),
            Text(
              formatInvoiceMoney(line.lineTotalCents),
              style: AppText.sans(
                size: 14,
                weight: FontWeight.w600,
                color: brand.inkStrong,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TotalsSection extends StatelessWidget {
  const _TotalsSection({required this.invoice});

  final ShopInvoiceModel invoice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final isExchange = invoice.type == ShopInvoiceType.exchange;

    String? exchangeLabel;
    ShopInvoiceBadgeTone exchangeTone = ShopInvoiceBadgeTone.neutral;
    if (isExchange) {
      if (invoice.finalTotalCents > 0) {
        exchangeLabel = l10n.adminShopInvoiceExchangeToCollect;
        exchangeTone = ShopInvoiceBadgeTone.brand;
      } else if (invoice.finalTotalCents == 0) {
        exchangeLabel = l10n.adminShopInvoiceExchangeEven;
        exchangeTone = ShopInvoiceBadgeTone.neutral;
      } else {
        exchangeLabel = l10n.adminShopInvoiceExchangeClientFavor;
        exchangeTone = ShopInvoiceBadgeTone.danger;
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: brand.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isExchange) ...[
            _TotalRow(
              label: l10n.adminShopInvoiceReturnedTotal,
              value: formatInvoiceMoney(invoice.returnedTotalCents),
            ),
            _TotalRow(
              label: l10n.adminShopInvoiceTakenTotal,
              value: formatInvoiceMoney(invoice.itemsTotalCents),
            ),
            _TotalRow(
              label: l10n.adminShopInvoiceDifference,
              value: formatInvoiceMoney(invoice.grossTotalCents),
            ),
          ] else
            _TotalRow(
              label: l10n.adminShopInvoiceSubtotal,
              value: formatInvoiceMoney(invoice.grossTotalCents),
            ),
          if (invoice.discountCents > 0)
            _TotalRow(
              label: l10n.adminShopInvoiceDiscount,
              value: '-${formatInvoiceMoney(invoice.discountCents)}',
            ),
          const Divider(height: 20),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.adminShopInvoiceFinalTotal,
                style: AppText.sans(
                  size: 16,
                  weight: FontWeight.w600,
                  color: brand.inkStrong,
                ),
              ),
              Text(
                formatInvoiceMoney(invoice.finalTotalCents),
                style: AppText.sans(
                  size: 18,
                  weight: FontWeight.w700,
                  color: brand.inkStrong,
                ),
              ),
              if (exchangeLabel != null)
                ShopInvoiceBadge(label: exchangeLabel, tone: exchangeTone),
            ],
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 8,
        runSpacing: 2,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(label, style: AppText.sans(size: 14, color: brand.inkMuted)),
          Text(
            value,
            style: AppText.sans(
              size: 14,
              weight: FontWeight.w500,
              color: brand.inkStrong,
            ),
          ),
        ],
      ),
    );
  }
}
