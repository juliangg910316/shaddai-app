import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/preferences/preferences_logic.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../preferences/providers/preferences_provider.dart';
import '../legal_content.dart';
import '../logic/legal_links.dart';
import 'cancellation_policy_text.dart';

/// Título de [page].
String legalPageTitle(AppLocalizations l10n, LegalPage page) => switch (page) {
  LegalPage.privacy => l10n.legalPrivacyTitle,
  LegalPage.deleteAccount => l10n.legalDeleteTitle,
  LegalPage.cancellationPolicy => l10n.policyTitle,
};

/// Las secciones de [page], cada una con su encabezado y su texto, con los
/// datos de [LegalContent] ya puestos (RF-13, RF-14).
List<(String, String)> legalSections(AppLocalizations l10n, LegalPage page) {
  const email = LegalContent.email;
  const whatsapp = LegalContent.whatsappDisplay;
  return switch (page) {
    LegalPage.privacy => [
      (
        l10n.legalPrivacyControllerTitle,
        l10n.legalPrivacyControllerBody(
          LegalContent.companyName,
          LegalContent.cnpj,
        ),
      ),
      (l10n.legalPrivacyDataTitle, l10n.legalPrivacyDataBody),
      (l10n.legalPrivacyPurposeTitle, l10n.legalPrivacyPurposeBody),
      (l10n.legalPrivacySharingTitle, l10n.legalPrivacySharingBody),
      (l10n.legalPrivacyRetentionTitle, l10n.legalPrivacyRetentionBody),
      (l10n.legalPrivacyRightsTitle, l10n.legalPrivacyRightsBody),
      (
        l10n.legalPrivacyContactTitle,
        l10n.legalPrivacyContactBody(email, whatsapp),
      ),
      (l10n.legalPrivacyMinorsTitle, l10n.legalPrivacyMinorsBody),
      (l10n.legalPrivacyChangesTitle, l10n.legalPrivacyChangesBody),
    ],
    LegalPage.deleteAccount => [
      (l10n.legalDeleteFromAppTitle, l10n.legalDeleteFromAppBody),
      (l10n.legalDeleteDeletedTitle, l10n.legalDeleteDeletedBody),
      (l10n.legalDeleteKeptTitle, l10n.legalDeleteKeptBody),
      (
        l10n.legalDeleteWithoutAppTitle,
        l10n.legalDeleteWithoutAppBody(email, whatsapp),
      ),
      (l10n.legalDeleteDeadlineTitle, l10n.legalDeleteDeadlineBody),
    ],
    // Su texto es [CancellationPolicyText], con el margen (spec 014).
    LegalPage.cancellationPolicy => const [],
  };
}

/// Una página legal en la web, sin sesión (spec 013, RF-13 a RF-15; plan
/// D-4): título, fecha, «Ler em português» / «Leer en español», sus
/// secciones, los enlaces a las otras páginas y el responsable con su CNPJ.
/// La política de cancelación muestra su texto con el margen de edición
/// vigente (spec 014, RF-39), y la privacidad la enlaza.
///
/// Con `?lang=es|pt` ([languageQuery]) se abre en ese idioma y lo guarda,
/// como el selector de la barra (D-5).
class LegalPageView extends ConsumerStatefulWidget {
  const LegalPageView({super.key, required this.page, this.languageQuery});

  final LegalPage page;
  final String? languageQuery;

  @override
  ConsumerState<LegalPageView> createState() => _LegalPageViewState();
}

class _LegalPageViewState extends ConsumerState<LegalPageView> {
  @override
  void initState() {
    super.initState();
    _applyLanguageQuery();
  }

  @override
  void didUpdateWidget(LegalPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languageQuery != widget.languageQuery) _applyLanguageQuery();
  }

  /// Fuera de la construcción: no se cambia un provider mientras se pinta.
  void _applyLanguageQuery() {
    final language = languageFromQuery(widget.languageQuery);
    if (language == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(languagePreferenceProvider.notifier).select(language);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final page = widget.page;
    final others = [
      for (final other in LegalPage.values)
        if (other != page) other,
    ];
    final otherLanguage = l10n.localeName.startsWith('pt')
        ? AppLanguage.es
        : AppLanguage.pt;
    final date = DateFormat.yMMMMd(l10n.localeName)
        .format(LegalContent.lastUpdated);

    final linkStyle = TextButton.styleFrom(
      foregroundColor: brand.accentText,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.centerLeft,
    );

    return Material(
      color: brand.background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 56),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                legalPageTitle(l10n, page),
                style: AppText.serif(size: 36, color: brand.inkStrong),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.legalLastUpdated(date),
              style: AppText.sans(size: 13, color: brand.inkMuted),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => ref
                  .read(languagePreferenceProvider.notifier)
                  .select(otherLanguage),
              style: linkStyle,
              child: Text(
                l10n.legalReadInOtherLanguage,
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w600,
                  color: brand.accentText,
                ),
              ),
            ),
            const SizedBox(height: 16),
            switch (page) {
              LegalPage.privacy || LegalPage.deleteAccount => Text(
                page == LegalPage.privacy
                    ? l10n.legalPrivacyIntro
                    : l10n.legalDeleteIntro,
                style: AppText.sans(size: 16, color: brand.ink, height: 1.7),
              ),
              LegalPage.cancellationPolicy => const CancellationPolicyText(
                size: 16,
              ),
            },
            for (final (title, body) in legalSections(l10n, page)) ...[
              const SizedBox(height: 32),
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: AppText.serif(size: 24, color: brand.inkStrong),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                body,
                style: AppText.sans(size: 15, color: brand.ink, height: 1.7),
              ),
            ],
            const SizedBox(height: 40),
            Divider(color: brand.hairline, height: 1),
            const SizedBox(height: 16),
            for (final other in others)
              TextButton(
                onPressed: () => context.go(other.route),
                style: linkStyle,
                child: Text(
                  legalPageTitle(l10n, other),
                  style: AppText.sans(
                    size: 14,
                    weight: FontWeight.w600,
                    color: brand.accentText,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Text(
              l10n.legalControllerLine(
                LegalContent.companyName,
                LegalContent.cnpj,
              ),
              style: AppText.sans(size: 13, color: brand.inkMuted),
            ),
            Text(
              '${LegalContent.email} · ${LegalContent.whatsappDisplay}',
              style: AppText.sans(size: 13, color: brand.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
