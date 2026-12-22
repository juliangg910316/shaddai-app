import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/external_links.dart';
import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../logic/legal_links.dart';

/// El enlace a una página legal (spec 013, RF-16, RF-17; plan § 3). En la
/// web abre su ruta; en Android/iOS, la página de dshaddai.com en el
/// navegador, en el idioma elegido (D-5).
class LegalLink extends ConsumerWidget {
  const LegalLink({super.key, this.page = LegalPage.privacy, this.color});

  final LegalPage page;

  /// Color del texto; por defecto, el dorado para texto ([accentText]). Sobre
  /// la superficie de marca, el que toque para ella.
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final color = this.color ?? context.brand.accentText;
    final label = switch (page) {
      LegalPage.privacy => l10n.privacyPolicyLink,
      LegalPage.deleteAccount => l10n.legalDeleteTitle,
      LegalPage.cancellationPolicy => l10n.policyTitle,
    };

    void open() {
      if (ref.read(isWebProvider)) {
        context.go(page.route);
      } else {
        final language = Localizations.localeOf(context).languageCode;
        ref.read(externalLinkLauncherProvider)(legalPageUri(page, language));
      }
    }

    return TextButton(
      onPressed: open,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: Text(
        label,
        style: AppText.sans(size: 13, weight: FontWeight.w500, color: color)
            .copyWith(
              decoration: TextDecoration.underline,
              decorationColor: color,
            ),
      ),
    );
  }
}
