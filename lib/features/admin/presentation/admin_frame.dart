import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/brand_colors.dart';
import '../../auth/providers/auth_provider.dart';
import '../../navigation/presentation/web_shell.dart';
import '../logic/admin_layout.dart';
import '../logic/admin_section.dart';
import '../providers/admin_unsaved_provider.dart';
import 'admin_side_menu.dart';
import 'admin_unsaved.dart';

/// El diseño que toca a una página del panel (spec 020, D-2). Lo pone
/// [AdminFrame]; sin él encima, es el de pantalla pequeña.
class AdminLayout extends InheritedWidget {
  const AdminLayout({
    super.key,
    required this.mode,
    required this.contentWidth,
    required super.child,
  });

  final AdminMenuMode mode;

  /// El ancho de la zona de contenido.
  final double contentWidth;

  bool get isLarge => mode != AdminMenuMode.none;

  /// Si los formularios y detalles van en dos columnas (RF-15).
  bool get twoColumns => adminUsesTwoColumns(mode, contentWidth);

  static AdminLayout of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AdminLayout>() ??
      AdminLayout(
        mode: AdminMenuMode.none,
        contentWidth: MediaQuery.sizeOf(context).width,
        child: const SizedBox(),
      );

  @override
  bool updateShouldNotify(AdminLayout old) =>
      mode != old.mode || contentWidth != old.contentWidth;
}

/// El `leading` de la página principal de una sección distinta de Agenda
/// (spec 020, RF-21): en pantalla pequeña y sin ninguna página debajo, un
/// botón que lleva a la agenda. En los demás casos, `null`: la `AppBar` pone
/// su flecha si hay página debajo y no es pantalla grande.
Widget? adminSectionLeading(BuildContext context) {
  if (AdminLayout.of(context).isLarge ||
      (ModalRoute.of(context)?.impliesAppBarDismissal ?? false)) {
    return null;
  }
  return BackButton(
    key: const ValueKey('admin-back-to-agenda'),
    onPressed: () => context.go(AdminSection.agenda.path),
  );
}

/// Desde esta escala de texto, en pantalla grande las etiquetas de los campos
/// van siempre arriba, donde tienen más sitio y no se cortan (RNF-4).
const _floatingLabelsTextScale = 1.3;

/// El marco de cada página del panel: en pantalla grande, el menú lateral y la
/// zona de contenido (spec 020, RF-1, D-1). En pantalla pequeña, la página
/// como antes: en Web, centrada a 640 px (RF-2).
///
/// El árbol es el mismo en los dos casos, para que al cambiar de tamaño no se
/// pierda el estado de la página (RF-20).
///
/// En pantalla grande, si la página tiene formularios, el botón de volver y
/// "atrás" de Android pasan por aquí y preguntan si hay cambios (RF-16).
class AdminFrame extends ConsumerStatefulWidget {
  const AdminFrame({
    super.key,
    required this.section,
    this.isSectionRoot = false,
    required this.child,
  });

  /// La sección de la página, que el menú marca (RF-6).
  final AdminSection section;

  /// Si es la página principal de la sección.
  final bool isSectionRoot;

  final Widget child;

  @override
  ConsumerState<AdminFrame> createState() => _AdminFrameState();
}

class _AdminFrameState extends ConsumerState<AdminFrame> {
  final _forms = <AdminForm>{};

  /// Los formularios se montan y desmontan mientras se construye el árbol: se
  /// redibuja después.
  void _formsChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// "Atrás" o el botón de volver, detenidos por el [PopScope].
  Future<void> _leave(Object? result) async {
    if (!await confirmAdminLeave(context, _forms) || !mounted) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop(result);
    } else {
      // Era la única página: "atrás" sale de la app.
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isWeb = ref.watch(isWebProvider);
    // Sin menú para quien no es admin.
    final isAdmin = ref.watch(
      currentUserProvider.select((user) => user.value?.role == 'admin'),
    );
    final mode = isAdmin
        ? adminMenuMode(size.width, size.height)
        : AdminMenuMode.none;
    final hasMenu = mode != AdminMenuMode.none;
    final theme = Theme.of(context);
    final largeText =
        MediaQuery.textScalerOf(context).scale(14) / 14 >
        _floatingLabelsTextScale;
    final inputTheme = !hasMenu
        ? theme.inputDecorationTheme
        : theme.inputDecorationTheme.copyWith(
            // Las pistas largas bajan de línea en lugar de cortarse.
            hintMaxLines: 3,
            floatingLabelBehavior: largeText
                ? FloatingLabelBehavior.always
                : null,
          );

    final page = ColoredBox(
      color: context.brand.background,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (hasMenu)
            AdminSideMenu(
              mode: mode,
              selected: widget.section,
              isSectionRoot: widget.isSectionRoot,
            ),
          Expanded(
            key: const ValueKey('admin-content'),
            // El margen seguro izquierdo ya lo ocupa el menú.
            child: MediaQuery.removePadding(
              context: context,
              removeLeft: hasMenu,
              child: AdminLayout(
                mode: mode,
                contentWidth: adminContentWidth(size.width, mode),
                child: Theme(
                  data: theme.copyWith(inputDecorationTheme: inputTheme),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isWeb && !hasMenu
                            ? WebShell.accountPageMaxWidth
                            : double.infinity,
                      ),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return PopScope(
      canPop: !hasMenu || _forms.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave(result);
      },
      child: AdminPageForms(
        forms: _forms,
        onChanged: _formsChanged,
        child: page,
      ),
    );
  }
}
