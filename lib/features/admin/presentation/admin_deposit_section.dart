import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/payment_settings_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../booking/logic/pix_code.dart';
import '../../booking/presentation/booking_notices.dart';
import '../../booking/providers/booking_provider.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/deposit_form.dart';
import '../providers/admin_provider.dart';
import 'admin_unsaved.dart';

/// «Seña» en los ajustes del calendario (spec 014, RF-26 a RF-28): el
/// porcentaje, el tipo de clave Pix, la clave, el beneficiario y la ciudad,
/// con su botón de guardar. Avisa si se pide seña sin datos de Pix.
///
/// Copia lo guardado a los campos una sola vez, cuando llega, para no pisar
/// lo que se está escribiendo. Avisa de sus cambios sin guardar aparte del
/// horario (spec 020, RF-16).
class AdminDepositSection extends ConsumerStatefulWidget {
  const AdminDepositSection({super.key});

  @override
  ConsumerState<AdminDepositSection> createState() =>
      _AdminDepositSectionState();
}

class _AdminDepositSectionState extends ConsumerState<AdminDepositSection> {
  final _percent = TextEditingController();
  final _key = TextEditingController();
  final _name = TextEditingController();
  final _city = TextEditingController();
  PixKeyType? _keyType;
  bool _loaded = false;
  bool _saving = false;
  DepositFormErrors? _errors;
  final _guard = GlobalKey<AdminFormGuardState>();

  /// Lo que se compara para saber si hay cambios sin guardar (spec 020).
  List<Object?> _snapshot() => [
    _percent.text,
    _keyType,
    _key.text,
    _name.text,
    _city.text,
  ];

  @override
  void dispose() {
    _percent.dispose();
    _key.dispose();
    _name.dispose();
    _city.dispose();
    super.dispose();
  }

  void _load(PaymentSettingsModel settings) {
    _percent.text = '${settings.depositPercent}';
    _keyType = settings.pixKeyType;
    _key.text = settings.pixKey;
    _name.text = settings.pixName;
    _city.text = settings.pixCity;
    _loaded = true;
  }

  Future<void> _save() async {
    final form = readDepositForm(
      percent: _percent.text,
      keyType: _keyType,
      key: _key.text,
      name: _name.text,
      city: _city.text,
    );
    final settings = form.settings;
    setState(() => _errors = form.errors);
    if (settings == null) return;

    setState(() => _saving = true);
    final saved = await ref
        .read(adminDepositSettingsControllerProvider)
        .save(settings);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) {
      // Muestra lo guardado: la clave normalizada, sin espacios.
      setState(() => _load(settings));
      _guard.currentState?.markSaved();
    }
    showBookingMessage(
      context,
      (l10n) => saved ? l10n.adminDepositSaved : l10n.adminDepositSaveError,
      isError: !saved,
    );
  }

  String? _pixError(AppLocalizations l10n, PixFieldError? error, int max) =>
      switch (error) {
        null => null,
        PixFieldError.tooLong => l10n.adminPixTooLong(max),
        PixFieldError.empty || PixFieldError.invalid => null,
      };

  String? _keyError(AppLocalizations l10n, PixFieldError? error) =>
      switch (error) {
        null => null,
        PixFieldError.empty => l10n.adminPixKeyEmpty,
        PixFieldError.invalid => l10n.adminPixKeyInvalid,
        PixFieldError.tooLong => l10n.adminPixKeyTooLong,
      };

  String _typeLabel(AppLocalizations l10n, PixKeyType type) => switch (type) {
    PixKeyType.cnpj => l10n.adminPixKeyTypeCnpj,
    PixKeyType.cpf => l10n.adminPixKeyTypeCpf,
    PixKeyType.phone => l10n.adminPixKeyTypePhone,
    PixKeyType.email => l10n.adminPixKeyTypeEmail,
    PixKeyType.random => l10n.adminPixKeyTypeRandom,
  };

  @override
  Widget build(BuildContext context) {
    final section = _section(context);
    return AdminFormGuard(
      key: _guard,
      ready: _loaded,
      saving: _saving,
      snapshot: _snapshot,
      child: section,
    );
  }

  Widget _section(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final payment = ref.watch(paymentSettingsProvider);
    final saved = payment.value;

    if (!_loaded) {
      if (saved == null) {
        return FlatCard(
          padding: const EdgeInsets.all(18),
          child: payment.hasError
              ? AppNotice(
                  message: l10n.bookingLoadError,
                  actions: [
                    AppNoticeButton(
                      label: l10n.bookingRetry,
                      onPressed: () => ref.invalidate(paymentSettingsProvider),
                    ),
                  ],
                )
              : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      }
      _load(saved);
    }

    final errors = _errors;
    final fieldStyle = AppText.sans(size: 15, color: brand.inkStrong);
    // RF-28: con seña y sin datos de Pix, no se pide seña a nadie.
    final missingPix =
        saved != null && saved.depositPercent > 0 && !saved.pixReady;

    return FlatCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      borderColor: brand.goldHairlineSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.adminDepositSection,
            style: AppText.serif(size: 19, color: brand.inkStrong),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.adminDepositHelp,
            style: AppText.sans(size: 14, color: brand.inkMuted),
          ),
          if (missingPix) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 20, color: brand.danger),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.adminDepositMissingPix,
                    style: AppText.sans(size: 14, color: brand.danger),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('deposit-percent'),
            controller: _percent,
            keyboardType: TextInputType.number,
            style: fieldStyle,
            decoration: InputDecoration(
              labelText: l10n.adminDepositPercent,
              errorText: errors?.percent == true
                  ? l10n.adminDepositPercentError
                  : null,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<PixKeyType>(
            key: const ValueKey('pix-key-type'),
            initialValue: _keyType,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: l10n.adminPixKeyType,
              errorText: errors?.keyType == true
                  ? l10n.adminPixKeyTypeRequired
                  : null,
            ),
            items: [
              for (final type in PixKeyType.values)
                DropdownMenuItem(
                  value: type,
                  child: Text(_typeLabel(l10n, type), style: fieldStyle),
                ),
            ],
            onChanged: (type) => setState(() => _keyType = type),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('pix-key'),
            controller: _key,
            style: fieldStyle,
            decoration: InputDecoration(
              labelText: l10n.adminPixKey,
              errorText: _keyError(l10n, errors?.key),
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('pix-name'),
            controller: _name,
            style: fieldStyle,
            decoration: InputDecoration(
              labelText: l10n.adminPixName,
              errorText: errors?.name == PixFieldError.empty
                  ? l10n.adminPixNameEmpty
                  : _pixError(l10n, errors?.name, pixNameMaxLength),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('pix-city'),
            controller: _city,
            style: fieldStyle,
            decoration: InputDecoration(
              labelText: l10n.adminPixCity,
              errorText: errors?.city == PixFieldError.empty
                  ? l10n.adminPixCityEmpty
                  : _pixError(l10n, errors?.city, pixCityMaxLength),
            ),
          ),
          const SizedBox(height: 18),
          GoldPillButton(
            key: const ValueKey('deposit-save'),
            label: l10n.adminDepositSave.toUpperCase(),
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
    );
  }
}
