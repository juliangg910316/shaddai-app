import 'package:image_picker/image_picker.dart';

import 'shop_image_repository.dart';

/// Origen de selección de imagen para un producto de tienda.
enum ShopImageSource { gallery, camera }

/// Contrato de selección de imágenes desde el dispositivo o navegador.
abstract class ShopImagePicker {
  Future<List<PendingShopImage>> pickFromGallery({required int limit});
  Future<PendingShopImage?> pickFromCamera();
}

/// Implementación real apoyada en `image_picker` (Android, iOS y Web).
class DeviceShopImagePicker implements ShopImagePicker {
  DeviceShopImagePicker({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<PendingShopImage>> pickFromGallery({required int limit}) async {
    if (limit <= 0) return const [];
    final List<XFile> files;
    if (limit == 1) {
      final single = await _picker.pickImage(source: ImageSource.gallery);
      files = single == null ? const [] : [single];
    } else {
      files = await _picker.pickMultiImage(limit: limit);
    }
    final result = <PendingShopImage>[];
    for (final file in files) {
      result.add(await _toPending(file));
    }
    return result;
  }

  @override
  Future<PendingShopImage?> pickFromCamera() async {
    final file = await _picker.pickImage(source: ImageSource.camera);
    if (file == null) return null;
    return _toPending(file);
  }

  Future<PendingShopImage> _toPending(XFile file) async {
    final bytes = await file.readAsBytes();
    final mime = file.mimeType ?? _guessMimeType(file.name);
    return PendingShopImage(fileName: file.name, mimeType: mime, bytes: bytes);
  }
}

String _guessMimeType(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  return '';
}
