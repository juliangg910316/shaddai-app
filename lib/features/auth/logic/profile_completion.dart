/// Qué le falta a una ficha para usar la app, sin Flutter ni Firebase (spec
/// 013, RF-22, RF-23; plan § 2).
library;

import '../../../data/models/user_model.dart';

/// Apple puede no dar el nombre: vacío o solo espacios (RF-23).
bool needsName(UserModel user) => user.displayName.trim().isEmpty;

/// Tiene WhatsApp (spec 003) y nombre (RF-23).
bool isProfileComplete(UserModel user) {
  final phone = user.phoneNumber;
  return phone != null && phone.isNotEmpty && !needsName(user);
}

/// Con ficha, si le falta algo: el router lleva a la captura. Sin ficha
/// (sin sesión o cargando) no se decide nada.
bool needsProfileCompletion(UserModel? user) =>
    user != null && !isProfileComplete(user);
