import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/shop_invoice_model.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../data/models/user_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/providers/admin_provider.dart';
import '../../booking/logic/recipient.dart';
import '../../booking/logic/salon_time.dart';
import '../../booking/providers/booking_provider.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_frame.dart';
import '../../admin/presentation/admin_unsaved.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_invoice_rules.dart';
import '../logic/shop_product_rules.dart';
import '../providers/shop_invoice_provider.dart';
import '../providers/shop_provider.dart';
import 'shop_invoice_widgets.dart';

enum _ClientMode { none, registered, free }

class _LineDraft {
  _LineDraft({required this.productId, String? initialPrice})
    : priceController = initialPrice != null
          ? TextEditingController(text: initialPrice)
          : null;

  final String productId;
  int quantity = 1;
  final TextEditingController? priceController;

  void dispose() => priceController?.dispose();
}

/// Formulario de nueva factura de tienda para Venta, Troca y Devolución al
/// proveedor (spec 018, RF-11 a RF-20, RNF-1 a RNF-4, RNF-6).
class AdminShopInvoiceFormView extends ConsumerStatefulWidget {
  const AdminShopInvoiceFormView({super.key});

  @override
  ConsumerState<AdminShopInvoiceFormView> createState() =>
      _AdminShopInvoiceFormViewState();
}

class _AdminShopInvoiceFormViewState
    extends ConsumerState<AdminShopInvoiceFormView> {
  final _discountController = TextEditingController();
  final _clientNameController = TextEditingController();
  final _clientPhoneController = TextEditingController();
  final _supplierController = TextEditingController();
  final _notesController = TextEditingController();

  ShopInvoiceType _type = ShopInvoiceType.sale;
  late DateTime _selectedDay;
  final List<_LineDraft> _items = [];
  final List<_LineDraft> _returnedItems = [];
  ShopPaymentMethod? _paymentMethod;

  _ClientMode _clientMode = _ClientMode.none;
  UserModel? _selectedClient;

  Map<ShopInvoiceField, ShopInvoiceFieldError> _errors = const {};
  Map<String, ShopInvoiceFieldError> _linePriceErrors = const {};
  String? _serverError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = ref.read(clockProvider)();
    _selectedDay = salonDay(toSalon(now));
  }

  @override
  void dispose() {
    _discountController.dispose();
    _clientNameController.dispose();
    _clientPhoneController.dispose();
    _supplierController.dispose();
    _notesController.dispose();
    for (final line in _items) {
      line.dispose();
    }
    for (final line in _returnedItems) {
      line.dispose();
    }
    super.dispose();
  }

  String _formatCentsForInput(int cents) {
    final whole = cents ~/ 100;
    final frac = (cents % 100).toString().padLeft(2, '0');
    return '$whole,$frac';
  }

  void _clearLinesAndTypeSpecificFields() {
    for (final line in _items) {
      line.dispose();
    }
    for (final line in _returnedItems) {
      line.dispose();
    }
    _items.clear();
    _returnedItems.clear();
    _discountController.clear();
    _paymentMethod = null;
    _clientMode = _ClientMode.none;
    _selectedClient = null;
    _clientNameController.clear();
    _clientPhoneController.clear();
    _supplierController.clear();
    _errors = const {};
    _linePriceErrors = const {};
    _serverError = null;
  }

  Future<void> _onSelectType(ShopInvoiceType nextType) async {
    if (_saving || nextType == _type) return;
    final hasLoadedLines = _items.isNotEmpty || _returnedItems.isNotEmpty;
    if (!hasLoadedLines) {
      setState(() {
        _type = nextType;
        _clearLinesAndTypeSpecificFields();
      });
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final l10n = AppLocalizations.of(dialogContext)!;
        final brand = dialogContext.brand;
        return AlertDialog(
          key: const ValueKey('shop-invoice-switch-type-dialog'),
          title: Text(l10n.adminShopInvoiceSwitchTypeTitle),
          content: SingleChildScrollView(
            child: Text(
              l10n.adminShopInvoiceSwitchTypeBody,
              style: AppText.sans(size: 15, color: brand.ink, height: 1.5),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('shop-dialog-cancel'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                l10n.cancelKeep,
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w500,
                  color: brand.inkMuted,
                ),
              ),
            ),
            ElevatedButton(
              key: const ValueKey('shop-invoice-switch-type-confirm'),
              style: ElevatedButton.styleFrom(
                backgroundColor: brand.brand,
                foregroundColor: brand.onPhoto,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.adminShopInvoiceSwitchTypeConfirm),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      setState(() {
        _type = nextType;
        _clearLinesAndTypeSpecificFields();
      });
    }
  }

  Future<void> _pickDate(DateTime now) async {
    if (_saving) return;
    final today = salonDay(toSalon(now));
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay.isAfter(today) ? today : _selectedDay,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
    );
    if (picked != null && mounted) {
      setState(() {
        // Como el día inicial (UTC), para que [_snapshot] los compare igual.
        _selectedDay = salonDay(picked);
        _errors = Map.of(_errors)..remove(ShopInvoiceField.invoiceDate);
      });
    }
  }

  Future<void> _openProductPicker({
    required List<ShopProductModel> allProducts,
    required bool isReturnedList,
  }) async {
    if (_saving) return;
    final itemIds = _items.map((e) => e.productId).toSet();
    final returnedIds = _returnedItems.map((e) => e.productId).toSet();

    final available = allProducts.where((p) {
      if (isReturnedList) {
        if (returnedIds.contains(p.id) || itemIds.contains(p.id)) {
          return false;
        }
        return p.stock < shopMaxStock;
      }
      if (!p.isActive || p.stock <= 0) return false;
      if (itemIds.contains(p.id)) return false;
      if (_type == ShopInvoiceType.exchange && returnedIds.contains(p.id)) {
        return false;
      }
      return true;
    }).toList();

    final selected = await showDialog<ShopProductModel>(
      context: context,
      builder: (dialogContext) => _ProductPickerDialog(products: available),
    );

    if (selected != null && mounted) {
      setState(() {
        if (isReturnedList) {
          _returnedItems.add(_LineDraft(productId: selected.id));
          _errors = Map.of(_errors)..remove(ShopInvoiceField.returnedItems);
        } else {
          final initialPrice = _type == ShopInvoiceType.supplierReturn
              ? _formatCentsForInput(selected.costCents ?? 0)
              : null;
          _items.add(
            _LineDraft(productId: selected.id, initialPrice: initialPrice),
          );
          _errors = Map.of(_errors)..remove(ShopInvoiceField.items);
          if (_type == ShopInvoiceType.supplierReturn) {
            _maybeSuggestSupplier(allProducts);
          }
        }
        _serverError = null;
      });
    }
  }

  void _maybeSuggestSupplier(List<ShopProductModel> allProducts) {
    if (_supplierController.text.trim().isNotEmpty || _items.isEmpty) return;
    final byId = {for (final p in allProducts) p.id: p};
    String? shared;
    for (final line in _items) {
      final supplier = byId[line.productId]?.supplier?.trim();
      if (supplier == null || supplier.isEmpty) return;
      if (shared == null) {
        shared = supplier;
      } else if (shared != supplier) {
        return;
      }
    }
    if (shared != null) {
      _supplierController.text = shared;
    }
  }

  Future<void> _openClientPicker() async {
    if (_saving) return;
    final selected = await showDialog<UserModel>(
      context: context,
      builder: (dialogContext) => const _ClientPickerDialog(),
    );
    if (selected != null && mounted) {
      setState(() {
        _selectedClient = selected;
        _errors = Map.of(_errors)
          ..remove(ShopInvoiceField.clientName)
          ..remove(ShopInvoiceField.clientPhone);
      });
    }
  }

  ShopInvoiceTotals _computeLiveTotals(Map<String, ShopProductModel> byId) {
    final itemCalcs = <ShopInvoiceLineCalc>[];
    for (final line in _items) {
      final product = byId[line.productId];
      if (product == null) continue;
      final unitCents = _type == ShopInvoiceType.supplierReturn
          ? (parseShopPriceCents(
                  line.priceController?.text ?? '',
                  allowZero: true,
                ) ??
                0)
          : product.priceCents;
      itemCalcs.add(
        ShopInvoiceLineCalc(quantity: line.quantity, unitPriceCents: unitCents),
      );
    }

    final returnedCalcs = <ShopInvoiceLineCalc>[];
    if (_type == ShopInvoiceType.exchange) {
      for (final line in _returnedItems) {
        final product = byId[line.productId];
        if (product == null) continue;
        returnedCalcs.add(
          ShopInvoiceLineCalc(
            quantity: line.quantity,
            unitPriceCents: product.priceCents,
          ),
        );
      }
    }

    final discountRaw = _discountController.text.trim();
    final discountCents = discountRaw.isEmpty
        ? 0
        : (parseShopPriceCents(discountRaw, allowZero: true) ?? 0);

    return computeShopInvoiceTotals(
      type: _type,
      items: itemCalcs,
      returnedItems: returnedCalcs,
      discountCents: discountCents,
    );
  }

  /// Lo que se compara para saber si hay cambios sin guardar (spec 020). Cada
  /// lista de líneas va precedida de su largo, para no confundirlas.
  List<Object?> _snapshot() => [
    _type,
    _selectedDay,
    for (final lines in [_items, _returnedItems]) ...[
      lines.length,
      for (final line in lines) ...[
        line.productId,
        line.quantity,
        line.priceController?.text,
      ],
    ],
    _discountController.text,
    _paymentMethod,
    _clientMode,
    _selectedClient?.uid,
    _clientNameController.text,
    _clientPhoneController.text,
    _supplierController.text,
    _notesController.text,
  ];

  Future<void> _submit(List<ShopProductModel> products) async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final now = ref.read(clockProvider)();
    final invoiceDate = resolveInvoiceDate(fromSalon(_selectedDay), now);

    final input = ShopInvoiceFormInput(
      type: _type,
      invoiceDate: invoiceDate,
      items: [
        for (final line in _items)
          ShopInvoiceFormLineInput(
            productId: line.productId,
            quantity: line.quantity,
            unitPriceText: line.priceController?.text,
          ),
      ],
      returnedItems: [
        for (final line in _returnedItems)
          ShopInvoiceFormLineInput(
            productId: line.productId,
            quantity: line.quantity,
          ),
      ],
      discountText: _discountController.text,
      paymentMethod: _paymentMethod,
      clientId: _clientMode == _ClientMode.registered
          ? _selectedClient?.uid
          : null,
      clientName: _clientMode == _ClientMode.free
          ? _clientNameController.text
          : (_clientMode == _ClientMode.registered
                ? (_selectedClient?.displayName ?? '')
                : ''),
      clientPhone: _clientMode == _ClientMode.free
          ? _clientPhoneController.text
          : (_clientMode == _ClientMode.registered
                ? (_selectedClient?.phoneNumber ?? '')
                : ''),
      supplier: _type == ShopInvoiceType.supplierReturn
          ? _supplierController.text
          : '',
      notes: _notesController.text,
    );

    final validation = validateShopInvoiceForm(
      input,
      products: products,
      now: now,
    );

    if (!validation.isValid) {
      String? bannerError;
      if (validation.duplicateTagProduct != null) {
        final dup = validation.duplicateTagProduct!;
        bannerError = l10n.adminShopInvoiceErrorDuplicateTagCode(
          dup.name,
          dup.tagCode,
        );
      }
      setState(() {
        _errors = validation.errors;
        _linePriceErrors = validation.linePriceErrors;
        _serverError = bannerError;
      });
      return;
    }

    setState(() {
      _saving = true;
      _errors = const {};
      _linePriceErrors = const {};
      _serverError = null;
    });

    final result = await ref
        .read(shopInvoiceActionsProvider)
        .createInvoice(validation.data!);

    if (!mounted) return;

    if (result.isOk) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.adminShopInvoiceCreated)));
      if (!ref.read(isWebProvider) && context.canPop()) {
        context.pop();
        return;
      }
      context.go('/admin/shop/invoices');
      return;
    }

    setState(() {
      _saving = false;
      _serverError = shopInvoiceRejectionText(l10n, result);
    });
  }

  String _fieldErrorText(
    AppLocalizations l10n,
    ShopInvoiceField field,
    ShopInvoiceFieldError error,
  ) {
    return switch (error) {
      ShopInvoiceFieldError.required => switch (field) {
        ShopInvoiceField.items => l10n.adminShopInvoiceErrorItemsRequired,
        ShopInvoiceField.returnedItems =>
          l10n.adminShopInvoiceErrorReturnedRequired,
        ShopInvoiceField.paymentMethod =>
          l10n.adminShopInvoiceErrorPaymentRequired,
        _ => l10n.adminShopErrorRequired,
      },
      ShopInvoiceFieldError.futureDate => l10n.adminShopInvoiceErrorFutureDate,
      ShopInvoiceFieldError.tooManyLines =>
        l10n.adminShopInvoiceErrorTooManyLines,
      ShopInvoiceFieldError.invalidPrice =>
        l10n.adminShopInvoiceErrorInvalidPrice,
      ShopInvoiceFieldError.invalidDiscount =>
        l10n.adminShopInvoiceErrorInvalidDiscount,
      ShopInvoiceFieldError.discountExceedsTotal =>
        l10n.adminShopInvoiceErrorDiscountExceedsTotal,
      ShopInvoiceFieldError.tooLong => switch (field) {
        ShopInvoiceField.clientName => l10n.adminShopErrorTooLong(
          shopInvoiceMaxClientNameLength,
        ),
        ShopInvoiceField.clientPhone => l10n.adminShopErrorTooLong(
          shopInvoiceMaxClientPhoneLength,
        ),
        ShopInvoiceField.supplier => l10n.adminShopErrorTooLong(
          shopMaxSupplierLength,
        ),
        ShopInvoiceField.notes => l10n.adminShopErrorTooLong(
          shopMaxNotesLength,
        ),
        _ => l10n.adminShopErrorTooLong(shopMaxNotesLength),
      },
      ShopInvoiceFieldError.duplicateTagCode => l10n.adminShopInvoiceSaveError,
      _ => l10n.adminShopInvoiceSaveError,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final now = ref.watch(clockProvider)();
    final productsAsync = ref.watch(shopProductsStreamProvider);

    return AdminFormGuard(
      saving: _saving,
      snapshot: _snapshot,
      child: Scaffold(
        backgroundColor: brand.background,
        appBar: AppBar(title: Text(l10n.adminShopInvoiceFormTitle)),
        body: productsAsync.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          error: (_, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: AppNotice(
                message: l10n.adminShopLoadError,
                actions: [
                  AppNoticeButton(
                    label: l10n.adminShopRetry,
                    onPressed: () => ref.invalidate(shopProductsStreamProvider),
                  ),
                ],
              ),
            ),
          ),
          data: (products) {
            final byId = {for (final p in products) p.id: p};
            final totals = _computeLiveTotals(byId);
            final showDiscount =
                _type != ShopInvoiceType.exchange || totals.grossTotalCents > 0;
            final showPayment =
                _type == ShopInvoiceType.sale ||
                (_type == ShopInvoiceType.exchange &&
                    totals.grossTotalCents > 0);
            final locale = Localizations.localeOf(context).toLanguageTag();

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                // En pantalla grande, el ancho lo limitan las columnas.
                constraints: BoxConstraints(
                  maxWidth: AdminLayout.of(context).isLarge
                      ? double.infinity
                      : 760,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  child: AdminTwoColumns(
                    gap: 20,
                    first: [
                      if (_serverError != null) ...[
                        AppNotice(message: _serverError!, actions: const []),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        l10n.adminShopInvoiceTypeLabel,
                        style: AppText.sans(
                          size: 14,
                          weight: FontWeight.w600,
                          color: brand.inkStrong,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final type in ShopInvoiceType.values)
                            _SelectableChipButton(
                              key: ValueKey(
                                'shop-invoice-type-${type.wireValue}',
                              ),
                              label: shopInvoiceTypeLabel(l10n, type),
                              selected: _type == type,
                              onPressed: _saving
                                  ? null
                                  : () => _onSelectType(type),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _DateSection(
                        selectedDay: _selectedDay,
                        locale: locale,
                        errorText: _errors[ShopInvoiceField.invoiceDate] != null
                            ? _fieldErrorText(
                                l10n,
                                ShopInvoiceField.invoiceDate,
                                _errors[ShopInvoiceField.invoiceDate]!,
                              )
                            : null,
                        onPressed: _saving ? null : () => _pickDate(now),
                      ),
                      const SizedBox(height: 20),
                      if (_type == ShopInvoiceType.exchange) ...[
                        _LinesSection(
                          title: l10n.adminShopInvoiceReturnedTitle,
                          addButtonKey: const ValueKey(
                            'shop-invoice-add-returned',
                          ),
                          addLabel: l10n.adminShopInvoiceAddReturnedAction,
                          lines: _returnedItems,
                          productsById: byId,
                          isReturnedList: true,
                          isSupplierReturn: false,
                          saving: _saving,
                          sectionError:
                              _errors[ShopInvoiceField.returnedItems] != null
                              ? _fieldErrorText(
                                  l10n,
                                  ShopInvoiceField.returnedItems,
                                  _errors[ShopInvoiceField.returnedItems]!,
                                )
                              : null,
                          linePriceErrors: const {},
                          onAddPressed: () => _openProductPicker(
                            allProducts: products,
                            isReturnedList: true,
                          ),
                          onChanged: () => setState(() => _serverError = null),
                        ),
                        const SizedBox(height: 20),
                      ],
                      _LinesSection(
                        title: _type == ShopInvoiceType.exchange
                            ? l10n.adminShopInvoiceTakenTitle
                            : l10n.adminShopInvoiceItemsTitle,
                        addButtonKey: const ValueKey('shop-invoice-add-item'),
                        addLabel: l10n.adminShopInvoiceAddItemAction,
                        lines: _items,
                        productsById: byId,
                        isReturnedList: false,
                        isSupplierReturn:
                            _type == ShopInvoiceType.supplierReturn,
                        saving: _saving,
                        sectionError: _errors[ShopInvoiceField.items] != null
                            ? _fieldErrorText(
                                l10n,
                                ShopInvoiceField.items,
                                _errors[ShopInvoiceField.items]!,
                              )
                            : null,
                        linePriceErrors: _linePriceErrors,
                        onAddPressed: () => _openProductPicker(
                          allProducts: products,
                          isReturnedList: false,
                        ),
                        onChanged: () => setState(() => _serverError = null),
                      ),
                    ],
                    second: [
                      _TotalsCard(
                        type: _type,
                        totals: totals,
                        showDiscount: showDiscount,
                        discountController: _discountController,
                        discountError:
                            _errors[ShopInvoiceField.discount] != null
                            ? _fieldErrorText(
                                l10n,
                                ShopInvoiceField.discount,
                                _errors[ShopInvoiceField.discount]!,
                              )
                            : null,
                        saving: _saving,
                        onDiscountChanged: () => setState(() {
                          _errors = Map.of(_errors)
                            ..remove(ShopInvoiceField.discount);
                        }),
                      ),
                      if (showPayment) ...[
                        const SizedBox(height: 20),
                        Text(
                          l10n.adminShopPaymentMethodTitle,
                          style: AppText.sans(
                            size: 14,
                            weight: FontWeight.w600,
                            color: brand.inkStrong,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final method in ShopPaymentMethod.values)
                              _SelectableChipButton(
                                key: ValueKey(
                                  'shop-invoice-payment-${method.wireValue}',
                                ),
                                label: shopPaymentMethodLabel(l10n, method),
                                selected: _paymentMethod == method,
                                onPressed: _saving
                                    ? null
                                    : () => setState(() {
                                        _paymentMethod = method;
                                        _errors = Map.of(_errors)
                                          ..remove(
                                            ShopInvoiceField.paymentMethod,
                                          );
                                      }),
                              ),
                          ],
                        ),
                        if (_errors[ShopInvoiceField.paymentMethod] !=
                            null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _fieldErrorText(
                              l10n,
                              ShopInvoiceField.paymentMethod,
                              _errors[ShopInvoiceField.paymentMethod]!,
                            ),
                            style: AppText.sans(size: 12, color: brand.danger),
                          ),
                        ],
                      ],
                      if (_type != ShopInvoiceType.supplierReturn) ...[
                        const SizedBox(height: 20),
                        _ClientSection(
                          mode: _clientMode,
                          selectedClient: _selectedClient,
                          nameController: _clientNameController,
                          phoneController: _clientPhoneController,
                          nameError:
                              _errors[ShopInvoiceField.clientName] != null
                              ? _fieldErrorText(
                                  l10n,
                                  ShopInvoiceField.clientName,
                                  _errors[ShopInvoiceField.clientName]!,
                                )
                              : null,
                          phoneError:
                              _errors[ShopInvoiceField.clientPhone] != null
                              ? _fieldErrorText(
                                  l10n,
                                  ShopInvoiceField.clientPhone,
                                  _errors[ShopInvoiceField.clientPhone]!,
                                )
                              : null,
                          saving: _saving,
                          onModeChanged: (mode) => setState(() {
                            _clientMode = mode;
                            if (mode != _ClientMode.registered) {
                              _selectedClient = null;
                            }
                          }),
                          onPickClient: _openClientPicker,
                          onClearClient: () =>
                              setState(() => _selectedClient = null),
                        ),
                      ] else ...[
                        const SizedBox(height: 20),
                        TextFormField(
                          key: const ValueKey('shop-invoice-supplier'),
                          controller: _supplierController,
                          enabled: !_saving,
                          maxLength: shopMaxSupplierLength,
                          decoration: InputDecoration(
                            labelText: l10n.adminShopInvoiceSupplierLabel,
                            errorText:
                                _errors[ShopInvoiceField.supplier] != null
                                ? _fieldErrorText(
                                    l10n,
                                    ShopInvoiceField.supplier,
                                    _errors[ShopInvoiceField.supplier]!,
                                  )
                                : null,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const ValueKey('shop-invoice-notes'),
                        controller: _notesController,
                        enabled: !_saving,
                        maxLines: 3,
                        maxLength: shopMaxNotesLength,
                        decoration: InputDecoration(
                          labelText: l10n.adminShopInvoiceNotesLabel,
                          errorText: _errors[ShopInvoiceField.notes] != null
                              ? _fieldErrorText(
                                  l10n,
                                  ShopInvoiceField.notes,
                                  _errors[ShopInvoiceField.notes]!,
                                )
                              : null,
                        ),
                      ),
                    ],
                    footer: [
                      const SizedBox(height: 24),
                      ElevatedButton(
                        key: const ValueKey('shop-invoice-submit'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brand.brand,
                          foregroundColor: brand.onPhoto,
                          minimumSize: const Size(double.infinity, 52),
                        ),
                        onPressed: _saving ? null : () => _submit(products),
                        child: _saving
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: brand.onPhoto,
                                ),
                              )
                            : Text(l10n.adminShopInvoiceSaveAction),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SelectableChipButton extends StatelessWidget {
  const _SelectableChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Semantics(
      button: true,
      selected: selected,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          backgroundColor: selected ? brand.brand : brand.surface,
          foregroundColor: selected ? brand.onPhoto : brand.inkStrong,
          side: BorderSide(
            color: selected ? brand.brand : brand.hairlineStrong,
          ),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

class _DateSection extends StatelessWidget {
  const _DateSection({
    required this.selectedDay,
    required this.locale,
    required this.errorText,
    required this.onPressed,
  });

  final DateTime selectedDay;
  final String locale;
  final String? errorText;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final formatted = DateFormat.yMd(locale).format(selectedDay);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.adminShopInvoiceDateLabel,
          style: AppText.sans(
            size: 14,
            weight: FontWeight.w600,
            color: brand.inkStrong,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('shop-invoice-date-button'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            foregroundColor: brand.inkStrong,
            side: BorderSide(color: brand.hairlineStrong),
          ),
          onPressed: onPressed,
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(formatted),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Text(errorText!, style: AppText.sans(size: 12, color: brand.danger)),
        ],
      ],
    );
  }
}

class _LinesSection extends StatelessWidget {
  const _LinesSection({
    required this.title,
    required this.addButtonKey,
    required this.addLabel,
    required this.lines,
    required this.productsById,
    required this.isReturnedList,
    required this.isSupplierReturn,
    required this.saving,
    required this.sectionError,
    required this.linePriceErrors,
    required this.onAddPressed,
    required this.onChanged,
  });

  final String title;
  final Key addButtonKey;
  final String addLabel;
  final List<_LineDraft> lines;
  final Map<String, ShopProductModel> productsById;
  final bool isReturnedList;
  final bool isSupplierReturn;
  final bool saving;
  final String? sectionError;
  final Map<String, ShopInvoiceFieldError> linePriceErrors;
  final VoidCallback onAddPressed;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final prefix = isReturnedList ? 'returned' : 'line';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              title,
              style: AppText.sans(
                size: 14,
                weight: FontWeight.w600,
                color: brand.inkStrong,
              ),
            ),
            OutlinedButton.icon(
              key: addButtonKey,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: brand.inkStrong,
                side: BorderSide(color: brand.hairlineStrong),
              ),
              onPressed: saving ? null : onAddPressed,
              icon: const Icon(Icons.add, size: 18),
              label: Text(addLabel),
            ),
          ],
        ),
        if (sectionError != null) ...[
          const SizedBox(height: 6),
          Text(
            sectionError!,
            style: AppText.sans(size: 12, color: brand.danger),
          ),
        ],
        for (var i = 0; i < lines.length; i++) ...[
          const SizedBox(height: 10),
          _LineCard(
            line: lines[i],
            product: productsById[lines[i].productId],
            keyPrefix: prefix,
            isReturnedList: isReturnedList,
            isSupplierReturn: isSupplierReturn,
            saving: saving,
            priceError: linePriceErrors[lines[i].productId] != null
                ? l10n.adminShopInvoiceErrorInvalidPrice
                : null,
            onDecrease: () {
              if (lines[i].quantity <= 1) return;
              lines[i].quantity--;
              onChanged();
            },
            onIncrease: (maxQty) {
              if (lines[i].quantity >= maxQty) return;
              lines[i].quantity++;
              onChanged();
            },
            onRemove: () {
              lines.removeAt(i).dispose();
              onChanged();
            },
            onPriceChanged: onChanged,
          ),
        ],
      ],
    );
  }
}

class _LineCard extends StatelessWidget {
  const _LineCard({
    required this.line,
    required this.product,
    required this.keyPrefix,
    required this.isReturnedList,
    required this.isSupplierReturn,
    required this.saving,
    required this.priceError,
    required this.onDecrease,
    required this.onIncrease,
    required this.onRemove,
    required this.onPriceChanged,
  });

  final _LineDraft line;
  final ShopProductModel? product;
  final String keyPrefix;
  final bool isReturnedList;
  final bool isSupplierReturn;
  final bool saving;
  final String? priceError;
  final VoidCallback onDecrease;
  final void Function(int maxQty) onIncrease;
  final VoidCallback onRemove;
  final VoidCallback onPriceChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final p = product;
    final maxQty = p == null
        ? 1
        : (isReturnedList ? shopMaxStock - p.stock : p.stock);
    final unitCents = isSupplierReturn
        ? (parseShopPriceCents(
                line.priceController?.text ?? '',
                allowZero: true,
              ) ??
              0)
        : (p?.priceCents ?? 0);
    final lineTotalCents = unitCents * line.quantity;

    return FlatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p?.name ?? line.productId,
                    style: AppText.sans(
                      size: 15,
                      weight: FontWeight.w600,
                      color: brand.inkStrong,
                    ),
                  ),
                  if (p != null)
                    Text(
                      '${p.tagCode} · ${p.size} · ${p.color} · ${l10n.adminShopStockUnits(p.stock)}',
                      style: AppText.sans(size: 13, color: brand.inkMuted),
                    ),
                ],
              ),
              if (p != null && !p.isActive)
                ShopInvoiceBadge(
                  label: l10n.adminShopInactiveBadge,
                  tone: ShopInvoiceBadgeTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey(
                      'shop-invoice-$keyPrefix-dec-${line.productId}',
                    ),
                    tooltip: l10n.adminShopInvoiceLineDecrease,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: saving || line.quantity <= 1 ? null : onDecrease,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '${line.quantity}',
                      style: AppText.sans(
                        size: 16,
                        weight: FontWeight.w600,
                        color: brand.inkStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey(
                      'shop-invoice-$keyPrefix-inc-${line.productId}',
                    ),
                    tooltip: l10n.adminShopInvoiceLineIncrease,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: saving || line.quantity >= maxQty
                        ? null
                        : () => onIncrease(maxQty),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatInvoiceMoney(lineTotalCents),
                    style: AppText.sans(
                      size: 15,
                      weight: FontWeight.w600,
                      color: brand.inkStrong,
                    ),
                  ),
                  IconButton(
                    key: ValueKey(
                      'shop-invoice-$keyPrefix-remove-${line.productId}',
                    ),
                    tooltip: l10n.adminShopInvoiceLineRemove,
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: Icon(Icons.delete_outline, color: brand.danger),
                    onPressed: saving ? null : onRemove,
                  ),
                ],
              ),
            ],
          ),
          if (isSupplierReturn && line.priceController != null) ...[
            const SizedBox(height: 10),
            TextFormField(
              key: ValueKey('shop-invoice-line-price-${line.productId}'),
              controller: line.priceController,
              enabled: !saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l10n.adminShopInvoiceUnitPriceLabel,
                errorText: priceError,
              ),
              onChanged: (_) => onPriceChanged(),
            ),
          ],
        ],
      ),
    );
  }
}

class _TotalsCard extends StatelessWidget {
  const _TotalsCard({
    required this.type,
    required this.totals,
    required this.showDiscount,
    required this.discountController,
    required this.discountError,
    required this.saving,
    required this.onDiscountChanged,
  });

  final ShopInvoiceType type;
  final ShopInvoiceTotals totals;
  final bool showDiscount;
  final TextEditingController discountController;
  final String? discountError;
  final bool saving;
  final VoidCallback onDiscountChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    final finalLabel = switch (totals.exchangeDirection) {
      ShopExchangeDirection.toCollect => l10n.adminShopInvoiceExchangeToCollect,
      ShopExchangeDirection.even => l10n.adminShopInvoiceExchangeEven,
      ShopExchangeDirection.inClientFavor =>
        l10n.adminShopInvoiceExchangeClientFavor,
      null => l10n.adminShopInvoiceFinalTotal,
    };

    final finalAmount = type == ShopInvoiceType.exchange
        ? formatInvoiceMoney(totals.finalTotalCents.abs())
        : formatInvoiceMoney(totals.finalTotalCents);

    final isClientFavor =
        totals.exchangeDirection == ShopExchangeDirection.inClientFavor;

    return FlatCard(
      key: const ValueKey('shop-invoice-totals'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (type == ShopInvoiceType.exchange) ...[
            _TotalRow(
              label: l10n.adminShopInvoiceReturnedTotal,
              amount: formatInvoiceMoney(totals.returnedTotalCents),
            ),
            const SizedBox(height: 6),
            _TotalRow(
              label: l10n.adminShopInvoiceTakenTotal,
              amount: formatInvoiceMoney(totals.itemsTotalCents),
            ),
            const SizedBox(height: 6),
            _TotalRow(
              label: l10n.adminShopInvoiceDifference,
              amount: formatInvoiceMoney(totals.grossTotalCents, signed: true),
            ),
          ] else
            _TotalRow(
              label: l10n.adminShopInvoiceSubtotal,
              amount: formatInvoiceMoney(totals.itemsTotalCents),
            ),
          if (showDiscount) ...[
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('shop-invoice-discount'),
              controller: discountController,
              enabled: !saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: l10n.adminShopInvoiceDiscount,
                errorText: discountError,
              ),
              onChanged: (_) => onDiscountChanged(),
            ),
          ],
          const SizedBox(height: 12),
          Divider(color: brand.hairline),
          const SizedBox(height: 8),
          _TotalRow(
            label: finalLabel,
            amount: finalAmount,
            emphasize: true,
            amountColor: isClientFavor ? brand.danger : brand.inkStrong,
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.amount,
    this.emphasize = false,
    this.amountColor,
  });

  final String label;
  final String amount;
  final bool emphasize;
  final Color? amountColor;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          label,
          style: AppText.sans(
            size: emphasize ? 16 : 14,
            weight: emphasize ? FontWeight.w700 : FontWeight.w500,
            color: emphasize ? brand.inkStrong : brand.inkMuted,
          ),
        ),
        Text(
          amount,
          style: AppText.sans(
            size: emphasize ? 17 : 14,
            weight: emphasize ? FontWeight.w700 : FontWeight.w600,
            color: amountColor ?? brand.inkStrong,
          ),
        ),
      ],
    );
  }
}

class _ClientSection extends StatelessWidget {
  const _ClientSection({
    required this.mode,
    required this.selectedClient,
    required this.nameController,
    required this.phoneController,
    required this.nameError,
    required this.phoneError,
    required this.saving,
    required this.onModeChanged,
    required this.onPickClient,
    required this.onClearClient,
  });

  final _ClientMode mode;
  final UserModel? selectedClient;
  final TextEditingController nameController;
  final TextEditingController phoneController;
  final String? nameError;
  final String? phoneError;
  final bool saving;
  final ValueChanged<_ClientMode> onModeChanged;
  final VoidCallback onPickClient;
  final VoidCallback onClearClient;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.adminShopInvoiceClientSection,
          style: AppText.sans(
            size: 14,
            weight: FontWeight.w600,
            color: brand.inkStrong,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _SelectableChipButton(
              key: const ValueKey('shop-invoice-client-mode-none'),
              label: l10n.adminShopInvoiceClientNone,
              selected: mode == _ClientMode.none,
              onPressed: saving ? null : () => onModeChanged(_ClientMode.none),
            ),
            _SelectableChipButton(
              key: const ValueKey('shop-invoice-client-mode-registered'),
              label: l10n.adminShopInvoiceClientRegistered,
              selected: mode == _ClientMode.registered,
              onPressed: saving
                  ? null
                  : () => onModeChanged(_ClientMode.registered),
            ),
            _SelectableChipButton(
              key: const ValueKey('shop-invoice-client-mode-free'),
              label: l10n.adminShopInvoiceClientFree,
              selected: mode == _ClientMode.free,
              onPressed: saving ? null : () => onModeChanged(_ClientMode.free),
            ),
          ],
        ),
        if (mode == _ClientMode.registered) ...[
          const SizedBox(height: 12),
          if (selectedClient != null)
            FlatCard(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selectedClient!.displayName,
                        style: AppText.sans(
                          size: 15,
                          weight: FontWeight.w600,
                          color: brand.inkStrong,
                        ),
                      ),
                      if (selectedClient!.phoneNumber != null &&
                          selectedClient!.phoneNumber!.isNotEmpty)
                        Text(
                          selectedClient!.phoneNumber!,
                          style: AppText.sans(size: 13, color: brand.inkMuted),
                        ),
                    ],
                  ),
                  TextButton(
                    key: const ValueKey('shop-invoice-client-clear'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: saving ? null : onClearClient,
                    child: Text(l10n.adminShopInvoiceClientClearAction),
                  ),
                ],
              ),
            )
          else
            OutlinedButton.icon(
              key: const ValueKey('shop-invoice-client-pick'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
                foregroundColor: brand.inkStrong,
                side: BorderSide(color: brand.hairlineStrong),
              ),
              onPressed: saving ? null : onPickClient,
              icon: const Icon(Icons.person_search_outlined, size: 18),
              label: Text(l10n.adminShopInvoiceClientPickAction),
            ),
        ],
        if (mode == _ClientMode.free) ...[
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('shop-invoice-client-name'),
            controller: nameController,
            enabled: !saving,
            maxLength: shopInvoiceMaxClientNameLength,
            decoration: InputDecoration(
              labelText: l10n.adminShopInvoiceClientNameLabel,
              errorText: nameError,
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            key: const ValueKey('shop-invoice-client-phone'),
            controller: phoneController,
            enabled: !saving,
            maxLength: shopInvoiceMaxClientPhoneLength,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: l10n.adminShopInvoiceClientPhoneLabel,
              errorText: phoneError,
            ),
          ),
        ],
      ],
    );
  }
}

class _ProductPickerDialog extends StatefulWidget {
  const _ProductPickerDialog({required this.products});

  final List<ShopProductModel> products;

  @override
  State<_ProductPickerDialog> createState() => _ProductPickerDialogState();
}

class _ProductPickerDialogState extends State<_ProductPickerDialog> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final q = foldText(_query);
    final filtered = q.isEmpty
        ? widget.products
        : widget.products.where((p) {
            return foldText(p.name).contains(q) ||
                foldText(p.tagCode).contains(q) ||
                foldText(p.size).contains(q) ||
                foldText(p.color).contains(q);
          }).toList();

    return AlertDialog(
      title: Text(l10n.adminShopInvoicePickerTitle),
      content: SizedBox(
        width: 480,
        height: 360,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('shop-invoice-picker-search'),
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.adminShopSearchHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        l10n.adminShopInvoicePickerEmpty,
                        style: AppText.sans(size: 14, color: brand.inkMuted),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          Divider(color: brand.hairline, height: 1),
                      itemBuilder: (context, index) {
                        final p = filtered[index];
                        return ListTile(
                          key: ValueKey('shop-invoice-picker-item-${p.id}'),
                          minTileHeight: 48,
                          title: Text(
                            p.name,
                            style: AppText.sans(
                              size: 15,
                              weight: FontWeight.w600,
                              color: brand.inkStrong,
                            ),
                          ),
                          subtitle: Text(
                            '${p.tagCode} · ${p.size} · ${p.color} · ${l10n.adminShopStockUnits(p.stock)}',
                            style: AppText.sans(
                              size: 13,
                              color: brand.inkMuted,
                            ),
                          ),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                formatInvoiceMoney(p.priceCents),
                                style: AppText.sans(
                                  size: 14,
                                  weight: FontWeight.w600,
                                  color: brand.inkStrong,
                                ),
                              ),
                              if (!p.isActive)
                                Text(
                                  l10n.adminShopInactiveBadge,
                                  style: AppText.sans(
                                    size: 11,
                                    color: brand.danger,
                                  ),
                                ),
                            ],
                          ),
                          onTap: () => Navigator.of(context).pop(p),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancelKeep),
        ),
      ],
    );
  }
}

class _ClientPickerDialog extends ConsumerStatefulWidget {
  const _ClientPickerDialog();

  @override
  ConsumerState<_ClientPickerDialog> createState() =>
      _ClientPickerDialogState();
}

class _ClientPickerDialogState extends ConsumerState<_ClientPickerDialog> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    final clientsAsync = ref.watch(adminClientsProvider);
    final q = foldText(_query);

    return AlertDialog(
      title: Text(l10n.adminShopInvoiceClientPickAction),
      content: SizedBox(
        width: 480,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: l10n.adminShopSearchHint,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: clientsAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (_, _) => Center(
                  child: Text(
                    l10n.adminShopLoadError,
                    style: AppText.sans(size: 14, color: brand.inkMuted),
                  ),
                ),
                data: (clients) {
                  final filtered = q.isEmpty
                      ? clients
                      : clients.where((u) {
                          return foldText(u.displayName).contains(q) ||
                              foldText(u.phoneNumber ?? '').contains(q);
                        }).toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        l10n.adminShopNoResults,
                        style: AppText.sans(size: 14, color: brand.inkMuted),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: brand.hairline, height: 1),
                    itemBuilder: (context, index) {
                      final u = filtered[index];
                      return ListTile(
                        key: ValueKey('shop-invoice-client-option-${u.uid}'),
                        minTileHeight: 48,
                        title: Text(
                          u.displayName,
                          style: AppText.sans(
                            size: 15,
                            weight: FontWeight.w600,
                            color: brand.inkStrong,
                          ),
                        ),
                        subtitle:
                            u.phoneNumber != null && u.phoneNumber!.isNotEmpty
                            ? Text(
                                u.phoneNumber!,
                                style: AppText.sans(
                                  size: 13,
                                  color: brand.inkMuted,
                                ),
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(u),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancelKeep),
        ),
      ],
    );
  }
}
