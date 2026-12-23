import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_text.dart';
import '../../../../l10n/app_localizations.dart';

/// Botón «Iniciar sesión con Apple» (spec 013, RF-21, RNF-6), en Android,
/// iOS y Web.
///
/// *Excepción de color*, como [GoogleBrandButton]: sigue la guía de Apple,
/// negro con texto blanco en tema claro y blanco con texto negro en oscuro,
/// con su logotipo.
class AppleBrandButton extends StatelessWidget {
  const AppleBrandButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  static const logoAsset = 'assets/images/apple_logo.svg';
  static const _black = Color(0xFF000000);
  static const _white = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fill = dark ? _white : _black;
    final ink = dark ? _black : _white;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(fill),
          foregroundColor: WidgetStatePropertyAll(ink),
          overlayColor: WidgetStatePropertyAll(ink.withValues(alpha: 0.12)),
          elevation: const WidgetStatePropertyAll(0),
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(vertical: 17, horizontal: 24),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // El logotipo es decorativo: el texto ya dice qué hace.
            ExcludeSemantics(
              child: SvgPicture.asset(
                logoAsset,
                width: 20,
                height: 20,
                colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.appleSignInAction,
                textAlign: TextAlign.center,
                // Sin el espaciado de letras del tema de los botones, como el
                // de Google.
                style: AppText.sans(
                  size: 16,
                  weight: FontWeight.w500,
                  color: ink,
                  spacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
