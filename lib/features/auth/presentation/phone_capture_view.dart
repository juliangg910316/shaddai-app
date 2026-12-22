import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../core/widgets/whatsapp_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../booking/logic/whatsapp.dart';
import '../logic/profile_completion.dart';
import '../providers/auth_provider.dart';

/// La captura al registrarse: el WhatsApp (spec 003, spec 009) y, si Apple
/// no dio el nombre, «Tu nombre» antes (spec 013, RF-23). El router vuelve a
/// `next` cuando la ficha está completa.
class PhoneCaptureView extends ConsumerStatefulWidget {
  const PhoneCaptureView({super.key});

  @override
  ConsumerState<PhoneCaptureView> createState() => _PhoneCaptureViewState();
}

class _PhoneCaptureViewState extends ConsumerState<PhoneCaptureView> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isLoading = false;

  /// Si se intentó guardar un número no válido (spec 009, RF-27).
  bool _invalid = false;

  /// Si se intentó guardar sin nombre (spec 013, RF-23).
  bool _nameMissing = false;

  @override
  void initState() {
    super.initState();
    // Si ya tenía WhatsApp y solo falta el nombre, aparece escrito en cuanto
    // llega la ficha, salvo que ya se haya empezado a escribir.
    ref.listenManual(currentUserProvider, (_, next) {
      final phone = next.value?.phoneNumber;
      if (phone != null && _phoneController.text.isEmpty) {
        _phoneController.text = phone;
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save({required bool askName}) async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final nameMissing = askName && name.isEmpty;
    // La misma validación que al cambiarlo desde el perfil y que la de una
    // persona sin cuenta (spec 009, D-7; spec 007).
    final invalid = !isValidWhatsApp(phone);
    if (nameMissing || invalid) {
      setState(() {
        _nameMissing = nameMissing;
        _invalid = invalid;
      });
      return;
    }

    setState(() {
      _nameMissing = false;
      _invalid = false;
      _isLoading = true;
    });

    final user = ref.read(currentUserProvider).value;
    if (user != null) {
      await ref
          .read(userRepositoryProvider)
          .completeProfile(user.uid, phone: phone, name: askName ? name : null);
      // Firestore suele mandar la ficha nueva antes de que termine la
      // escritura: el router ya ha salido de la captura y esta pantalla no
      // está, así que no queda nada que refrescar.
      if (!mounted) return;
      // Forzar refresco para que GoRouter detecte que ya está completa
      ref.invalidate(currentUserProvider);
    }

    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final user = ref.watch(currentUserProvider).value;
    final askName = user != null && needsName(user);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sello de la marca, igual que en la pantalla de acceso
              const Center(child: BrandLogo(size: 76)),
              const SizedBox(height: 26),
              Center(
                child: Text(
                  l10n.completeProfileTitle,
                  style: AppText.serif(size: 30, color: brand.inkStrong),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: SizedBox(
                  width: 260,
                  child: Text(
                    l10n.completeProfileSubtitle,
                    textAlign: TextAlign.center,
                    style: AppText.sans(
                      size: 15,
                      weight: FontWeight.w300,
                      color: brand.inkMuted,
                      height: 1.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 34),
              if (askName) ...[
                TextField(
                  key: const ValueKey('capture-name'),
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: l10n.captureNameLabel,
                    errorText: _nameMissing ? l10n.captureNameRequired : null,
                  ),
                ),
                const SizedBox(height: 20),
              ],
              WhatsAppField(
                controller: _phoneController,
                errorText: _invalid ? l10n.whatsAppInvalid : null,
              ),
              const SizedBox(height: 30),
              if (_isLoading)
                const SizedBox(
                  height: 54,
                  child: Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else
                GoldPillButton(
                  label: l10n.saveAndContinueAction,
                  onPressed: () => _save(askName: askName),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
