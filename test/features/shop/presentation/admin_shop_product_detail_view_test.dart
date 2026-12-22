import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_product_detail_view.dart';
import 'package:shaddai/features/shop/presentation/shop_widgets.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../../helpers/fake_error_reporter.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/pump_app.dart';

ShopProductModel _product({
  String id = 'p1',
  String name = 'Vestido Midi',
  String tagCode = 'VST-01',
  int priceCents = 18990,
  int? costCents = 9500,
  String size = 'M',
  String color = 'Verde',
  ShopGender gender = ShopGender.female,
  String category = 'Vestidos',
  int stock = 4,
  String? supplier = 'Atelier Sul',
  String? notes = 'Tela fresca',
  List<ShopProductImage> images = const [],
  bool isActive = true,
  bool hasInvoices = false,
  DateTime? createdAt,
  DateTime? updatedAt,
}) {
  return ShopProductModel(
    id: id,
    name: name,
    tagCode: tagCode,
    priceCents: priceCents,
    costCents: costCents,
    size: size,
    color: color,
    gender: gender,
    category: category,
    stock: stock,
    supplier: supplier,
    notes: notes,
    images: images,
    isActive: isActive,
    hasInvoices: hasInvoices,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 10, 14, 0),
    updatedAt: updatedAt ?? DateTime.utc(2026, 12, 11, 16, 30),
  );
}

GoRouter _detailTestRouter({String initialId = 'p1'}) => GoRouter(
  initialLocation: '/admin/shop/$initialId',
  routes: [
    GoRoute(
      path: '/admin/shop',
      builder: (context, state) =>
          const Scaffold(body: Text('route-shop-list')),
    ),
    GoRoute(
      path: '/admin/shop/:id',
      builder: (context, state) =>
          AdminShopProductDetailView(productId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/admin/shop/:id/edit',
      builder: (context, state) =>
          Scaffold(body: Text('route-edit-${state.pathParameters['id']}')),
    ),
  ],
);

class _SlowDeleteImageRepository extends FakeShopImageRepository {
  final completer = Completer<void>();

  @override
  Future<void> deleteByPath(String path) async {
    deletedPaths.add(path);
    await completer.future;
  }
}

void main() {
  group('AdminShopProductDetailView (T8)', () {
    testWidgets(
      'muestra galería navegable, atributos completos y fechas en hora del salón',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
                ShopProductImage(
                  url: 'https://fake.storage/p1/1.jpg',
                  path: 'shopProducts/p1/1.jpg',
                ),
              ],
              // 2026-12-10 01:30 UTC -> 2026-12-09 22:30 en Curitiba (UTC-3).
              createdAt: DateTime.utc(2026, 12, 10, 1, 30),
              updatedAt: DateTime.utc(2026, 12, 12, 15, 45),
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(find.text('Vestido Midi'), findsOneWidget);
        expect(find.textContaining('VST-01'), findsOneWidget);
        expect(find.textContaining('R\$ 189,90'), findsOneWidget);
        expect(find.textContaining('R\$ 95'), findsOneWidget);
        expect(find.textContaining('Vestidos'), findsOneWidget);
        expect(find.textContaining('Verde'), findsOneWidget);
        expect(find.textContaining('Femenino'), findsOneWidget);
        expect(find.textContaining('Atelier Sul'), findsOneWidget);
        expect(find.textContaining('Tela fresca'), findsOneWidget);

        // Hora del salón (UTC-3): 01:30 UTC del 10/12 -> 22:30 del 9/12.
        expect(find.textContaining('22:30'), findsOneWidget);
        expect(find.textContaining('12:45'), findsOneWidget);

        // Galería navegable.
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-gallery-next')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-gallery-prev')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('shop-gallery-next')));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('shop-gallery-prev')));
        await tester.pumpAndSettle();
        expect(find.text('1 / 2'), findsOneWidget);

        // Navega a editar.
        await tester.ensureVisible(
          find.byKey(const ValueKey('shop-detail-edit')),
        );
        await tester.tap(find.byKey(const ValueKey('shop-detail-edit')));
        await tester.pumpAndSettle();
        expect(find.text('route-edit-p1'), findsOneWidget);
      },
    );

    testWidgets('muestra marcador cuando no tiene imágenes y marca Agotado', (
      tester,
    ) async {
      final repo = FakeShopProductRepository(
        initial: [
          _product(
            stock: 0,
            costCents: null,
            supplier: null,
            notes: null,
            images: const [],
          ),
        ],
      );

      await pumpApp(
        tester,
        router: _detailTestRouter(),
        shopProductRepository: repo,
      );
      await tester.pumpAndSettle();

      expect(find.byType(ShopImagePlaceholder), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-gallery-next')), findsNothing);
      expect(find.byKey(const ValueKey('shop-gallery-prev')), findsNothing);
      expect(find.text('Agotado'), findsOneWidget);
    });

    testWidgets(
      'muestra error legible y permite reintentar cuando falla carga',
      (tester) async {
        final repo = FakeShopProductRepository();
        repo.loadError = Exception('RAW_DETAIL_ERR');

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-retry')), findsOneWidget);
        expect(find.textContaining('RAW_DETAIL_ERR'), findsNothing);

        repo.loadError = null;
        repo.emit([_product()]);
        await tester.tap(find.byKey(const ValueKey('shop-retry')));
        await tester.pumpAndSettle();

        expect(find.text('Vestido Midi'), findsOneWidget);
      },
    );

    testWidgets('muestra aviso cuando el producto no existe', (tester) async {
      final repo = FakeShopProductRepository(initial: const []);

      await pumpApp(
        tester,
        router: _detailTestRouter(initialId: 'missing'),
        shopProductRepository: repo,
      );
      await tester.pumpAndSettle();

      expect(find.text('Este producto ya no existe.'), findsOneWidget);
    });

    testWidgets(
      'desactivar pide confirmación, cancela sin cambios y confirma desactivando',
      (tester) async {
        final repo = FakeShopProductRepository(initial: [_product()]);

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('shop-detail-deactivate')),
        );
        await tester.tap(find.byKey(const ValueKey('shop-detail-deactivate')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('shop-deactivate-dialog')),
          findsOneWidget,
        );
        expect(find.textContaining('VST-01'), findsWidgets);

        await tester.tap(find.byKey(const ValueKey('shop-dialog-cancel')));
        await tester.pumpAndSettle();

        expect(repo.currentProducts.single.isActive, isTrue);

        await tester.tap(find.byKey(const ValueKey('shop-detail-deactivate')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shop-deactivate-confirm')));
        await tester.pumpAndSettle();

        expect(repo.currentProducts.single.isActive, isFalse);
        expect(
          find.byKey(const ValueKey('shop-detail-reactivate')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'reactivar directo funciona si el código está libre y bloquea si hay conflicto',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', tagCode: 'VST-01', isActive: false),
            _product(id: 'p2', tagCode: 'vst-01', isActive: true),
          ],
        );

        await pumpApp(
          tester,
          router: _detailTestRouter(initialId: 'p1'),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('shop-detail-reactivate')),
        );
        await tester.tap(find.byKey(const ValueKey('shop-detail-reactivate')));
        await tester.pumpAndSettle();

        expect(
          repo.currentProducts.firstWhere((p) => p.id == 'p1').isActive,
          isFalse,
        );
        expect(
          find.textContaining('Ya existe un producto activo'),
          findsOneWidget,
        );

        // Ahora el otro producto se desactiva y el código queda libre.
        await repo.setActive('p2', isActive: false);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('shop-detail-reactivate')));
        await tester.pumpAndSettle();

        expect(
          repo.currentProducts.firstWhere((p) => p.id == 'p1').isActive,
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'eliminar pide confirmación, cancela sin borrar y al confirmar borra producto e imágenes',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
              ],
            ),
          ],
        );
        final imageRepo = FakeShopImageRepository();

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
          shopImageRepository: imageRepo,
        );
        await tester.pumpAndSettle();

        final deleteButton = find.byKey(const ValueKey('shop-detail-delete'));
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('shop-delete-dialog')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('shop-dialog-cancel')));
        await tester.pumpAndSettle();

        expect(repo.currentProducts, hasLength(1));
        expect(imageRepo.deletedPaths, isEmpty);

        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shop-delete-confirm')));
        await tester.pumpAndSettle();

        expect(repo.currentProducts, isEmpty);
        expect(imageRepo.deletedPaths, ['shopProducts/p1/0.jpg']);
        expect(find.text('route-shop-list'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra progreso mientras ejecuta acción y avisa si falla o ya no existe',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [_product(isActive: false)],
        );
        repo.actionCompleter = Completer<void>();

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('shop-detail-reactivate')),
        );
        await tester.tap(find.byKey(const ValueKey('shop-detail-reactivate')));
        await tester.pump();

        final reactivateBtn = tester.widget<ButtonStyleButton>(
          find.byKey(const ValueKey('shop-detail-reactivate')),
        );
        expect(reactivateBtn.enabled, isFalse);

        repo.actionCompleter!.completeError(Exception('NET_FAIL'));
        await tester.pumpAndSettle();

        expect(
          find.text('No se pudo completar la acción. Inténtalo de nuevo.'),
          findsOneWidget,
        );

        // Si fue eliminado externamente al intentar reactivar, vuelve a la lista.
        repo.actionCompleter = null;
        repo.setActiveError = const ShopProductNotFoundException();
        await tester.tap(find.byKey(const ValueKey('shop-detail-reactivate')));
        await tester.pumpAndSettle();

        expect(find.text('route-shop-list'), findsOneWidget);
      },
    );

    testWidgets(
      'es utilizable al 200 % de texto en 320 px de ancho sin desbordes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final repo = FakeShopProductRepository(
          initial: [
            _product(
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
                ShopProductImage(
                  url: 'https://fake.storage/p1/1.jpg',
                  path: 'shopProducts/p1/1.jpg',
                ),
              ],
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'cumple contraste WCAG AA y áreas táctiles >= 48 px en claro y oscuro',
      (tester) async {
        for (final brightness in [Brightness.light, Brightness.dark]) {
          final handle = tester.ensureSemantics();
          final repo = FakeShopProductRepository(initial: [_product(stock: 0)]);

          await pumpApp(
            tester,
            router: _detailTestRouter(),
            stored: {'theme': brightness == Brightness.dark ? 'dark' : 'light'},
            shopProductRepository: repo,
          );
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

          for (final key in [
            'shop-detail-edit',
            'shop-detail-deactivate',
            'shop-detail-delete',
          ]) {
            final size = tester.getSize(find.byKey(ValueKey(key)));
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
          }

          handle.dispose();
        }
      },
    );

    testWidgets(
      'no muestra aviso de producto inexistente mientras _busy borra imágenes tras eliminar el documento',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
              ],
            ),
          ],
        );
        final imageRepo = _SlowDeleteImageRepository();

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
          shopImageRepository: imageRepo,
        );
        await tester.pumpAndSettle();

        final deleteButton = find.byKey(const ValueKey('shop-detail-delete'));
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shop-delete-confirm')));
        // El documento ya se borró (stream emite null), pero deleteByPaths sigue en curso.
        await tester.pump();
        await tester.pump();

        final l10n = await AppLocalizations.delegate.load(const Locale('es'));
        expect(find.text(l10n.adminShopNotFound), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        imageRepo.completer.complete();
        await tester.pumpAndSettle();
        expect(find.text('route-shop-list'), findsOneWidget);
      },
    );

    testWidgets(
      'producto activo con hasInvoices oculta Eliminar, conserva Editar y Desactivar y muestra nota',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [_product(isActive: true, hasInvoices: true)],
        );

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(find.byKey(const ValueKey('shop-detail-edit')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-has-invoices-note')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'producto desactivado con hasInvoices oculta Eliminar, conserva Reactivar y muestra nota',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [_product(isActive: false, hasInvoices: true)],
        );

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(find.byKey(const ValueKey('shop-detail-edit')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-detail-reactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-has-invoices-note')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'concurrencia: si delete lanza ShopProductInUseException, avisa al usuario sin navegar ni reportar error',
      (tester) async {
        final reporter = FakeErrorReporter();
        final repo = FakeShopProductRepository(
          initial: [_product(hasInvoices: false)],
        )..inUseError = const ShopProductInUseException();

        await pumpApp(
          tester,
          router: _detailTestRouter(),
          errorReporter: reporter,
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        final deleteButton = find.byKey(const ValueKey('shop-detail-delete'));
        await tester.ensureVisible(deleteButton);
        await tester.tap(deleteButton);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shop-delete-confirm')));
        await tester.pumpAndSettle();

        final l10n = await AppLocalizations.delegate.load(const Locale('es'));
        expect(
          find.text(l10n.adminShopDeleteInUseError),
          findsAtLeastNWidgets(1),
        );
        expect(find.text('route-shop-list'), findsNothing);
        expect(repo.currentProducts, hasLength(1));
        expect(reporter.records, isEmpty);
      },
    );
  });
}
