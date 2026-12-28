import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Un formulario del panel montado (spec 020, RF-16 a RF-19).
abstract interface class AdminForm {
  /// Si está en pantalla grande: solo ahí se avisa (RF-2).
  bool get isLarge;

  /// Mientras se guarda no se puede salir de él.
  bool get isSaving;

  /// Si algún valor es distinto del que tenía al abrirlo o al guardarlo.
  bool get hasChanges;
}

/// Los formularios montados en cualquier página del panel: el menú y la salida
/// preguntan por todos, también por los que tienen otra página encima. Es un
/// registro que se consulta al salir; nadie se redibuja con él.
class AdminUnsavedRegistry {
  final forms = <AdminForm>{};
}

final adminUnsavedProvider = Provider<AdminUnsavedRegistry>(
  (ref) => AdminUnsavedRegistry(),
);
