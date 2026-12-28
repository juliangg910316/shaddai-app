import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme/app_text.dart';
import '../theme/brand_colors.dart';

/// Iniciales de un nombre ("Ana Herrera" -> "AH").
String initialsOf(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '·';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
}

/// Título de sección con la línea dorada que lo acompaña en el diseño.
class SectionHeading extends StatelessWidget {
  final String title;
  final double size;

  const SectionHeading(this.title, {super.key, this.size = 21});

  @override
  Widget build(BuildContext context) {
    // El título ocupa lo que necesita y la línea, el resto. Con el texto
    // muy grande, el título se parte en líneas y deja sitio a la línea.
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: (constraints.maxWidth - 36).clamp(0, double.infinity),
            ),
            child: Text(
              title,
              style: AppText.serif(
                size: size,
                weight: FontWeight.w500,
                color: context.brand.inkStrong,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(height: 1, color: context.brand.goldHairline),
          ),
        ],
      ),
    );
  }
}

/// Título de sección con una acción tipo "VER TODO" a la derecha.
class SectionHeadingWithAction extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback? onAction;

  const SectionHeadingWithAction(
    this.title, {
    super.key,
    required this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: AppText.serif(
            size: 21,
            weight: FontWeight.w500,
            color: context.brand.inkStrong,
          ),
        ),
        GestureDetector(
          onTap: onAction,
          child: Text(
            actionLabel,
            style: AppText.eyebrow(
              size: 11,
              color: context.brand.accentText,
              spacing: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

/// Avatar circular verde con iniciales doradas; usa la foto si existe.
///
/// Sin [background] ni [foreground], usa los colores de marca del tema.
class InitialsAvatar extends StatelessWidget {
  final String? photoUrl;
  final String? name;
  final double size;
  final Color? background;
  final Color? foreground;
  final bool goldBorder;
  final bool serifInitials;

  const InitialsAvatar({
    super.key,
    this.photoUrl,
    this.name,
    this.size = 40,
    this.background,
    this.foreground,
    this.goldBorder = false,
    this.serifInitials = false,
  });

  @override
  Widget build(BuildContext context) {
    final initials = initialsOf(name);
    final brand = context.brand;
    final foreground = this.foreground ?? brand.onBrand;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? brand.brand,
        shape: BoxShape.circle,
        border: goldBorder ? Border.all(color: brand.accent) : null,
        image: photoUrl != null
            ? DecorationImage(image: NetworkImage(photoUrl!), fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: photoUrl != null
          ? null
          // Con el texto muy ampliado, las iniciales se reducen hasta caber
          // en el círculo, sin partirse (spec 020, RNF-4).
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                initials,
                style: serifInitials
                    ? AppText.serif(
                        size: size * 0.36,
                        weight: FontWeight.w400,
                        color: foreground,
                      )
                    : AppText.sans(size: size * 0.34, color: foreground),
              ),
            ),
    );
  }
}

/// Botón principal dorado en píldora ("RESERVAR TURNO", "CONFIRMAR 12:00").
class GoldPillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const GoldPillButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final brand = context.brand;
    // Verde sobre dorado: el mismo par en los dos temas (5,1:1).
    final ink = brand.brand;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: brand.accent,
          foregroundColor: ink,
          // Deshabilitado sigue siendo legible ("ELIGE UN HORARIO").
          disabledBackgroundColor: brand.placeholder,
          disabledForegroundColor: brand.inkMuted,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        child: Text(
          label,
          style: AppText.sans(
            size: 12,
            weight: FontWeight.w600,
            spacing: 2,
            color: enabled ? ink : brand.inkMuted,
          ),
        ),
      ),
    );
  }
}

/// Botón secundario: solo contorno, sin relleno. Sin [color], usa la tinta de
/// títulos del tema.
class OutlinePillButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final IconData? icon;

  const OutlinePillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.brand.inkStrong;

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 15),
          side: BorderSide(color: color.withValues(alpha: 0.25)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 9),
            ],
            // Una etiqueta larga con el texto grande pasa a otra línea en
            // lugar de desbordarse.
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppText.sans(
                  size: 12,
                  weight: FontWeight.w500,
                  spacing: 2,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Marco vacío color arena que reemplaza una foto todavía no cargada.
class PhotoPlaceholder extends StatelessWidget {
  final String? label;
  final double? height;
  final double radius;
  final Color? color;

  const PhotoPlaceholder({
    super.key,
    this.label,
    this.height,
    this.radius = 14,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;

    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: color ?? brand.placeholder,
        borderRadius: BorderRadius.circular(radius),
      ),
      alignment: Alignment.center,
      child: Text(
        label ?? AppLocalizations.of(context)!.photoPlaceholderDefault,
        style: AppText.eyebrow(size: 9, spacing: 1.6, color: brand.inkMuted),
      ),
    );
  }
}

/// Imagen de red con placeholder arena mientras carga o si falla.
class NetworkPhoto extends StatelessWidget {
  final String url;
  final double? height;
  final double radius;
  final String? placeholderLabel;
  final Color? placeholderColor;

  const NetworkPhoto({
    super.key,
    required this.url,
    this.height,
    this.radius = 14,
    this.placeholderLabel,
    this.placeholderColor,
  });

  @override
  Widget build(BuildContext context) {
    final fallback = PhotoPlaceholder(
      label: placeholderLabel,
      height: height,
      radius: radius,
      color: placeholderColor,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}

/// Tarjeta plana del diseño: fondo hueso claro y borde de 1px (sin sombra).
class FlatCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? color;
  final double radius;

  const FlatCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.color,
    this.radius = 16,
  });

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? brand.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? brand.hairline),
      ),
      child: child,
    );
  }
}

/// Glifo de WhatsApp del diseño (burbuja + auricular), dibujado a mano para no
/// depender de un paquete de iconos extra.
class WhatsAppIcon extends StatelessWidget {
  final double size;
  final Color? color;

  const WhatsAppIcon({super.key, this.size = 19, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _WhatsAppPainter(color ?? context.brand.inkStrong),
      ),
    );
  }
}

class _WhatsAppPainter extends CustomPainter {
  final Color color;

  const _WhatsAppPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // Los trazados están definidos sobre una caja de 24x24 (viewBox del diseño).
    final scale = size.width / 24;
    canvas.scale(scale);

    const radius = Radius.circular(8);
    final bubble = Path()
      ..moveTo(20, 11.5)
      ..arcToPoint(const Offset(8.2, 18.5), radius: radius)
      ..lineTo(4, 20)
      ..lineTo(5.6, 16)
      ..arcToPoint(const Offset(20, 11.5), radius: radius, largeArc: true)
      ..close();

    final handset = Path()
      ..moveTo(8.8, 9.2)
      ..cubicTo(9.2, 11.8, 12.2, 14.8, 14.8, 15.2)
      ..lineTo(16, 13.8)
      ..lineTo(14, 12.6)
      ..lineTo(13, 13.4)
      ..cubicTo(12, 12.9, 11, 11.9, 10.5, 10.9)
      ..lineTo(11.3, 9.9)
      ..lineTo(10.1, 7.9)
      ..close();

    canvas.drawPath(
      bubble,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
    canvas.drawPath(handset, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WhatsAppPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Etiqueta y color de cada estado de turno, tal como aparecen en el diseño.
class AppointmentStatusStyle {
  final String label;
  final Color color;

  const AppointmentStatusStyle(this.label, this.color);

  /// Etiquetas de la vista de cliente ("CONFIRMADA" / "EN REVISIÓN").
  static AppointmentStatusStyle forClient(
    AppLocalizations l10n,
    String status,
    BrandColors brand,
  ) {
    switch (status) {
      case 'confirmed':
        return AppointmentStatusStyle(
          l10n.statusConfirmedClient,
          brand.inkStrong,
        );
      case 'cancelled':
        return AppointmentStatusStyle(l10n.statusCancelledClient, brand.danger);
      default:
        return AppointmentStatusStyle(
          l10n.statusWaitingConfirmationClient,
          brand.accentText,
        );
    }
  }

  /// Etiquetas del panel admin ("CONFIRMADO" / "POR CONFIRMAR").
  static AppointmentStatusStyle forAdmin(
    AppLocalizations l10n,
    String status,
    BrandColors brand,
  ) {
    switch (status) {
      case 'confirmed':
        return AppointmentStatusStyle(
          l10n.statusConfirmedAdmin,
          brand.inkStrong,
        );
      case 'cancelled':
        return AppointmentStatusStyle(l10n.statusCancelledAdmin, brand.danger);
      default:
        return AppointmentStatusStyle(
          l10n.pendingConfirmationLabel,
          brand.accentText,
        );
    }
  }
}
