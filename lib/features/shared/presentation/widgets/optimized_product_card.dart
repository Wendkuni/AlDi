import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/connectivity_service.dart';

/// Carte produit optimisée avec image adaptative et skeleton loading
class OptimizedProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  final VoidCallback? onTap;
  final VoidCallback? onAddToCart;
  final bool showRating;
  final bool showDiscount;
  
  const OptimizedProductCard({
    super.key,
    required this.product,
    this.onTap,
    this.onAddToCart,
    this.showRating = true,
    this.showDiscount = true,
  });
  
  @override
  Widget build(BuildContext context) {
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final discount = product['discount'] as num? ?? 0;
    final price = product['price'] as num? ?? 0;
    final rating = product['rating'] as num? ?? 0;
    // Vérifier si le vendeur/shop est certifié
    final shopData = product['shop'] ?? product['shops'];
    final bool isCertified = shopData != null 
        ? (shopData['is_certified'] == true) 
        : (product['is_certified'] == true || product['shop_is_certified'] == true);
    
    return GestureDetector(
      onTap: onTap ?? () => context.push('/product/${product['id']}'),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image optimisée
            Expanded(
              child: Stack(
                children: [
                  // Image avec optimisation selon connexion
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(12),
                      ),
                      child: _OptimizedProductImage(
                        imageUrl: imageUrl,
                      ),
                    ),
                  ),
                  
                  // Badge de réduction
                  if (showDiscount && discount > 0)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '-${discount.toInt()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  
                  // Badge Certifié (en haut à droite)
                  if (isCertified)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.green.shade400, Colors.green.shade600],
                          ),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.green.withOpacity(0.3),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.verified,
                              size: 10,
                              color: Colors.white,
                            ),
                            SizedBox(width: 2),
                            Text(
                              'Certifié',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            
            // Détails du produit
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nom du produit
                  Text(
                    product['name'] ?? 'Produit',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  
                  // Prix
                  Row(
                    children: [
                      if (discount > 0) ...[
                        Text(
                          '${_formatPrice(price)} F',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        '${_formatPrice(_calculateDiscountedPrice(price, discount))} F',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: discount > 0 ? Colors.red : AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                  
                  // Rating
                  if (showRating && rating > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.star,
                          size: 14,
                          color: Colors.amber[700],
                        ),
                        const SizedBox(width: 2),
                        Text(
                          rating.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  String _formatPrice(num price) {
    return price.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]} ',
    );
  }
  
  num _calculateDiscountedPrice(num price, num discount) {
    return price - (price * discount / 100);
  }
  
  List<String> _parseImageUrls(dynamic rawImages) {
    if (rawImages == null) return [];
    
    if (rawImages is List) {
      return rawImages
          .map((e) => e?.toString() ?? '')
          .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
          .toList();
    }
    
    if (rawImages is String && rawImages.isNotEmpty) {
      if (rawImages.startsWith('{') && rawImages.endsWith('}')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', ''))
            .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
            .toList();
      }
      
      if (rawImages.startsWith('[') && rawImages.endsWith(']')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', '').replaceAll("'", ''))
            .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
            .toList();
      }
      
      if (rawImages.startsWith('http') || rawImages.startsWith('/')) {
        return [rawImages];
      }
    }
    
    return [];
  }
}

/// Image de produit optimisée selon la qualité de connexion
class _OptimizedProductImage extends StatelessWidget {
  final String? imageUrl;
  
  const _OptimizedProductImage({this.imageUrl});
  
  @override
  Widget build(BuildContext context) {
    if (imageUrl == null || imageUrl!.isEmpty) {
      return const Center(
        child: Icon(Icons.image, size: 50, color: Colors.grey),
      );
    }
    
    // Optimiser l'URL selon la qualité de connexion
    final quality = ConnectivityService().currentQuality;
    final optimizedUrl = _getOptimizedUrl(imageUrl!, quality);
    
    return CachedNetworkImage(
      imageUrl: optimizedUrl,
      width: double.infinity,
      fit: BoxFit.cover,
      // Limiter le cache en mémoire selon la qualité
      memCacheWidth: quality.maxImageSize.toInt(),
      // Timeout adapté à la connexion
      fadeInDuration: Duration(milliseconds: quality == ConnectionQuality.poor ? 100 : 200),
      fadeOutDuration: Duration(milliseconds: quality == ConnectionQuality.poor ? 50 : 100),
      placeholder: (context, url) => _buildShimmerPlaceholder(),
      errorWidget: (context, url, error) => const Icon(
        Icons.broken_image,
        size: 50,
        color: Colors.grey,
      ),
    );
  }
  
  String _getOptimizedUrl(String url, ConnectionQuality quality) {
    // Si c'est une URL Supabase Storage, ajouter les paramètres de transformation
    if (url.contains('supabase') && url.contains('/storage/')) {
      final maxSize = quality.maxImageSize.toInt();
      final imageQuality = quality.imageQuality;
      
      if (!url.contains('?')) {
        return '$url?width=$maxSize&quality=$imageQuality';
      } else if (!url.contains('width=')) {
        return '$url&width=$maxSize&quality=$imageQuality';
      }
    }
    return url;
  }
  
  Widget _buildShimmerPlaceholder() {
    return Container(
      color: Colors.grey[200],
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(Colors.grey[400]!),
          ),
        ),
      ),
    );
  }
}

/// Skeleton loader pour le chargement initial
class ProductCardSkeleton extends StatelessWidget {
  const ProductCardSkeleton({super.key});
  
  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image placeholder
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
              ),
            ),
          ),
          // Détails placeholder
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 14,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 14,
                  width: 80,
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 10,
                  width: 50,
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Grid de skeleton loaders pour le chargement initial
class ProductsGridSkeleton extends StatelessWidget {
  final int itemCount;
  
  const ProductsGridSkeleton({
    super.key,
    this.itemCount = 6,
  });
  
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.75,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) => const ProductCardSkeleton(),
    );
  }
}
