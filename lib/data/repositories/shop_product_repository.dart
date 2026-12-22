import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/shop_product_model.dart';

/// Ya existe un producto activo con el mismo código de etiqueta normalizado.
class DuplicateTagCodeException implements Exception {
  const DuplicateTagCodeException();
}

/// El producto solicitado no existe en Firestore.
class ShopProductNotFoundException implements Exception {
  const ShopProductNotFoundException();
}

/// El producto ya figura en alguna factura y no puede eliminarse (spec 018).
class ShopProductInUseException implements Exception {
  const ShopProductInUseException();
}

/// Acceso a la colección `shopProducts` en Firestore (spec 017, plan § 9.2).
class ShopProductRepository {
  ShopProductRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('shopProducts');

  /// Todos los productos de la tienda en tiempo real (activos y desactivados).
  Stream<List<ShopProductModel>> watchAll() => _collection.snapshots().map(
    (snapshot) => snapshot.docs
        .map((doc) => ShopProductModel.fromMap(doc.id, doc.data()))
        .toList(),
  );

  /// Un producto concreto en tiempo real, o `null` si no existe.
  Stream<ShopProductModel?> watchById(String id) =>
      _collection.doc(id).snapshots().map((doc) {
        final data = doc.data();
        if (!doc.exists || data == null) return null;
        return ShopProductModel.fromMap(doc.id, data);
      });

  /// Lectura puntual de un producto por [id], o `null` si no existe.
  Future<ShopProductModel?> fetchById(String id) async {
    final doc = await _collection.doc(id).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return ShopProductModel.fromMap(doc.id, data);
  }

  /// Comprueba si existe algún producto activo con [normalizedTagCode]
  /// distinto de [excludeId].
  Future<bool> hasActiveTagCode(
    String normalizedTagCode, {
    String? excludeId,
  }) async {
    final query = await _collection
        .where('isActive', isEqualTo: true)
        .where('tagCodeNormalized', isEqualTo: normalizedTagCode)
        .get();
    return query.docs.any((doc) => doc.id != excludeId);
  }

  /// Crea un producto nuevo validando antes que su código no esté repetido
  /// entre los activos.
  Future<void> create(ShopProductModel product) async {
    if (product.isActive && await hasActiveTagCode(product.tagCodeNormalized)) {
      throw const DuplicateTagCodeException();
    }
    await _collection.doc(product.id).set({
      ...product.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Actualiza un producto existente validando existencia y unicidad de código
  /// activo.
  Future<void> update(ShopProductModel product) async {
    final docRef = _collection.doc(product.id);
    final existing = await docRef.get();
    if (!existing.exists) throw const ShopProductNotFoundException();

    if (product.isActive &&
        await hasActiveTagCode(
          product.tagCodeNormalized,
          excludeId: product.id,
        )) {
      throw const DuplicateTagCodeException();
    }
    await docRef.update({
      ...product.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Activa o desactiva un producto. Al reactivar comprueba que no choque con
  /// otro producto activo con el mismo código de etiqueta.
  Future<void> setActive(String id, {required bool isActive}) async {
    final docRef = _collection.doc(id);
    final doc = await docRef.get();
    final data = doc.data();
    if (!doc.exists || data == null) throw const ShopProductNotFoundException();

    if (isActive) {
      final product = ShopProductModel.fromMap(doc.id, data);
      if (await hasActiveTagCode(product.tagCodeNormalized, excludeId: id)) {
        throw const DuplicateTagCodeException();
      }
    }
    await docRef.update({
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Elimina permanentemente un producto de Firestore. Lanza
  /// [ShopProductInUseException] si tiene facturas asociadas (spec 018, RF-26).
  Future<void> delete(String id) async {
    final docRef = _collection.doc(id);
    final doc = await docRef.get();
    final data = doc.data();
    if (!doc.exists || data == null) {
      throw const ShopProductNotFoundException();
    }
    if (data['hasInvoices'] == true) {
      throw const ShopProductInUseException();
    }
    try {
      await docRef.delete();
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        final latest = await docRef.get();
        if (latest.data()?['hasInvoices'] == true) {
          throw const ShopProductInUseException();
        }
      }
      rethrow;
    }
  }
}
