import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/user_mode_service.dart';
import '../../../../core/widgets/login_required_dialog.dart';

/// Page publique d'une boutique (vue client)
class ShopDetailScreen extends StatefulWidget {
  final String shopId;

  const ShopDetailScreen({super.key, required this.shopId});

  @override
  State<ShopDetailScreen> createState() => _ShopDetailScreenState();
}

class _ShopDetailScreenState extends State<ShopDetailScreen> {
  final _supabase = Supabase.instance.client;

  Map<String, dynamic>? _shop;
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;
  bool _isFollowing = false;

  /// Vérifie si l'utilisateur connecté est le propriétaire de la boutique
  bool get _isOwner {
    final userId = _supabase.auth.currentUser?.id;
    return userId != null && _shop != null && _shop!['vendor_id'] == userId;
  }

  @override
  void initState() {
    super.initState();
    _loadShopData();
  }

  Future<void> _loadShopData() async {
    setState(() => _isLoading = true);

    try {
      // Charger les infos de la boutique
      final shopData = await _supabase
          .from('shops')
          .select('*')
          .eq('id', widget.shopId)
          .single();

      // Charger les produits de la boutique
      List<Map<String, dynamic>> productsData = [];
      try {
        productsData = await _supabase
            .from('products')
            .select('*')
            .eq('shop_id', widget.shopId)
            .eq('is_available', true)
            .order('created_at', ascending: false);
      } catch (e) {
        debugPrint('Erreur chargement produits: $e');
      }

      // Vérifier si l'utilisateur suit cette boutique
      final userId = _supabase.auth.currentUser?.id;
      bool following = false;
      if (userId != null) {
        try {
          final followData = await _supabase
              .from('shop_followers')
              .select('id')
              .eq('shop_id', widget.shopId)
              .eq('user_id', userId)
              .maybeSingle();
          following = followData != null;
        } catch (e) {
          debugPrint('Erreur vérification suivi: $e');
        }
      }

      setState(() {
        _shop = shopData;
        _products = List<Map<String, dynamic>>.from(productsData);
        _isFollowing = following;
      });
    } catch (e) {
      debugPrint('Erreur chargement boutique: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleFollow() async {
    // Vérifier la connexion avec option d'annuler
    final isLoggedIn = await LoginRequiredDialog.requireLogin(
      context,
      feature: 'suivre cette boutique',
    );
    if (!isLoggedIn || !mounted) return;

    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      if (_isFollowing) {
        await _supabase
            .from('shop_followers')
            .delete()
            .eq('shop_id', widget.shopId)
            .eq('user_id', userId);
      } else {
        await _supabase.from('shop_followers').insert({
          'shop_id': widget.shopId,
          'user_id': userId,
        });
      }

      setState(() => _isFollowing = !_isFollowing);
      _loadShopData(); // Refresh to update follower count
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    }
  }

  /// Parse les URLs d'images depuis différents formats PostgreSQL/Supabase
  List<String> _parseImageUrls(dynamic rawImages) {
    if (rawImages == null) return [];

    if (rawImages is List) {
      return rawImages
          .map((e) => e?.toString() ?? '')
          .where(
            (url) =>
                url.isNotEmpty &&
                (url.startsWith('http') || url.startsWith('/')),
          )
          .toList();
    }

    if (rawImages is String && rawImages.isNotEmpty) {
      if (rawImages.startsWith('{') && rawImages.endsWith('}')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', ''))
            .where(
              (url) =>
                  url.isNotEmpty &&
                  (url.startsWith('http') || url.startsWith('/')),
            )
            .toList();
      }

      if (rawImages.startsWith('[') && rawImages.endsWith(']')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', '').replaceAll("'", ''))
            .where(
              (url) =>
                  url.isNotEmpty &&
                  (url.startsWith('http') || url.startsWith('/')),
            )
            .toList();
      }

      if (rawImages.startsWith('http') || rawImages.startsWith('/')) {
        return [rawImages];
      }
    }

    return [];
  }

  @override
  Widget build(BuildContext context) {
    final userModeService = UserModeService();

    // Fonction de retour intelligente selon le mode
    void goBack() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(userModeService.isVendorMode ? '/vendor/shops' : '/home');
      }
    }

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: goBack,
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_shop == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: goBack,
          ),
        ),
        body: const Center(child: Text('Boutique non trouvée')),
      );
    }

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // App Bar avec cover
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: goBack,
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  _shop!['cover_url'] != null &&
                          _shop!['cover_url'].toString().isNotEmpty
                      ? Image.network(
                          _shop!['cover_url'],
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: AppTheme.primaryColor.withOpacity(0.3),
                              child: const Center(
                                child: CircularProgressIndicator(),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            debugPrint('❌ Error loading shop cover: $error');
                            return Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    AppTheme.primaryColor,
                                    AppTheme.primaryColor.withOpacity(0.7),
                                  ],
                                ),
                              ),
                            );
                          },
                        )
                      : Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppTheme.primaryColor,
                                AppTheme.primaryColor.withOpacity(0.7),
                              ],
                            ),
                          ),
                        ),
                  // Gradient overlay
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.5),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Shop info
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Logo with error handling
                      Container(
                        width: 80,
                        height: 80,
                        margin: const EdgeInsets.only(top: -50),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white, width: 4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child:
                              _shop!['logo_url'] != null &&
                                  _shop!['logo_url'].toString().isNotEmpty
                              ? Image.network(
                                  _shop!['logo_url'],
                                  width: 80,
                                  height: 80,
                                  fit: BoxFit.cover,
                                  loadingBuilder:
                                      (context, child, loadingProgress) {
                                        if (loadingProgress == null)
                                          return child;
                                        return Center(
                                          child: SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        );
                                      },
                                  errorBuilder: (context, error, stackTrace) {
                                    debugPrint(
                                      '❌ Error loading shop logo: $error',
                                    );
                                    return Icon(
                                      Icons.store,
                                      size: 40,
                                      color: AppTheme.primaryColor,
                                    );
                                  },
                                )
                              : Icon(
                                  Icons.store,
                                  size: 40,
                                  color: AppTheme.primaryColor,
                                ),
                        ),
                      ),
                      const SizedBox(width: 16),

                      // Name and verification
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _shop!['name'] ?? 'Boutique',
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                // Badge Certifié (documents fournis)
                                if (_shop!['is_certified'] == true)
                                  Container(
                                    margin: const EdgeInsets.only(right: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          Colors.green.shade400,
                                          Colors.green.shade600,
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(12),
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
                                          size: 14,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Certifié',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                // Badge vérifié admin (ancien)
                                if (_shop!['is_verified'] == true)
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Colors.blue,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                              ],
                            ),
                            if (_shop!['city'] != null)
                              Row(
                                children: [
                                  Icon(
                                    Icons.location_on,
                                    size: 14,
                                    color: Colors.grey.shade600,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _shop!['city'],
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Description
                  if (_shop!['description'] != null) ...[
                    Text(
                      _shop!['description'],
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Stats row
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStat('${_products.length}', 'Produits'),
                        _buildStat(
                          _shop!['rating']?.toStringAsFixed(1) ?? '0.0',
                          'Note',
                          icon: Icons.star,
                          iconColor: Colors.amber,
                        ),
                        _buildStat(
                          '${_shop!['follower_count'] ?? 0}',
                          'Abonnés',
                        ),
                        _buildStat('${_shop!['total_sales'] ?? 0}', 'Ventes'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Localisation de la boutique avec carte
                  if (_shop!['latitude'] != null &&
                      _shop!['longitude'] != null) ...[
                    _buildLocationSection(),
                    const SizedBox(height: 16),
                  ],

                  // Follow button - Hidden for shop owner
                  if (!_isOwner) ...[
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _toggleFollow,
                        icon: Icon(_isFollowing ? Icons.check : Icons.add),
                        label: Text(_isFollowing ? 'Abonné' : 'S\'abonner'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _isFollowing
                              ? Colors.grey.shade200
                              : AppTheme.primaryColor,
                          foregroundColor: _isFollowing
                              ? Colors.black87
                              : Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Products section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Produits',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${_products.length} article${_products.length > 1 ? 's' : ''}',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Products grid
          _products.isEmpty
              ? SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 60,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Aucun produit disponible',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                )
              : SliverPadding(
                  padding: const EdgeInsets.all(12),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.62,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _buildProductCard(_products[index]),
                      childCount: _products.length,
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  /// Ouvre l'application de navigation (Google Maps, Apple Maps, etc.)
  Future<void> _openNavigation() async {
    final lat = _shop!['latitude'];
    final lng = _shop!['longitude'];
    final shopName = _shop!['name'] ?? 'Boutique';

    // URL pour Google Maps avec itinéraire
    final googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving',
    );

    // URL de fallback pour ouvrir juste la position
    final fallbackUrl = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );

    try {
      if (await canLaunchUrl(googleMapsUrl)) {
        await launchUrl(googleMapsUrl, mode: LaunchMode.externalApplication);
      } else if (await canLaunchUrl(fallbackUrl)) {
        await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Impossible d\'ouvrir la navigation')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur: $e')));
      }
    }
  }

  Widget _buildLocationSection() {
    final lat = _shop!['latitude'] as double;
    final lng = _shop!['longitude'] as double;
    final address = _shop!['address'] as String?;
    final city = _shop!['city'] as String?;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.location_on,
                    color: AppTheme.primaryColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Localisation de la boutique',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (address != null && address.isNotEmpty)
                        Text(
                          address,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        )
                      else if (city != null)
                        Text(
                          city,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Mini carte
          Container(
            height: 180,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: LatLng(lat, lng),
                  initialZoom: 15,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none, // Carte en lecture seule
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.aldi.app',
                  ),
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: LatLng(lat, lng),
                        width: 50,
                        height: 50,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppTheme.primaryColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.primaryColor.withOpacity(0.4),
                                blurRadius: 10,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.store,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Bouton Y aller / Suivre l'itinéraire
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _openNavigation,
                icon: const Icon(Icons.directions, color: Colors.white),
                label: const Text(
                  'Y aller - Suivre l\'itinéraire',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green.shade600,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStat(
    String value,
    String label, {
    IconData? icon,
    Color? iconColor,
  }) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 4),
            ],
            Text(
              value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final category = product['category'];
    final categoryName = category?['name'];
    final subCategoryName = product['sub_category']?['name'] ?? product['subcategory']?['name'];
    final groupPurchaseEnabled = product['group_purchase_enabled'] == true;

    return GestureDetector(
      onTap: () => context.push('/product/${product['id']}'),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image avec badge groupe
            Expanded(
              flex: 5,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                    child: Container(
                      width: double.infinity,
                      color: Colors.grey[100],
                      child: imageUrl != null
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => const Center(
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              errorWidget: (context, url, error) => const Icon(
                                Icons.image,
                                size: 32,
                                color: Colors.grey,
                              ),
                            )
                          : const Icon(Icons.image, size: 32, color: Colors.grey),
                    ),
                  ),
                  // Badge achat groupé
                  if (groupPurchaseEnabled)
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.group, size: 9, color: Colors.white),
                            SizedBox(width: 2),
                            Text(
                              'Groupe',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Infos
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Nom du produit
                    Text(
                      product['name'] ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15),
                    ),
                    const SizedBox(height: 2),
                    // Catégorie ou sous-catégorie
                    if (subCategoryName != null || categoryName != null)
                      Text(
                        subCategoryName ?? categoryName ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 9, color: Colors.blue[400]),
                      ),
                    const Spacer(),
                    // Prix
                    Text(
                      '${product['price']} CFA',
                      style: TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
