import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/error_reporting.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../data/repositories/shop_image_picker.dart';
import '../../../data/repositories/shop_image_repository.dart';
import '../../../data/repositories/shop_product_repository.dart';
import '../../booking/providers/booking_provider.dart';
import '../logic/shop_catalog_logic.dart';
import '../logic/shop_product_rules.dart';
import '../presentation/shop_widgets.dart';

/// Repositorio de productos de tienda en Firestore.
final shopProductRepositoryProvider = Provider<ShopProductRepository>(
  (ref) => ShopProductRepository(),
);

/// Repositorio de imágenes de tienda en Firebase Storage.
final shopImageRepositoryProvider = Provider<ShopImageRepository>(
  (ref) => ShopImageRepository(),
);

/// Selector de imágenes desde galería/cámara/archivos.
final shopImagePickerProvider = Provider<ShopImagePicker>(
  (ref) => DeviceShopImagePicker(),
);

/// Constructor inyectable para renderizar imágenes de red (permite fakes sin
/// tráfico HTTP en los tests de pantalla y aceptación).
final shopNetworkImageBuilderProvider =
    Provider<Widget Function(BuildContext context, String url, {BoxFit fit})>(
      (ref) =>
          (context, url, {BoxFit fit = BoxFit.cover}) => Image.network(
            url,
            fit: fit,
            loadingBuilder: (context, child, loadingProgress) =>
                loadingProgress == null ? child : const ShopImagePlaceholder(),
            errorBuilder: (_, _, _) => const ShopImagePlaceholder(),
          ),
    );

/// Todos los productos de la tienda en tiempo real (activos y desactivados).
final shopProductsStreamProvider = StreamProvider<List<ShopProductModel>>(
  (ref) => ref.watch(shopProductRepositoryProvider).watchAll(),
  retry: (_, _) => null,
);

/// Un producto concreto en tiempo real, o `null` si no existe.
final shopProductByIdProvider =
    StreamProvider.family<ShopProductModel?, String>(
      (ref, id) => ref.watch(shopProductRepositoryProvider).watchById(id),
    );

/// Estado de búsqueda y filtros de la lista de stock de tienda.
class ShopCatalogFilterController extends Notifier<ShopCatalogFilter> {
  @override
  ShopCatalogFilter build() => const ShopCatalogFilter();

  void setQuery(String query) => state = state.copyWith(query: query);

  void setGender(ShopGender? gender) =>
      state = state.copyWith(gender: () => gender);

  void setAvailability(ShopAvailabilityFilter availability) =>
      state = state.copyWith(availability: availability);

  void setStatus(ShopStatusFilter status) =>
      state = state.copyWith(status: status);

  void reset() => state = const ShopCatalogFilter();
}

final shopCatalogFilterProvider =
    NotifierProvider<ShopCatalogFilterController, ShopCatalogFilter>(
      ShopCatalogFilterController.new,
    );

/// Resumen del inventario activo (productos activos, unidades y agotados).
final shopInventorySummaryProvider = Provider<ShopInventorySummary>((ref) {
  final products = ref.watch(shopProductsStreamProvider).value ?? const [];
  return summarizeActiveInventory(products);
});

/// Productos filtrados y ordenados según [shopCatalogFilterProvider].
final filteredShopProductsProvider =
    Provider<AsyncValue<List<ShopProductModel>>>((ref) {
      final productsAsync = ref.watch(shopProductsStreamProvider);
      final filter = ref.watch(shopCatalogFilterProvider);
      return productsAsync.whenData(
        (products) => filterAndSortShopProducts(products, filter),
      );
    });

/// Elemento de imagen en el formulario: ya subida o pendiente de subir.
sealed class ShopImageInput {
  const ShopImageInput();
}

final class ExistingShopImage extends ShopImageInput {
  const ExistingShopImage(this.image);

  final ShopProductImage image;
}

final class NewShopImage extends ShopImageInput {
  const NewShopImage(this.pending);

  final PendingShopImage pending;
}

/// Resultado de una operación de escritura sobre un producto de tienda.
enum ShopActionStatus { ok, duplicateTagCode, notFound, inUse, failed }

class ShopActionResult {
  const ShopActionResult._({required this.status, this.productId});

  const ShopActionResult.ok(String productId)
    : this._(status: ShopActionStatus.ok, productId: productId);

  const ShopActionResult.duplicateTagCode()
    : this._(status: ShopActionStatus.duplicateTagCode);

  const ShopActionResult.notFound() : this._(status: ShopActionStatus.notFound);

  const ShopActionResult.inUse() : this._(status: ShopActionStatus.inUse);

  const ShopActionResult.failed() : this._(status: ShopActionStatus.failed);

  final ShopActionStatus status;
  final String? productId;

  bool get isOk => status == ShopActionStatus.ok;
  bool get isDuplicateTagCode => status == ShopActionStatus.duplicateTagCode;
  bool get isNotFound => status == ShopActionStatus.notFound;
  bool get isInUse => status == ShopActionStatus.inUse;
  bool get isFailed => status == ShopActionStatus.failed;
}

/// Controlador de acciones CRUD y ciclo de vida de productos de tienda
/// (spec 017, plan § 4 y § 9.4).
class ShopProductActions {
  ShopProductActions(this._ref, {String Function()? newId})
    : _newId = newId ?? const Uuid().v4;

  final Ref _ref;
  final String Function() _newId;

  /// Crea o actualiza un producto subiendo sus nuevas imágenes primero,
  /// haciendo rollback best-effort si falla la subida o Firestore, y limpiando
  /// las imágenes quitadas solo tras confirmar el guardado (RF-12, RF-15 a
  /// RF-17, RF-21).
  Future<ShopActionResult> saveProduct({
    String? productId,
    required ValidatedShopProductData data,
    required bool isEditing,
    List<ShopImageInput> orderedImages = const [],
    List<String> removedExistingPaths = const [],
    DateTime? existingCreatedAt,
    DateTime? now,
  }) async {
    final id = productId ?? _newId();
    final timestamp = now ?? _ref.read(clockProvider)();
    final createdAt = existingCreatedAt ?? timestamp;
    final imageRepo = _ref.read(shopImageRepositoryProvider);
    final productRepo = _ref.read(shopProductRepositoryProvider);

    final uploadedPaths = <String>[];
    final finalImages = <ShopProductImage>[];

    for (final item in orderedImages) {
      switch (item) {
        case ExistingShopImage(:final image):
          finalImages.add(image);
        case NewShopImage(:final pending):
          try {
            final uploaded = await imageRepo.upload(
              productId: id,
              image: pending,
            );
            uploadedPaths.add(uploaded.path);
            finalImages.add(uploaded);
          } catch (error, stack) {
            await _cleanupUploadedPaths(uploadedPaths);
            _ref
                .read(errorReporterProvider)
                .record(
                  error,
                  stack,
                  reason: 'No se pudo subir la imagen del producto',
                );
            return const ShopActionResult.failed();
          }
      }
    }

    final product = ShopProductModel(
      id: id,
      name: data.name,
      tagCode: data.tagCode,
      priceCents: data.priceCents,
      costCents: data.costCents,
      size: data.size,
      color: data.color,
      gender: data.gender,
      category: data.category,
      stock: data.stock,
      supplier: data.supplier,
      notes: data.notes,
      images: finalImages,
      isActive: data.isActive,
      createdAt: createdAt,
      updatedAt: timestamp,
    );

    try {
      if (isEditing) {
        await productRepo.update(product);
      } else {
        await productRepo.create(product);
      }
    } on DuplicateTagCodeException {
      await _cleanupUploadedPaths(uploadedPaths);
      return const ShopActionResult.duplicateTagCode();
    } on ShopProductNotFoundException {
      await _cleanupUploadedPaths(uploadedPaths);
      return const ShopActionResult.notFound();
    } catch (error, stack) {
      await _cleanupUploadedPaths(uploadedPaths);
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo guardar el producto');
      return const ShopActionResult.failed();
    }

    if (isEditing && removedExistingPaths.isNotEmpty) {
      for (final path in removedExistingPaths) {
        try {
          await imageRepo.deleteByPath(path);
        } catch (error, stack) {
          _ref
              .read(errorReporterProvider)
              .record(
                error,
                stack,
                reason: 'No se pudo borrar una imagen quitada del producto',
              );
        }
      }
    }

    return ShopActionResult.ok(id);
  }

  /// Desactiva un producto activo (RF-23, RF-26).
  Future<ShopActionResult> deactivateProduct(String id) async {
    try {
      await _ref
          .read(shopProductRepositoryProvider)
          .setActive(id, isActive: false);
      return ShopActionResult.ok(id);
    } on ShopProductNotFoundException {
      return const ShopActionResult.notFound();
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo desactivar el producto');
      return const ShopActionResult.failed();
    }
  }

  /// Reactiva un producto desactivado si su código no choca con otro activo
  /// (RF-24, RF-26).
  Future<ShopActionResult> reactivateProduct(String id) async {
    try {
      await _ref
          .read(shopProductRepositoryProvider)
          .setActive(id, isActive: true);
      return ShopActionResult.ok(id);
    } on ShopProductNotFoundException {
      return const ShopActionResult.notFound();
    } on DuplicateTagCodeException {
      return const ShopActionResult.duplicateTagCode();
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo reactivar el producto');
      return const ShopActionResult.failed();
    }
  }

  /// Elimina permanentemente el producto y luego sus imágenes (RF-25, RF-26).
  Future<ShopActionResult> deleteProduct(ShopProductModel product) async {
    try {
      await _ref.read(shopProductRepositoryProvider).delete(product.id);
    } on ShopProductNotFoundException {
      return const ShopActionResult.notFound();
    } on ShopProductInUseException {
      return const ShopActionResult.inUse();
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo eliminar el producto');
      return const ShopActionResult.failed();
    }

    final imageRepo = _ref.read(shopImageRepositoryProvider);
    for (final image in product.images) {
      try {
        await imageRepo.deleteByPath(image.path);
      } catch (error, stack) {
        _ref
            .read(errorReporterProvider)
            .record(
              error,
              stack,
              reason: 'No se pudo eliminar una imagen del producto borrado',
            );
      }
    }

    return ShopActionResult.ok(product.id);
  }

  Future<void> _cleanupUploadedPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final imageRepo = _ref.read(shopImageRepositoryProvider);
    for (final path in paths) {
      try {
        await imageRepo.deleteByPath(path);
      } catch (_) {
        // Limpieza best-effort para no ocultar el fallo principal.
      }
    }
  }
}

final shopProductActionsProvider = Provider<ShopProductActions>(
  ShopProductActions.new,
);
