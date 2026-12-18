import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/money.dart';
import '../../models/product.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/decor.dart';

/// A product in a grid: photo, name and price on a white card. On devices
/// with a pointer it lifts and zooms its photo slightly on hover.
class ProductCard extends StatefulWidget {
  const ProductCard({super.key, required this.product});

  final Product product;

  @override
  State<ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends State<ProductCard> {
  bool _hovered = false;

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final textTheme = Theme.of(context).textTheme;
    final price = formatCents(product.minPriceCents);
    final animate = !MediaQuery.disableAnimationsOf(context);
    final lifted = _hovered && animate;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedSlide(
        duration: _duration,
        curve: Curves.easeOut,
        // Moves the painted card only: the grid's layout never changes.
        offset: Offset(0, lifted ? -0.015 : 0),
        child: AnimatedContainer(
          duration: _duration,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: AppColors.chocolate.withValues(
                  alpha: lifted ? 0.16 : 0.07,
                ),
                blurRadius: lifted ? 24 : 10,
                offset: Offset(0, lifted ? 10 : 4),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => context.push(
                '/product/${product.slug}',
                extra: product.name, // The tab shows it while it loads.
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: ClipRect(
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.easeOutCubic,
                        scale: lifted ? 1.05 : 1,
                        child: ProductImageView(url: product.coverUrl),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text.rich(
                          TextSpan(
                            children: [
                              if (product.hasPriceRange)
                                TextSpan(
                                  text: 'DESDE  ',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: AppColors.mauve,
                                    letterSpacing: 1.4,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              TextSpan(
                                text: price,
                                style: textTheme.titleSmall?.copyWith(
                                  color: AppColors.forest,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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

/// Responsive grid of products (2 columns on phones, up to 4 on desktop).
class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text('Todavía no hay productos aquí.')),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / 260).floor().clamp(2, 4);
        final cellWidth = (constraints.maxWidth - 16 * (columns - 1)) / columns;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: products.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            // Square image + room for a two-line name and the price.
            mainAxisExtent: cellWidth + 92,
          ),
          itemBuilder: (_, index) => Reveal(
            delay: Reveal.staggered(index),
            child: ProductCard(product: products[index]),
          ),
        );
      },
    );
  }
}
