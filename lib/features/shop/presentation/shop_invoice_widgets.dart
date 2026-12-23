import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../data/models/shop_invoice_model.dart';
import '../../../data/repositories/shop_invoice_rejection.dart';
import '../../../l10n/app_localizations.dart';

/// Formatea un importe de factura en céntimos con dos decimales (`R$ 130,00`,
/// `R$ 0,00`, `-R$ 20,00`) (RF-4, RF-5, RNF-6).
String formatInvoiceMoney(int cents, {bool signed = false}) {
  final isNegative = cents < 0;
  final absCents = cents.abs();
  final digits = (absCents ~/ 100).toString();
  final reais = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) reais.write('.');
    reais.write(digits[i]);
  }
  final rest = (absCents % 100).toString().padLeft(2, '0');
  final formatted = 'R\$ $reais,$rest';
  if (isNegative) return '-$formatted';
  if (signed && cents > 0) return '+$formatted';
  return formatted;
}

/// Traduce [ShopInvoiceType] al idioma activo (RF-5, RF-8, RNF-1).
String shopInvoiceTypeLabel(AppLocalizations l10n, ShopInvoiceType type) =>
    switch (type) {
      ShopInvoiceType.sale => l10n.adminShopInvoiceTypeSale,
      ShopInvoiceType.exchange => l10n.adminShopInvoiceTypeExchange,
      ShopInvoiceType.supplierReturn => l10n.adminShopInvoiceTypeSupplierReturn,
    };

/// Traduce [ShopInvoiceStatus] al idioma activo (RF-8, RF-21, RNF-1).
String shopInvoiceStatusLabel(
  AppLocalizations l10n,
  ShopInvoiceStatus status,
) => switch (status) {
  ShopInvoiceStatus.active => l10n.adminShopInvoiceStatusActive,
  ShopInvoiceStatus.voided => l10n.adminShopInvoiceStatusVoided,
};

/// Traduce [ShopPaymentMethod] al idioma activo (RF-5, RF-14, RNF-1).
String shopPaymentMethodLabel(
  AppLocalizations l10n,
  ShopPaymentMethod method,
) => switch (method) {
  ShopPaymentMethod.pix => l10n.adminShopPaymentPix,
  ShopPaymentMethod.cash => l10n.adminShopPaymentCash,
  ShopPaymentMethod.debitCard => l10n.adminShopPaymentDebitCard,
  ShopPaymentMethod.creditCard => l10n.adminShopPaymentCreditCard,
};

/// Traduce un rechazo del servidor [ShopInvoiceWriteResult] al idioma activo
/// (RF-17, RF-18, RF-19, RF-23, RF-24, RNF-1).
String shopInvoiceRejectionText(
  AppLocalizations l10n,
  ShopInvoiceWriteResult result, {
  bool forVoid = false,
}) {
  final product = result.productName ?? result.productId ?? '';
  final available = result.availableStock ?? 0;
  final code = result.tagCode ?? '';
  return switch (result.rejection) {
    ShopInvoiceRejection.insufficientStock =>
      forVoid
          ? l10n.adminShopInvoiceErrorVoidInsufficientStock(product, available)
          : l10n.adminShopInvoiceErrorInsufficientStock(product, available),
    ShopInvoiceRejection.productInactive =>
      l10n.adminShopInvoiceErrorProductInactive(product),
    ShopInvoiceRejection.productNotFound =>
      l10n.adminShopInvoiceErrorProductNotFound(product),
    ShopInvoiceRejection.stockOverflow =>
      l10n.adminShopInvoiceErrorStockOverflow(product),
    ShopInvoiceRejection.duplicateTagCode =>
      l10n.adminShopInvoiceErrorDuplicateTagCode(product, code),
    ShopInvoiceRejection.alreadyVoided =>
      l10n.adminShopInvoiceErrorAlreadyVoided,
    ShopInvoiceRejection.notFound => l10n.adminShopInvoiceDetailNotFound,
    _ =>
      forVoid ? l10n.adminShopInvoiceVoidError : l10n.adminShopInvoiceSaveError,
  };
}

enum ShopInvoiceBadgeTone { neutral, danger, brand }

/// Par de colores con contraste WCAG AA (≥ 4,5:1) para etiquetas de facturas.
({Color background, Color border, Color foreground}) shopInvoiceBadgeColors(
  BrandColors brand,
  ShopInvoiceBadgeTone tone,
) => switch (tone) {
  ShopInvoiceBadgeTone.neutral => (
    background: brand.placeholder,
    border: brand.hairlineStrong,
    foreground: brand.inkStrong,
  ),
  ShopInvoiceBadgeTone.danger => (
    background: brand.surface,
    border: brand.danger,
    foreground: brand.danger,
  ),
  ShopInvoiceBadgeTone.brand => (
    background: brand.brand,
    border: brand.brand,
    foreground: brand.onPhoto,
  ),
};

/// Etiqueta compacta con contraste WCAG AA para tipo y estado de factura
/// (RF-5, RF-21, RNF-2).
class ShopInvoiceBadge extends StatelessWidget {
  const ShopInvoiceBadge({
    super.key,
    required this.label,
    this.tone = ShopInvoiceBadgeTone.neutral,
  });

  final String label;
  final ShopInvoiceBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = shopInvoiceBadgeColors(context.brand, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        label,
        style: AppText.sans(
          size: 11,
          weight: FontWeight.w600,
          color: colors.foreground,
        ),
      ),
    );
  }
}
