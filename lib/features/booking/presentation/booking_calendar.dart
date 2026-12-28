import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/utils/capitalize.dart';
import '../../../core/widgets/legacy_material_bridge.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_frame.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/booking_edit.dart';
import '../logic/booking_window.dart';
import '../logic/salon_time.dart';
import '../providers/booking_provider.dart';

/// El día del salón como fecha local, que es con lo que trabaja
/// `TableCalendar`: así el día no depende de la zona del dispositivo (plan,
/// "Hora del salón en la vista").
DateTime _local(DateTime salonDay) =>
    DateTime(salonDay.year, salonDay.month, salonDay.day);

/// La fecha local de `TableCalendar` como día del salón.
DateTime _salon(DateTime local) =>
    DateTime.utc(local.year, local.month, local.day);

/// El calendario de la reserva: solo deja elegir los días de la ventana que
/// abren y no están bloqueados (spec 005, RF-1 a RF-3). Sin ninguno, un
/// texto y WhatsApp en su lugar.
///
/// En la edición, también el día del turno original aunque ya no cumpla las
/// reglas, y el calendario llega hasta él si está más allá de la ventana
/// (spec 006, RF-5, RF-9).
class BookingCalendar extends ConsumerStatefulWidget {
  const BookingCalendar({super.key});

  @override
  ConsumerState<BookingCalendar> createState() => _BookingCalendarState();
}

class _BookingCalendarState extends ConsumerState<BookingCalendar> {
  /// El mes que se ve; sigue al día elegido cuando cambia.
  DateTime? _focused;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(calendarSettingsProvider).value;
    final day = ref.watch(
      bookingSelectionProvider.select((state) => state.selection.day),
    );
    final today = ref.watch(
      salonNowProvider.select(
        (now) => salonDay(now.value ?? toSalon(ref.read(clockProvider)())),
      ),
    );
    final original = ref.watch(editTargetProvider);
    // Los días cerrados enteros por un cierre (spec 008, RF-13).
    final closures = ref.watch(closureRangesProvider).value ?? const [];
    ref.listen(
      bookingSelectionProvider.select((state) => state.selection.day),
      (_, next) {
        if (next != null) setState(() => _focused = next);
      },
    );
    if (settings == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    // 365 días para la admin, 60 para la clienta (spec 007, RF-12).
    final window = bookingWindow(
      today,
      days: ref.watch(bookingWindowDaysProvider),
    );
    bool selectable(DateTime d) => original == null
        ? isSelectableDay(d, settings, window, closures: closures)
        : isEditDaySelectable(
            d,
            settings,
            window,
            original,
            closures: closures,
          );
    // En la edición siempre se puede elegir al menos el día original.
    if (original == null && !window.days.any(selectable)) {
      return AppNotice(
        message: l10n.bookingNoDaysAvailable,
        actions: const [WhatsappNoticeButton()],
      );
    }

    final brand = context.brand;
    // En el panel en pantalla grande, el mes y los días crecen con el texto
    // en lugar de cortarse (spec 020, RNF-4). En Reservas, como siempre.
    final isLarge = AdminLayout.of(context).isLarge;
    final daysOfWeekHeight = isLarge
        ? math.max(22.0, MediaQuery.textScalerOf(context).scale(10) * 1.5)
        : 22.0;
    final material = MaterialLocalizations.of(context);
    // El rango del calendario: la ventana y, en la edición, el día original.
    final originalDay = original == null ? null : salonDay(original.start);
    final first = originalDay != null && originalDay.isBefore(window.first)
        ? originalDay
        : window.first;
    final last = originalDay != null && originalDay.isAfter(window.last)
        ? originalDay
        : window.last;
    bool inRange(DateTime d) => !d.isBefore(first) && !d.isAfter(last);
    var focused = _focused ?? day ?? window.first;
    if (!inRange(focused)) focused = day ?? window.first;

    // Las flechas de `table_calendar` usan el Material antiguo (spec 019, D-5).
    return LegacyMaterialBridge(
      child: TableCalendar(
        locale: l10n.localeName,
        firstDay: _local(first),
        lastDay: _local(last),
        focusedDay: _local(focused),
        startingDayOfWeek: StartingDayOfWeek.monday,
        availableGestures: AvailableGestures.horizontalSwipe,
        rowHeight: 48,
        daysOfWeekHeight: daysOfWeekHeight,
        selectedDayPredicate: (d) => day != null && isSameDay(_local(day), d),
        enabledDayPredicate: (d) => selectable(_salon(d)),
        onDaySelected: (selected, _) {
          final next = _salon(selected);
          setState(() => _focused = next);
          ref.read(bookingSelectionProvider.notifier).selectDay(next);
        },
        onPageChanged: (page) => _focused = _salon(page),
        // Flechas y mes de al menos 48 px de alto, para tocarlos (RNF-2).
        headerStyle: HeaderStyle(
          formatButtonVisible: false,
          titleCentered: true,
          headerPadding: const EdgeInsets.only(bottom: 8),
          leftChevronIcon: Icon(
            Icons.chevron_left,
            color: brand.accentIcon,
            semanticLabel: material.previousMonthTooltip,
          ),
          rightChevronIcon: Icon(
            Icons.chevron_right,
            color: brand.accentIcon,
            semanticLabel: material.nextMonthTooltip,
          ),
          leftChevronPadding: const EdgeInsets.all(12),
          rightChevronPadding: const EdgeInsets.all(12),
          leftChevronMargin: EdgeInsets.zero,
          rightChevronMargin: EdgeInsets.zero,
        ),
        calendarBuilders: CalendarBuilders(
          // "Noviembre de 2026" / "Novembro de 2026".
          headerTitleBuilder: (context, month) => ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 48,
              maxHeight: isLarge ? double.infinity : 48,
            ),
            child: Center(
              heightFactor: isLarge ? 1 : null,
              child: Text(
                capitalizeFirst(
                  DateFormat.yMMMM(l10n.localeName).format(month),
                ),
                textAlign: TextAlign.center,
                style: AppText.serif(
                  size: 18,
                  color: brand.inkStrong,
                  spacing: 0.5,
                ),
              ),
            ),
          ),
        ),
        daysOfWeekStyle: DaysOfWeekStyle(
          // Inicial del día en el idioma activo: L M X… / S T Q…
          dowTextFormatter: (date, locale) =>
              DateFormat.E(locale).format(date)[0].toUpperCase(),
          weekdayStyle: AppText.sans(
            size: 10,
            color: brand.inkMuted,
            spacing: 0.8,
          ),
          weekendStyle: AppText.sans(
            size: 10,
            color: brand.accentText,
            spacing: 0.8,
          ),
        ),
        calendarStyle: CalendarStyle(
          cellMargin: const EdgeInsets.all(4),
          defaultTextStyle: AppText.sans(size: 14, color: brand.ink),
          weekendTextStyle: AppText.sans(size: 14, color: brand.accentText),
          // Días de otro mes y días que no se pueden elegir: más suaves, pero
          // legibles.
          outsideTextStyle: AppText.sans(size: 14, color: brand.inkMuted),
          disabledTextStyle: AppText.sans(
            size: 14,
            weight: FontWeight.w300,
            color: brand.inkMuted,
          ),
          todayDecoration: BoxDecoration(
            color: brand.accent.withValues(alpha: 0.28),
            shape: BoxShape.circle,
          ),
          todayTextStyle: AppText.sans(size: 14, color: brand.inkStrong),
          selectedDecoration: BoxDecoration(
            color: brand.brand,
            shape: BoxShape.circle,
          ),
          selectedTextStyle: AppText.sans(
            size: 14,
            weight: FontWeight.w500,
            color: brand.onBrand,
          ),
        ),
      ),
    );
  }
}
