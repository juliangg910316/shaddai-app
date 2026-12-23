import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/app_localizations.dart';
import '../app_version.dart';
import '../platform/external_links.dart';
import '../theme/app_text.dart';
import '../theme/brand_colors.dart';
import '../widgets/app_widgets.dart';
import '../widgets/brand_logo.dart';

/// Pide actualizar la app y no deja usar el resto (spec 013, RF-9). Está
/// por encima del navegador de la app (plan D-9): no usa nada que necesite
/// `Navigator` ni `Overlay`.
class UpdateRequiredView extends ConsumerWidget {
  const UpdateRequiredView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    return Scaffold(
      backgroundColor: brand.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandLogo(size: 76)),
                  const SizedBox(height: 26),
                  Text(
                    l10n.updateRequiredTitle,
                    textAlign: TextAlign.center,
                    style: AppText.serif(size: 30, color: brand.inkStrong),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.updateRequiredBody,
                    textAlign: TextAlign.center,
                    style: AppText.sans(
                      size: 15,
                      weight: FontWeight.w300,
                      color: brand.inkMuted,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 34),
                  GoldPillButton(
                    label: l10n.updateRequiredAction,
                    onPressed: () => ref.read(externalLinkLauncherProvider)(
                      storeLinkFor(defaultTargetPlatform),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
