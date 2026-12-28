import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../l10n/app_localizations.dart';
import '../../preferences/presentation/language_switch.dart';
import '../../preferences/presentation/theme_menu_button.dart';
import '../logic/admin_layout.dart';
import '../logic/admin_section.dart';
import 'admin_navigation.dart';

/// Desde esta escala de texto, el menú reducido enseña solo los iconos
/// (spec 020, RNF-4).
const _iconsOnlyTextScale = 1.3;

/// El menú lateral del panel (spec 020, RF-3 a RF-6, RF-8, RF-10): el logo, las
/// secciones y, al fondo, el tema, el idioma y la salida (logo, tema e idioma,
/// solo en Web). Si no cabe de alto, se desplaza.
class AdminSideMenu extends ConsumerWidget {
  const AdminSideMenu({
    super.key,
    required this.mode,
    required this.selected,
    required this.isSectionRoot,
  });

  final AdminMenuMode mode;
  final AdminSection selected;
  final bool isSectionRoot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final isWeb = ref.watch(isWebProvider);
    final compact = mode == AdminMenuMode.compact;

    final sections = <AdminSection, (IconData, String)>{
      AdminSection.agenda: (
        Icons.calendar_today_outlined,
        l10n.adminMenuAgenda,
      ),
      AdminSection.clients: (Icons.group_outlined, l10n.adminMenuClients),
      AdminSection.services: (Icons.spa_outlined, l10n.adminMenuServices),
      AdminSection.closures: (
        Icons.event_busy_outlined,
        l10n.adminMenuClosures,
      ),
      AdminSection.shop: (Icons.storefront_outlined, l10n.adminMenuShop),
      AdminSection.schedule: (Icons.schedule_outlined, l10n.adminMenuSchedule),
    };

    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWeb)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Center(child: BrandLogo(size: compact ? 48 : 64)),
          ),
        for (final MapEntry(key: section, value: (icon, label))
            in sections.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _MenuEntry(
              key: ValueKey('admin-menu-${section.name}'),
              // La Tienda conserva la clave del botón de la cabecera (D-6).
              contentKey: section == AdminSection.shop
                  ? const ValueKey('admin-open-shop')
                  : null,
              icon: icon,
              label: label,
              compact: compact,
              selected: section == selected,
              onTap: () => openAdminSection(
                context,
                ref,
                section,
                current: selected,
                isSectionRoot: isSectionRoot,
              ),
            ),
          ),
      ],
    );

    final bottom = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWeb) ...const [
          SizedBox(height: 12),
          Center(child: ThemeMenuButton()),
          Center(child: LanguageSwitch()),
          SizedBox(height: 8),
        ],
        _MenuEntry(
          key: const ValueKey('admin-menu-exit'),
          icon: Icons.logout,
          label: isWeb ? l10n.adminMenuBackToSite : l10n.adminMenuBackToApp,
          compact: compact,
          onTap: () => leaveAdminPanel(context, ref),
        ),
      ],
    );

    return SizedBox(
      key: const ValueKey('admin-menu'),
      width: adminMenuWidth(mode) + MediaQuery.paddingOf(context).left,
      child: Material(
        color: brand.surface,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: brand.hairline)),
          ),
          child: SafeArea(
            right: false,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: l10n.adminMenuLabel,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 3 : 8,
                        vertical: 12,
                      ),
                      // La salida, al fondo si sobra alto.
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [top, bottom],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una entrada del menú: el icono con el nombre debajo (reducido) o al lado
/// (completo). Mide al menos 48 × 48 px (RNF-3).
class _MenuEntry extends StatelessWidget {
  const _MenuEntry({
    super.key,
    this.contentKey,
    required this.icon,
    required this.label,
    required this.compact,
    this.selected,
    required this.onTap,
  });

  final Key? contentKey;
  final IconData icon;
  final String label;
  final bool compact;

  /// `null` en la salida, que no es una sección.
  final bool? selected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    final active = selected ?? false;
    final color = active ? brand.onBrand : brand.ink;
    final iconsOnly =
        compact &&
        MediaQuery.textScalerOf(context).scale(14) / 14 > _iconsOnlyTextScale;
    final radius = BorderRadius.circular(12);
    final style = AppText.sans(
      size: compact ? 12 : 13,
      // En peso medio: un texto pequeño y fino pierde contraste al pintarse.
      weight: active ? FontWeight.w600 : FontWeight.w500,
      color: color,
    );
    final image = Icon(icon, size: 24, color: color);

    Widget content;
    if (iconsOnly) {
      content = Tooltip(
        message: label,
        child: Center(child: image),
      );
    } else if (compact) {
      final text = Text(label, textAlign: TextAlign.center, style: style);
      content = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          image,
          const SizedBox(height: 4),
          // Un nombre de una sola palabra no se parte.
          label.contains(' ')
              ? text
              : FittedBox(fit: BoxFit.scaleDown, child: text),
        ],
      );
    } else {
      content = Row(
        children: [
          image,
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: style)),
        ],
      );
    }

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: active ? brand.brand : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            focusColor: color.withValues(alpha: 0.2),
            child: ConstrainedBox(
              key: contentKey,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 2 : 8,
                  vertical: 8,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
