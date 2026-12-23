import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/app_theme.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/theme/contrast.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_rejection.dart';
import 'package:shaddai/features/shop/presentation/shop_invoice_widgets.dart';
import 'package:shaddai/l10n/app_localizations.dart';

void main() {
  testWidgets('etiquetas localizadas en ES y PT', (tester) async {
    for (final locale in const [Locale('es'), Locale('pt')]) {
      late AppLocalizations l10n;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) {
              l10n = AppLocalizations.of(context)!;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(
        shopInvoiceTypeLabel(l10n, ShopInvoiceType.sale),
        l10n.adminShopInvoiceTypeSale,
      );
      expect(
        shopInvoiceTypeLabel(l10n, ShopInvoiceType.exchange),
        l10n.adminShopInvoiceTypeExchange,
      );
      expect(
        shopInvoiceTypeLabel(l10n, ShopInvoiceType.supplierReturn),
        l10n.adminShopInvoiceTypeSupplierReturn,
      );

      expect(
        shopInvoiceStatusLabel(l10n, ShopInvoiceStatus.active),
        l10n.adminShopInvoiceStatusActive,
      );
      expect(
        shopInvoiceStatusLabel(l10n, ShopInvoiceStatus.voided),
        l10n.adminShopInvoiceStatusVoided,
      );

      expect(
        shopPaymentMethodLabel(l10n, ShopPaymentMethod.pix),
        l10n.adminShopPaymentPix,
      );
      expect(
        shopPaymentMethodLabel(l10n, ShopPaymentMethod.cash),
        l10n.adminShopPaymentCash,
      );
      expect(
        shopPaymentMethodLabel(l10n, ShopPaymentMethod.debitCard),
        l10n.adminShopPaymentDebitCard,
      );
      expect(
        shopPaymentMethodLabel(l10n, ShopPaymentMethod.creditCard),
        l10n.adminShopPaymentCreditCard,
      );
    }
  });

  testWidgets('traducción de rechazos del servidor', (tester) async {
    late AppLocalizations l10n;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('es'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            l10n = AppLocalizations.of(context)!;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(
      shopInvoiceRejectionText(
        l10n,
        const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.insufficientStock,
          productName: 'Blusa',
          availableStock: 2,
        ),
      ),
      l10n.adminShopInvoiceErrorInsufficientStock('Blusa', 2),
    );
    expect(
      shopInvoiceRejectionText(
        l10n,
        const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.insufficientStock,
          productName: 'Blusa',
          availableStock: 0,
        ),
        forVoid: true,
      ),
      l10n.adminShopInvoiceErrorVoidInsufficientStock('Blusa', 0),
    );
    expect(
      shopInvoiceRejectionText(
        l10n,
        const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.duplicateTagCode,
          productName: 'Blusa',
          tagCode: 'ETQ-01',
        ),
      ),
      l10n.adminShopInvoiceErrorDuplicateTagCode('Blusa', 'ETQ-01'),
    );
    expect(
      shopInvoiceRejectionText(
        l10n,
        const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.alreadyVoided,
        ),
      ),
      l10n.adminShopInvoiceErrorAlreadyVoided,
    );
  });

  test('badges cumplen contraste WCAG AA en tema claro y oscuro', () {
    for (final brand in [BrandColors.light, BrandColors.dark]) {
      for (final tone in ShopInvoiceBadgeTone.values) {
        final colors = shopInvoiceBadgeColors(brand, tone);
        expect(
          contrastRatio(
            colors.foreground.toARGB32(),
            colors.background.toARGB32(),
          ),
          greaterThanOrEqualTo(4.5),
          reason: 'Contraste insuficiente para $tone',
        );
      }
    }
  });

  testWidgets('ShopInvoiceBadge renderiza etiqueta', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ShopInvoiceBadge(
            label: 'Venta',
            tone: ShopInvoiceBadgeTone.brand,
          ),
        ),
      ),
    );

    expect(find.text('Venta'), findsOneWidget);
  });
}
