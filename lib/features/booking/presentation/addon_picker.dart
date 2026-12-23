import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../data/models/booked_service_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../services/logic/price_list_view_logic.dart';
import '../../services/providers/price_list_provider.dart';
import '../logic/bookable_catalog.dart';
import '../providers/booking_provider.dart';

/// Los adicionales de la categoría del servicio [item], debajo de él cuando
/// está marcado, para marcar los que se quiera (spec 005, RF-18, RF-20,
/// RF-21; spec 014, RF-2). Un combo o un servicio sin adicionales no los
/// muestra (RF-19).
class AddonPicker extends ConsumerWidget {
  const AddonPicker({super.key, required this.item});

  final BookableRef item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marked = ref.watch(
      bookingSelectionProvider.select((state) {
        for (final selected in state.selection.items) {
          if (selected.ref == item) return selected.addonIds;
        }
        return null;
      }),
    );
    final catalog = ref.watch(bookableCatalogProvider);
    if (marked == null ||
        item.kind != BookedKind.service ||
        catalog is! PriceViewReady<BookableCatalog>) {
      return const SizedBox.shrink();
    }
    final addons = availableAddons(catalog.value, item);
    if (addons.isEmpty) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 16, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.bookingStepAddons,
              style: AppText.sans(
                size: 13,
                weight: FontWeight.w600,
                color: brand.inkMuted,
              ),
            ),
          ),
          for (final addon in addons)
            CheckboxListTile(
              value: marked.contains(addon.id),
              onChanged: (_) => ref
                  .read(bookingSelectionProvider.notifier)
                  .toggleAddon(item, addon.id),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: brand.brand,
              checkColor: brand.onBrand,
              title: Text(
                addon.name.of(l10n.localeName),
                style: AppText.sans(size: 15, color: brand.ink),
              ),
              secondary: Text(
                formatPrice(addon.priceCents, addon: true),
                style: AppText.sans(size: 14, color: brand.inkMuted),
              ),
            ),
        ],
      ),
    );
  }
}
