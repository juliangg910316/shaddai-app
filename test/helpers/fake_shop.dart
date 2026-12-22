import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_picker.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';

/// Repositorio en memoria de productos de tienda para tests (spec 017, § 9.6).
class FakeShopProductRepository implements ShopProductRepository {
  FakeShopProductRepository({List<ShopProductModel>? initial})
    : _products = List.of(initial ?? const []);

  final List<ShopProductModel> _products;
  final _listeners = <StreamController<List<ShopProductModel>>>[];

  Object? loadError;
  Object? saveError;
  Object? setActiveError;
  Object? deleteError;
  Object? inUseError;
  Completer<void>? saveCompleter;
  Completer<void>? actionCompleter;

  List<ShopProductModel> get currentProducts => List.unmodifiable(_products);

  void emit(List<ShopProductModel> products) {
    _products
      ..clear()
      ..addAll(products);
    loadError = null;
    for (final listener in List.of(_listeners)) {
      listener.add(List.unmodifiable(_products));
    }
  }

  void emitError(Object error) {
    loadError = error;
    for (final listener in List.of(_listeners)) {
      listener.addError(error);
    }
  }

  @override
  Stream<List<ShopProductModel>> watchAll() {
    late final StreamController<List<ShopProductModel>> controller;
    controller = StreamController<List<ShopProductModel>>(
      onListen: () {
        if (loadError != null) {
          controller.addError(loadError!);
        } else {
          controller.add(List.unmodifiable(_products));
        }
      },
      onCancel: () => _listeners.remove(controller),
    );
    _listeners.add(controller);
    return controller.stream;
  }

  @override
  Stream<ShopProductModel?> watchById(String id) => watchAll().map((list) {
    for (final item in list) {
      if (item.id == id) return item;
    }
    return null;
  });

  @override
  Future<ShopProductModel?> fetchById(String id) async {
    for (final item in _products) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<bool> hasActiveTagCode(
    String normalizedTagCode, {
    String? excludeId,
  }) async => _products.any(
    (p) =>
        p.isActive &&
        p.id != excludeId &&
        p.tagCodeNormalized == normalizedTagCode,
  );

  @override
  Future<void> create(ShopProductModel product) async {
    if (saveCompleter != null) await saveCompleter!.future;
    if (saveError != null) throw saveError!;
    if (product.isActive && await hasActiveTagCode(product.tagCodeNormalized)) {
      throw const DuplicateTagCodeException();
    }
    _products.add(product);
    emit(List.of(_products));
  }

  @override
  Future<void> update(ShopProductModel product) async {
    if (saveCompleter != null) await saveCompleter!.future;
    if (saveError != null) throw saveError!;
    final index = _products.indexWhere((p) => p.id == product.id);
    if (index < 0) throw const ShopProductNotFoundException();
    if (product.isActive &&
        await hasActiveTagCode(
          product.tagCodeNormalized,
          excludeId: product.id,
        )) {
      throw const DuplicateTagCodeException();
    }
    _products[index] = product;
    emit(List.of(_products));
  }

  @override
  Future<void> setActive(String id, {required bool isActive}) async {
    if (actionCompleter != null) await actionCompleter!.future;
    if (setActiveError != null) throw setActiveError!;
    final index = _products.indexWhere((p) => p.id == id);
    if (index < 0) throw const ShopProductNotFoundException();
    final current = _products[index];
    if (isActive &&
        await hasActiveTagCode(current.tagCodeNormalized, excludeId: id)) {
      throw const DuplicateTagCodeException();
    }
    _products[index] = current.copyWith(isActive: isActive);
    emit(List.of(_products));
  }

  @override
  Future<void> delete(String id) async {
    if (actionCompleter != null) await actionCompleter!.future;
    if (inUseError != null) throw inUseError!;
    if (deleteError != null) throw deleteError!;
    final index = _products.indexWhere((p) => p.id == id);
    if (index < 0) throw const ShopProductNotFoundException();
    if (_products[index].hasInvoices) {
      throw const ShopProductInUseException();
    }
    _products.removeAt(index);
    emit(List.of(_products));
  }

  /// Actualiza el producto simulando la escritura atómica de una Cloud
  /// Function (stock, activación y marca `hasInvoices`, spec 018).
  void applyServerProductUpdate(
    String id, {
    int? stock,
    bool? isActive,
    bool? hasInvoices,
    DateTime? updatedAt,
  }) {
    final index = _products.indexWhere((p) => p.id == id);
    if (index < 0) return;
    _products[index] = _products[index].copyWith(
      stock: stock,
      isActive: isActive,
      hasInvoices: hasInvoices,
      updatedAt: updatedAt,
    );
    emit(List.of(_products));
  }
}

/// Repositorio en memoria de imágenes en Storage para tests (spec 017, § 9.6).
class FakeShopImageRepository implements ShopImageRepository {
  final List<
    ({String productId, PendingShopImage image, ShopProductImage result})
  >
  uploaded = [];
  final List<String> deletedPaths = [];

  Object? uploadError;
  int? failUploadAtIndex;
  Object? deleteError;
  Completer<void>? uploadCompleter;

  int _uploadAttempts = 0;

  @override
  Future<ShopProductImage> upload({
    required String productId,
    required PendingShopImage image,
  }) async {
    final attemptIndex = _uploadAttempts++;
    if (uploadCompleter != null) await uploadCompleter!.future;
    if (uploadError != null) throw uploadError!;
    if (failUploadAtIndex != null && attemptIndex == failUploadAtIndex) {
      throw Exception('Fake upload failed at index $attemptIndex');
    }
    final result = ShopProductImage(
      url: 'https://fake.storage/$productId/$attemptIndex-${image.fileName}',
      path: 'shopProducts/$productId/$attemptIndex-${image.fileName}',
    );
    uploaded.add((productId: productId, image: image, result: result));
    return result;
  }

  @override
  Future<void> deleteByPath(String path) async {
    if (deleteError != null) throw deleteError!;
    deletedPaths.add(path);
  }
}

/// Selector de imágenes falso para tests (spec 017, § 9.6).
class FakeShopImagePicker implements ShopImagePicker {
  FakeShopImagePicker({this.galleryResult = const [], this.cameraResult});

  List<PendingShopImage> galleryResult;
  PendingShopImage? cameraResult;

  @override
  Future<List<PendingShopImage>> pickFromGallery({required int limit}) async {
    if (limit <= 0) return const [];
    return galleryResult.take(limit).toList();
  }

  @override
  Future<PendingShopImage?> pickFromCamera() async => cameraResult;
}

/// Constructor de imágenes sin tráfico de red para tests.
Widget fakeShopNetworkImageBuilder(
  BuildContext context,
  String url, {
  BoxFit fit = BoxFit.cover,
}) => SizedBox.expand(
  key: ValueKey('shop-network-image-$url'),
  child: const ColoredBox(color: Color(0xFFE0E0E0)),
);
