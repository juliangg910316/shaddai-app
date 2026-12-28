/// El diseño del panel según el espacio, sin Flutter ni Firebase (spec 020,
/// plan § 3).
library;

import 'dart:math' as math;

/// El menú lateral: sin menú (pantalla pequeña), reducido o completo.
enum AdminMenuMode { none, compact, full }

/// Desde aquí, con [adminLargeMinHeight], la pantalla es grande (RF-1).
const adminLargeMinWidth = 720.0;

/// Deja fuera a los móviles en horizontal.
const adminLargeMinHeight = 480.0;

/// Desde este ancho el menú se ve completo (RF-4).
const adminFullMenuMinWidth = 1000.0;

/// Ancho mínimo de una tarjeta con el texto sin ampliar (RF-13).
const adminMinCardWidth = 280.0;

const adminMaxColumns = 3;

/// Desde este ancho de la zona de contenido, los formularios y detalles van en
/// dos columnas (RF-15).
const adminTwoColumnsMinWidth = 720.0;

/// El menú que corresponde a un espacio de [width] × [height] (RF-1, 2, 4).
AdminMenuMode adminMenuMode(double width, double height) {
  if (width < adminLargeMinWidth || height < adminLargeMinHeight) {
    return AdminMenuMode.none;
  }
  return width < adminFullMenuMinWidth
      ? AdminMenuMode.compact
      : AdminMenuMode.full;
}

double adminMenuWidth(AdminMenuMode mode) => switch (mode) {
  AdminMenuMode.none => 0,
  AdminMenuMode.compact => 96,
  AdminMenuMode.full => 240,
};

/// El ancho de la zona de contenido en un espacio de [width].
double adminContentWidth(double width, AdminMenuMode mode) =>
    width - adminMenuWidth(mode);

/// Cuántas columnas de tarjetas caben en [available] (la zona de contenido sin
/// sus márgenes), con [spacing] entre ellas: de 1 a [adminMaxColumns]. El
/// mínimo por tarjeta crece con [textScale] (RF-13).
int adminColumns(double available, double textScale, {double spacing = 12}) {
  final minWidth = adminMinCardWidth * math.max(1, textScale);
  final fit = ((available + spacing) / (minWidth + spacing)).floor();
  return fit.clamp(1, adminMaxColumns);
}

/// Si un formulario o un detalle reparte sus grupos en dos columnas (RF-15).
bool adminUsesTwoColumns(AdminMenuMode mode, double contentWidth) =>
    mode != AdminMenuMode.none && contentWidth >= adminTwoColumnsMinWidth;
