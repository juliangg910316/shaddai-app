import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/utils/capitalize.dart';
import '../../../l10n/app_localizations.dart';
import '../../legal/presentation/cancellation_policy_text.dart';
import '../../services/logic/price_list_view_logic.dart';
import '../logic/bookable_catalog.dart';
import '../logic/deposit.dart';
import '../logic/pix_code.dart';
import '../logic/salon_time.dart';
import '../providers/booking_provider.dart';
import 'pix_qr.dart';

export '../logic/deposit.dart' show DepositPaymentData;

/// Abre los datos de pago de [data] (spec 014, RF-16, RF-22). Con
/// [onBackToLanding] (Web, tras reservar), también "Volver al inicio"
/// (spec 002, RF-22).
Future<void> showDepositPayment(
  BuildContext context,
  DepositPaymentData data, {
  VoidCallback? onBackToLanding,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      DepositPaymentDialog(data: data, onBackToLanding: onBackToLanding),
);

/// Los datos de pago de un turno con seña (spec 014, RF-16, RF-17, RF-22):
/// los detalles del turno, el importe (o la diferencia tras una edición), el
/// QR de Pix con ese importe y el botón para copiar el código «Pix copia e
/// cola», y la política de cancelación (RF-37). El QR se construye con los datos de Pix vigentes (D-9). Ningún
/// pago pasa por la app (RNF-5).
class DepositPaymentDialog extends ConsumerStatefulWidget {
  const DepositPaymentDialog({
    super.key,
    required this.data,
    this.onBackToLanding,
  });

  final DepositPaymentData data;
  final VoidCallback? onBackToLanding;

  @override
  ConsumerState<DepositPaymentDialog> createState() =>
      _DepositPaymentDialogState();
}

class _DepositPaymentDialogState extends ConsumerState<DepositPaymentDialog> {
  bool _copied = false;

  Future<void> _copy(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    setState(() => _copied = true);
    final l10n = AppLocalizations.of(context)!;
    SemanticsService.sendAnnouncement(
      View.of(context),
      l10n.pixCopied,
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Textos en el build: si cambia el idioma con el diálogo abierto, el
    // diálogo también cambia.
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final locale = l10n.localeName;
    final data = widget.data;
    final settings = ref.watch(paymentSettingsProvider).value;
    final start = toSalon(data.start);
    final end = toSalon(data.end);
    final hm = DateFormat.Hm(locale);
    final amount = formatPrice(data.deposit.dueCents);
    final total = totalOfItems(data.items);

    final body = AppText.sans(size: 15, color: brand.ink, height: 1.5);
    final strong = AppText.sans(
      size: 15,
      weight: FontWeight.w600,
      color: brand.inkStrong,
    );

    Widget row(String label, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: strong)),
        const SizedBox(width: 12),
        Text(value, style: strong),
      ],
    );

    final code = settings == null || !settings.pixReady
        ? null
        : pixCopyPaste(
            key: settings.pixKey,
            name: settings.pixName,
            city: settings.pixCity,
            amountCents: data.deposit.dueCents,
            txid: pixTxid(data.appointmentId),
          );

    final actionStyle = AppText.sans(
      size: 12,
      weight: FontWeight.w500,
      spacing: 1.2,
      color: brand.inkMuted,
    );
    final onBackToLanding = widget.onBackToLanding;

    return AlertDialog(
      title: Text(l10n.depositPaymentTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Los detalles del turno (RF-16).
            Text(
              capitalizeFirst(DateFormat.yMMMMEEEEd(locale).format(start)),
              style: body,
            ),
            Text(
              l10n.bookingTimeRange(hm.format(start), hm.format(end)),
              style: body,
            ),
            for (final item in data.items) ...[
              const SizedBox(height: 8),
              row(
                item.name.of(locale),
                formatPrice(
                  item.priceCents,
                  from: item.priceFrom ? l10n.priceFrom : null,
                ),
              ),
              for (final addon in item.addons)
                Text(
                  '${addon.name.of(locale)} · '
                  '${formatPrice(addon.priceCents, addon: true)}',
                  style: body,
                ),
            ],
            const SizedBox(height: 8),
            row(
              l10n.bookingTotal,
              formatPrice(
                total.cents,
                from: total.from ? l10n.priceFrom : null,
              ),
            ),
            Divider(height: 32, color: brand.hairline),
            // El importe: la seña, o la diferencia tras editar (RF-22).
            Text(
              data.difference
                  ? l10n.depositDifference(amount)
                  : l10n.depositAmount(amount),
              style: AppText.sans(
                size: 17,
                weight: FontWeight.w600,
                color: brand.inkStrong,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.depositPaymentHelp,
              style: AppText.sans(size: 14, color: brand.inkMuted),
            ),
            const SizedBox(height: 16),
            if (code == null)
              const Center(child: CircularProgressIndicator(strokeWidth: 2))
            else ...[
              PixQr(code: code, label: l10n.pixQrLabel(amount)),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => _copy(code),
                icon: Icon(Icons.copy, size: 18, color: brand.inkStrong),
                label: Text(
                  l10n.pixCopyAction,
                  style: AppText.sans(
                    size: 14,
                    weight: FontWeight.w600,
                    color: brand.inkStrong,
                  ),
                ),
              ),
              if (_copied) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.check, size: 18, color: brand.inkStrong),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.pixCopied,
                        style: AppText.sans(size: 14, color: brand.inkStrong),
                      ),
                    ),
                  ],
                ),
              ],
            ],
            // La política de cancelación (RF-37).
            Divider(height: 32, color: brand.hairline),
            const CancellationPolicyText(),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            MaterialLocalizations.of(context).closeButtonLabel,
            style: actionStyle,
          ),
        ),
        if (onBackToLanding != null)
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              onBackToLanding();
            },
            child: Text(
              l10n.bookingBackToLanding,
              style: AppText.sans(
                size: 12,
                weight: FontWeight.w600,
                spacing: 1.2,
                color: brand.onBrand,
              ),
            ),
          ),
      ],
    );
  }
}
