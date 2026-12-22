import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/app_theme.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/theme/contrast.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/logic/shop_product_rules.dart';
import 'package:shaddai/features/shop/presentation/shop_widgets.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

Widget _wrapWithApp({
  required Widget child,
  Locale locale = const Locale('es'),
  ThemeMode themeMode = ThemeMode.light,
  Widget Function(BuildContext, String, {BoxFit fit})? imageBuilder,
}) {
  return ProviderScope(
    overrides: [
      if (imageBuilder != null)
        shopNetworkImageBuilderProvider.overrideWithValue(imageBuilder),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('Textos ES y PT de tienda', () {
    test('traduce claves clave, plurales y placeholders en ES y PT', () async {
      final es = await AppLocalizations.delegate.load(const Locale('es'));
      final pt = await AppLocalizations.delegate.load(const Locale('pt'));

      expect(es.adminShopTitle, 'Stock de tienda');
      expect(pt.adminShopTitle, 'Estoque da loja');

      expect(es.adminShopSummaryProducts(1), '1 producto');
      expect(es.adminShopSummaryProducts(3), '3 productos');
      expect(pt.adminShopSummaryUnits(1), '1 unidade');
      expect(pt.adminShopSummaryUnits(5), '5 unidades');
      expect(es.adminShopSummaryOutOfStock(1), '1 agotado');
      expect(es.adminShopSummaryOutOfStock(2), '2 agotados');
      expect(pt.adminShopSummaryOutOfStock(2), '2 esgotados');

      expect(es.adminShopImagesTitle(2, 5), 'Imágenes (2/5)');
      expect(pt.adminShopImagesTitle(2, 5), 'Imagens (2/5)');

      expect(es.adminShopNoImageLabel, 'Sin foto');
      expect(pt.adminShopNoImageLabel, 'Sem foto');
    });

    test('traduce ShopGender en ES y PT', () async {
      final es = await AppLocalizations.delegate.load(const Locale('es'));
      final pt = await AppLocalizations.delegate.load(const Locale('pt'));

      expect(shopGenderLabel(es, ShopGender.female), 'Femenino');
      expect(shopGenderLabel(es, ShopGender.male), 'Masculino');
      expect(shopGenderLabel(es, ShopGender.unisex), 'Unisex');

      expect(shopGenderLabel(pt, ShopGender.female), 'Feminino');
      expect(shopGenderLabel(pt, ShopGender.male), 'Masculino');
      expect(shopGenderLabel(pt, ShopGender.unisex), 'Unissex');
    });

    test('traduce ShopFieldError en ES y PT', () async {
      final es = await AppLocalizations.delegate.load(const Locale('es'));
      final pt = await AppLocalizations.delegate.load(const Locale('pt'));

      expect(shopFieldErrorText(es, null), isNull);
      expect(
        shopFieldErrorText(es, ShopFieldError.required),
        es.adminShopErrorRequired,
      );
      expect(
        shopFieldErrorText(es, ShopFieldError.invalidPrice),
        es.adminShopErrorInvalidPrice,
      );
      expect(
        shopFieldErrorText(es, ShopFieldError.invalidCost),
        es.adminShopErrorInvalidCost,
      );
      expect(
        shopFieldErrorText(es, ShopFieldError.invalidStock),
        es.adminShopErrorInvalidStock,
      );
      expect(
        shopFieldErrorText(es, ShopFieldError.tooLong, maxLength: 40),
        'Como mucho 40 caracteres.',
      );
      expect(
        shopFieldErrorText(es, ShopFieldError.duplicateTagCode),
        es.adminShopErrorDuplicateTagCode,
      );

      expect(
        shopFieldErrorText(pt, ShopFieldError.tooLong, maxLength: 120),
        'No máximo 120 caracteres.',
      );
      expect(
        shopFieldErrorText(pt, ShopFieldError.duplicateTagCode),
        pt.adminShopErrorDuplicateTagCode,
      );
    });
  });

  group('ShopImagePlaceholder y ShopNetworkImage', () {
    testWidgets('muestra el marcador sin foto y su etiqueta accesible', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          child: const ShopImagePlaceholder(
            width: 120,
            height: 120,
            showLabel: true,
          ),
        ),
      );

      expect(find.byType(ShopImagePlaceholder), findsOneWidget);
      expect(find.text('Sin foto'), findsOneWidget);
      expect(find.bySemanticsLabel('Sin foto'), findsOneWidget);
    });

    testWidgets('ShopNetworkImage usa marcador cuando la URL es nula o vacía', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShopNetworkImage(url: null, width: 64, height: 64),
              ShopNetworkImage(url: '   ', width: 64, height: 64),
            ],
          ),
        ),
      );

      expect(find.byType(ShopImagePlaceholder), findsNWidgets(2));
    });

    testWidgets('ShopNetworkImage usa shopNetworkImageBuilderProvider', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithApp(
          imageBuilder: (context, url, {BoxFit fit = BoxFit.cover}) =>
              Text('img:$url', key: const Key('fake-net-img')),
          child: const ShopNetworkImage(
            url: 'https://example.com/vestido.jpg',
            width: 80,
            height: 80,
          ),
        ),
      );

      expect(find.byKey(const Key('fake-net-img')), findsOneWidget);
      expect(find.text('img:https://example.com/vestido.jpg'), findsOneWidget);
      expect(find.byType(ShopImagePlaceholder), findsNothing);
    });

    testWidgets(
      'Image.network por defecto cae al marcador si falla la descarga',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithApp(
            child: const ShopNetworkImage(
              url: 'https://invalid.example.test/missing.jpg',
              width: 80,
              height: 80,
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(find.byType(ShopImagePlaceholder), findsOneWidget);
      },
    );

    testWidgets(
      'Image.network por defecto muestra marcador de carga mientras descarga',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithApp(
            child: const ShopNetworkImage(
              url: 'https://invalid.example.test/loading.jpg',
              width: 80,
              height: 80,
            ),
          ),
        );

        final image = tester.widget<Image>(find.byType(Image));
        expect(image.loadingBuilder, isNotNull);

        final context = tester.element(find.byType(Image));
        const loadedChild = Text('loaded', key: Key('loaded-child'));

        final whileLoading = image.loadingBuilder!(
          context,
          loadedChild,
          const ImageChunkEvent(
            cumulativeBytesLoaded: 50,
            expectedTotalBytes: 100,
          ),
        );
        expect(whileLoading, isA<ShopImagePlaceholder>());

        final whenDone = image.loadingBuilder!(context, loadedChild, null);
        expect(whenDone, same(loadedChild));

        await tester.pumpAndSettle();
      },
    );
  });

  group('ShopBadge y contraste AA', () {
    test('todas las variantes cumplen contraste WCAG AA en claro y oscuro', () {
      for (final brand in [BrandColors.light, BrandColors.dark]) {
        for (final tone in ShopBadgeTone.values) {
          final colors = shopBadgeColors(brand, tone);
          final ratio = contrastRatio(
            colors.foreground.toARGB32(),
            colors.background.toARGB32(),
          );
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: 'Fallo contraste AA para $tone',
          );
        }
      }
    });

    testWidgets('renderiza el texto del badge', (tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          child: const ShopBadge(label: 'Agotado', tone: ShopBadgeTone.danger),
        ),
      );

      expect(find.text('Agotado'), findsOneWidget);
    });
  });
}
