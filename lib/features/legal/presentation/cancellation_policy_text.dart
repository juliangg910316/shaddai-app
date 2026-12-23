import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../booking/providers/booking_provider.dart';
import '../logic/cancellation_policy.dart';

/// El margen escrito en horas y minutos, en el idioma activo (spec 014,
/// RF-38a): «24 horas», «1 hora», «1 hora y 30 minutos», «30 minutos».
String policyMarginLabel(AppLocalizations l10n, int marginMinutes) {
  final (:hours, :minutes) = policyMargin(marginMinutes);
  if (hours == 0) return l10n.policyMinutes(minutes);
  if (minutes == 0) return l10n.policyHours(hours);
  return l10n.policyHoursAndMinutes(
    l10n.policyHours(hours),
    l10n.policyMinutes(minutes),
  );
}

/// El texto de una frase de la lista con el plazo [margin].
String policyLineText(AppLocalizations l10n, PolicyLine line, String margin) =>
    switch (line) {
      PolicyLine.confirmed => l10n.policyConfirmed,
      PolicyLine.deadline => l10n.policyDeadline(margin),
      PolicyLine.late => l10n.policyLate(margin),
      PolicyLine.refund => l10n.policyRefund,
      PolicyLine.exceptional => l10n.policyExceptional,
    };

/// La política de cancelación de la autora (spec 014, RF-37, RF-38), con el
/// margen de edición vigente como plazo; sin las frases del plazo si es 0
/// (RF-38b). Va en los datos de pago, al cancelar un turno con seña y en su
/// página web. Mientras llega el margen, no muestra nada.
class CancellationPolicyText extends ConsumerWidget {
  const CancellationPolicyText({super.key, this.size = 14});

  /// El tamaño del texto: 14 en los diálogos, más grande en la página web.
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final margin = ref.watch(
      calendarSettingsProvider.select((s) => s.value?.editMarginMinutes),
    );
    if (margin == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final marginText = policyMarginLabel(l10n, margin);
    final body = AppText.sans(size: size, color: brand.ink, height: 1.6);

    return Column(
      key: const ValueKey('cancellation-policy'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.policyIntro,
          style: AppText.sans(
            size: size,
            weight: FontWeight.w600,
            color: brand.inkStrong,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 8),
        for (final line in policyLines(marginMinutes: margin))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text('•  ', style: body)),
                Expanded(
                  child: Text(
                    policyLineText(l10n, line, marginText),
                    style: body,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Text(l10n.policyClosing1, style: body),
        const SizedBox(height: 8),
        Text(l10n.policyClosing2, style: body),
      ],
    );
  }
}
