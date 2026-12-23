import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// El QR de Pix de [code] (spec 014, RF-16, RNF-2, RNF-3).
///
/// Excepción de color (`no_hardcoded_style_test`): módulos negros sobre un
/// recuadro blanco en los dos temas, porque los lectores de QR de los bancos
/// necesitan ese contraste. El lector de pantalla lo anuncia con [label]
/// («QR de Pix por R$ X»). Mide 220 px y encoge si no cabe.
class PixQr extends StatelessWidget {
  const PixQr({super.key, required this.code, required this.label});

  final String code;
  final String label;

  static const _size = 220.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: true,
      // Un tamaño fijo, que no pregunta al QR, porque el diálogo mide el
      // ancho intrínseco y el QR usa un LayoutBuilder; FittedBox lo encoge
      // si no cabe.
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Container(
            width: _size,
            height: _size,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: QrImageView(
              data: code,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Colors.black,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Colors.black,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
