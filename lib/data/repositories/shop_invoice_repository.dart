import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/shop_invoice_model.dart';

/// Lectura en tiempo real y puntual de `shopInvoices` en Firestore (spec 018).
/// Las escrituras van exclusivamente por [ShopInvoiceFunctions].
class ShopInvoiceRepository {
  ShopInvoiceRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('shopInvoices');

  /// Todas las facturas de tienda en tiempo real.
  Stream<List<ShopInvoiceModel>> watchAll() => _collection.snapshots().map(
    (snapshot) => snapshot.docs
        .map((doc) => ShopInvoiceModel.fromMap(doc.id, doc.data()))
        .toList(),
  );

  /// Una factura concreta en tiempo real, o `null` si no existe.
  Stream<ShopInvoiceModel?> watchById(String id) =>
      _collection.doc(id).snapshots().map((doc) {
        final data = doc.data();
        if (!doc.exists || data == null) return null;
        return ShopInvoiceModel.fromMap(doc.id, data);
      });

  /// Lectura puntual de una factura por [id], o `null` si no existe.
  Future<ShopInvoiceModel?> fetchById(String id) async {
    final doc = await _collection.doc(id).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return ShopInvoiceModel.fromMap(doc.id, data);
  }
}
