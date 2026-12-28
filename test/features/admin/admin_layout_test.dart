import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/admin/logic/admin_layout.dart';

/// Lógica pura del diseño del panel en pantallas grandes (spec 020, plan § 3,
/// T1).
void main() {
  test('el menú según el espacio (RF-1, RF-2, RF-4)', () {
    const cases = [
      (719.0, 1000.0, AdminMenuMode.none),
      (720.0, 1000.0, AdminMenuMode.compact),
      (999.0, 1000.0, AdminMenuMode.compact),
      (1000.0, 1000.0, AdminMenuMode.full),
      (1440.0, 900.0, AdminMenuMode.full),
      (720.0, 479.0, AdminMenuMode.none),
      (720.0, 480.0, AdminMenuMode.compact),
      (1280.0, 479.0, AdminMenuMode.none),
      (1280.0, 480.0, AdminMenuMode.full),
      // Móvil en vertical y en horizontal.
      (400.0, 800.0, AdminMenuMode.none),
      (900.0, 400.0, AdminMenuMode.none),
    ];
    for (final (width, height, mode) in cases) {
      expect(adminMenuMode(width, height), mode, reason: '$width × $height');
    }
  });

  test('el ancho del menú y de la zona de contenido (RF-4)', () {
    const cases = [
      (AdminMenuMode.none, 400.0, 0.0, 400.0),
      (AdminMenuMode.compact, 720.0, 96.0, 624.0),
      (AdminMenuMode.full, 1440.0, 240.0, 1200.0),
    ];
    for (final (mode, width, menu, content) in cases) {
      expect(adminMenuWidth(mode), menu, reason: '$mode');
      expect(adminContentWidth(width, mode), content, reason: '$mode');
    }
  });

  test('las columnas según el espacio y la escala del texto (RF-13)', () {
    const cases = [
      // (disponible, escala, columnas)
      (0.0, 1.0, 1),
      (279.0, 1.0, 1),
      (571.0, 1.0, 1),
      (572.0, 1.0, 2),
      (863.0, 1.0, 2),
      (864.0, 1.0, 3),
      (3000.0, 1.0, 3),
      // Pantallas de 720, 1024 y 1440 sin el menú ni los márgenes (CA-11).
      (584.0, 1.0, 2),
      (744.0, 1.0, 2),
      (1160.0, 1.0, 3),
      // Texto ampliado: el mínimo crece en la misma proporción (CA-13).
      (744.0, 2.0, 1),
      (1160.0, 2.0, 2),
      (1160.0, 1.3, 3),
      // Un texto reducido no baja el mínimo de 280.
      (571.0, 0.8, 1),
    ];
    for (final (available, scale, columns) in cases) {
      expect(
        adminColumns(available, scale),
        columns,
        reason: '$available a $scale',
      );
    }
  });

  test('las columnas cuentan la separación pedida (RF-13)', () {
    expect(adminColumns(560, 1, spacing: 0), 2);
    expect(adminColumns(575, 1, spacing: 16), 1);
    expect(adminColumns(576, 1, spacing: 16), 2);
  });

  test('dos columnas en formularios y detalles (RF-15)', () {
    const cases = [
      (AdminMenuMode.none, 900.0, false),
      (AdminMenuMode.compact, 719.0, false),
      (AdminMenuMode.compact, 720.0, true),
      (AdminMenuMode.full, 760.0, true),
    ];
    for (final (mode, contentWidth, two) in cases) {
      expect(
        adminUsesTwoColumns(mode, contentWidth),
        two,
        reason: '$mode $contentWidth',
      );
    }
  });
}
