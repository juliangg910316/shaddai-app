import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/utils/capitalize.dart';
import '../../../data/models/booked_service_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../services/logic/price_list_view_logic.dart';
import '../../services/providers/price_list_provider.dart';
import '../logic/bookable_catalog.dart';
import '../logic/recipient.dart';
import '../providers/admin_booking_provider.dart';
import '../providers/booking_provider.dart';
import 'booking_section_title.dart';

/// Lo elegido hasta ahora: la fecha, la hora de inicio y de fin, cada
/// servicio o combo con sus adicionales y su precio, la duración total y el
/// total (spec 005, RF-22; spec 014, RF-9).
/// Solo aparece con una hora o un servicio elegidos. El diálogo de
/// confirmación lo muestra sin su título ([showTitle]).
///
/// Con [admin], empieza por para quién es el turno (spec 007, RF-16).
class BookingSummary extends ConsumerWidget {
  const BookingSummary({super.key, this.showTitle = true, this.admin = false});

  final bool showTitle;
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(bookingSelectionProvider).selection;
    final start = selection.start;
    final day = selection.day;
    final recipient = admin
        ? ref.watch(bookingRecipientProvider.select((s) => s.recipient))
        : null;
    if (start == null && selection.items.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final locale = l10n.localeName;
    // Cada elemento elegido que sigue disponible, con sus adicionales
    // (spec 014, RF-9).
    final items = switch (ref.watch(bookableCatalogProvider)) {
      PriceViewReady(:final value) => availableSnapshotsOf(
        value,
        selection.items,
      ),
      _ => const <BookedServiceModel>[],
    };
    final duration = durationOfItems(items);
    final hm = DateFormat.Hm(locale);
    final body = AppText.sans(size: 15, color: brand.ink, height: 1.5);
    final strong = AppText.sans(
      size: 15,
      weight: FontWeight.w600,
      color: brand.inkStrong,
    );

    Widget row(String label, String value, {TextStyle? style}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: style ?? body)),
        const SizedBox(width: 12),
        Text(value, style: style ?? body),
      ],
    );

    return Column(
      key: const ValueKey('bookingSummary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showTitle) ...[
          BookingSectionTitle(l10n.bookingStepSummary),
          const SizedBox(height: 8),
        ],
        if (recipient != null) ...[
          Text(l10n.bookingSummaryFor(recipient.name.trim()), style: strong),
          Text(_recipientDetail(l10n, recipient), style: body),
          const SizedBox(height: 8),
        ],
        if (day != null)
          Text(
            capitalizeFirst(DateFormat.yMMMMEEEEd(locale).format(day)),
            style: body,
          ),
        if (start != null)
          Text(
            items.isEmpty
                ? hm.format(start)
                : l10n.bookingTimeRange(
                    hm.format(start),
                    hm.format(start.add(Duration(minutes: duration))),
                  ),
            style: body,
          ),
        if (items.isNotEmpty) ...[
          for (final item in items) ...[
            const SizedBox(height: 8),
            row(
              item.name.of(locale),
              formatPrice(
                item.priceCents,
                from: item.priceFrom ? l10n.priceFrom : null,
              ),
              style: strong,
            ),
            for (final addon in item.addons)
              Text(
                '${addon.name.of(locale)} · '
                '${formatPrice(addon.priceCents, addon: true)}',
                style: body,
              ),
          ],
          const SizedBox(height: 8),
          row(l10n.bookingTotalDuration, formatDuration(duration)),
          () {
            final total = totalOfItems(items);
            return row(
              l10n.bookingTotal,
              formatPrice(
                total.cents,
                from: total.from ? l10n.priceFrom : null,
              ),
              style: strong,
            );
          }(),
        ],
      ],
    );
  }
}

/// El WhatsApp de para quién y, si no tiene cuenta, "sin cuenta" (RF-16).
String _recipientDetail(AppLocalizations l10n, Recipient recipient) {
  final phone = recipient.phone.trim();
  return switch (recipient) {
    AccountRecipient() => phone,
    GuestRecipient() => [phone, l10n.bookingSummaryGuest].join(' · '),
  };
}
