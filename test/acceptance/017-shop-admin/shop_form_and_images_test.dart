// Spec 017 — Crear y editar productos, validaciones, progreso, recuperación
// de errores y gestión de imágenes (CA-9 a CA-16).
import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_picker.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/pump_web_app.dart';

final _t0 = DateTime.utc(2026, 11, 10, 14, 0);

/// PNG 1×1 transparente válido para que `Image.memory` decodifique sin error.
final _validPngBytes = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, //
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, //
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

PendingShopImage _validImage(String name, {String mimeType = 'image/png'}) =>
    PendingShopImage(fileName: name, mimeType: mimeType, bytes: _validPngBytes);

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 9990,
  int? costCents,
  String size = 'M',
  String color = 'Negro',
  ShopGender gender = ShopGender.female,
  String category = 'Blusas',
  int stock = 3,
  String? supplier,
  String? notes,
  List<ShopProductImage> images = const [],
  bool isActive = true,
}) => ShopProductModel(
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
  createdAt: _t0,
  updatedAt: _t0,
);

/// Selector que devuelve todos los archivos configurados aunque superen `limit`,
/// como ocurre con `<input type="file" multiple>` en Web (RF-18).
class _UnlimitedFakeShopImagePicker implements ShopImagePicker {
  _UnlimitedFakeShopImagePicker({this.galleryResult = const []});

  List<PendingShopImage> galleryResult;

  @override
  Future<List<PendingShopImage>> pickFromGallery({required int limit}) async =>
      List.of(galleryResult);

  @override
  Future<PendingShopImage?> pickFromCamera() async => null;
}

Future<void> _enterKey(WidgetTester tester, String key, String value) async {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

Future<void> _triggerAddImages(WidgetTester tester) async {
  await _tapKey(tester, 'shop-form-add-image');
  // En Android/iOS puede abrirse un selector entre galería y cámara.
  final galleryOption = find.byKey(const ValueKey('shop-pick-gallery'));
  if (galleryOption.evaluate().isNotEmpty) {
    await tester.ensureVisible(galleryOption);
    await tester.pump();
    await tester.tap(galleryOption);
    await settleWeb(tester);
  }
}

Future<void> _fillValidProductForm(
  WidgetTester tester, {
  String name = 'Vestido Midi',
  String tagCode = 'ETQ-101',
  String category = 'Vestidos',
  String size = 'M',
  String color = 'Terracota',
  String genderKey = 'shop-field-gender-female',
  String price = '149,90',
  String stock = '0',
  String? cost,
  String? supplier,
  String? notes,
}) async {
  await _enterKey(tester, 'shop-field-name', name);
  await _enterKey(tester, 'shop-field-tagCode', tagCode);
  await _enterKey(tester, 'shop-field-category', category);
  await _enterKey(tester, 'shop-field-size', size);
  await _enterKey(tester, 'shop-field-color', color);
  await _tapKey(tester, genderKey);
  await _enterKey(tester, 'shop-field-price', price);
  await _enterKey(tester, 'shop-field-stock', stock);
  if (cost != null) {
    await _enterKey(tester, 'shop-field-cost', cost);
  }
  if (supplier != null) {
    await _enterKey(tester, 'shop-field-supplier', supplier);
  }
  if (notes != null) {
    await _enterKey(tester, 'shop-field-notes', notes);
  }
}

void main() {
  group('CA-9 a CA-12 (RF-11 a RF-14, RF-16): Crear, editar y validar', () {
    testWidgets(
      'CA-9 (RF-11, RF-14, RF-16): crea producto con stock 0, precio con '
      'coma y campos opcionales, regresa a la lista y lo muestra',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-add-product');
        expect(webLocation(tester).path, '/admin/shop/new');

        await _fillValidProductForm(
          tester,
          name: 'Vestido Seda',
          tagCode: 'ETQ-900',
          category: 'Vestidos',
          size: 'P',
          color: 'Champagne',
          price: '149,90',
          stock: '0',
          cost: '75,50',
          supplier: 'Atelier Sul',
          notes: 'Edición limitada',
        );

        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, hasLength(1));
        final saved = shopRepo.currentProducts.single;
        expect(saved.name, 'Vestido Seda');
        expect(saved.tagCode, 'ETQ-900');
        expect(saved.priceCents, 14990);
        expect(saved.costCents, 7550);
        expect(saved.stock, 0);
        expect(saved.size, 'P');
        expect(saved.color, 'Champagne');
        expect(saved.gender, ShopGender.female);
        expect(saved.category, 'Vestidos');
        expect(saved.supplier, 'Atelier Sul');
        expect(saved.notes, 'Edición limitada');
        expect(saved.isActive, isTrue);

        expect(webLocation(tester).path, '/admin/shop');
        expect(
          find.byKey(ValueKey('shop-product-${saved.id}')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'CA-10 (RF-12): impide crear un producto activo con código duplicado '
      'ignorando espacios y mayúsculas',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', name: 'Blusa Existente', tagCode: 'ETQ-100'),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Otra Blusa',
          tagCode: ' etq-100 ',
          price: '99,90',
          stock: '2',
        );

        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, hasLength(1));
        expect(webLocation(tester).path, '/admin/shop/new');
      },
    );

    testWidgets(
      'CA-10 (RF-12): impide editar otro producto activo asignándole un '
      'código ya en uso',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', name: 'Blusa Uno', tagCode: 'ETQ-100'),
            _product(id: 'p2', name: 'Blusa Dos', tagCode: 'ETQ-200'),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p2/edit',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _enterKey(tester, 'shop-field-tagCode', ' etq-100 ');
        await _tapKey(tester, 'shop-form-save');

        final p2 = shopRepo.currentProducts.firstWhere((p) => p.id == 'p2');
        expect(p2.tagCode, 'ETQ-200');
        expect(webLocation(tester).path, '/admin/shop/p2/edit');
      },
    );

    testWidgets(
      'CA-11 (RF-12): editar un producto manteniendo su propio código guarda '
      'los cambios sin reportar duplicado',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Uno',
              tagCode: 'ETQ-100',
              priceCents: 9990,
              stock: 3,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1/edit',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _enterKey(tester, 'shop-field-price', '199,90');
        await _enterKey(tester, 'shop-field-stock', '7');
        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, hasLength(1));
        final updated = shopRepo.currentProducts.single;
        expect(updated.tagCode, 'ETQ-100');
        expect(updated.priceCents, 19990);
        expect(updated.stock, 7);
        expect(webLocation(tester).path, '/admin/shop/p1');
      },
    );

    testWidgets(
      'CA-12 (RF-13): impide guardar cuando hay campos vacíos o precios/stock '
      'inválidos',
      (tester) async {
        final shopRepo = FakeShopProductRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        // Intento 1: todo vacío.
        await _tapKey(tester, 'shop-form-save');
        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop/new');

        // Intento 2: precio 0, costo negativo, stock negativo.
        await _fillValidProductForm(
          tester,
          price: '0',
          cost: '-10',
          stock: '-1',
        );
        await _tapKey(tester, 'shop-form-save');
        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop/new');

        // Intento 3: formato decimal inválido y stock no entero.
        await _enterKey(tester, 'shop-field-price', '10,999');
        await _enterKey(tester, 'shop-field-cost', '15,999');
        await _enterKey(tester, 'shop-field-stock', '2.5');
        await _tapKey(tester, 'shop-form-save');
        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop/new');
      },
    );
  });

  group('CA-13 (RF-15, RF-17): Progreso, bloqueo de envíos y recuperación '
      'de fallos', () {
    testWidgets(
      'CA-13 (RF-15): mientras se guarda muestra progreso y deshabilita el '
      'botón para impedir duplicados',
      (tester) async {
        final saveGate = Completer<void>();
        final shopRepo = FakeShopProductRepository()..saveCompleter = saveGate;

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Camisa Progreso',
          tagCode: 'ETQ-PROG',
          price: '120,00',
          stock: '2',
        );

        final saveFinder = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveFinder);
        await tester.pump();
        await tester.tap(saveFinder);
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Segundo toque mientras guarda no debe crear un duplicado.
        await tester.tap(saveFinder, warnIfMissed: false);
        await tester.pump();

        saveGate.complete();
        await settleWeb(tester);

        expect(shopRepo.currentProducts, hasLength(1));
        expect(webLocation(tester).path, '/admin/shop');
      },
    );

    testWidgets(
      'CA-13 (RF-17): si falla guardar conserva el formulario, limpia las '
      'imágenes recién subidas, no expone el error técnico y permite reintentar',
      (tester) async {
        const rawError = 'RAW_SAVE_FAILURE_503';
        final shopRepo = FakeShopProductRepository()
          ..saveError = Exception(rawError);
        final imageRepo = FakeShopImageRepository();
        final picker = FakeShopImagePicker(
          galleryResult: [_validImage('foto1.png')],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          shopImagePicker: picker,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Vestido Persistente',
          tagCode: 'ETQ-503',
          price: '180,00',
          stock: '4',
        );
        await _triggerAddImages(tester);
        expect(find.byKey(const ValueKey('shop-form-image-0')), findsOneWidget);

        await _tapKey(tester, 'shop-form-save');

        // Permanece en el formulario con todos los valores y sin error crudo.
        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop/new');
        expect(find.textContaining(rawError), findsNothing);
        expect(find.text('Vestido Persistente'), findsOneWidget);
        expect(find.text('ETQ-503'), findsOneWidget);
        expect(find.text('180,00'), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-0')), findsOneWidget);

        // La imagen recién subida en el intento fallido fue limpiada.
        expect(imageRepo.uploaded, hasLength(1));
        expect(
          imageRepo.deletedPaths,
          contains(imageRepo.uploaded.single.result.path),
        );

        // Reintentar tras resolverse el fallo funciona.
        shopRepo.saveError = null;
        await _tapKey(tester, 'shop-form-save');
        expect(shopRepo.currentProducts, hasLength(1));
        expect(shopRepo.currentProducts.single.name, 'Vestido Persistente');
        expect(webLocation(tester).path, '/admin/shop');
      },
    );

    testWidgets(
      'CA-13 (RF-17): si falla la subida de una segunda imagen limpia la '
      'primera, no guarda el producto y conserva el formulario',
      (tester) async {
        final shopRepo = FakeShopProductRepository();
        final imageRepo = FakeShopImageRepository()..failUploadAtIndex = 1;
        final picker = FakeShopImagePicker(
          galleryResult: [_validImage('a.png'), _validImage('b.png')],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          shopImagePicker: picker,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Chaqueta Denim',
          tagCode: 'ETQ-IMG-ERR',
          price: '210,00',
          stock: '2',
        );
        await _triggerAddImages(tester);

        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop/new');
        expect(find.text('Chaqueta Denim'), findsOneWidget);
        expect(imageRepo.uploaded, hasLength(1));
        expect(
          imageRepo.deletedPaths,
          contains(imageRepo.uploaded.single.result.path),
        );
      },
    );

    testWidgets(
      'CA-13 (RF-17): si el producto fue eliminado en otro dispositivo '
      'mientras se editaba, avisa y vuelve a la lista sin recrearlo',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Borrada', tagCode: 'B-1')],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1/edit',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        // Otro dispositivo elimina el producto mientras está abierto en edición.
        shopRepo.emit(const []);
        await settleWeb(tester);

        await _enterKey(tester, 'shop-field-name', 'Blusa Editada');
        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, isEmpty);
        expect(webLocation(tester).path, '/admin/shop');
      },
    );
  });

  group('CA-14 a CA-16 (RF-18 a RF-21): Imágenes del producto', () {
    testWidgets(
      'CA-14 (RF-18, RF-20): añade hasta 5 imágenes, cambia portada, quita '
      'la portada promoviendo la siguiente y bloquea superar 5',
      (tester) async {
        final shopRepo = FakeShopProductRepository();
        final imageRepo = FakeShopImageRepository();
        final picker = _UnlimitedFakeShopImagePicker(
          galleryResult: [
            _validImage('foto1.png'),
            _validImage('foto2.png'),
            _validImage('foto3.png'),
          ],
        );

        await pumpMobileApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          shopImagePicker: picker,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Vestido Galería',
          tagCode: 'ETQ-GAL',
          price: '250,00',
          stock: '3',
        );

        // Añade 3 imágenes.
        await _triggerAddImages(tester);
        expect(find.byKey(const ValueKey('shop-form-image-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-2')), findsOneWidget);

        // Selecciona 4 archivos más: solo deben añadirse 2 hasta llegar a 5.
        picker.galleryResult = [
          _validImage('foto4.png'),
          _validImage('foto5.png'),
          _validImage('foto6.png'),
          _validImage('foto7.png'),
        ];
        await _triggerAddImages(tester);
        expect(find.byKey(const ValueKey('shop-form-image-4')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-5')), findsNothing);

        // Al llegar a 5, intentar añadir una sexta no debe aumentar el conteo.
        picker.galleryResult = [_validImage('foto8.png')];
        final addBtn = find.byKey(const ValueKey('shop-form-add-image'));
        if (addBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(addBtn);
          await tester.pump();
          await tester.tap(addBtn, warnIfMissed: false);
          await settleWeb(tester);
        }
        expect(find.byKey(const ValueKey('shop-form-image-5')), findsNothing);

        // Quita la portada actual (índice 0, foto1.png) -> foto2.png pasa a
        // ser la nueva portada y quedan 4 imágenes: [2, 3, 4, 5].
        await _tapKey(tester, 'shop-form-remove-image-0');
        expect(find.byKey(const ValueKey('shop-form-image-3')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-4')), findsNothing);

        // Marca la imagen en índice 1 (foto3.png) como portada -> foto3.png
        // queda primera.
        await _tapKey(tester, 'shop-form-make-cover-1');

        await _tapKey(tester, 'shop-form-save');

        expect(shopRepo.currentProducts, hasLength(1));
        final saved = shopRepo.currentProducts.single;
        expect(saved.images, hasLength(4));
        expect(saved.images.first.path, contains('foto3.png'));
        expect(
          saved.images.any((img) => img.path.contains('foto1.png')),
          isFalse,
        );
        expect(saved.coverUrl, saved.images.first.url);
      },
    );

    testWidgets(
      'CA-15 (RF-19): rechaza formato no admitido y archivo > 5 MB sin '
      'perder las imágenes válidas ni los campos del formulario',
      (tester) async {
        final shopRepo = FakeShopProductRepository();
        final picker = FakeShopImagePicker(
          galleryResult: [
            _validImage('valida.png'),
            PendingShopImage(
              fileName: 'manual.pdf',
              mimeType: 'application/pdf',
              bytes: Uint8List(64),
            ),
            PendingShopImage(
              fileName: 'enorme.jpg',
              mimeType: 'image/jpeg',
              bytes: Uint8List(5 * 1024 * 1024 + 1),
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImagePicker: picker,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _fillValidProductForm(
          tester,
          name: 'Blusa Validada',
          tagCode: 'ETQ-VAL',
          price: '95,00',
          stock: '1',
        );

        await _triggerAddImages(tester);

        // Solo se conservó la imagen válida y el formulario sigue intacto.
        expect(find.byKey(const ValueKey('shop-form-image-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-1')), findsNothing);
        expect(find.text('Blusa Validada'), findsOneWidget);
        expect(find.text('ETQ-VAL'), findsOneWidget);
      },
    );

    testWidgets(
      'CA-16 (RF-21): al quitar una imagen guardada en edición la elimina '
      'del almacenamiento al guardar',
      (tester) async {
        const img1 = ShopProductImage(
          url: 'https://fake.storage/p1/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        const img2 = ShopProductImage(
          url: 'https://fake.storage/p1/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        );
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Dos Fotos',
              tagCode: 'ETQ-2F',
              images: const [img1, img2],
            ),
          ],
        );
        final imageRepo = FakeShopImageRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1/edit',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-form-remove-image-1');
        await _tapKey(tester, 'shop-form-save');

        final updated = shopRepo.currentProducts.single;
        expect(updated.images, hasLength(1));
        expect(updated.images.single.path, img1.path);
        expect(imageRepo.deletedPaths, [img2.path]);
        expect(webLocation(tester).path, '/admin/shop/p1');
      },
    );

    testWidgets(
      'CA-16 (RF-21): si falla la limpieza de la imagen huérfana tras '
      'guardar, el producto queda actualizado y el fallo se registra '
      'internamente',
      (tester) async {
        const img1 = ShopProductImage(
          url: 'https://fake.storage/p1/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        const img2 = ShopProductImage(
          url: 'https://fake.storage/p1/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        );
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Cleanup',
              tagCode: 'ETQ-CLN',
              images: const [img1, img2],
            ),
          ],
        );
        final imageRepo = FakeShopImageRepository()
          ..deleteError = Exception('storage-delete-timeout');

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1/edit',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-form-remove-image-1');
        await _tapKey(tester, 'shop-form-save');

        final updated = shopRepo.currentProducts.single;
        expect(updated.images, hasLength(1));
        expect(updated.images.single.path, img1.path);
        expect(webLocation(tester).path, '/admin/shop/p1');
        expect(reporter.records, isNotEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
