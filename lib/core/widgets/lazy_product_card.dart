import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import 'lazy_image.dart';

/// Carte de produit optimisée avec lazy loading
/// Charge les images et données seulement quand visible
class LazyProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback? onTap;
  final VoidCallback? onAddToCart;
  final bool showAddToCart;
  final bool isCompact;

  const LazyProductCard({
    super.key,
    required this.product,
    this.onTap,
    this.onAddToCart,
    this.showAddToCart = true,
    this.isCompact = false,
  });

  String? get _imageUrl {
    final images = product['image_urls'] as List?;
    if (images != null && images.isNotEmpty) {
      return images.first?.toString();
    }
    return null;
  }

  String get _name => product['name']?.toString() ?? 'Produit';
  
  double get _price {
    final price = product['price'];
    if (price is num) return price.toDouble();
    if (price is String) return double.tryParse(price) ?? 0;
    return 0;
  }

  double? get _originalPrice {
    final original = product['original_price'];
    if (original is num && original > _price) return original.toDouble();
    return null;
  }

  int get _discount {
    if (_originalPrice == null || _originalPrice! <= _price) return 0;
    return ((1 - _price / _originalPrice!) * 100).round();
  }

  bool get _isInStock {
    final stock = product['stock'];
    if (stock is num) return stock > 0;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap ?? () => _navigateToProduct(context),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image avec lazy loading
            _buildImage(),

            // Infos produit
            Expanded(
              child: Padding(
                padding: EdgeInsets.all(isCompact ? 8 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Nom
                    Text(
                      _name,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: isCompact ? 12 : 14,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const Spacer(),

                    // Prix
                    _buildPrice(),

                    // Bouton ajouter au panier
                    if (showAddToCart && !isCompact) ...[
                      const SizedBox(height: 8),
                      _buildAddToCartButton(),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImage() {
    return Stack(
      children: [
        // Image principale
        ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          child: AspectRatio(
            aspectRatio: 1,
            child: LazyImage(
              imageUrl: _imageUrl,
              fit: BoxFit.cover,
            ),
          ),
        ),

        // Badge promo
        if (_discount > 0)
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '-$_discount%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

        // Badge rupture de stock
        if (!_isInStock)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.5),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(12)),
              ),
              child: const Center(
                child: Text(
                  'Rupture',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPrice() {
    return Row(
      children: [
        // Prix actuel
        Text(
          '${_price.toStringAsFixed(0)} F',
          style: TextStyle(
            color: AppTheme.primaryColor,
            fontWeight: FontWeight.bold,
            fontSize: isCompact ? 13 : 16,
          ),
        ),

        // Prix barré
        if (_originalPrice != null) ...[
          const SizedBox(width: 6),
          Text(
            '${_originalPrice!.toStringAsFixed(0)} F',
            style: TextStyle(
              color: Colors.grey,
              fontSize: isCompact ? 10 : 12,
              decoration: TextDecoration.lineThrough,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAddToCartButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isInStock ? onAddToCart : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primaryColor,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          elevation: 0,
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_shopping_cart, size: 16),
            SizedBox(width: 4),
            Text('Ajouter', style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  void _navigateToProduct(BuildContext context) {
    final productId = product['id']?.toString();
    if (productId != null) {
      context.push('/product/$productId');
    }
  }
}

/// Carte de produit horizontale (pour les listes)
class LazyProductCardHorizontal extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final Widget? trailing;

  const LazyProductCardHorizontal({
    super.key,
    required this.product,
    this.onTap,
    this.onRemove,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final images = product['image_urls'] as List?;
    final imageUrl = images?.isNotEmpty == true ? images!.first.toString() : null;
    final name = product['name']?.toString() ?? 'Produit';
    final price = product['price'] is num ? (product['price'] as num).toDouble() : 0.0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Row(
          children: [
            // Image
            LazyImage(
              imageUrl: imageUrl,
              width: 70,
              height: 70,
              borderRadius: BorderRadius.circular(8),
            ),

            const SizedBox(width: 12),

            // Infos
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${price.toStringAsFixed(0)} F',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            // Actions
            if (trailing != null) trailing!,
            if (onRemove != null)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.close, color: Colors.grey),
              ),
          ],
        ),
      ),
    );
  }
}

/// Skeleton de chargement pour les cartes produit
class ProductCardSkeleton extends StatelessWidget {
  final bool isCompact;

  const ProductCardSkeleton({super.key, this.isCompact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image skeleton
          Container(
            height: 120,
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Center(
              child: Icon(
                Icons.image_outlined,
                color: Colors.grey[400],
                size: 40,
              ),
            ),
          ),

          // Content skeleton
          Padding(
            padding: EdgeInsets.all(isCompact ? 8 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSkeletonLine(width: double.infinity, height: 14),
                const SizedBox(height: 8),
                _buildSkeletonLine(width: 80, height: 12),
                const SizedBox(height: 12),
                _buildSkeletonLine(width: 60, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkeletonLine({required double width, required double height}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
