import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/services/chat_service.dart';
import '../../../../core/services/cache_service.dart';
import '../../../../core/services/cart_service.dart';
import '../../../../core/services/ads_service.dart';
import '../../../../core/widgets/cart_badge.dart';
import '../../../../core/widgets/login_required_dialog.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../shared/presentation/pages/chat_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _supabase = Supabase.instance.client;
  final _chatService = ChatService();
  final _cacheService = CacheService();
  final _adsService = AdsService();
  final _scrollController = ScrollController();

  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _showFloatingSearch = false;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _featuredProducts = [];
  List<Map<String, dynamic>> _newProducts = [];
  List<Map<String, dynamic>> _popularProducts = [];
  List<Map<String, dynamic>> _bannerAds =
      []; // Publicités depuis le panel admin

  // Ventes flash
  bool _hasActiveFlashSales = false;

  int _currentBannerIndex = 0;
  final PageController _bannerController = PageController();

  @override
  void initState() {
    super.initState();
    _loadHomeData();
    _scrollController.addListener(_onScroll);

    // Auto-scroll banner
    Future.delayed(const Duration(seconds: 3), _autoScrollBanner);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _bannerController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.offset > 100 && !_showFloatingSearch) {
      setState(() => _showFloatingSearch = true);
    } else if (_scrollController.offset <= 100 && _showFloatingSearch) {
      setState(() => _showFloatingSearch = false);
    }
  }

  void _autoScrollBanner() {
    if (!mounted) return;
    Future.delayed(const Duration(seconds: 4), () {
      if (!mounted || !_bannerController.hasClients) return;
      // Calculer le nombre total de bannières (statiques + dynamiques)
      final totalBanners = _getDefaultBanners().length + _bannerAds.length;
      if (totalBanners == 0) return;
      final nextPage = (_currentBannerIndex + 1) % totalBanners;
      _bannerController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
      _autoScrollBanner();
    });
  }

  /// Bannières statiques par défaut
  List<Map<String, dynamic>> _getDefaultBanners() {
    return [
      {
        'title': 'Bienvenue sur AlDi 🛒',
        'subtitle': 'La marketplace du Burkina Faso',
        'color1': AppTheme.primaryColor,
        'color2': Colors.orange[700]!,
        'icon': Icons.storefront,
        'type': 'static',
      },
      {
        'title': 'Ventes Flash ⚡',
        'subtitle': 'Jusqu\'à -50% sur des milliers d\'articles',
        'color1': Colors.red[600]!,
        'color2': Colors.red[400]!,
        'icon': Icons.flash_on,
        'type': 'static',
      },
      {
        'title': 'Vente en Live 🔴',
        'subtitle': 'Achetez en direct avec les vendeurs !',
        'color1': Colors.purple[600]!,
        'color2': Colors.purple[400]!,
        'icon': Icons.live_tv,
        'type': 'static',
      },
    ];
  }

  Future<void> _contactVendor(String vendorId, String vendorName) async {
    final isLoggedIn = await LoginRequiredDialog.requireLogin(
      context,
      feature: 'contacter ce vendeur',
    );
    if (!isLoggedIn || !mounted) return;

    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null) return;

    if (currentUser.id == vendorId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vous ne pouvez pas vous contacter vous-même'),
        ),
      );
      return;
    }

    try {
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
        ErrorHandler.showError(context, e);
      }
    }
  }

  /// Formater le prix avec séparateur de milliers et sans décimales
  String _formatPrice(dynamic price) {
    if (price == null) return '0';

    // Convertir en nombre
    double numPrice;
    if (price is num) {
      numPrice = price.toDouble();
    } else {
      numPrice = double.tryParse(price.toString()) ?? 0;
    }

    // Arrondir à l'entier et formater avec espaces
    final intPrice = numPrice.round();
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

  Future<void> _loadHomeData({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      await _loadFromCache();
    }
    await _loadFromNetwork();
  }

  Future<void> _loadFromCache() async {
    try {
      final cachedCategories = _cacheService.getCategories();
      final cachedFeatured = _cacheService.getFeaturedProducts();
      final cachedNew = _cacheService.getNewProducts();

      if (cachedCategories != null ||
          cachedFeatured != null ||
          cachedNew != null) {
        setState(() {
          if (cachedCategories != null) _categories = cachedCategories;
          if (cachedFeatured != null) _featuredProducts = cachedFeatured;
          if (cachedNew != null) _newProducts = cachedNew;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Cache error: $e');
    }
  }

  Future<void> _loadFromNetwork() async {
    if (mounted && !_isLoading) {
      setState(() => _isRefreshing = true);
    }

    try {
      final userId = _supabase.auth.currentUser?.id;
      final now = DateTime.now();
      final twoDaysAgo = now.subtract(const Duration(days: 2));

      // Catégories
      final categoriesResponse = await _supabase
          .from('categories')
          .select('*')
          .order('display_order', ascending: true)
          .limit(10);

      // ============================================
      // SUGGESTIONS POUR VOUS - Basé sur l'historique d'achat
      // ============================================
      List<dynamic> suggestedResponse = [];
      if (userId != null) {
        try {
          // Récupérer les catégories les plus achetées par l'utilisateur
          final purchasedCategories = await _supabase
              .from('order_items')
              .select('product:products(category_id)')
              .eq(
                'order_id',
                _supabase.from('orders').select('id').eq('client_id', userId),
              )
              .limit(50);

          // Extraire les category_id uniques
          final Set<String> favoriteCategoryIds = {};
          for (var item in purchasedCategories) {
            final categoryId = item['product']?['category_id'];
            if (categoryId != null) {
              favoriteCategoryIds.add(categoryId.toString());
            }
          }

          if (favoriteCategoryIds.isNotEmpty) {
            // Produits des catégories préférées
            suggestedResponse = await _supabase
                .from('products')
                .select(
                  'id, name, price, discount, image_urls, rating, group_purchase_enabled, colors, sizes, shoes_sizes, shop:shops(id, name, vendor_id, is_certified), category:categories(id, name)',
                )
                .eq('is_available', true)
                .inFilter('category_id', favoriteCategoryIds.toList())
                .order('created_at', ascending: false)
                .limit(10);
          }
        } catch (e) {
          debugPrint('Suggestions personnalisées: $e');
        }
      }

      // Si pas de suggestions personnalisées, afficher les produits récents
      if (suggestedResponse.isEmpty) {
        suggestedResponse = await _supabase
            .from('products')
            .select(
              'id, name, price, discount, image_urls, rating, group_purchase_enabled, colors, sizes, shoes_sizes, shop:shops(id, name, vendor_id, is_certified), category:categories(id, name)',
            )
            .eq('is_available', true)
            .order('created_at', ascending: false)
            .limit(10);
      }

      // ============================================
      // NOUVEAUTÉS - Produits de moins de 2 jours
      // ============================================
      final newProductsResponse = await _supabase
          .from('products')
          .select(
            'id, name, price, discount, image_urls, rating, group_purchase_enabled, colors, sizes, shoes_sizes, shop:shops(id, name, vendor_id, is_certified), category:categories(id, name)',
          )
          .eq('is_available', true)
          .gte('created_at', twoDaysAgo.toIso8601String())
          .order('created_at', ascending: false)
          .limit(10);

      // ============================================
      // TOUS LES ARTICLES - Tous les produits disponibles
      // ============================================
      final allProductsResponse = await _supabase
          .from('products')
          .select(
            'id, name, price, discount, image_urls, rating, group_purchase_enabled, colors, sizes, shoes_sizes, shop:shops(id, name, vendor_id, is_certified), category:categories(id, name)',
          )
          .eq('is_available', true)
          .order('created_at', ascending: false)
          .limit(30);

      final categoriesList = List<Map<String, dynamic>>.from(
        categoriesResponse,
      );
      final suggestedList = List<Map<String, dynamic>>.from(suggestedResponse);
      final newList = List<Map<String, dynamic>>.from(newProductsResponse);
      final allProductsList = List<Map<String, dynamic>>.from(
        allProductsResponse,
      );

      // Charger les bannières publicitaires depuis le panel admin
      final bannerAdsList = await _adsService.getActiveAds('home_banner');
      debugPrint('📢 ${bannerAdsList.length} bannières publicitaires chargées');

      // Vérifier s'il y a des ventes flash actives
      bool hasFlashSales = false;
      try {
        final flashSalesResponse = await _supabase
            .from('flash_sales')
            .select('id')
            .eq('status', 'active')
            .lte('starts_at', DateTime.now().toIso8601String())
            .gte('ends_at', DateTime.now().toIso8601String())
            .limit(1);
        hasFlashSales = (flashSalesResponse as List).isNotEmpty;
      } catch (e) {
        // Table peut ne pas exister, on ignore
        debugPrint('Flash sales check: $e');
      }

      _cacheService.cacheCategories(categoriesList);
      _cacheService.cacheFeaturedProducts(suggestedList);
      _cacheService.cacheNewProducts(newList);

      await CartService().loadCart();

      // Debug: afficher les produits et leurs images
      debugPrint('===== PRODUITS CHARGÉS =====');
      debugPrint('Suggestions: ${suggestedList.length} produits');
      for (var p in suggestedList) {
        debugPrint('  - ${p['name']}: images=${p['image_urls']}');
      }
      debugPrint('Tous les articles: ${allProductsList.length} produits');
      for (var p in allProductsList.take(5)) {
        debugPrint('  - ${p['name']}: images=${p['image_urls']}');
      }

      if (mounted) {
        setState(() {
          _categories = categoriesList;
          _featuredProducts = suggestedList; // Suggestions personnalisées
          _newProducts = newList; // Nouveautés < 2 jours
          _popularProducts = allProductsList; // Tous les articles
          _bannerAds = bannerAdsList;
          _hasActiveFlashSales = hasFlashSales;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        if (_categories.isEmpty && _featuredProducts.isEmpty) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Erreur de connexion: $e')));
        }
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                RefreshIndicator(
                  onRefresh: () => _loadHomeData(forceRefresh: true),
                  child: CustomScrollView(
                    controller: _scrollController,
                    slivers: [
                      // AppBar avec recherche
                      _buildSliverAppBar(),

                      // Contenu
                      SliverToBoxAdapter(
                        child: Column(
                          children: [
                            // Bannières promotionnelles
                            _buildBannerCarousel(),

                            // Catégories en grille
                            _buildCategoriesGrid(),

                            // Actions rapides
                            _buildQuickActions(),

                            // Ventes flash
                            _buildFlashSaleSection(),

                            // Produits suggérés pour vous (basé sur historique d'achat)
                            _buildSectionHeader(
                              '${tr.suggestionsForYou} 💡',
                              '/products?filter=featured',
                            ),
                            _buildHorizontalProductList(_featuredProducts),

                            // Nouveautés (< 2 jours) - Caché si vide
                            if (_newProducts.isNotEmpty) ...[
                              _buildSectionHeader(
                                '${tr.newArrivals} 🆕',
                                '/products?filter=new',
                              ),
                              _buildHorizontalProductList(_newProducts),
                            ],

                            // Tous les articles (grille verticale)
                            _buildSectionHeader(
                              '${tr.allProducts} 🛍️',
                              '/products',
                            ),
                            _buildProductsGrid(_popularProducts),

                            const SizedBox(height: 100),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Indicateur de mise à jour
                if (_isRefreshing)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 60,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Mise à jour...',
                              style: TextStyle(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      // Note: bottomNavigationBar géré par ClientMainScreen
    );
  }

  // ========== SLIVER APP BAR ==========
  Widget _buildSliverAppBar() {
    return SliverAppBar(
      expandedHeight: 120,
      floating: true,
      pinned: true,
      backgroundColor: AppTheme.primaryColor,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.primaryColor,
                AppTheme.primaryColor.withOpacity(0.8),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  // Header avec logo et icônes
                  Row(
                    children: [
                      const Text(
                        'AlDi',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(
                          Icons.notifications_outlined,
                          color: Colors.white,
                        ),
                        onPressed: () {},
                      ),
                      CartBadge(
                        onTap: () => context.push('/cart'),
                        iconColor: Colors.white,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: GestureDetector(
            onTap: () => context.push('/search'),
            child: Container(
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  Icon(Icons.search, color: Colors.grey[400]),
                  const SizedBox(width: 12),
                  Text(
                    'Rechercher sur AlDi...',
                    style: TextStyle(color: Colors.grey[500], fontSize: 15),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      Icons.camera_alt_outlined,
                      color: Colors.grey[400],
                      size: 22,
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

  // ========== BANNER CAROUSEL ==========
  Widget _buildBannerCarousel() {
    // Combiner les bannières statiques avec les publicités du panel admin
    final defaultBanners = _getDefaultBanners();
    final totalBanners = [
      ..._bannerAds,
      ...defaultBanners,
    ]; // Pubs admin en premier

    if (totalBanners.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      height: 160,
      margin: const EdgeInsets.all(16),
      child: Stack(
        children: [
          PageView.builder(
            controller: _bannerController,
            onPageChanged: (index) =>
                setState(() => _currentBannerIndex = index),
            itemCount: totalBanners.length,
            itemBuilder: (context, index) {
              final banner = totalBanners[index];

              // Vérifier si c'est une pub du panel admin (avec image_url)
              final isAdminAd = banner['image_url'] != null;

              if (isAdminAd) {
                // Bannière publicitaire avec image depuis le panel admin
                return _buildAdminAdBanner(banner);
              } else {
                // Bannière statique par défaut
                return _buildStaticBanner(banner);
              }
            },
          ),
          // Indicateurs
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(totalBanners.length, (index) {
                return Container(
                  width: _currentBannerIndex == index ? 24 : 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: _currentBannerIndex == index
                        ? Colors.white
                        : Colors.white.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  /// Bannière publicitaire créée depuis le panel admin
  Widget _buildAdminAdBanner(Map<String, dynamic> ad) {
    return GestureDetector(
      onTap: () {
        // Enregistrer le clic
        _adsService.recordClick(ad['id']);

        // Ouvrir le lien de destination si défini
        final targetUrl = ad['target_url'] as String?;
        if (targetUrl != null && targetUrl.isNotEmpty) {
          // Naviguer vers la destination (product, shop, category, etc.)
          if (targetUrl.startsWith('/')) {
            context.push(targetUrl);
          }
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Image de la publicité
              CachedNetworkImage(
                imageUrl: ad['image_url'] ?? '',
                fit: BoxFit.cover,
                placeholder: (context, url) => Container(
                  color: Colors.grey[200],
                  child: const Center(child: CircularProgressIndicator()),
                ),
                errorWidget: (context, url, error) => Container(
                  color: AppTheme.primaryColor,
                  child: const Center(
                    child: Icon(
                      Icons.image_not_supported,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
              // Overlay avec titre si présent
              if (ad['title'] != null && (ad['title'] as String).isNotEmpty)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.7),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ad['title'] ?? '',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (ad['description'] != null &&
                            (ad['description'] as String).isNotEmpty)
                          Text(
                            ad['description'] ?? '',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.9),
                              fontSize: 12,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ),
              // Badge "Pub"
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'Pub',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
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

  /// Bannière statique par défaut
  Widget _buildStaticBanner(Map<String, dynamic> banner) {
    return GestureDetector(
      onTap: () {
        final title = banner['title'] as String;
        if (title.contains('Bienvenue')) {
          context.push('/products');
        } else if (title.contains('Flash')) {
          context.push('/flash-sales');
        } else if (title.contains('Live')) {
          context.push('/lives');
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [banner['color1'] as Color, banner['color2'] as Color],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -20,
              bottom: -20,
              child: Icon(
                banner['icon'] as IconData,
                size: 120,
                color: Colors.white.withOpacity(0.2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    banner['title'] as String,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    banner['subtitle'] as String,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Découvrir',
                      style: TextStyle(
                        color: banner['color1'] as Color,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== CATEGORIES GRID ==========
  Widget _buildCategoriesGrid() {
    if (_categories.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  tr.categories,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                GestureDetector(
                  onTap: () => context.push('/categories'),
                  child: Text(
                    '${tr.seeAll} >',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Liste horizontale scrollable
          SizedBox(
            height: 90,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final category = _categories[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: _buildCategoryItem(category),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryItem(Map<String, dynamic> category) {
    final data = _getCategoryData(category['name'] ?? '');
    final emoji = data['emoji'] as String;
    final color = data['color'] as Color;

    return GestureDetector(
      onTap: () => context.push('/products?category=${category['id']}'),
      child: SizedBox(
        width: 80,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              category['name'] ?? '',
              style: const TextStyle(fontSize: 10, height: 1.2),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ========== QUICK ACTIONS ==========
  Widget _buildQuickActions() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _buildActionButton(
            icon: Icons.flash_on,
            label: 'Flash',
            color: Colors.red,
            onTap: () => context.push('/flash-sales'),
          ),
          const SizedBox(width: 12),
          _buildActionButton(
            icon: Icons.groups,
            label: 'Groupe',
            color: Colors.blue,
            onTap: () => context.push('/group-purchases'),
          ),
          const SizedBox(width: 12),
          _buildActionButton(
            icon: Icons.casino,
            label: 'Roue',
            color: Colors.amber,
            onTap: () => context.push('/spin-wheel'),
          ),
          const SizedBox(width: 12),
          _buildActionButton(
            icon: Icons.stars,
            label: 'Points',
            color: Colors.green,
            onTap: () => context.push('/points-shop'),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey[700],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ========== PROMO SECTION (Flash Sales only) ==========
  // Affiche les ventes flash seulement s'il y en a
  Widget _buildFlashSaleSection() {
    // Afficher seulement s'il y a des ventes flash actives
    if (!_hasActiveFlashSales) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: _buildPromoCard(
        onTap: () => context.push('/flash-sales'),
        gradient: [Colors.orange[500]!, Colors.red[400]!],
        icon: Icons.flash_on,
        title: '${tr.flashSales} ⚡',
        subtitle: tr.flashSalesUpTo,
        ctaText: tr.enjoyNow,
        ctaColor: Colors.orange[600]!,
      ),
    );
  }

  /// Widget générique pour une carte promo
  Widget _buildPromoCard({
    required VoidCallback onTap,
    required List<Color> gradient,
    required IconData icon,
    required String title,
    required String subtitle,
    required String ctaText,
    required Color ctaColor,
    String? badge,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: gradient[0].withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              children: [
                Icon(icon, color: Colors.white, size: 24),
                if (badge != null)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          color: ctaColor,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 11,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                ctaText,
                style: TextStyle(
                  color: ctaColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ========== SECTION HEADER ==========
  Widget _buildSectionHeader(String title, String route) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          GestureDetector(
            onTap: () => context.push(route),
            child: Row(
              children: [
                Text(
                  tr.seeAll,
                  style: TextStyle(
                    color: AppTheme.primaryColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: AppTheme.primaryColor,
                  size: 20,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ========== HORIZONTAL PRODUCT LIST ==========
  Widget _buildHorizontalProductList(List<Map<String, dynamic>> products) {
    if (products.isEmpty) {
      return Container(
        height: 150,
        color: Colors.white,
        child: const Center(
          child: Text('Aucun produit', style: TextStyle(color: Colors.grey)),
        ),
      );
    }

    // Filtrer les produits invalides
    final validProducts = products
        .where((p) => p['id'] != null && p['name'] != null)
        .toList();

    if (validProducts.isEmpty) {
      return Container(
        height: 175,
        color: Colors.white,
        child: const Center(
          child: Text(
            'Aucun produit disponible',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    // Hauteur dynamique selon la présence de variantes
    final bool hasVariants = validProducts.any((p) =>
      _parseVariantList(p['colors']).isNotEmpty ||
      _parseVariantList(p['sizes']).isNotEmpty ||
      _parseVariantList(p['shoes_sizes']).isNotEmpty
    );
    final double listHeight = hasVariants ? 230.0 : 185.0;

    return Container(
      height: listHeight,
      color: Colors.white,
      padding: const EdgeInsets.only(bottom: 0),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        itemCount: validProducts.length,
        itemBuilder: (context, index) {
          return _buildHorizontalProductCard(validProducts[index]);
        },
      ),
    );
  }

  Widget _buildHorizontalProductCard(Map<String, dynamic> product) {
    // Vérifier si le produit est valide
    if (product.isEmpty || product['id'] == null) {
      debugPrint('⚠️ Produit invalide ignoré');
      return const SizedBox.shrink();
    }

    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final shop = product['shop'];
    final category = product['category'];
    final vendorId = shop?['vendor_id'];
    final vendorName = shop?['name'] ?? 'Vendeur';
    final shopName = shop?['name'];
    final categoryName = category?['name'];
    final subCategoryName =
        product['sub_category']?['name'] ?? product['subcategory']?['name'];
    final groupPurchaseEnabled = product['group_purchase_enabled'] == true;
    final productName = product['name']?.toString() ?? 'Produit';
    final rawPrice = product['price'];
    final productPrice = _formatPrice(rawPrice);

    // Variantes du produit
    final colors = _parseVariantList(product['colors']);
    final sizes = _parseVariantList(product['sizes']);
    final shoesSizes = _parseVariantList(product['shoes_sizes']);

    // Debug: afficher les infos du produit
    debugPrint('🛒 Produit: $productName, image: ${imageUrl ?? "AUCUNE"}');

    return GestureDetector(
      onTap: () => context.push('/product/${product['id']}'),
      child: Container(
        width: 140,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image avec badge groupe
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(10),
                  ),
                  child: Container(
                    height: 90,
                    width: double.infinity,
                    color: Colors.grey[100],
                    child: imageUrl != null && imageUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: imageUrl,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: 90,
                            placeholder: (context, url) => const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                            errorWidget: (context, url, error) => Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.image_not_supported_outlined,
                                    size: 24,
                                    color: AppTheme.primaryColor.withOpacity(
                                      0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    child: Text(
                                      productName,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 8,
                                        color: Colors.grey[500],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  size: 28,
                                  color: AppTheme.primaryColor.withOpacity(0.5),
                                ),
                                const SizedBox(height: 4),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    productName,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
                // Badge achat groupé
                if (groupPurchaseEnabled)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [Colors.blue[600]!, Colors.blue[400]!],
                        ),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.blue.withOpacity(0.3),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.groups, size: 10, color: Colors.white),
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
            // Infos
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Nom du produit
                    Text(
                      productName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 1),
                    // Boutique et catégorie sur une ligne
                    if (shopName != null ||
                        subCategoryName != null ||
                        categoryName != null)
                      Text(
                        shopName ?? subCategoryName ?? categoryName ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                      ),
                    // Variantes (couleurs, tailles, pointures)
                    if (colors.isNotEmpty ||
                        sizes.isNotEmpty ||
                        shoesSizes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 3,
                          children: [
                            // Couleurs (petits cercles)
                            if (colors.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ...colors.take(5).map(
                                    (color) => Container(
                                      width: 12,
                                      height: 12,
                                      margin: const EdgeInsets.only(right: 2),
                                      decoration: BoxDecoration(
                                        color: _getColorFromName(color),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.grey[400]!,
                                          width: 0.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.1),
                                            blurRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (colors.length > 5)
                                    Text(
                                      '+${colors.length - 5}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                ],
                              ),
                            // Tailles
                            if (sizes.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue[50],
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue[200]!, width: 0.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.straighten, size: 8, color: Colors.blue[700]),
                                    const SizedBox(width: 2),
                                    Text(
                                      sizes.length == 1
                                          ? sizes.first
                                          : '${sizes.first}-${sizes.last}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blue[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            // Pointures
                            if (shoesSizes.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange[50],
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.orange[200]!, width: 0.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.directions_walk, size: 8, color: Colors.orange[700]),
                                    const SizedBox(width: 2),
                                    Text(
                                      shoesSizes.length == 1
                                          ? shoesSizes.first
                                          : '${shoesSizes.first}-${shoesSizes.last}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.orange[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    // Prix et chat
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$productPrice F CFA',
                            style: TextStyle(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (vendorId != null)
                          GestureDetector(
                            onTap: () => _contactVendor(vendorId, vendorName),
                            child: Icon(
                              Icons.chat_bubble_outline,
                              size: 16,
                              color: AppTheme.primaryColor,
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

  // ========== PRODUCTS GRID ==========
  Widget _buildProductsGrid(List<Map<String, dynamic>> products) {
    if (products.isEmpty) {
      return Container(
        height: 200,
        color: Colors.white,
        child: const Center(
          child: Text('Aucun produit', style: TextStyle(color: Colors.grey)),
        ),
      );
    }

    // Filtrer les produits invalides
    final validProducts = products
        .where((p) => p['id'] != null && p['name'] != null)
        .toList();

    if (validProducts.isEmpty) {
      return Container(
        height: 200,
        color: Colors.white,
        child: const Center(
          child: Text(
            'Aucun produit disponible',
            style: TextStyle(color: Colors.grey),
          ),
        ),
      );
    }

    final displayProducts = validProducts.length > 6
        ? validProducts.sublist(0, 6)
        : validProducts;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        children: [
          for (int i = 0; i < displayProducts.length; i += 2)
            Padding(
              padding: EdgeInsets.only(
                bottom: i + 2 < displayProducts.length ? 10 : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildGridProductCard(displayProducts[i]),
                    ),
                    const SizedBox(width: 10),
                    if (i + 1 < displayProducts.length)
                      Expanded(
                        child: _buildGridProductCard(displayProducts[i + 1]),
                      )
                    else
                      const Expanded(child: SizedBox()),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGridProductCard(Map<String, dynamic> product) {
    // Vérifier si le produit est valide
    if (product.isEmpty || product['id'] == null) {
      debugPrint('⚠️ Produit grille invalide ignoré');
      return const SizedBox.shrink();
    }

    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final shop = product['shop'];
    final category = product['category'];
    final shopName = shop?['name'];
    final categoryName = category?['name'];
    final subCategoryName =
        product['sub_category']?['name'] ?? product['subcategory']?['name'];
    final vendorId = shop?['vendor_id'];
    final vendorName = shop?['name'] ?? 'Vendeur';
    final groupPurchaseEnabled = product['group_purchase_enabled'] == true;
    final productName = product['name']?.toString() ?? 'Produit';
    final rawPrice = product['price'];
    final productPrice = _formatPrice(rawPrice);

    // Variantes du produit
    final colors = _parseVariantList(product['colors']);
    final sizes = _parseVariantList(product['sizes']);
    final shoesSizes = _parseVariantList(product['shoes_sizes']);

    // Debug
    debugPrint('📦 Grid Produit: $productName, image: ${imageUrl ?? "AUCUNE"}');

    return GestureDetector(
      onTap: () => context.push('/product/${product['id']}'),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Image avec badge groupe
            AspectRatio(
              aspectRatio: 1.0,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      child: imageUrl != null && imageUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: imageUrl,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                color: Colors.grey[100],
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        productName,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Container(
                                color: Colors.grey[100],
                                child: Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.image_not_supported,
                                        size: 32,
                                        color: Colors.grey[400],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        productName,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : Container(
                              color: Colors.grey[100],
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.inventory_2_outlined,
                                      size: 32,
                                      color: AppTheme.primaryColor.withOpacity(
                                        0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      child: Text(
                                        productName,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),
                  // Badge achat groupé
                  if (groupPurchaseEnabled)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.blue[600]!, Colors.blue[400]!],
                          ),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.blue.withOpacity(0.3),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.groups, size: 11, color: Colors.white),
                            SizedBox(width: 3),
                            Text(
                              'Groupe',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Nom du produit
                  Text(
                    productName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.0,
                    ),
                  ),
                  // Boutique ou catégorie
                  if (shopName != null ||
                      subCategoryName != null ||
                      categoryName != null)
                    Text(
                      shopName ?? subCategoryName ?? categoryName ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: Colors.grey[600], height: 1.0),
                    ),
                    // Variantes (couleurs, tailles, pointures)
                    if (colors.isNotEmpty ||
                        sizes.isNotEmpty ||
                        shoesSizes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 3,
                          children: [
                            // Couleurs (petits cercles)
                            if (colors.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ...colors.take(5).map(
                                    (color) => Container(
                                      width: 12,
                                      height: 12,
                                      margin: const EdgeInsets.only(right: 2),
                                      decoration: BoxDecoration(
                                        color: _getColorFromName(color),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.grey[400]!,
                                          width: 0.5,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.1),
                                            blurRadius: 1,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (colors.length > 5)
                                    Text(
                                      '+${colors.length - 5}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                ],
                              ),
                            // Tailles
                            if (sizes.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue[50],
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue[200]!, width: 0.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.straighten, size: 8, color: Colors.blue[700]),
                                    const SizedBox(width: 2),
                                    Text(
                                      sizes.length == 1
                                          ? sizes.first
                                          : '${sizes.first}-${sizes.last}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.blue[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            // Pointures
                            if (shoesSizes.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.orange[50],
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.orange[200]!, width: 0.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.directions_walk, size: 8, color: Colors.orange[700]),
                                    const SizedBox(width: 2),
                                    Text(
                                      shoesSizes.length == 1
                                          ? shoesSizes.first
                                          : '${shoesSizes.first}-${shoesSizes.last}',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.orange[700],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 4),
                    // Prix et bouton chat
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$productPrice F CFA',
                            style: TextStyle(
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (vendorId != null)
                          GestureDetector(
                            onTap: () => _contactVendor(vendorId, vendorName),
                            child: Icon(
                              Icons.chat_bubble_outline,
                              size: 16,
                              color: AppTheme.primaryColor,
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
    );
  }

  // ========== CATEGORY DATA ==========
  Map<String, dynamic> _getCategoryData(String categoryName) {
    final categoryData = {
      'Électronique': {'emoji': '📱', 'color': Colors.blue},
      'Electronique': {'emoji': '📱', 'color': Colors.blue},
      'Mode': {'emoji': '👗', 'color': Colors.pink},
      'Vêtements': {'emoji': '👕', 'color': Colors.indigo},
      'Vetements': {'emoji': '👕', 'color': Colors.indigo},
      'Vestimentaire': {'emoji': '👔', 'color': Colors.indigo},
      'Chaussures': {'emoji': '👟', 'color': Colors.amber},
      'Maison': {'emoji': '🏠', 'color': Colors.brown},
      'Beauté': {'emoji': '💄', 'color': Colors.purple},
      'Beaute': {'emoji': '💄', 'color': Colors.purple},
      'Alimentation': {'emoji': '🍎', 'color': Colors.teal},
      'Sports': {'emoji': '⚽', 'color': Colors.green},
      'Sport': {'emoji': '⚽', 'color': Colors.green},
      'Bébé': {'emoji': '👶', 'color': Colors.lightBlue},
      'Bebe': {'emoji': '👶', 'color': Colors.lightBlue},
      'Auto-Moto': {'emoji': '🏍️', 'color': Colors.grey},
      'Automobile': {'emoji': '🚗', 'color': Colors.blueGrey},
      'Informatique': {'emoji': '💻', 'color': Colors.blueGrey},
      'Cuisine': {'emoji': '🍳', 'color': Colors.deepOrange},
      'Décoration': {'emoji': '🖼️', 'color': Colors.teal},
      'Bijoux': {'emoji': '💍', 'color': Colors.amber},
      'Santé': {'emoji': '💊', 'color': Colors.red},
      'Sante': {'emoji': '💊', 'color': Colors.red},
      'Artisanat': {'emoji': '🎨', 'color': Colors.amber},
      'Agriculture': {'emoji': '🌾', 'color': Colors.lightGreen},
      'Services': {'emoji': '🛠️', 'color': Colors.blue},
      'Autres': {'emoji': '🛍️', 'color': Colors.grey},
    };

    if (categoryData.containsKey(categoryName)) {
      return categoryData[categoryName]!;
    }

    for (final key in categoryData.keys) {
      if (categoryName.toLowerCase().contains(key.toLowerCase()) ||
          key.toLowerCase().contains(categoryName.toLowerCase())) {
        return categoryData[key]!;
      }
    }

    return {'emoji': '🛍️', 'color': Colors.grey};
  }
}
