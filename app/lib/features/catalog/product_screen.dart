import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../core/rich_text.dart';
import '../../core/auth.dart';
import '../../core/share.dart';
import '../../core/theme.dart';
import '../../models/product.dart';
import '../../repositories/cart_repository.dart';
import '../../repositories/catalog_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/social_icons.dart';

class ProductScreen extends ConsumerWidget {
  const ProductScreen({super.key, required this.slug, this.name});

  final String slug;

  /// The product's name, when the page that opened it already knew it (a
  /// product card, the cart): the tab shows it while the product loads.
  /// `null` on a direct visit or a reload.
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(productBySlugProvider(slug));
    final loaded = product.value;
    // Set from the first frame, while the product loads: the address changes
    // in that frame, and the tab mustn't keep the page opened before. Until
    // the product arrives it's the name the opening page passed, if any.
    return PageTitle(
      name: product.hasValue
          ? (loaded == null ? null : loaded.seoTitle ?? loaded.name)
          : name,
      child: ContentWidth(
        padding: const EdgeInsets.all(16),
        child: AsyncView(
          value: product,
          onRetry: () => ref.invalidate(productBySlugProvider(slug)),
          builder: (product) => product == null
              ? const Padding(
                  padding: EdgeInsets.all(48),
                  child: Center(
                    child: Text(
                      'Este producto no existe o ya no está disponible.',
                    ),
                  ),
                )
              : _ProductDetail(product: product),
        ),
      ),
    );
  }
}

class _ProductDetail extends ConsumerStatefulWidget {
  const _ProductDetail({required this.product});

  final Product product;

  @override
  ConsumerState<_ProductDetail> createState() => _ProductDetailState();
}

class _ProductDetailState extends ConsumerState<_ProductDetail> {
  ProductVariant? _variant;
  int _quantity = 1;
  int _imageIndex = 0;
  bool _adding = false;
  final _customization = TextEditingController();

  /// Value picked in each choice list, by list name.
  final _choices = <String, String>{};

  Product get product => widget.product;

  @override
  void initState() {
    super.initState();
    _variant = product.activeVariants.firstOrNull;
  }

  @override
  void dispose() {
    _customization.dispose();
    super.dispose();
  }

  /// Stock isn't tracked, so only the cart's own line limit applies.
  static const _maxQuantity = 99;

  Future<void> _addToCart() async {
    final variant = _variant;
    if (variant == null) return;

    if (ref.read(currentUserProvider) == null) {
      final from = GoRouterState.of(context).uri.toString();
      context.go('/login?from=${Uri.encodeComponent(from)}');
      return;
    }

    final missing = product.choiceFields
        .where((field) => !_choices.containsKey(field.label))
        .firstOrNull;
    if (missing != null) {
      showMessage(context, 'Elige: ${missing.label}');
      return;
    }

    if (product.isCustomizable && _customization.text.trim().isEmpty) {
      showMessage(
        context,
        'Indica: ${product.customizationLabel ?? 'personalización'}',
      );
      return;
    }

    setState(() => _adding = true);
    try {
      await ref
          .read(cartProvider.notifier)
          .add(
            variant.id,
            quantity: _quantity,
            customization: _customization.text.trim(),
            choices: Map.of(_choices),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Añadido al carrito'),
          action: SnackBarAction(
            label: 'Ver carrito',
            textColor: AppColors.cream,
            onPressed: () => context.go('/cart'),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showMessage(context, describeError(error));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 800;
    final gallery = _Gallery(
      images: product.images,
      index: _imageIndex,
      onSelect: (i) => setState(() => _imageIndex = i),
    );
    final info = _buildInfo(context);

    return isWide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: gallery),
              const SizedBox(width: 32),
              Expanded(child: info),
            ],
          )
        : Column(children: [gallery, const SizedBox(height: 24), info]);
  }

  Widget _buildInfo(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final variant = _variant;
    final price = variant == null
        ? product.basePriceCents
        : product.priceOf(variant);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The name and the price can be selected and copied (drag or
        // double-click with a mouse, long-press on a phone). Only these texts
        // and the description: the buttons and fields below keep their taps.
        _Copyable(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(product.name, style: textTheme.displaySmall),
              const SizedBox(height: 8),
              Text(
                formatCents(price),
                style: textTheme.titleLarge?.copyWith(
                  color: AppColors.chocolate,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        for (final option in variantOptions(product.activeVariants)) ...[
          Text(option.name, style: textTheme.titleSmall),
          const SizedBox(height: 8),
          _OptionValues(
            product: product,
            option: option,
            selected: variant == null
                ? const {}
                : optionsOf(variant, product.activeVariants),
            onPicked: (picked) => setState(() {
              _variant = picked;
              _quantity = 1;
            }),
          ),
          const SizedBox(height: 24),
        ],
        for (final field in product.choiceFields) ...[
          DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            label: Text(field.label),
            hintText: 'Elige una opción',
            requestFocusOnTap: false,
            initialSelection: _choices[field.label],
            onSelected: (value) => setState(() {
              if (value != null) _choices[field.label] = value;
            }),
            dropdownMenuEntries: [
              for (final option in field.options)
                DropdownMenuEntry(value: option, label: option),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (product.isCustomizable) ...[
          // Room for long texts, e.g. the ten names of a pack of ten baubles.
          TextField(
            controller: _customization,
            maxLength: 500,
            minLines: 3,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: product.customizationLabel ?? 'Personalización',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            _QuantityStepper(
              value: _quantity,
              max: _maxQuantity,
              onChanged: (q) => setState(() => _quantity = q),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: variant == null || _adding ? null : _addToCart,
                icon: _adding
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_shopping_cart),
                label: const Text('Añadir al carrito'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _ShareButton(product: product),
        if (product.description != null) ...[
          const SizedBox(height: 24),
          _Copyable(
            child: RichDescription(
              product.description!,
              style: textTheme.bodyLarge?.copyWith(color: AppColors.chocolate),
            ),
          ),
        ],
      ],
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({
    required this.images,
    required this.index,
    required this.onSelect,
  });

  final List<ProductImage> images;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final current = images.isEmpty
        ? null
        : images[index.clamp(0, images.length - 1)].url;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: AspectRatio(
            aspectRatio: 1,
            child: ProductImageView(url: current),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 72,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => onSelect(i),
                child: Container(
                  width: 72,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: i == index ? AppColors.forest : Colors.transparent,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ProductImageView(url: images[i].url),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Text the visitor can select and copy: drag or double-click with a mouse,
/// long-press on a phone (Flutter's menu, in Spanish like the whole app; see
/// `core/locale.dart`).
class _Copyable extends StatefulWidget {
  const _Copyable({required this.child});

  final Widget child;

  @override
  State<_Copyable> createState() => _CopyableState();
}

class _CopyableState extends State<_Copyable> {
  // Out of the Tab order: it would be an invisible stop between the controls.
  // Clicking or long-pressing the text still focuses it, so Ctrl+C works.
  final _focusNode = FocusNode(
    debugLabel: 'Copyable product text',
    skipTraversal: true,
  );

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionArea(focusNode: _focusNode, child: widget.child);
}

/// Shares the product with a friend, below «Añadir al carrito» and quieter
/// than it: outlined in forest (70 %), full width. On the web it opens WhatsApp
/// (wa.me) with the WhatsApp glyph, in forest rather than WhatsApp green to
/// stay in the palette; in the Android app, the system share sheet. On hover
/// or focus the glyph tilts like a nudge (200 ms, as the footer's social
/// icons); still with reduced motion.
class _ShareButton extends StatefulWidget {
  const _ShareButton({required this.product});

  final Product product;

  @override
  State<_ShareButton> createState() => _ShareButtonState();
}

class _ShareButtonState extends State<_ShareButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final whatsApp = sharesThroughWhatsApp;
    final still = MediaQuery.disableAnimationsOf(context);
    final active = (_hovered || _focused) && !still;
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () =>
            shareProduct(name: widget.product.name, slug: widget.product.slug),
        onHover: (hovered) => setState(() => _hovered = hovered),
        onFocusChange: (focused) => setState(() => _focused = focused),
        style:
            OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              textStyle: textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
            ).copyWith(
              // A sageLight wash on hover / focus instead of a grey tint, and a
              // firmer forest outline when focused from the keyboard.
              backgroundColor: WidgetStateProperty.resolveWith(
                (states) =>
                    states.contains(WidgetState.hovered) ||
                        states.contains(WidgetState.focused)
                    ? AppColors.sageLight.withValues(alpha: 0.7)
                    : Colors.transparent,
              ),
              side: WidgetStateProperty.resolveWith(
                (states) => BorderSide(
                  color: states.contains(WidgetState.focused)
                      ? AppColors.forest
                      // 70 %: still quieter than «Añadir al carrito», but
                      // above 3:1 against sage (WCAG 1.4.11).
                      : AppColors.forest.withValues(alpha: 0.7),
                  width: states.contains(WidgetState.focused) ? 2 : 1.2,
                ),
              ),
            ),
        icon: AnimatedRotation(
          turns: active ? -12 / 360 : 0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutBack,
          child: AnimatedScale(
            scale: active ? 1.12 : 1,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            child: whatsApp
                ? const SocialIcon(
                    SocialNetwork.whatsapp,
                    color: AppColors.forest,
                  )
                : const Icon(Icons.share_outlined, size: 20),
          ),
        ),
        // The hint merges into the button's own node (no excludeSemantics),
        // so screen readers announce where it leads and keep the tap action.
        label: Semantics(
          hint: whatsApp
              ? 'Se abre WhatsApp, en una pestaña nueva o en su app'
              : null,
          child: Text(whatsApp ? 'Compartir por WhatsApp' : 'Compartir'),
        ),
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.value,
    required this.max,
    required this.onChanged,
  });

  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: value > 1 ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove),
          ),
          Text('$value', style: const TextStyle(fontWeight: FontWeight.w600)),
          IconButton(
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    );
  }
}

/// One row of values for an option; the selected one is highlighted.
class _OptionValues extends StatelessWidget {
  const _OptionValues({
    required this.product,
    required this.option,
    required this.selected,
    required this.onPicked,
  });

  final Product product;
  final VariantOption option;
  final Map<String, String> selected;
  final ValueChanged<ProductVariant> onPicked;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final value in option.values)
          Builder(
            builder: (context) {
              final isSelected = selected[option.name] == value;
              return ChoiceChip(
                label: Text(value),
                selected: isSelected,
                labelStyle: TextStyle(
                  color: isSelected ? AppColors.cream : AppColors.ink,
                ),
                onSelected: (_) {
                  final picked = product.pick(selected, option.name, value);
                  if (picked != null) onPicked(picked);
                },
              );
            },
          ),
      ],
    );
  }
}
