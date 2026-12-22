import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../l10n/app_localizations.dart';
import '../logic/shop_product_rules.dart';
import '../providers/shop_provider.dart';

/// Traduce [ShopGender] al idioma activo (RF-5, RF-8, RNF-1).
String shopGenderLabel(AppLocalizations l10n, ShopGender gender) =>
    switch (gender) {
      ShopGender.female => l10n.adminShopGenderFemale,
      ShopGender.male => l10n.adminShopGenderMale,
      ShopGender.unisex => l10n.adminShopGenderUnisex,
    };

/// Traduce un [ShopFieldError] al idioma activo; si [error] es `null`
/// devuelve `null` (RF-13, RNF-1).
String? shopFieldErrorText(
  AppLocalizations l10n,
  ShopFieldError? error, {
  int? maxLength,
}) => switch (error) {
  null => null,
  ShopFieldError.required => l10n.adminShopErrorRequired,
  ShopFieldError.invalidPrice => l10n.adminShopErrorInvalidPrice,
  ShopFieldError.invalidCost => l10n.adminShopErrorInvalidCost,
  ShopFieldError.invalidStock => l10n.adminShopErrorInvalidStock,
  ShopFieldError.tooLong => l10n.adminShopErrorTooLong(maxLength ?? 0),
  ShopFieldError.duplicateTagCode => l10n.adminShopErrorDuplicateTagCode,
};

/// Marcador visual para productos sin foto o cuando una imagen de red no
/// puede mostrarse (RF-5, RF-22, RNF-2).
class ShopImagePlaceholder extends StatelessWidget {
  const ShopImagePlaceholder({
    super.key,
    this.width,
    this.height,
    this.borderRadius = 8,
    this.showLabel = false,
  });

  final double? width;
  final double? height;
  final double borderRadius;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final l10n = AppLocalizations.of(context)!;

    return Semantics(
      label: l10n.adminShopNoImageLabel,
      image: true,
      excludeSemantics: true,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: brand.placeholder,
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: brand.hairline),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.checkroom_outlined,
              color: brand.inkMuted,
              size: showLabel ? 28 : 22,
            ),
            if (showLabel) ...[
              const SizedBox(height: 6),
              Text(
                l10n.adminShopNoImageLabel,
                textAlign: TextAlign.center,
                style: AppText.sans(size: 12, color: brand.inkMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Muestra una imagen de producto desde [url] usando el constructor inyectable
/// [shopNetworkImageBuilderProvider], o [ShopImagePlaceholder] si [url] es
/// nula o vacía (RF-5, RF-20, RF-22).
class ShopNetworkImage extends ConsumerWidget {
  const ShopNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = 8,
    this.showPlaceholderLabel = false,
  });

  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double borderRadius;
  final bool showPlaceholderLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trimmed = url?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return ShopImagePlaceholder(
        width: width,
        height: height,
        borderRadius: borderRadius,
        showLabel: showPlaceholderLabel,
      );
    }

    final buildImage = ref.watch(shopNetworkImageBuilderProvider);
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: buildImage(context, trimmed, fit: fit),
      ),
    );
  }
}

enum ShopBadgeTone { neutral, danger, brand }

/// Par de colores con contraste WCAG AA (≥ 4,5:1) para etiquetas de tienda.
({Color background, Color border, Color foreground}) shopBadgeColors(
  BrandColors brand,
  ShopBadgeTone tone,
) => switch (tone) {
  ShopBadgeTone.neutral => (
    background: brand.placeholder,
    border: brand.hairlineStrong,
    foreground: brand.inkStrong,
  ),
  ShopBadgeTone.danger => (
    background: brand.surface,
    border: brand.danger,
    foreground: brand.danger,
  ),
  ShopBadgeTone.brand => (
    background: brand.brand,
    border: brand.brand,
    foreground: brand.onPhoto,
  ),
};

/// Etiqueta compacta con contraste AA para estado de stock, desactivado o
/// portada (RF-5, RF-20, RNF-2).
class ShopBadge extends StatelessWidget {
  const ShopBadge({
    super.key,
    required this.label,
    this.tone = ShopBadgeTone.neutral,
  });

  final String label;
  final ShopBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = shopBadgeColors(context.brand, tone);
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
