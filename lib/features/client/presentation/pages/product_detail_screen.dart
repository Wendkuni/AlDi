import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:yiika_app/core/services/chat_service.dart';
import 'package:yiika_app/core/services/cache_service.dart';
import 'package:yiika_app/core/services/cart_service.dart';
import 'package:yiika_app/core/widgets/cart_badge.dart';
import 'package:yiika_app/core/widgets/login_required_dialog.dart';
import 'package:yiika_app/core/theme/app_theme.dart';
import 'package:yiika_app/core/utils/error_handler.dart';
import 'package:yiika_app/features/gamification/data/group_purchase_service.dart';

class ProductDetailScreen extends StatefulWidget {
  final String productId;

  const ProductDetailScreen({super.key, required this.productId});

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final _supabase = Supabase.instance.client;
  final _chatService = ChatService();
  final _cacheService = CacheService();

  bool _isLoading = true;
  Map<String, dynamic>? _product;
  Map<String, dynamic>? _vendor;
  Map<String, dynamic>? _shop;
  Map<String, dynamic>? _category;
  List<Map<String, dynamic>> _similarProducts = [];
  int _quantity = 1;
  int _currentImageIndex = 0;
  String? _selectedVariant;

  // Variables pour les variantes sélectionnées
  String? _selectedColor;
  String? _selectedSize;
  String? _selectedShoesSize;

  /// Liste des noms de catégories vestimentaires
  static const List<String> _clothingCategoryNames = [
    'vêtements',
    'vetements',
    'mode',
    'habillement',
    'chaussures',
    'accessoires mode',
    'sacs',
    'bijoux',
    'montres',
    'lunettes',
    'ceintures',
    'foulards',
    'clothing',
    'fashion',
    'shoes',
    'apparel',
  ];

  /// Vérifie si le produit est dans une catégorie vestimentaire
  bool get _isClothingCategory {
    if (_category == null) return false;
    final categoryName = (_category!['name'] ?? '').toString().toLowerCase();
    return _clothingCategoryNames.any((name) => categoryName.contains(name));
  }

  /// Parse les URLs d'images depuis différents formats PostgreSQL/Supabase
  List<String> _parseImageUrls(dynamic rawImages) {
    if (rawImages == null) return [];

    // Si c'est déjà une List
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

    // Si c'est un String
    if (rawImages is String && rawImages.isNotEmpty) {
      // Format PostgreSQL array: {url1,url2}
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

      // Format JSON array: ["url1", "url2"]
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

      // URL simple
      if (rawImages.startsWith('http') || rawImages.startsWith('/')) {
        return [rawImages];
      }
    }

    return [];
  }

  /// Parse un champ array PostgreSQL (couleurs, tailles, pointures)
  List<String> _parseArrayField(dynamic rawData) {
    if (rawData == null) return [];

    // Si c'est déjà une List
    if (rawData is List) {
      return rawData
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }

    // Si c'est un String au format PostgreSQL array: {item1,item2}
    if (rawData is String && rawData.isNotEmpty) {
      if (rawData.startsWith('{') && rawData.endsWith('}')) {
        final cleaned = rawData.substring(1, rawData.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((item) => item.trim().replaceAll('"', ''))
            .where((item) => item.isNotEmpty)
            .toList();
      }

      // Format JSON array: ["item1", "item2"]
      if (rawData.startsWith('[') && rawData.endsWith(']')) {
        final cleaned = rawData.substring(1, rawData.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((item) => item.trim().replaceAll('"', '').replaceAll("'", ''))
            .where((item) => item.isNotEmpty)
            .toList();
      }
    }

    return [];
  }

  @override
  void initState() {
    super.initState();
    _loadProduct();
  }

  Future<void> _loadProduct() async {
    // Essayer d'abord de charger depuis le cache
    final cachedProduct = _cacheService.getProduct(widget.productId);
    if (cachedProduct != null) {
      setState(() {
        _product = cachedProduct;
        _isLoading = false;
      });
      // Continuer en arrière-plan pour actualiser
      _loadFromNetwork(showLoading: false);
    } else {
      await _loadFromNetwork(showLoading: true);
    }
  }

  Future<void> _loadFromNetwork({bool showLoading = true}) async {
    if (showLoading) {
      setState(() => _isLoading = true);
    }

    debugPrint('📦 Loading product: ${widget.productId}');

    try {
      // Charger le produit
      final productResponse = await _supabase
          .from('products')
          .select('*')
          .eq('id', widget.productId)
          .single();

      debugPrint('📦 Product loaded: ${productResponse['name']}');
      debugPrint('📦 Product images: ${productResponse['image_urls']}');

      // Charger les infos du vendeur
      if (productResponse['vendor_id'] != null) {
        debugPrint('👤 Loading vendor: ${productResponse['vendor_id']}');
        final vendorResponse = await _supabase
            .from('users')
            .select('id, full_name, phone')
            .eq('id', productResponse['vendor_id'])
            .maybeSingle();

        debugPrint('👤 Vendor loaded: ${vendorResponse?['full_name']}');

        // Charger la boutique du produit
        Map<String, dynamic>? shopResponse;

        // Si le produit a un shop_id, charger cette boutique spécifique
        if (productResponse['shop_id'] != null) {
          shopResponse = await _supabase
              .from('shops')
              .select(
                'id, name, logo_url, description, rating, review_count, is_certified',
              )
              .eq('id', productResponse['shop_id'])
              .maybeSingle();
        } else {
          // Sinon, prendre la première boutique du vendeur
          final shopList = await _supabase
              .from('shops')
              .select(
                'id, name, logo_url, description, rating, review_count, is_certified',
              )
              .eq('vendor_id', productResponse['vendor_id'])
              .limit(1);
          shopResponse = shopList.isNotEmpty ? shopList.first : null;
        }

        debugPrint('🏪 Shop loaded: ${shopResponse?['name']}');

        setState(() {
          _vendor = vendorResponse;
          _shop = shopResponse;
        });
      }

      // Charger la catégorie pour savoir si c'est vestimentaire
      if (productResponse['category_id'] != null) {
        final categoryResponse = await _supabase
            .from('categories')
            .select('id, name')
            .eq('id', productResponse['category_id'])
            .maybeSingle();

        setState(() {
          _category = categoryResponse;
        });
      }

      // Charger les produits similaires (même catégorie)
      if (productResponse['category_id'] != null) {
        final similarResponse = await _supabase
            .from('products')
            .select('*')
            .eq('category_id', productResponse['category_id'])
            .eq('is_available', true)
            .neq('id', widget.productId)
            .limit(4);

        setState(() {
          _similarProducts = List<Map<String, dynamic>>.from(similarResponse);
        });
      }

      setState(() {
        _product = productResponse;
        _isLoading = false;
      });

      // Mettre en cache le produit
      _cacheService.cacheProduct(widget.productId, productResponse);

      debugPrint('✅ Product detail loaded successfully');
    } catch (e, stackTrace) {
      debugPrint('❌ Error loading product: $e');
      debugPrint('Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur de chargement: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _addToCart() async {
    final user = _supabase.auth.currentUser;

    // Vérifier si c'est son propre produit (seulement si connecté)
    final vendorId = _product?['vendor_id'] ?? _vendor?['id'];
    if (user != null && vendorId == user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vous ne pouvez pas ajouter vos propres produits au panier',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Vérifier si des variantes sont requises et sélectionnées
    final hasColors = _parseArrayField(_product!['colors']).isNotEmpty;
    final hasSizes = _parseArrayField(_product!['sizes']).isNotEmpty;
    final hasShoesSizes = _parseArrayField(_product!['shoes_sizes']).isNotEmpty;

    if (hasColors && _selectedColor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une couleur'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (hasSizes && _selectedSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une taille'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (hasShoesSizes && _selectedShoesSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une pointure'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      // Utiliser CartService pour ajouter au panier (fonctionne en mode invité aussi)
      final success = await CartService().addToCart(
        productId: widget.productId,
        product: _product!, // Passer les infos produit pour le panier local
        quantity: _quantity,
        selectedColor: _selectedColor,
        selectedSize: _selectedSize,
        selectedShoesSize: _selectedShoesSize,
      );

      if (mounted && success) {
        final variantInfo = [
          _selectedColor,
          _selectedSize,
          _selectedShoesSize,
        ].where((v) => v != null).join(' - ');

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              variantInfo.isNotEmpty
                  ? 'Produit ajouté ($variantInfo)'
                  : 'Produit ajouté au panier',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Acheter maintenant - Ajoute au panier et redirige vers le checkout
  Future<void> _buyNow() async {
    // Vérifier si c'est son propre produit (seulement si connecté)
    final user = _supabase.auth.currentUser;
    final vendorId = _product?['vendor_id'] ?? _vendor?['id'];
    if (user != null && vendorId == user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas acheter vos propres produits'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Vérifier si des variantes sont requises et sélectionnées
    final hasColors = _parseArrayField(_product!['colors']).isNotEmpty;
    final hasSizes = _parseArrayField(_product!['sizes']).isNotEmpty;
    final hasShoesSizes = _parseArrayField(_product!['shoes_sizes']).isNotEmpty;

    if (hasColors && _selectedColor == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une couleur'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (hasSizes && _selectedSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une taille'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (hasShoesSizes && _selectedShoesSize == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez sélectionner une pointure'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    try {
      // Ajouter au panier
      final success = await CartService().addToCart(
        productId: widget.productId,
        product: _product!,
        quantity: _quantity,
        selectedColor: _selectedColor,
        selectedSize: _selectedSize,
        selectedShoesSize: _selectedShoesSize,
      );

      if (mounted && success) {
        // Rediriger directement vers le checkout
        context.push('/checkout');
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Afficher le dialogue de création d'achat groupé
  void _showCreateGroupPurchaseDialog() {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      LoginRequiredDialog.show(context, feature: 'créer un achat groupé');
      return;
    }

    // Vérifier si le vendeur a activé l'achat groupé
    final groupEnabled = _product!['group_purchase_enabled'] == true;
    final discount2 = _product!['group_discount_2'] as int?;
    final discount5 = _product!['group_discount_5'] as int?;
    final discount10 = _product!['group_discount_10'] as int?;
    final autoAccept = _product!['group_auto_accept'] ?? true;

    if (!groupEnabled ||
        (discount2 == null && discount5 == null && discount10 == null)) {
      // L'achat groupé n'est pas activé par le vendeur
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Row(
            children: [
              Icon(Icons.info_outline, color: Colors.orange),
              const SizedBox(width: 8),
              const Text('Non disponible'),
            ],
          ),
          content: const Text(
            'Le vendeur n\'a pas activé l\'achat groupé pour ce produit.\n\n'
            'Vous pouvez contacter le vendeur pour lui demander d\'activer cette option.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Compris'),
            ),
          ],
        ),
      );
      return;
    }

    final price = (_product!['price'] as num).toDouble();
    final durationHours =
        _product!['group_duration_hours'] as int? ??
        24; // Durée définie par le vendeur
    int selectedTier = 2; // Par défaut 2 personnes

    // Construire la liste des paliers disponibles
    final availableTiers = <Map<String, dynamic>>[];
    if (discount2 != null) {
      availableTiers.add({
        'participants': 2,
        'discount': discount2,
        'price': price * (1 - discount2 / 100),
        'icon': Icons.people_outline,
        'color': Colors.green,
      });
    }
    if (discount5 != null) {
      availableTiers.add({
        'participants': 5,
        'discount': discount5,
        'price': price * (1 - discount5 / 100),
        'icon': Icons.groups_outlined,
        'color': Colors.blue,
      });
    }
    if (discount10 != null) {
      availableTiers.add({
        'participants': 10,
        'discount': discount10,
        'price': price * (1 - discount10 / 100),
        'icon': Icons.groups,
        'color': Colors.purple,
      });
    }

    if (availableTiers.isEmpty) return;
    selectedTier = availableTiers.first['participants'] as int;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          final selectedTierData = availableTiers.firstWhere(
            (t) => t['participants'] == selectedTier,
            orElse: () => availableTiers.first,
          );

          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.group,
                          color: Colors.blue,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Créer un Achat Groupé',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Réductions définies par le vendeur',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Produit
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        if (_parseImageUrls(_product!['image_urls']).isNotEmpty)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              _parseImageUrls(_product!['image_urls']).first,
                              width: 60,
                              height: 60,
                              fit: BoxFit.cover,
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _product!['name'] ?? 'Produit',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    '${price.toInt()} FCFA',
                                    style: TextStyle(
                                      color: Colors.grey[500],
                                      fontSize: 13,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${(selectedTierData['price'] as double).toInt()} FCFA',
                                    style: const TextStyle(
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Choisir le palier
                  const Text(
                    'Choisir le nombre de participants',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  // Liste des paliers disponibles
                  ...availableTiers.map((tier) {
                    final isSelected = selectedTier == tier['participants'];
                    final tierColor = tier['color'] as Color;

                    return GestureDetector(
                      onTap: () => setModalState(
                        () => selectedTier = tier['participants'] as int,
                      ),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? tierColor.withOpacity(0.1)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? tierColor : Colors.grey[300]!,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              tier['icon'] as IconData,
                              color: tierColor,
                              size: 28,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${tier['participants']} personnes',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: isSelected
                                          ? tierColor
                                          : Colors.black87,
                                    ),
                                  ),
                                  Text(
                                    '${(tier['price'] as double).toInt()} FCFA par personne',
                                    style: TextStyle(
                                      color: Colors.grey[600],
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: tierColor,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '-${tier['discount']}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            if (isSelected) ...[
                              const SizedBox(width: 8),
                              Icon(Icons.check_circle, color: tierColor),
                            ],
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 16),

                  // Durée définie par le vendeur (affichage info)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.timer, color: Colors.blue, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Durée du groupe : ${durationHours >= 24 ? '${durationHours ~/ 24} jour(s)' : '${durationHours}h'}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.blue[700],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Info acceptation auto
                  if (autoAccept) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle,
                            color: Colors.green,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Acceptation automatique quand le groupe sera complet',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.green[700],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // Bouton créer
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        Navigator.pop(context);
                        await _createGroupPurchaseWithVendorTiers(
                          minParticipants: selectedTier,
                          discount: selectedTierData['discount'] as int,
                          durationHours: durationHours,
                          autoAccept: autoAccept,
                        );
                      },
                      icon: const Icon(Icons.group_add),
                      label: Text('Créer le groupe ($selectedTier personnes)'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDiscountRow(
    String label,
    TextEditingController controller,
    double price,
    Color color,
  ) {
    final discount = int.tryParse(controller.text) ?? 0;
    final discountedPrice = price * (1 - discount / 100);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.group, color: color, size: 20),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w500, color: color),
          ),
          const Spacer(),
          SizedBox(
            width: 50,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                suffixText: '%',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '= ${discountedPrice.toInt()} F',
            style: TextStyle(fontWeight: FontWeight.bold, color: color),
          ),
        ],
      ),
    );
  }

  /// Créer un groupe avec les paliers prédéfinis du vendeur
  Future<void> _createGroupPurchaseWithVendorTiers({
    required int minParticipants,
    required int discount,
    required int durationHours,
    required bool autoAccept,
  }) async {
    final price = (_product!['price'] as num).toDouble();
    final vendorId = _product!['vendor_id'] ?? _vendor?['id'];

    // Récupérer tous les paliers du vendeur
    final discount2 = _product!['group_discount_2'] as int?;
    final discount5 = _product!['group_discount_5'] as int?;
    final discount10 = _product!['group_discount_10'] as int?;

    if (vendorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vendeur non trouvé'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      final result = await GroupPurchaseService.createGroupPurchase(
        productId: widget.productId,
        vendorId: vendorId,
        originalPrice: price,
        groupPrice2: discount2 != null ? price * (1 - discount2 / 100) : price,
        groupPrice3: null,
        groupPrice5: discount5 != null ? price * (1 - discount5 / 100) : null,
        groupPrice10: discount10 != null
            ? price * (1 - discount10 / 100)
            : null,
        durationHours: durationHours,
        minParticipants: minParticipants,
        maxParticipants: 50,
        title: _product!['name'],
        autoAccept: autoAccept,
      );

      if (result['success'] == true && result['group'] != null && mounted) {
        final group = result['group'];
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Groupe créé ! Code: ${group.shareCode}'),
            backgroundColor: Colors.green,
            action: SnackBarAction(
              label: 'Voir',
              textColor: Colors.white,
              onPressed: () => context.push('/group-purchases'),
            ),
          ),
        );
      } else {
        final errorMsg =
            result['error'] ?? 'Erreur lors de la création du groupe';
        throw Exception(errorMsg);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Ancienne méthode conservée pour compatibilité
  Future<void> _createGroupPurchase({
    required int discount2,
    required int discount5,
    required int discount10,
    required int durationHours,
  }) async {
    await _createGroupPurchaseWithVendorTiers(
      minParticipants: 2,
      discount: discount2,
      durationHours: durationHours,
      autoAccept: false,
    );
  }

  /// Construit la section des variantes (couleurs, tailles, pointures) avec un design moderne
  Widget _buildVariantsSection() {
    final colors = _parseArrayField(_product!['colors']);
    final sizes = _parseArrayField(_product!['sizes']);
    final shoesSizes = _parseArrayField(_product!['shoes_sizes']);

    // Si aucune variante, ne rien afficher
    if (colors.isEmpty && sizes.isEmpty && shoesSizes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titre de section
          Row(
            children: [
              Icon(Icons.tune, size: 20, color: AppTheme.primaryColor),
              const SizedBox(width: 8),
              const Text(
                'Choisir les options',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Couleurs
          if (colors.isNotEmpty) ...[
            _buildVariantRow(
              icon: Icons.palette,
              label: 'Couleur',
              isRequired: true,
              selectedValue: _selectedColor,
              child: SizedBox(
                height: 44,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: colors.length,
                  itemBuilder: (context, index) {
                    final color = colors[index];
                    final isSelected = _selectedColor == color;
                    final colorValue = _getColorFromName(color);

                    return GestureDetector(
                      onTap: () => setState(() => _selectedColor = color),
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        child: Column(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: colorValue,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.primaryColor
                                      : Colors.grey[300]!,
                                  width: isSelected ? 3 : 1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppTheme.primaryColor
                                              .withOpacity(0.3),
                                          blurRadius: 8,
                                          spreadRadius: 1,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: isSelected
                                  ? Icon(
                                      Icons.check,
                                      size: 18,
                                      color: colorValue.computeLuminance() > 0.5
                                          ? Colors.black
                                          : Colors.white,
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              color,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? AppTheme.primaryColor
                                    : Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Tailles
          if (sizes.isNotEmpty) ...[
            _buildVariantRow(
              icon: Icons.straighten,
              label: 'Taille',
              isRequired: true,
              selectedValue: _selectedSize,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: sizes.map((size) {
                  final isSelected = _selectedSize == size;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedSize = size),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryColor
                            : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primaryColor
                              : Colors.grey[300]!,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Text(
                        size,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : Colors.grey[700],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Pointures
          if (shoesSizes.isNotEmpty) ...[
            _buildVariantRow(
              icon: Icons.directions_walk,
              label: 'Pointure',
              isRequired: true,
              selectedValue: _selectedShoesSize,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: shoesSizes.map((shoesSize) {
                  final isSelected = _selectedShoesSize == shoesSize;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedShoesSize = shoesSize),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryColor
                            : Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.primaryColor
                              : Colors.grey[300]!,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          shoesSize,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: isSelected ? Colors.white : Colors.grey[700],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVariantRow({
    required IconData icon,
    required String label,
    required bool isRequired,
    required String? selectedValue,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey[600]),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
            if (isRequired) ...[
              const SizedBox(width: 4),
              Text(
                '*',
                style: TextStyle(
                  color: Colors.red[400],
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
            const Spacer(),
            if (selectedValue != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  selectedValue,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }

  /// Convertit un nom de couleur en Color
  Color _getColorFromName(String colorName) {
    final colorMap = {
      'rouge': Colors.red,
      'red': Colors.red,
      'bleu': Colors.blue,
      'blue': Colors.blue,
      'vert': Colors.green,
      'green': Colors.green,
      'jaune': Colors.yellow,
      'yellow': Colors.yellow,
      'orange': Colors.orange,
      'rose': Colors.pink,
      'pink': Colors.pink,
      'violet': Colors.purple,
      'purple': Colors.purple,
      'noir': Colors.black,
      'black': Colors.black,
      'blanc': Colors.white,
      'white': Colors.white,
      'gris': Colors.grey,
      'grey': Colors.grey,
      'gray': Colors.grey,
      'marron': Colors.brown,
      'brown': Colors.brown,
      'beige': const Color(0xFFF5F5DC),
      'bordeaux': const Color(0xFF800020),
      'turquoise': Colors.cyan,
      'cyan': Colors.cyan,
      'doré': const Color(0xFFFFD700),
      'gold': const Color(0xFFFFD700),
      'argenté': const Color(0xFFC0C0C0),
      'silver': const Color(0xFFC0C0C0),
      'kaki': const Color(0xFF806B2A),
      'khaki': const Color(0xFFF0E68C),
      'corail': const Color(0xFFFF7F50),
      'coral': const Color(0xFFFF7F50),
      'marine': const Color(0xFF000080),
      'navy': const Color(0xFF000080),
    };

    final lowerName = colorName.toLowerCase().trim();
    return colorMap[lowerName] ?? Colors.grey;
  }

  /// Contacter le vendeur à propos de ce produit
  Future<void> _contactVendor() async {
    await _openChat();
  }

  Future<void> _openChat() async {
    // Vérifier la connexion avec option d'annuler
    final isLoggedIn = await LoginRequiredDialog.requireLogin(
      context,
      feature: 'contacter ce vendeur',
    );
    if (!isLoggedIn || !mounted) return;

    final user = _supabase.auth.currentUser;
    if (user == null) return;

    if (_vendor == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Vendeur non disponible')));
      return;
    }

    // Ne pas permettre de s'écrire à soi-même
    if (user.id == _vendor!['id']) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous écrire à vous-même'),
        ),
      );
      return;
    }

    try {
      // Créer ou récupérer la conversation
      final conversationId = await _chatService.getOrCreateConversation(
        userId1: user.id,
        userId2: _vendor!['id'],
      );

      if (conversationId != null && mounted) {
        // Naviguer vers le chat avec le contexte du produit
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => _ChatWithProduct(
              conversationId: conversationId,
              otherUserName: _vendor!['full_name'] ?? 'Vendeur',
              otherUserId: _vendor!['id'],
              productName: _product!['name'],
              productPrice: _product!['price']?.toString() ?? '0',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Badge indiquant que l'achat groupé est disponible avec le meilleur taux
  Widget _buildGroupPurchaseBadge() {
    final discount2 = _product!['group_discount_2'] as int?;
    final discount5 = _product!['group_discount_5'] as int?;
    final discount10 = _product!['group_discount_10'] as int?;

    // Trouver le meilleur taux disponible
    final maxDiscount = [
      discount2,
      discount5,
      discount10,
    ].whereType<int>().fold(0, (a, b) => a > b ? a : b);

    if (maxDiscount == 0) return const SizedBox.shrink();

    return GestureDetector(
      onTap: _showCreateGroupPurchaseDialog,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Colors.blue, Colors.purple]),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.blue.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.groups, color: Colors.white, size: 16),
            const SizedBox(width: 4),
            Text(
              'Jusqu\'à -$maxDiscount%',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
          ),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_product == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/home');
              }
            },
          ),
        ),
        body: const Center(child: Text('Produit non trouvé')),
      );
    }

    // Gérer les différents formats d'images (image_urls ou images)
    final rawImages = _product!['image_urls'] ?? _product!['images'];
    final images = _parseImageUrls(rawImages);

    debugPrint('🖼️ Product images raw: $rawImages');
    debugPrint('🖼️ Product images parsed: $images');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Détails du produit'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
        actions: [CartBadge(onTap: () => context.push('/cart'))],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Galerie d'images
            if (images.isNotEmpty) ...[
              CarouselSlider(
                options: CarouselOptions(
                  height: 300,
                  viewportFraction: 1.0,
                  enableInfiniteScroll: images.length > 1,
                  onPageChanged: (index, reason) {
                    setState(() => _currentImageIndex = index);
                  },
                ),
                items: images.map((imageUrl) {
                  debugPrint('🖼️ Loading image URL: $imageUrl');
                  return Image.network(
                    imageUrl,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Center(
                        child: CircularProgressIndicator(
                          value: loadingProgress.expectedTotalBytes != null
                              ? loadingProgress.cumulativeBytesLoaded /
                                    loadingProgress.expectedTotalBytes!
                              : null,
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) {
                      debugPrint('❌ Image load error for $imageUrl: $error');
                      return Container(
                        color: Colors.grey[200],
                        child: const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.broken_image,
                                size: 60,
                                color: Colors.grey,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Image non disponible',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
              if (images.length > 1)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: images.asMap().entries.map((entry) {
                    return Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _currentImageIndex == entry.key
                            ? Theme.of(context).primaryColor
                            : Colors.grey[300],
                      ),
                    );
                  }).toList(),
                ),
            ] else
              Container(
                height: 300,
                color: Colors.grey[200],
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.image, size: 80, color: Colors.grey),
                      SizedBox(height: 8),
                      Text(
                        'Pas d\'image',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),

            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Nom et prix
                  Text(
                    _product!['name'],
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '${_product!['price']} FCFA',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      // Badge achat groupé si disponible
                      if (_product!['group_purchase_enabled'] == true) ...[
                        const SizedBox(width: 12),
                        _buildGroupPurchaseBadge(),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Stock (support both 'stock_quantity' and 'stock' field names)
                  Builder(
                    builder: (context) {
                      final stock =
                          _product!['stock_quantity'] ??
                          _product!['stock'] ??
                          0;
                      final inStock = stock > 0;
                      return Row(
                        children: [
                          Icon(
                            inStock ? Icons.check_circle : Icons.cancel,
                            color: inStock ? Colors.green : Colors.red,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            inStock ? 'En stock' : 'Rupture de stock',
                            style: TextStyle(
                              color: inStock ? Colors.green : Colors.red,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Boutique et Vendeur
                  if (_vendor != null || _shop != null) ...[
                    const Text(
                      'Vendeur',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Carte de la boutique (si existe)
                    if (_shop != null)
                      InkWell(
                        onTap: () => context.push('/shop/${_shop!['id']}'),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey[300]!),
                          ),
                          child: Row(
                            children: [
                              // Logo boutique
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).primaryColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: _shop!['logo_url'] != null
                                    ? ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          _shop!['logo_url'],
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Icon(
                                            Icons.store,
                                            color: Theme.of(
                                              context,
                                            ).primaryColor,
                                          ),
                                        ),
                                      )
                                    : Icon(
                                        Icons.store,
                                        color: Theme.of(context).primaryColor,
                                      ),
                              ),
                              const SizedBox(width: 12),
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
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        // Badge Certifié
                                        if (_shop!['is_certified'] == true)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.green.shade400,
                                                  Colors.green.shade600,
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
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
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        Icon(
                                          Icons.arrow_forward_ios,
                                          size: 14,
                                          color: Colors.grey[600],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    if (_shop!['rating'] != null)
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.star,
                                            size: 14,
                                            color: Colors.amber[700],
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${(_shop!['rating'] as num).toStringAsFixed(1)} (${_shop!['review_count'] ?? 0} avis)',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                      ),
                                    Text(
                                      'Voir la boutique',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context).primaryColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    const SizedBox(height: 12),

                    // Bouton contacter
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey[50],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: Theme.of(context).primaryColor,
                            child: Text(
                              (_vendor?['full_name'] ??
                                      _shop?['name'] ??
                                      'V')[0]
                                  .toUpperCase(),
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _vendor?['full_name'] ?? 'Vendeur',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  'Poser une question sur ce produit',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey[600],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.chat, size: 18),
                            label: const Text('Contacter'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(context).primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () => _openChat(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Description
                  const Text(
                    'Description',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _product!['description'] ?? 'Aucune description disponible',
                    style: const TextStyle(fontSize: 16, height: 1.5),
                  ),
                  const SizedBox(height: 24),

                  // ========== SECTION VARIANTES ==========
                  _buildVariantsSection(),

                  // Quantité
                  const Text(
                    'Quantité',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        onPressed: _quantity > 1
                            ? () => setState(() => _quantity--)
                            : null,
                        icon: const Icon(Icons.remove_circle_outline),
                        iconSize: 32,
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$_quantity',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed:
                            _quantity <
                                (_product!['stock_quantity'] ??
                                    _product!['stock'] ??
                                    0)
                            ? () => setState(() => _quantity++)
                            : null,
                        icon: const Icon(Icons.add_circle_outline),
                        iconSize: 32,
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // Produits similaires
                  if (_similarProducts.isNotEmpty) ...[
                    const Text(
                      'Produits similaires',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 200,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _similarProducts.length,
                        itemBuilder: (context, index) {
                          final product = _similarProducts[index];
                          return _buildSimilarProductCard(product);
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              // Bouton Achat Groupé (uniquement si activé par le vendeur)
              if (_product!['group_purchase_enabled'] == true) ...[
                Container(
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: IconButton(
                    onPressed:
                        (_product!['stock_quantity'] ??
                                _product!['stock'] ??
                                0) >
                            0
                        ? _showCreateGroupPurchaseDialog
                        : null,
                    icon: const Icon(Icons.group),
                    color: Colors.blue,
                    tooltip: 'Achat groupé',
                  ),
                ),
                const SizedBox(width: 8),
              ],
              // Bouton Ajouter au panier
              Expanded(
                child: OutlinedButton.icon(
                  onPressed:
                      (_product!['stock_quantity'] ?? _product!['stock'] ?? 0) >
                          0
                      ? _addToCart
                      : null,
                  icon: const Icon(Icons.shopping_cart_outlined),
                  label: const Text(
                    'Panier',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    side: BorderSide(
                      color:
                          (_product!['stock_quantity'] ??
                                  _product!['stock'] ??
                                  0) >
                              0
                          ? AppTheme.primaryColor
                          : Colors.grey,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Bouton Acheter maintenant
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed:
                      (_product!['stock_quantity'] ?? _product!['stock'] ?? 0) >
                          0
                      ? _buyNow
                      : null,
                  icon: const Icon(Icons.flash_on, color: Colors.white),
                  label: const Text(
                    'Acheter maintenant',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSimilarProductCard(Map<String, dynamic> product) {
    // Gérer les différents formats d'images (image_urls ou images)
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;

    return GestureDetector(
      onTap: () {
        context.push('/product/${product['id']}');
      },
      child: Container(
        width: 140,
        margin: const EdgeInsets.only(right: 12),
        child: Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: imageUrl != null
                    ? Image.network(
                        imageUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.grey[200],
                            child: const Icon(Icons.image),
                          );
                        },
                      )
                    : Container(
                        color: Colors.grey[200],
                        child: const Icon(Icons.image),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product['name'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${product['price']} FCFA',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).primaryColor,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Widget de chat avec contexte du produit
class _ChatWithProduct extends StatefulWidget {
  final String conversationId;
  final String otherUserName;
  final String otherUserId;
  final String productName;
  final String productPrice;

  const _ChatWithProduct({
    required this.conversationId,
    required this.otherUserName,
    required this.otherUserId,
    required this.productName,
    required this.productPrice,
  });

  @override
  State<_ChatWithProduct> createState() => _ChatWithProductState();
}

class _ChatWithProductState extends State<_ChatWithProduct> {
  final _chatService = ChatService();
  final _supabase = Supabase.instance.client;
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  bool _showProductCard = true;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _subscribeToMessages();
  }

  @override
  void dispose() {
    _chatService.unsubscribeFromConversation(widget.conversationId);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    setState(() => _isLoading = true);
    try {
      final messages = await _chatService.loadMessages(widget.conversationId);
      setState(() {
        _messages = messages.reversed.toList();
      });
      _scrollToBottom();
    } catch (e) {
      debugPrint('Erreur chargement messages: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _subscribeToMessages() {
    _chatService.subscribeToConversation(widget.conversationId, (message) {
      if (mounted) {
        setState(() => _messages.add(message));
        _scrollToBottom();
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage([String? customMessage]) async {
    final content = customMessage ?? _messageController.text.trim();
    if (content.isEmpty) return;

    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    setState(() => _isSending = true);
    _messageController.clear();

    try {
      await _chatService.sendMessage(
        conversationId: widget.conversationId,
        senderId: userId,
        content: content,
      );
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _sendProductInquiry() {
    _sendMessage(
      'Bonjour! Je suis intéressé par "${widget.productName}" à ${widget.productPrice} FCFA. Est-ce disponible ?',
    );
    setState(() => _showProductCard = false);
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.otherUserName, style: const TextStyle(fontSize: 16)),
            const Text(
              'Vendeur',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          // Carte du produit (affichée initialement)
          if (_showProductCard)
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.shopping_bag, color: Colors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.productName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${widget.productPrice} FCFA',
                          style: TextStyle(color: Colors.green.shade700),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _sendProductInquiry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('Demander'),
                  ),
                ],
              ),
            ),

          // Messages
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? const Center(
                    child: Text(
                      'Aucun message.\nCommencez la conversation !',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      final isMe = message['sender_id'] == currentUserId;
                      return _buildMessageBubble(message, isMe);
                    },
                  ),
          ),

          // Input
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.shade200,
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _messageController,
                      decoration: InputDecoration(
                        hintText: 'Écrivez votre message...',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade100,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                      ),
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    backgroundColor: Theme.of(context).primaryColor,
                    child: IconButton(
                      icon: _isSending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send, color: Colors.white),
                      onPressed: _isSending ? null : () => _sendMessage(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> message, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? Theme.of(context).primaryColor : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomRight: isMe ? const Radius.circular(4) : null,
            bottomLeft: !isMe ? const Radius.circular(4) : null,
          ),
        ),
        child: Text(
          message['content'] ?? '',
          style: TextStyle(color: isMe ? Colors.white : Colors.black87),
        ),
      ),
    );
  }
}
