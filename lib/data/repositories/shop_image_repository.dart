import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:uuid/uuid.dart';

import '../models/shop_product_model.dart';

/// Imagen seleccionada en el dispositivo, pendiente de subir a Storage.
class PendingShopImage {
  const PendingShopImage({
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

/// Subida y borrado de imágenes de productos en Firebase Storage (spec 017).
class ShopImageRepository {
  ShopImageRepository({FirebaseStorage? storage, Uuid? uuid})
    : _storage = storage ?? FirebaseStorage.instance,
      _uuid = uuid ?? const Uuid();

  final FirebaseStorage _storage;
  final Uuid _uuid;

  /// Sube [image] bajo `shopProducts/<productId>/<uuid>.<ext>` y devuelve la
  /// referencia con URL pública y ruta interna.
  Future<ShopProductImage> upload({
    required String productId,
    required PendingShopImage image,
  }) async {
    final ext = _extensionFor(image);
    final path = 'shopProducts/$productId/${_uuid.v4()}$ext';
    final ref = _storage.ref(path);
    await ref.putData(
      image.bytes,
      SettableMetadata(contentType: _contentTypeFor(image)),
    );
    final url = await ref.getDownloadURL();
    return ShopProductImage(url: url, path: path);
  }

  /// Borra una imagen de Storage por su [path]. Ignora si ya no existe.
  Future<void> deleteByPath(String path) async {
    try {
      await _storage.ref(path).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }
}

String _extensionFor(PendingShopImage image) {
  final mime = image.mimeType.toLowerCase();
  if (mime == 'image/png') return '.png';
  if (mime == 'image/webp') return '.webp';
  if (mime == 'image/jpeg' || mime == 'image/jpg') return '.jpg';

  final lower = image.fileName.toLowerCase();
  if (lower.endsWith('.png')) return '.png';
  if (lower.endsWith('.webp')) return '.webp';
  return '.jpg';
}

String _contentTypeFor(PendingShopImage image) {
  final mime = image.mimeType.trim().toLowerCase();
  if (mime.isNotEmpty) return mime;
  final ext = _extensionFor(image);
  return switch (ext) {
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    _ => 'image/jpeg',
  };
}
