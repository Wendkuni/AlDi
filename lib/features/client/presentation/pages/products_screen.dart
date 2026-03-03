import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/services/cache_service.dart';
import '../../../../core/services/chat_service.dart';
import '../../../../core/widgets/login_required_dialog.dart';
import '../../../../core/widgets/ad_banner_widget.dart';
import '../../../shared/presentation/pages/chat_screen.dart';

class ProductsScreen extends StatefulWidget {
  final String? categoryId;
  final String? subcategoryId;
  final String? filter; // 'featured' ou 'new'

  const ProductsScreen({
    super.key,
    this.categoryId,
    this.subcategoryId,
    this.filter,
  });

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final _supabase = Supabase.instance.client;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _cacheService = CacheService();
  final _chatService = ChatService();

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  List<Map<String, dynamic>> _products = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _subcategories = [];

  String? _selectedCategoryId;
  String? _selectedSubcategoryId;
  String _sortBy = 'created_at';
  bool _sortAscending = false;
  double _minPrice = 0;
  double _maxPrice = 1000000;
  String _searchQuery = '';

  static const int _pageSize = 20; // Pagination : 20 produits par page
  int _currentPage = 0;

  String get _screenTitle {
    if (widget.filter == 'featured') return 'Produits vedettes';
    if (widget.filter == 'new') return 'Nouveautés';
    if (_selectedCategoryId != null) {
      final cat = _categories.firstWhere(
        (c) => c['id'] == _selectedCategoryId,
        orElse: () => {'name': 'Produits'},
      );
      return cat['name'] ?? 'Produits';
    }
    return 'Tous les produits';
  }

  @override
  void initState() {
    super.initState();
    _selectedCategoryId = widget.categoryId;
    _selectedSubcategoryId = widget.subcategoryId;
    // Configurer le tri selon le filtre
    if (widget.filter == 'featured') {
      _sortBy = 'view_count';
      _sortAscending = false;
    } else if (widget.filter == 'new') {
      _sortBy = 'created_at';
      _sortAscending = false;
    }
    _loadCategories();
    if (_selectedCategoryId != null) {
      _loadSubcategories(_selectedCategoryId!);
    }
    _loadProducts(reset: true);

    // Listener pour charger plus de produits au scroll
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Détecte quand l'utilisateur scroll près du bas pour charger plus
  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 500) {
      if (!_isLoadingMore && _hasMore) {
        _loadMoreProducts();
      }
    }
  }

  Future<void> _loadCategories() async {
    try {
      // Essayer d'abord le cache
      var categories = _cacheService.getCategories();
      if (categories != null) {
        setState(() {
          _categories = categories;
        });
      }

      // Charger depuis le réseau en arrière-plan
      final response = await _supabase
          .from('categories')
          .select('id, name')
          .order('name');

      final newCategories = List<Map<String, dynamic>>.from(response);
      _cacheService.cacheCategories(newCategories);

      if (mounted) {
        setState(() {
          _categories = newCategories;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de chargement des catégories: $e')),
        );
      }
    }
  }

  Future<void> _loadSubcategories(String categoryId) async {
    try {
      final response = await _supabase
          .from('subcategories')
          .select('id, name, category_id')
          .eq('category_id', categoryId)
          .order('name');

      if (mounted) {
        setState(() {
          _subcategories = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (e) {
      debugPrint('Error loading subcategories: $e');
      setState(() {
        _subcategories = [];
      });
    }
  }

  Future<void> _loadProducts({bool reset = false}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _products = [];
        _currentPage = 0;
        _hasMore = true;
      });
    }

    try {
      var query = _supabase
          .from('products')
          .select(
            'id, name, price, discount, image_urls, rating, view_count, category_id, subcategory_id, vendor_id, colors, sizes, shoes_sizes, shop:shops(id, name, vendor_id)',
          )
          .eq('is_available', true);

      // Filtre par sous-catégorie (prioritaire)
      if (_selectedSubcategoryId != null &&
          _selectedSubcategoryId!.isNotEmpty) {
        query = query.eq('subcategory_id', _selectedSubcategoryId!);
      }
      // Sinon filtre par catégorie
      else if (_selectedCategoryId != null && _selectedCategoryId!.isNotEmpty) {
        query = query.eq('category_id', _selectedCategoryId!);
      }

      // Filtre par prix
      query = query.gte('price', _minPrice).lte('price', _maxPrice);

      // Recherche
      if (_searchQuery.isNotEmpty) {
        query = query.or(
          'name.ilike.%$_searchQuery%,description.ilike.%$_searchQuery%',
        );
      }

      // Pagination
      final offset = _currentPage * _pageSize;
      final response = await query
          .order(_sortBy, ascending: _sortAscending)
          .range(offset, offset + _pageSize - 1);

      final newProducts = List<Map<String, dynamic>>.from(response);

      if (mounted) {
        setState(() {
          if (reset) {
            _products = newProducts;
          } else {
            _products.addAll(newProducts);
          }
          _hasMore = newProducts.length == _pageSize;
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Erreur de chargement: $e')));
      }
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _loadMoreProducts() async {
    if (_isLoadingMore || !_hasMore) return;

    setState(() => _isLoadingMore = true);
    _currentPage++;
    await _loadProducts(reset: false);
  }

  void _showFiltersDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Filtres',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () {
                      setModalState(() {
                        _selectedCategoryId = null;
                        _minPrice = 0;
                        _maxPrice = 1000000;
                      });
                      setState(() {
                        _selectedCategoryId = null;
                        _minPrice = 0;
                        _maxPrice = 1000000;
                      });
                      _loadProducts();
                      Navigator.pop(context);
                    },
                    child: const Text('Réinitialiser'),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Catégorie
              const Text(
                'Catégorie',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedCategoryId,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Toutes les catégories',
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Toutes les catégories'),
                  ),
                  ..._categories.map(
                    (cat) => DropdownMenuItem(
                      value: cat['id'],
                      child: Text(cat['name']),
                    ),
                  ),
                ],
                onChanged: (value) {
                  setModalState(() => _selectedCategoryId = value);
                  setState(() => _selectedCategoryId = value);
                },
              ),
              const SizedBox(height: 16),

              // Prix
              const Text(
                'Fourchette de prix (FCFA)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      initialValue: _minPrice.toInt().toString(),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Min',
                      ),
                      onChanged: (value) {
                        final price = double.tryParse(value) ?? 0;
                        setModalState(() => _minPrice = price);
                        setState(() => _minPrice = price);
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      initialValue: _maxPrice.toInt().toString(),
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Max',
                      ),
                      onChanged: (value) {
                        final price = double.tryParse(value) ?? 1000000;
                        setModalState(() => _maxPrice = price);
                        setState(() => _maxPrice = price);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Boutons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Annuler'),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        _loadProducts(reset: true);
                        Navigator.pop(context);
                      },
                      child: const Text('Appliquer'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSortDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trier par'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Plus récents'),
              leading: Radio<String>(
                value: 'created_at_desc',
                groupValue: '${_sortBy}_${_sortAscending ? "asc" : "desc"}',
                onChanged: (value) {
                  setState(() {
                    _sortBy = 'created_at';
                    _sortAscending = false;
                  });
                  _loadProducts();
                  Navigator.pop(context);
                },
              ),
            ),
            ListTile(
              title: const Text('Prix croissant'),
              leading: Radio<String>(
                value: 'price_asc',
                groupValue: '${_sortBy}_${_sortAscending ? "asc" : "desc"}',
                onChanged: (value) {
                  setState(() {
                    _sortBy = 'price';
                    _sortAscending = true;
                  });
                  _loadProducts();
                  Navigator.pop(context);
                },
              ),
            ),
            ListTile(
              title: const Text('Prix décroissant'),
              leading: Radio<String>(
                value: 'price_desc',
                groupValue: '${_sortBy}_${_sortAscending ? "asc" : "desc"}',
                onChanged: (value) {
                  setState(() {
                    _sortBy = 'price';
                    _sortAscending = false;
                  });
                  _loadProducts();
                  Navigator.pop(context);
                },
              ),
            ),
            ListTile(
              title: const Text('Plus populaires'),
              leading: Radio<String>(
                value: 'sales_count_desc',
                groupValue: '${_sortBy}_${_sortAscending ? "asc" : "desc"}',
                onChanged: (value) {
                  setState(() {
                    _sortBy = 'sales_count';
                    _sortAscending = false;
                  });
                  _loadProducts();
                  Navigator.pop(context);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(_screenTitle),
        actions: [
          // Bouton Filtrer (catégorie, prix)
          TextButton.icon(
            onPressed: _showFiltersDialog,
            icon: const Icon(Icons.filter_list, size: 20, color: Colors.white),
            label: const Text(
              'Filtrer',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
          // Bouton Trier (prix, date)
          TextButton.icon(
            onPressed: _showSortDialog,
            icon: const Icon(Icons.swap_vert, size: 20, color: Colors.white),
            label: const Text(
              'Trier',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Barre de recherche
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Rechercher un produit...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                          _loadProducts();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
                // Debounce pour éviter trop de requêtes
                Future.delayed(const Duration(milliseconds: 500), () {
                  if (_searchQuery == value) {
                    _loadProducts(reset: true);
                  }
                });
              },
            ),
          ),

          // Filtres actifs
          if (_selectedCategoryId != null ||
              _minPrice > 0 ||
              _maxPrice < 1000000)
            Container(
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  if (_selectedCategoryId != null)
                    Chip(
                      label: Text(
                        _categories.firstWhere(
                          (c) => c['id'] == _selectedCategoryId,
                          orElse: () => {'name': 'Catégorie'},
                        )['name'],
                      ),
                      onDeleted: () {
                        setState(() => _selectedCategoryId = null);
                        _loadProducts(reset: true);
                      },
                    ),
                  if (_minPrice > 0 || _maxPrice < 1000000)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Chip(
                        label: Text(
                          '${_minPrice.toInt()} - ${_maxPrice.toInt()} FCFA',
                        ),
                        onDeleted: () {
                          setState(() {
                            _minPrice = 0;
                            _maxPrice = 1000000;
                          });
                          _loadProducts(reset: true);
                        },
                      ),
                    ),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // 📢 Bannière publicitaire - Placement: products_page
          const AdBannerWidget(
            placement: 'products_page',
            height: 100,
            showAsCarousel: true,
            margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          ),

          // Liste des produits
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _products.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.shopping_bag_outlined,
                          size: 64,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Aucun produit trouvé',
                          style: TextStyle(fontSize: 18, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _selectedCategoryId = null;
                              _minPrice = 0;
                              _maxPrice = 1000000;
                              _searchQuery = '';
                              _searchController.clear();
                            });
                            _loadProducts(reset: true);
                          },
                          child: const Text('Réinitialiser les filtres'),
                        ),
                      ],
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: () => _loadProducts(reset: true),
                    child: GridView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.all(12),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            childAspectRatio: 0.62,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: _products.length + (_isLoadingMore ? 1 : 0),
                      itemBuilder: (context, index) {
                        // Dernier item = loader de pagination
                        if (index == _products.length) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final product = _products[index];
                        return _buildProductCard(product);
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Contacter le vendeur d'un produit
  Future<void> _contactVendor(String vendorId, String vendorName) async {
    // Vérifier la connexion avec option d'annuler
    final isLoggedIn = await LoginRequiredDialog.requireLogin(
      context,
      feature: 'contacter ce vendeur',
    );
    if (!isLoggedIn || !mounted) return;

    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null) return;

    // Ne pas permettre de se contacter soi-même
    if (currentUser.id == vendorId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous contacter vous-même'),
        ),
      );
      return;
    }

    try {
      // Créer ou récupérer la conversation
      final conversationId = await _chatService.getOrCreateConversation(
        userId1: currentUser.id,
        userId2: vendorId,
      );

      if (conversationId != null && mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              conversationId: conversationId,
              otherUserName: vendorName,
              otherUserId: vendorId,
            ),
          ),
        );
      }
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

  /// Formater le prix avec séparateurs de milliers
  String _formatPrice(dynamic rawPrice) {
    if (rawPrice == null) return '0';
    
    double price;
    if (rawPrice is int) {
      price = rawPrice.toDouble();
    } else if (rawPrice is double) {
      price = rawPrice;
    } else if (rawPrice is String) {
      price = double.tryParse(rawPrice) ?? 0;
    } else {
      return '0';
    }
    
    // Formater avec séparateurs de milliers
    final intPrice = price.toInt();
    final formatted = intPrice.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]} ',
    );
    return formatted;
  }

  /// Parser les variantes (couleurs, tailles, pointures) depuis la BD
  List<String> _parseVariantList(dynamic rawVariants) {
    if (rawVariants == null) return [];

    if (rawVariants is List) {
      return rawVariants
          .map((e) => e?.toString() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
    }

    if (rawVariants is String && rawVariants.isNotEmpty) {
      // Format PostgreSQL array: {item1,item2,item3}
      if (rawVariants.startsWith('{') && rawVariants.endsWith('}')) {
        final cleaned = rawVariants.substring(1, rawVariants.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((e) => e.trim().replaceAll('"', ''))
            .where((e) => e.isNotEmpty)
            .toList();
      }
      // Format JSON array
      if (rawVariants.startsWith('[') && rawVariants.endsWith(']')) {
        final cleaned = rawVariants.substring(1, rawVariants.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((e) => e.trim().replaceAll('"', '').replaceAll("'", ''))
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }

    return [];
  }

  /// Convertir un nom de couleur en Color Flutter
  Color _getColorFromName(String colorName) {
    final Map<String, Color> colorMap = {
      'rouge': Colors.red,
      'red': Colors.red,
      'bleu': Colors.blue,
      'blue': Colors.blue,
      'vert': Colors.green,
      'green': Colors.green,
      'jaune': Colors.yellow,
      'yellow': Colors.yellow,
      'orange': Colors.orange,
      'noir': Colors.black,
      'black': Colors.black,
      'blanc': Colors.white,
      'white': Colors.white,
      'gris': Colors.grey,
      'grey': Colors.grey,
      'gray': Colors.grey,
      'rose': Colors.pink,
      'pink': Colors.pink,
      'violet': Colors.purple,
      'purple': Colors.purple,
      'marron': Colors.brown,
      'brown': Colors.brown,
      'beige': const Color(0xFFF5F5DC),
      'doré': const Color(0xFFFFD700),
      'gold': const Color(0xFFFFD700),
      'argent': const Color(0xFFC0C0C0),
      'silver': const Color(0xFFC0C0C0),
    };

    final lowerName = colorName.toLowerCase();
    return colorMap[lowerName] ?? Colors.grey;
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    // Gérer les différents formats d'images (image_urls ou images)
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final shop = product['shop'];
    final category = product['category'];
    final shopName = shop?['name'];
    final categoryName = category?['name'];
    final subCategoryName = product['sub_category']?['name'] ?? product['subcategory']?['name'];
    final vendorId = shop?['vendor_id'];
    final vendorName = shop?['name'] ?? 'Vendeur';
    final groupPurchaseEnabled = product['group_purchase_enabled'] == true;
    
    // Variantes
    final colors = _parseVariantList(product['colors']);
    final sizes = _parseVariantList(product['sizes']);
    final shoesSizes = _parseVariantList(product['shoes_sizes']);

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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Partie haute: nom, boutique, catégorie, variantes
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Nom du produit
                        Text(
                          product['name'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, height: 1.15),
                        ),
                        const SizedBox(height: 2),
                        // Nom de la boutique
                        if (shopName != null)
                          Text(
                            shopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9, color: Colors.grey[600]),
                          ),
                        // Catégorie ou sous-catégorie
                        if (subCategoryName != null || categoryName != null)
                          Text(
                            subCategoryName ?? categoryName ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9, color: Colors.blue[400]),
                          ),
                        // Variantes (couleurs, tailles, pointures)
                        if (colors.isNotEmpty || sizes.isNotEmpty || shoesSizes.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Wrap(
                              spacing: 3,
                              runSpacing: 2,
                              children: [
                                // Couleurs (petits cercles)
                                if (colors.isNotEmpty)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ...colors.take(4).map(
                                        (color) => Container(
                                          width: 10,
                                          height: 10,
                                          margin: const EdgeInsets.only(right: 2),
                                          decoration: BoxDecoration(
                                            color: _getColorFromName(color),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.grey[400]!,
                                              width: 0.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (colors.length > 4)
                                        Text(
                                          '+${colors.length - 4}',
                                          style: TextStyle(fontSize: 7, color: Colors.grey[600]),
                                        ),
                                    ],
                                  ),
                                // Tailles
                                if (sizes.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Colors.blue[50],
                                      borderRadius: BorderRadius.circular(3),
                                      border: Border.all(color: Colors.blue[200]!, width: 0.5),
                                    ),
                                    child: Text(
                                      sizes.length == 1 ? sizes.first : '${sizes.first}-${sizes.last}',
                                      style: TextStyle(fontSize: 7, fontWeight: FontWeight.w600, color: Colors.blue[700]),
                                    ),
                                  ),
                                // Pointures
                                if (shoesSizes.isNotEmpty)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: Colors.orange[50],
                                      borderRadius: BorderRadius.circular(3),
                                      border: Border.all(color: Colors.orange[200]!, width: 0.5),
                                    ),
                                    child: Text(
                                      shoesSizes.length == 1 ? shoesSizes.first : '${shoesSizes.first}-${shoesSizes.last}',
                                      style: TextStyle(fontSize: 7, fontWeight: FontWeight.w600, color: Colors.orange[700]),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    // Partie basse: Prix et bouton chat
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_formatPrice(product['price'])} F CFA',
                            style: TextStyle(
                              color: Theme.of(context).primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        if (vendorId != null)
                          GestureDetector(
                            onTap: () => _contactVendor(vendorId, vendorName),
                            child: Icon(
                              Icons.chat_bubble_outline,
                              size: 16,
                              color: Theme.of(context).primaryColor,
                            ),
                          ),
                      ],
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
