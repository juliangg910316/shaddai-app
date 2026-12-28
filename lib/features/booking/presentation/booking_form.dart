import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../navigation/providers/tab_scroll_provider.dart';
import '../logic/booking_selection.dart';
import '../providers/admin_booking_provider.dart';
import '../providers/booking_provider.dart';
import 'book_button.dart';
import 'booking_calendar.dart';
import 'booking_notices.dart';
import 'booking_section_title.dart';
import 'booking_summary.dart';
import 'recipient_picker.dart';
import 'service_picker.dart';
import 'slot_grid.dart';

/// El formulario de reserva: calendario, horas, servicios, adicionales,
/// resumen y "Agendar turno" (spec 005, RF-1, RF-23). [onConfirmed] guarda
/// el turno cuando la clienta lo confirma.
///
/// Con [editing], es la edición del turno activo (spec 006, RF-4, RF-10,
/// RF-18): título "Editar turno", "Guardar cambios" y, debajo, "Cancelar",
/// que vuelve al turno sin cambios.
///
/// Con [admin], es la reserva de la admin (spec 007, RF-1): título "Agendar
/// un turno" y, antes que nada, "Para quién". Con los dos, la edición de un
/// turno por la admin (spec 008, RF-19).
///
/// [scrollController] es por defecto el de la pestaña Reservas; la edición
/// de la admin, en otra ruta mientras la pestaña sigue montada, trae el suyo.
/// [onCancel] es lo que hace "Cancelar" en la edición; por defecto, cerrarla.
class BookingForm extends ConsumerStatefulWidget {
  const BookingForm({
    super.key,
    required this.onConfirmed,
    this.editing = false,
    this.admin = false,
    this.scrollController,
    this.onCancel,
    this.showTitle = true,
  });

  /// Sin título cuando la página ya lo lleva en su barra.
  final bool showTitle;

  final VoidCallback onConfirmed;
  final bool editing;
  final bool admin;
  final ScrollController? scrollController;
  final VoidCallback? onCancel;

  @override
  ConsumerState<BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends ConsumerState<BookingForm> {
  /// Tras tocar "Agendar turno" con algo sin elegir: se marca cada parte
  /// que falte mientras siga faltando (RF-24).
  bool _showMissing = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final settingsAsync = ref.watch(calendarSettingsProvider);
    final missing = _showMissing
        ? missingParts(
            ref.watch(bookingSelectionProvider).selection,
            admin: widget.admin,
            recipient: widget.admin
                ? ref.watch(bookingRecipientProvider).recipient
                : null,
          )
        : const <BookingPart>{};
    // La persona ya tiene un turno activo: también se marca (RF-14).
    final recipientActive =
        _showMissing &&
        widget.admin &&
        ref.watch(recipientActiveAppointmentProvider) != null;

    final first = <Widget>[
      if (widget.showTitle) ...[
        Center(
          child: Text(
            widget.editing
                ? l10n.bookingEditTitle
                : widget.admin
                ? l10n.bookingAdminTitle
                : l10n.bookAppointment,
            style: AppText.serif(size: 24, color: brand.inkStrong),
          ),
        ),
        const SizedBox(height: 18),
      ],
      if (widget.admin) ...[
        _MissingFrame(
          message: missing.contains(BookingPart.recipient)
              ? l10n.bookingMissingRecipient
              : null,
          // Su aviso ya sale dentro de "Para quién".
          marked: recipientActive,
          child: RecipientPicker(showErrors: _showMissing),
        ),
        const SizedBox(height: 24),
      ],
      BookingSectionTitle(l10n.bookingStepDate),
      const SizedBox(height: 4),
      // Sin calendario no hay fechas ni horas: un solo aviso (RF-48).
      if (settingsAsync.hasError)
        const BookingLoadErrorNotice(schedule: true)
      else ...[
        const BookingCalendar(),
        const SizedBox(height: 18),
        _MissingFrame(
          message: missing.contains(BookingPart.slot)
              ? l10n.bookingMissingSlot
              : null,
          child: const SlotGrid(),
        ),
      ],
      const SizedBox(height: 24),
    ];
    final second = <Widget>[
      _MissingFrame(
        message: missing.contains(BookingPart.item)
            ? l10n.bookingMissingService
            : null,
        child: const ServicePicker(),
      ),
      const SizedBox(height: 16),
      BookingSummary(admin: widget.admin),
      const SizedBox(height: 24),
      BookButton(
        editing: widget.editing,
        admin: widget.admin,
        onMissing: () => setState(() => _showMissing = true),
        onConfirmed: widget.onConfirmed,
      ),
      if (widget.editing) ...[
        const SizedBox(height: 12),
        OutlinePillButton(
          label: l10n.cancelAction,
          onPressed:
              widget.onCancel ??
              () => ref.read(editTargetProvider.notifier).end(),
        ),
      ],
    ];

    return ListView(
      controller:
          widget.scrollController ??
          ref.watch(tabScrollControllerProvider(MobileTab.booking)),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.of(context).padding.top + 14,
        20,
        32,
      ),
      // La edición de la admin reparte sus grupos en dos columnas en pantalla
      // grande (spec 020, RF-15).
      children: widget.editing && widget.admin
          ? [AdminTwoColumns(first: first, second: second)]
          : [...first, ...second],
    );
  }
}

/// Marca una parte sin elegir con un borde y su texto de error (RF-24).
/// Con [marked] y sin [message], solo el borde: la parte ya dice qué pasa.
class _MissingFrame extends StatelessWidget {
  const _MissingFrame({
    required this.message,
    required this.child,
    this.marked = false,
  });

  /// El texto de lo que falta, o `null` si no falta.
  final String? message;
  final bool marked;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    if (message == null && !marked) return child;
    final brand = context.brand;

    return Container(
      key: const ValueKey('missingFrame'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: brand.danger, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          child,
          if (message != null) ...[
            const SizedBox(height: 8),
            Text(
              message,
              style: AppText.sans(
                size: 14,
                weight: FontWeight.w500,
                color: brand.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
