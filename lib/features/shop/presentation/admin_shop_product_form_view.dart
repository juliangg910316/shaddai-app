import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/brand_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../data/repositories/shop_image_picker.dart';
import '../../../data/repositories/shop_image_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../admin/presentation/admin_columns.dart';
import '../../admin/presentation/admin_frame.dart';
import '../../admin/presentation/admin_unsaved.dart';
import '../../services/presentation/price_list_notices.dart';
import '../logic/shop_product_rules.dart';
import '../providers/shop_provider.dart';
import 'shop_widgets.dart';

/// Formulario para crear o editar un producto de tienda con hasta 5 imágenes
/// (spec 017, RF-11 a RF-21, RNF-1 a RNF-4).
class AdminShopProductFormView extends ConsumerStatefulWidget {
  const AdminShopProductFormView({super.key, this.productId});

  final String? productId;

  bool get isEditing => productId != null;

  @override
  ConsumerState<AdminShopProductFormView> createState() =>
      _AdminShopProductFormViewState();
}

class _AdminShopProductFormViewState
    extends ConsumerState<AdminShopProductFormView> {
  final _nameController = TextEditingController();
  final _tagCodeController = TextEditingController();
  final _categoryController = TextEditingController();
  final _sizeController = TextEditingController();
  final _colorController = TextEditingController();
  final _priceController = TextEditingController();
  final _stockController = TextEditingController();
  final _costController = TextEditingController();
  final _supplierController = TextEditingController();
  final _notesController = TextEditingController();

  ShopGender? _gender;
  bool _isActive = true;
  DateTime? _existingCreatedAt;
  List<ShopImageInput> _images = const [];
  final List<String> _removedExistingPaths = [];
  String? _imageNotice;
  Map<ShopProductField, ShopFieldError> _errors = const {};

  bool _initialized = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (!widget.isEditing) {
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _tagCodeController.dispose();
    _categoryController.dispose();
    _sizeController.dispose();
    _colorController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _costController.dispose();
    _supplierController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _populateFromProduct(ShopProductModel product) {
    _nameController.text = product.name;
    _tagCodeController.text = product.tagCode;
    _categoryController.text = product.category;
    _sizeController.text = product.size;
    _colorController.text = product.color;
    _gender = product.gender;
    _priceController.text = _formatCentsForInput(product.priceCents);
    _stockController.text = product.stock.toString();
    _costController.text = product.costCents != null
        ? _formatCentsForInput(product.costCents!)
        : '';
    _supplierController.text = product.supplier ?? '';
    _notesController.text = product.notes ?? '';
    _isActive = product.isActive;
    _existingCreatedAt = product.createdAt;
    _images = product.images.map(ExistingShopImage.new).toList();
    _initialized = true;
  }

  String _formatCentsForInput(int cents) {
    final whole = cents ~/ 100;
    final frac = (cents % 100).toString().padLeft(2, '0');
    return '$whole,$frac';
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _navigateToList() {
    if (!ref.read(isWebProvider)) {
      final router = GoRouter.of(context);
      String currentLocation() {
        final matches = router.routerDelegate.currentConfiguration.matches;
        return matches.isEmpty ? '' : matches.last.matchedLocation;
      }

      while (context.canPop() && currentLocation() != '/admin/shop') {
        context.pop();
      }
      if (currentLocation() == '/admin/shop') {
        return;
      }
    }
    context.go('/admin/shop');
  }

  Future<void> _onAddImagePressed() async {
    if (_saving || _images.length >= shopMaxImages) return;

    final isWeb = ref.read(isWebProvider);
    if (isWeb) {
      await _pickFromGallery();
      return;
    }

    final l10n = AppLocalizations.of(context)!;
    final source = await showModalBottomSheet<ShopImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('shop-pick-gallery'),
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.adminShopPickGallery),
              minTileHeight: 48,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ShopImageSource.gallery),
            ),
            ListTile(
              key: const ValueKey('shop-pick-camera'),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(l10n.adminShopPickCamera),
              minTileHeight: 48,
              onTap: () =>
                  Navigator.of(sheetContext).pop(ShopImageSource.camera),
            ),
          ],
        ),
      ),
    );

    if (!mounted || source == null) return;
    switch (source) {
      case ShopImageSource.gallery:
        await _pickFromGallery();
      case ShopImageSource.camera:
        await _pickFromCamera();
    }
  }

  Future<void> _pickFromGallery() async {
    final remaining = shopMaxImages - _images.length;
    if (remaining <= 0) return;
    final picker = ref.read(shopImagePickerProvider);
    final picked = await picker.pickFromGallery(limit: remaining + 1);
    if (!mounted || picked.isEmpty) return;
    _applyPickedImages(picked);
  }

  Future<void> _pickFromCamera() async {
    if (_images.length >= shopMaxImages) return;
    final picker = ref.read(shopImagePickerProvider);
    final picked = await picker.pickFromCamera();
    if (!mounted || picked == null) return;
    _applyPickedImages([picked]);
  }

  void _applyPickedImages(List<PendingShopImage> picked) {
    final l10n = AppLocalizations.of(context)!;
    final result = filterPickedImages(
      picked: picked,
      currentCount: _images.length,
    );

    if (result.accepted.isNotEmpty) {
      setState(() {
        _images = [..._images, ...result.accepted.map(NewShopImage.new)];
      });
    }

    final notices = <String>[
      if (result.rejections.contains(ShopImageRejection.invalidFormat))
        l10n.adminShopImageInvalidFormat,
      if (result.rejections.contains(ShopImageRejection.tooLarge))
        l10n.adminShopImageTooLarge,
      if (result.overflowCount > 0) l10n.adminShopImagesOverflow,
    ];
    setState(() {
      _imageNotice = notices.isEmpty ? null : notices.join(' ');
    });
  }

  void _promoteToCover(int index) {
    if (_saving) return;
    setState(() {
      _images = promoteCoverImage(_images, index);
    });
  }

  void _removeImage(int index) {
    if (_saving) return;
    final removed = _images[index];
    setState(() {
      if (removed case ExistingShopImage(:final image)) {
        _removedExistingPaths.add(image.path);
      }
      _images = removeImageAt(_images, index);
    });
  }

  /// Lo que se compara para saber si hay cambios sin guardar (spec 020).
  List<Object?> _snapshot() => [
    _nameController.text,
    _tagCodeController.text,
    _categoryController.text,
    _sizeController.text,
    _colorController.text,
    _gender,
    _priceController.text,
    _stockController.text,
    _costController.text,
    _supplierController.text,
    _notesController.text,
    _isActive,
    ..._images,
  ];

  Future<void> _onSavePressed() async {
    if (_saving) return;
    final l10n = AppLocalizations.of(context)!;
    final existingProducts =
        ref.read(shopProductsStreamProvider).value ??
        const <ShopProductModel>[];

    final validation = validateShopProductForm(
      ShopProductFormInput(
        name: _nameController.text,
        tagCode: _tagCodeController.text,
        price: _priceController.text,
        cost: _costController.text,
        size: _sizeController.text,
        color: _colorController.text,
        gender: _gender,
        category: _categoryController.text,
        stock: _stockController.text,
        supplier: _supplierController.text,
        notes: _notesController.text,
        isActive: _isActive,
      ),
      existingProducts: existingProducts,
      editingId: widget.productId,
    );

    if (!validation.isValid) {
      setState(() => _errors = validation.errors);
      return;
    }

    setState(() {
      _errors = const {};
      _saving = true;
    });

    final result = await ref
        .read(shopProductActionsProvider)
        .saveProduct(
          productId: widget.productId,
          data: validation.data!,
          isEditing: widget.isEditing,
          orderedImages: _images,
          removedExistingPaths: _removedExistingPaths,
          existingCreatedAt: _existingCreatedAt,
        );

    if (!mounted) return;

    switch (result.status) {
      case ShopActionStatus.ok:
        _showSnackBar(
          widget.isEditing ? l10n.adminShopUpdated : l10n.adminShopCreated,
        );
        if (!ref.read(isWebProvider) && context.canPop()) {
          context.pop();
        } else {
          context.go(
            widget.isEditing
                ? '/admin/shop/${widget.productId}'
                : '/admin/shop',
          );
        }
      case ShopActionStatus.duplicateTagCode:
        setState(() {
          _saving = false;
          _errors = const {
            ShopProductField.tagCode: ShopFieldError.duplicateTagCode,
          };
        });
        _showSnackBar(l10n.adminShopErrorDuplicateTagCode);
      case ShopActionStatus.notFound:
        setState(() => _saving = false);
        _showSnackBar(l10n.adminShopNotFound);
        _navigateToList();
      case ShopActionStatus.inUse:
      case ShopActionStatus.failed:
        setState(() => _saving = false);
        _showSnackBar(l10n.adminShopSaveError);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;
    // Mantiene actualizado el stream de productos para validar unicidad de código.
    ref.watch(shopProductsStreamProvider);
    final title = widget.isEditing
        ? l10n.adminShopFormEditTitle
        : l10n.adminShopFormCreateTitle;

    Widget body;
    if (widget.isEditing && !_initialized) {
      final productAsync = ref.watch(
        shopProductByIdProvider(widget.productId!),
      );
      body = productAsync.when(
        loading: () =>
            const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        error: (err, _) {
          debugPrint('Error al cargar producto para editar: $err');
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: AppNotice(
                message: l10n.adminShopLoadError,
                actions: [
                  AppNoticeButton(
                    key: const ValueKey('shop-retry'),
                    label: l10n.adminShopRetry,
                    onPressed: () => ref.invalidate(
                      shopProductByIdProvider(widget.productId!),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
        data: (product) {
          if (product == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: AppNotice(
                  message: l10n.adminShopNotFound,
                  actions: [
                    AppNoticeButton(
                      label: l10n.adminShopTitle,
                      onPressed: _navigateToList,
                    ),
                  ],
                ),
              ),
            );
          }
          _populateFromProduct(product);
          return _buildForm(context, l10n, brand);
        },
      );
    } else {
      body = _buildForm(context, l10n, brand);
    }

    return AdminFormGuard(
      ready: _initialized,
      saving: _saving,
      snapshot: _snapshot,
      child: Scaffold(
        backgroundColor: brand.background,
        appBar: AppBar(title: Text(title)),
        // En pantalla grande, arriba aunque el formulario sea corto.
        body: Align(
          alignment: AdminLayout.of(context).isLarge
              ? Alignment.topCenter
              : Alignment.center,
          child: ConstrainedBox(
            // En pantalla grande, el ancho lo limitan las columnas.
            constraints: BoxConstraints(
              maxWidth: AdminLayout.of(context).isLarge ? double.infinity : 720,
            ),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _buildForm(
    BuildContext context,
    AppLocalizations l10n,
    BrandColors brand,
  ) {
    final limitReached = _images.length >= shopMaxImages;
    // En dos columnas las fotos van en la primera; si no, donde siempre.
    final twoColumns = AdminLayout.of(context).twoColumns;

    final photos = FlatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                l10n.adminShopImagesTitle(_images.length, shopMaxImages),
                style: AppText.sans(
                  size: 14,
                  weight: FontWeight.w600,
                  color: brand.inkStrong,
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('shop-form-add-image'),
                onPressed: _saving || limitReached ? null : _onAddImagePressed,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: Text(l10n.adminShopAddImage),
              ),
            ],
          ),
          if (_imageNotice != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                _imageNotice!,
                style: AppText.sans(size: 12, color: brand.danger),
              ),
            ),
          ],
          if (limitReached) ...[
            const SizedBox(height: 8),
            Text(
              l10n.adminShopImagesLimitReached,
              style: AppText.sans(size: 12, color: brand.inkMuted),
            ),
          ],
          if (_images.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < _images.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _ImageItemRow(
                key: ValueKey('shop-form-image-$i'),
                index: i,
                item: _images[i],
                enabled: !_saving,
                onMakeCover: i == 0 ? null : () => _promoteToCover(i),
                onRemove: () => _removeImage(i),
              ),
            ],
          ],
        ],
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: AdminTwoColumns(
        gap: 16,
        first: [
          if (twoColumns) ...[photos, const SizedBox(height: 20)],
          _FormTextField(
            fieldKey: const ValueKey('shop-field-name'),
            controller: _nameController,
            label: l10n.adminShopFieldName,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.name],
              maxLength: shopMaxNameLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-tagCode'),
            controller: _tagCodeController,
            label: l10n.adminShopFieldTagCode,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.tagCode],
              maxLength: shopMaxTagCodeLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-category'),
            controller: _categoryController,
            label: l10n.adminShopFieldCategory,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.category],
              maxLength: shopMaxCategoryLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-size'),
            controller: _sizeController,
            label: l10n.adminShopFieldSize,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.size],
              maxLength: shopMaxSizeLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-color'),
            controller: _colorController,
            label: l10n.adminShopFieldColor,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.color],
              maxLength: shopMaxColorLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.adminShopFieldGender,
            style: AppText.sans(
              size: 13,
              weight: FontWeight.w600,
              color: brand.inkStrong,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in const [
                (
                  gender: ShopGender.female,
                  key: ValueKey('shop-field-gender-female'),
                ),
                (
                  gender: ShopGender.male,
                  key: ValueKey('shop-field-gender-male'),
                ),
                (
                  gender: ShopGender.unisex,
                  key: ValueKey('shop-field-gender-unisex'),
                ),
              ])
                _GenderChip(
                  chipKey: option.key,
                  label: shopGenderLabel(l10n, option.gender),
                  selected: _gender == option.gender,
                  enabled: !_saving,
                  onSelected: () => setState(() => _gender = option.gender),
                ),
            ],
          ),
          if (_errors[ShopProductField.gender] != null) ...[
            const SizedBox(height: 6),
            Text(
              shopFieldErrorText(l10n, _errors[ShopProductField.gender])!,
              style: AppText.sans(size: 12, color: brand.danger),
            ),
          ],
        ],
        second: [
          _FormTextField(
            fieldKey: const ValueKey('shop-field-price'),
            controller: _priceController,
            label: l10n.adminShopFieldPrice,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.price],
            ),
            enabled: !_saving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-stock'),
            controller: _stockController,
            label: l10n.adminShopFieldStock,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.stock],
            ),
            enabled: !_saving,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-cost'),
            controller: _costController,
            label: l10n.adminShopFieldCost,
            errorText: shopFieldErrorText(l10n, _errors[ShopProductField.cost]),
            enabled: !_saving,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-supplier'),
            controller: _supplierController,
            label: l10n.adminShopFieldSupplier,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.supplier],
              maxLength: shopMaxSupplierLength,
            ),
            enabled: !_saving,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          _FormTextField(
            fieldKey: const ValueKey('shop-field-notes'),
            controller: _notesController,
            label: l10n.adminShopFieldNotes,
            errorText: shopFieldErrorText(
              l10n,
              _errors[ShopProductField.notes],
              maxLength: shopMaxNotesLength,
            ),
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.newline,
          ),
          if (!twoColumns) ...[const SizedBox(height: 20), photos],
        ],
        footer: [
          const SizedBox(height: 24),
          FilledButton(
            key: const ValueKey('shop-form-save'),
            onPressed: _saving ? null : _onSavePressed,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 48),
              backgroundColor: brand.brand,
              foregroundColor: brand.onPhoto,
            ),
            child: _saving
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: brand.onPhoto,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(child: Text(l10n.adminShopSaveAction)),
                    ],
                  )
                : Text(l10n.adminShopSaveAction),
          ),
        ],
      ),
    );
  }
}

class _FormTextField extends StatelessWidget {
  const _FormTextField({
    required this.fieldKey,
    required this.controller,
    required this.label,
    required this.errorText,
    required this.enabled,
    this.keyboardType,
    this.textInputAction,
    this.minLines = 1,
    this.maxLines = 1,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String label;
  final String? errorText;
  final bool enabled;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final int minLines;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return TextField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      minLines: minLines,
      maxLines: maxLines,
      style: AppText.sans(size: 14, color: brand.inkStrong),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AppText.sans(size: 14, color: brand.inkMuted),
        errorText: errorText,
        errorStyle: AppText.sans(size: 12, color: brand.danger),
        errorMaxLines: 3,
        filled: true,
        fillColor: brand.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: brand.hairlineStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: brand.hairlineStrong),
        ),
      ),
    );
  }
}

class _GenderChip extends StatelessWidget {
  const _GenderChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final Key chipKey;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final brand = context.brand;
    return ChoiceChip(
      key: chipKey,
      label: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Center(
          widthFactor: 1,
          child: Text(
            label,
            style: AppText.sans(
              size: 13,
              weight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? brand.onPhoto : brand.inkStrong,
            ),
          ),
        ),
      ),
      selected: selected,
      onSelected: enabled ? (_) => onSelected() : null,
      showCheckmark: false,
      selectedColor: brand.brand,
      backgroundColor: brand.surface,
      side: BorderSide(color: selected ? brand.brand : brand.hairlineStrong),
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
  }
}

class _ImageItemRow extends StatelessWidget {
  const _ImageItemRow({
    super.key,
    required this.index,
    required this.item,
    required this.enabled,
    required this.onMakeCover,
    required this.onRemove,
  });

  final int index;
  final ShopImageInput item;
  final bool enabled;
  final VoidCallback? onMakeCover;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brand = context.brand;

    final Widget preview = switch (item) {
      ExistingShopImage(:final image) => ShopNetworkImage(
        url: image.url,
        width: 72,
        height: 72,
      ),
      NewShopImage(:final pending) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          pending.bytes,
          width: 72,
          height: 72,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) =>
              const ShopImagePlaceholder(width: 72, height: 72),
        ),
      ),
    };

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: brand.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: brand.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          preview,
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (index == 0)
                  ShopBadge(
                    label: l10n.adminShopCoverBadge,
                    tone: ShopBadgeTone.brand,
                  )
                else
                  TextButton(
                    key: ValueKey('shop-form-make-cover-$index'),
                    onPressed: enabled ? onMakeCover : null,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: Text(l10n.adminShopMakeCover),
                  ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('shop-form-remove-image-$index'),
            tooltip: l10n.adminShopRemoveImage,
            onPressed: enabled ? onRemove : null,
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: Icon(Icons.delete_outline, color: brand.danger),
          ),
        ],
      ),
    );
  }
}
