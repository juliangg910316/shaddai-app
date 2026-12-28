import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../providers/admin_unsaved_provider.dart';
import 'admin_frame.dart';

/// Si se puede salir de [forms] (spec 020, RF-16 a RF-19): sí, sin preguntar,
/// en pantalla pequeña o sin cambios; no, mientras alguno se guarda; y, con
/// cambios, lo que conteste la admin al aviso.
Future<bool> confirmAdminLeave(
  BuildContext context,
  Iterable<AdminForm> forms,
) async {
  final large = [
    for (final form in forms)
      if (form.isLarge) form,
  ];
  if (large.any((form) => form.isSaving)) return false;
  if (!large.any((form) => form.hasChanges)) return true;
  final discard = await showDialog<bool>(
    context: context,
    builder: (_) => const _UnsavedDialog(),
  );
  // Cerrar el aviso es seguir editando (RF-17).
  return discard ?? false;
}

/// [confirmAdminLeave] para los formularios de la página de [context]: su botón
/// «Cancelar» (plan D-5).
Future<bool> confirmAdminPageLeave(BuildContext context) => confirmAdminLeave(
  context,
  context.getInheritedWidgetOfExactType<AdminPageForms>()?.forms ?? const [],
);

class _UnsavedDialog extends StatelessWidget {
  const _UnsavedDialog();

  @override
  Widget build(BuildContext context) {
    // Textos leídos aquí dentro: el diálogo cambia de idioma si cambia el de
    // la app.
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      key: const ValueKey('admin-unsaved-dialog'),
      scrollable: true,
      title: Text(l10n.adminUnsavedTitle),
      content: Text(l10n.adminUnsavedBody),
      actions: [
        TextButton(
          key: const ValueKey('admin-unsaved-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.adminUnsavedKeep),
        ),
        TextButton(
          key: const ValueKey('admin-unsaved-discard'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.adminUnsavedDiscard),
        ),
      ],
    );
  }
}

/// Los formularios de una página del panel. Lo pone [AdminFrame], que con
/// ellos decide si el botón de volver y "atrás" preguntan antes.
class AdminPageForms extends InheritedWidget {
  const AdminPageForms({
    super.key,
    required this.forms,
    required this.onChanged,
    required super.child,
  });

  final Set<AdminForm> forms;

  /// Se ha montado o desmontado un formulario.
  final VoidCallback onChanged;

  @override
  bool updateShouldNotify(AdminPageForms old) => false;
}

/// Vigila los cambios sin guardar de un formulario del panel (spec 020, RF-16,
/// D-4): compara los valores de [snapshot] con los que tenía al abrirse (o al
/// llamar a [AdminFormGuardState.markSaved]), así que deshacer a mano deja de
/// contar como cambio.
class AdminFormGuard extends ConsumerStatefulWidget {
  const AdminFormGuard({
    super.key,
    this.ready = true,
    this.saving = false,
    required this.snapshot,
    required this.child,
  });

  /// Si el formulario ya tiene sus valores iniciales.
  final bool ready;

  final bool saving;

  /// Los valores del formulario, comparados uno a uno.
  final List<Object?> Function() snapshot;

  final Widget child;

  @override
  ConsumerState<AdminFormGuard> createState() => AdminFormGuardState();
}

class AdminFormGuardState extends ConsumerState<AdminFormGuard>
    implements AdminForm {
  late final AdminUnsavedRegistry _registry;
  AdminPageForms? _page;
  List<Object?>? _saved;

  @override
  bool isLarge = false;

  @override
  bool get isSaving => widget.saving;

  @override
  bool get hasChanges {
    final saved = _saved;
    return saved != null && !listEquals(saved, widget.snapshot());
  }

  /// Lo que hay ahora, o [values] (lo que se envió a guardar), queda
  /// guardado: para formularios que siguen abiertos.
  void markSaved([List<Object?>? values]) =>
      _saved = values ?? widget.snapshot();

  void _takeFirst() {
    if (_saved == null && widget.ready) markSaved();
  }

  @override
  void initState() {
    super.initState();
    _registry = ref.read(adminUnsavedProvider)..forms.add(this);
    _takeFirst();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    isLarge = AdminLayout.of(context).isLarge;
    if (_page == null) {
      _page = context.getInheritedWidgetOfExactType<AdminPageForms>();
      _page?.forms.add(this);
      _page?.onChanged();
    }
  }

  @override
  void didUpdateWidget(AdminFormGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _takeFirst();
  }

  @override
  void dispose() {
    _registry.forms.remove(this);
    _page?.forms.remove(this);
    _page?.onChanged();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
