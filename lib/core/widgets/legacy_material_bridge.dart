import 'package:material_ui/material_ui.dart';
// El único import del Material antiguo del proyecto (spec 019, RF-1).
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;

/// Puente hacia el Material antiguo para paquetes de terceros que aún no usan
/// `material_ui` (spec 019, plan D-5).
///
/// Existe por `table_calendar` 3.3.0: las flechas de mes del calendario de
/// Reservas son un `InkWell` antiguo, que exige un `Material` antiguo como
/// ancestro y lee el `Theme` antiguo. El puente copia a ese `Theme` los
/// colores, los textos, la plataforma y la densidad del tema actual; el
/// `Material` es transparente y no pinta nada.
///
/// Borrar este archivo, y su excepción en la spec 019 (CA-1), cuando
/// `table_calendar` publique una versión que use `material_ui`.
class LegacyMaterialBridge extends StatelessWidget {
  const LegacyMaterialBridge({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // El puente oficial nace obsoleto: es solo para la migración.
    // ignore: deprecated_member_use
    return MaterialUiCompatibilityBridge(
      child: legacy.Material(
        type: legacy.MaterialType.transparency,
        child: child,
      ),
    );
  }
}
