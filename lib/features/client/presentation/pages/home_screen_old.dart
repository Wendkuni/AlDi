import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/chat_service.dart';
import '../../../../core/services/cache_service.dart';
import '../../../../core/services/cart_service.dart';
import '../../../../core/widgets/cart_badge.dart';
import '../../../../core/widgets/login_required_dialog.dart';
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
  bool _isLoading = true;
  bool _isRefreshing = false;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _featuredProducts = [];
  List<Map<String, dynamic>> _newProducts = [];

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
        const SnackBar(content: Text('Vous ne pouvez pas vous contacter vous-même')),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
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
          .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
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
            .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
            .toList();
      }
      
      // Format JSON array: ["url1", "url2"]
      if (rawImages.startsWith('[') && rawImages.endsWith(']')) {
        final cleaned = rawImages.substring(1, rawImages.length - 1);
        if (cleaned.isEmpty) return [];
        return cleaned
            .split(',')
            .map((url) => url.trim().replaceAll('"', '').replaceAll("'", ''))
            .where((url) => url.isNotEmpty && (url.startsWith('http') || url.startsWith('/')))
            .toList();
      }
      
      // URL simple
      if (rawImages.startsWith('http') || rawImages.startsWith('/')) {
        return [rawImages];
      }
    }
    
    return [];
  }

  @override
  void initState() {
    super.initState();
    _loadHomeData();
  }

  /// Charge d'abord le cache puis rafraîchit en arrière-plan
  Future<void> _loadHomeData({bool forceRefresh = false}) async {
    // Si pas de rafraîchissement forcé, charger d'abord depuis le cache
    if (!forceRefresh) {
      await _loadFromCache();
    }
    
    // Ensuite, charger depuis le réseau en arrière-plan
    await _loadFromNetwork();
  }

  /// Charge les données depuis le cache local (instantané)
  Future<void> _loadFromCache() async {
    try {
      final cachedCategories = _cacheService.getCategories();
      final cachedFeatured = _cacheService.getFeaturedProducts();
      final cachedNew = _cacheService.getNewProducts();
      
      if (cachedCategories != null || cachedFeatured != null || cachedNew != null) {
        setState(() {
          if (cachedCategories != null) _categories = cachedCategories;
          if (cachedFeatured != null) _featuredProducts = cachedFeatured;
          if (cachedNew != null) _newProducts = cachedNew;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Erreur cache: $e');
    }
  }

  /// Charge les données fraîches depuis le réseau
  Future<void> _loadFromNetwork() async {
    // Si on a déjà des données du cache, pas de loader
    if (_categories.isEmpty && _featuredProducts.isEmpty && _newProducts.isEmpty) {
      setState(() => _isLoading = true);
    } else {
      setState(() => _isRefreshing = true);
    }
    
    try {
      // Charger en parallèle pour optimiser
      final results = await Future.wait([
        // Catégories - seulement les champs nécessaires
        _supabase
            .from('categories')
            .select('id, name')
            .order('name'),
        // Produits vedettes - champs optimisés + vendeur pour le chat
        _supabase
            .from('products')
            .select('id, name, price, discount, image_urls, rating, view_count, vendor_id, shop:shops(id, name, vendor_id)')
            .eq('is_available', true)
            .order('view_count', ascending: false)
            .limit(6),
        // Nouveaux produits - champs optimisés + vendeur pour le chat
        _supabase
            .from('products')
            .select('id, name, price, discount, image_urls, rating, created_at, vendor_id, shop:shops(id, name, vendor_id)')
            .eq('is_available', true)
            .order('created_at', ascending: false)
            .limit(6),
      ]);

      final categoriesResponse = results[0];
      final featuredResponse = results[1];
      final newProductsResponse = results[2];

      // Mettre en cache les nouvelles données
      final categoriesList = List<Map<String, dynamic>>.from(categoriesResponse);
      final featuredList = List<Map<String, dynamic>>.from(featuredResponse);
      final newList = List<Map<String, dynamic>>.from(newProductsResponse);
      
      _cacheService.cacheCategories(categoriesList);
      _cacheService.cacheFeaturedProducts(featuredList);
      _cacheService.cacheNewProducts(newList);

      // Recharger le panier depuis le service global (avec await)
      await CartService().loadCart();
      debugPrint('🛒 HomeScreen: Panier rechargé - ${CartService().itemCount} items');

      if (mounted) {
        setState(() {
          _categories = categoriesList;
          _featuredProducts = featuredList;
          _newProducts = newList;
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        // En cas d'erreur réseau, garder les données du cache si disponibles
        if (_categories.isEmpty && _featuredProducts.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Erreur de connexion: $e')),
          );
        }
      }
      if (mounted) {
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
      appBar: AppBar(
        title: const Text(
          'AlDi',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          CartBadge(
            onTap: () => context.push('/cart'),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _loadHomeData(forceRefresh: true),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Indicateur de synchronisation en cours
                        if (_isRefreshing)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            color: AppTheme.primaryColor.withOpacity(0.1),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Mise à jour...',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        
                        // Bannière promotionnelle
                        _buildPromotionalBanner(),
                        
                        const SizedBox(height: 16),
                        
                        // Section Gamification - Quick Access
                        _buildGamificationSection(),
                        
                        const SizedBox(height: 24),
                        
                        // Catégories - "Voir tout" affiche toutes les catégories
                        _buildSectionTitle('Catégories', route: '/categories'),
                        _buildCategoriesSection(),
                        
                        const SizedBox(height: 24),
                        
                        // Produits vedettes - "Voir tout" affiche les produits triés par popularité
                        _buildSectionTitle('Produits vedettes', route: '/products?filter=featured'),
                        _buildProductsGrid(_featuredProducts),
                        
                        const SizedBox(height: 24),
                        
                        // Nouveautés - "Voir tout" affiche les produits récents
                        _buildSectionTitle('Nouveautés', route: '/products?filter=new'),
                        _buildProductsGrid(_newProducts),
                        
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: 0,
        onTap: (index) {
          final isGuest = _supabase.auth.currentUser == null;
          switch (index) {
            case 0:
              // Déjà sur l'accueil
              break;
            case 1:
              // Commandes - nécessite connexion
              if (isGuest) {
                LoginRequiredDialog.show(
                  context,
                  message: 'Connectez-vous pour voir vos commandes.',
                );
              } else {
                context.go('/orders');
              }
              break;
            case 2:
              // Messages - nécessite connexion
              if (isGuest) {
                LoginRequiredDialog.show(
                  context,
                  message: 'Connectez-vous pour accéder aux messages.',
                );
              } else {
                context.go('/conversations');
              }
              break;
            case 3:
              context.go('/profile');
              break;
          }
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home),
            label: 'Accueil',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.shopping_bag),
            label: 'Commandes',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat),
            label: 'Messages',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildPromotionalBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppTheme.primaryGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryColor.withOpacity(0.35),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Bienvenue sur AlDi 👋',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Découvrez les meilleurs produits du Burkina Faso',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.9),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => context.push('/products'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppTheme.primaryColor,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Explorer',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.storefront,
              size: 50,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, {String? route}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          TextButton(
            onPressed: () => context.push(route ?? '/products'),
            child: const Text('Voir tout'),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesSection() {
    if (_categories.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Aucune catégorie disponible'),
      );
    }

    return SizedBox(
      height: 120,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final category = _categories[index];
          return _buildCategoryCard(category);
        },
      ),
    );
  }

  Widget _buildCategoryCard(Map<String, dynamic> category) {
    // Emojis et couleurs pour chaque catégorie - Mapping complet
    final categoryData = {
      // Électronique & Tech
      'Électronique': {'emoji': '📱', 'color': Colors.blue},
      'Electronique': {'emoji': '📱', 'color': Colors.blue},
      'Informatique': {'emoji': '💻', 'color': Colors.blueGrey},
      'Téléphones': {'emoji': '📲', 'color': Colors.deepPurple},
      'Telephones': {'emoji': '📲', 'color': Colors.deepPurple},
      'High-Tech': {'emoji': '🖥️', 'color': Colors.blue},
      'Ordinateurs': {'emoji': '💻', 'color': Colors.blueGrey},
      'Tablettes': {'emoji': '📱', 'color': Colors.indigo},
      'TV & Audio': {'emoji': '📺', 'color': Colors.purple},
      'Photo & Vidéo': {'emoji': '📷', 'color': Colors.grey},
      'Jeux vidéo': {'emoji': '🎮', 'color': Colors.green},
      'Consoles': {'emoji': '🕹️', 'color': Colors.purple},
      
      // Mode & Vêtements
      'Mode': {'emoji': '👗', 'color': Colors.pink},
      'Vêtements': {'emoji': '👕', 'color': Colors.indigo},
      'Vetements': {'emoji': '👕', 'color': Colors.indigo},
      'Chaussures': {'emoji': '👟', 'color': Colors.amber},
      'Accessoires': {'emoji': '👜', 'color': Colors.cyan},
      'Bijoux': {'emoji': '💍', 'color': Colors.amber},
      'Montres': {'emoji': '⌚', 'color': Colors.grey},
      'Sacs': {'emoji': '👜', 'color': Colors.brown},
      'Lunettes': {'emoji': '👓', 'color': Colors.blueGrey},
      'Mode Femme': {'emoji': '👗', 'color': Colors.pink},
      'Mode Homme': {'emoji': '👔', 'color': Colors.blue},
      'Mode Enfant': {'emoji': '🧒', 'color': Colors.orange},
      
      // Maison & Déco
      'Maison': {'emoji': '🏠', 'color': Colors.brown},
      'Meubles': {'emoji': '🛋️', 'color': Colors.brown},
      'Décoration': {'emoji': '🖼️', 'color': Colors.teal},
      'Decoration': {'emoji': '🖼️', 'color': Colors.teal},
      'Cuisine': {'emoji': '🍳', 'color': Colors.deepOrange},
      'Électroménager': {'emoji': '🧊', 'color': Colors.lightBlue},
      'Electromenager': {'emoji': '🧊', 'color': Colors.lightBlue},
      'Jardin': {'emoji': '🌻', 'color': Colors.green},
      'Bricolage': {'emoji': '🔧', 'color': Colors.grey},
      'Outillage': {'emoji': '🔨', 'color': Colors.blueGrey},
      'Literie': {'emoji': '🛏️', 'color': Colors.indigo},
      'Salle de bain': {'emoji': '🚿', 'color': Colors.lightBlue},
      
      // Beauté & Santé
      'Beauté': {'emoji': '💄', 'color': Colors.purple},
      'Beaute': {'emoji': '💄', 'color': Colors.purple},
      'Santé': {'emoji': '💊', 'color': Colors.red},
      'Sante': {'emoji': '💊', 'color': Colors.red},
      'Cosmétique': {'emoji': '💋', 'color': Colors.pink},
      'Cosmetique': {'emoji': '💋', 'color': Colors.pink},
      'Parfums': {'emoji': '🌸', 'color': Colors.purple},
      'Soins': {'emoji': '🧴', 'color': Colors.teal},
      'Bien-être': {'emoji': '🧘', 'color': Colors.green},
      'Bien-etre': {'emoji': '🧘', 'color': Colors.green},
      
      // Alimentation
      'Alimentation': {'emoji': '🍎', 'color': Colors.teal},
      'Épicerie': {'emoji': '🛒', 'color': Colors.orange},
      'Epicerie': {'emoji': '🛒', 'color': Colors.orange},
      'Boissons': {'emoji': '🥤', 'color': Colors.blue},
      'Fruits & Légumes': {'emoji': '🥕', 'color': Colors.green},
      'Boulangerie': {'emoji': '🥖', 'color': Colors.amber},
      'Viandes': {'emoji': '🍖', 'color': Colors.red},
      'Poissons': {'emoji': '🐟', 'color': Colors.blue},
      'Produits locaux': {'emoji': '🌍', 'color': Colors.green},
      
      // Sports & Loisirs
      'Sports': {'emoji': '⚽', 'color': Colors.green},
      'Sport': {'emoji': '⚽', 'color': Colors.green},
      'Fitness': {'emoji': '💪', 'color': Colors.orange},
      'Vélos': {'emoji': '🚴', 'color': Colors.blue},
      'Camping': {'emoji': '⛺', 'color': Colors.green},
      'Pêche': {'emoji': '🎣', 'color': Colors.blue},
      'Loisirs': {'emoji': '🎯', 'color': Colors.purple},
      
      // Véhicules
      'Auto-Moto': {'emoji': '🏍️', 'color': Colors.grey},
      'Auto': {'emoji': '🚗', 'color': Colors.red},
      'Moto': {'emoji': '🏍️', 'color': Colors.grey},
      'Véhicules': {'emoji': '🚗', 'color': Colors.red},
      'Vehicules': {'emoji': '🚗', 'color': Colors.red},
      'Pièces auto': {'emoji': '🔩', 'color': Colors.blueGrey},
      'Accessoires auto': {'emoji': '🚙', 'color': Colors.grey},
      
      // Bébé & Enfants
      'Bébé': {'emoji': '👶', 'color': Colors.lightBlue},
      'Bebe': {'emoji': '👶', 'color': Colors.lightBlue},
      'Jouets': {'emoji': '🧸', 'color': Colors.red},
      'Puériculture': {'emoji': '🍼', 'color': Colors.pink},
      'Puericulture': {'emoji': '🍼', 'color': Colors.pink},
      'Enfants': {'emoji': '👧', 'color': Colors.orange},
      
      // Culture & Education
      'Livres': {'emoji': '📚', 'color': Colors.orange},
      'Musique': {'emoji': '🎵', 'color': Colors.purple},
      'Films': {'emoji': '🎬', 'color': Colors.red},
      'Éducation': {'emoji': '🎓', 'color': Colors.blue},
      'Education': {'emoji': '🎓', 'color': Colors.blue},
      'Fournitures scolaires': {'emoji': '✏️', 'color': Colors.yellow},
      
      // Artisanat & Agriculture
      'Artisanat': {'emoji': '🎨', 'color': Colors.amber},
      'Agriculture': {'emoji': '🌾', 'color': Colors.lightGreen},
      'Élevage': {'emoji': '🐄', 'color': Colors.brown},
      'Elevage': {'emoji': '🐄', 'color': Colors.brown},
      'Semences': {'emoji': '🌱', 'color': Colors.green},
      'Engrais': {'emoji': '🧪', 'color': Colors.teal},
      'Art': {'emoji': '🎭', 'color': Colors.purple},
      'Tissus': {'emoji': '🧵', 'color': Colors.pink},
      'Poterie': {'emoji': '🏺', 'color': Colors.brown},
      
      // Services & Autres
      'Services': {'emoji': '🛠️', 'color': Colors.blue},
      'Immobilier': {'emoji': '🏢', 'color': Colors.blueGrey},
      'Emploi': {'emoji': '💼', 'color': Colors.indigo},
      'Animaux': {'emoji': '🐕', 'color': Colors.amber},
      'Bureau': {'emoji': '🗄️', 'color': Colors.grey},
      'Fournitures': {'emoji': '📎', 'color': Colors.blue},
      'Cadeaux': {'emoji': '🎁', 'color': Colors.red},
      'Fêtes': {'emoji': '🎉', 'color': Colors.purple},
      'Fetes': {'emoji': '🎉', 'color': Colors.purple},
      'Autres': {'emoji': '🛍️', 'color': Colors.grey},
    };

    // Trouver l'emoji en normalisant le nom de catégorie
    final categoryName = category['name'] as String? ?? '';
    var data = categoryData[categoryName];
    
    // Si pas trouvé, essayer de trouver une correspondance partielle
    if (data == null) {
      for (final key in categoryData.keys) {
        if (categoryName.toLowerCase().contains(key.toLowerCase()) ||
            key.toLowerCase().contains(categoryName.toLowerCase())) {
          data = categoryData[key];
          break;
        }
      }
    }
    
    // Fallback avec emoji shopping bag au lieu de carton
    data ??= {'emoji': '🛍️', 'color': Colors.grey};
    final emoji = data['emoji'] as String;
    final color = data['color'] as Color;

    return GestureDetector(
      onTap: () => context.push('/products?category=${category['id']}'),
      child: Container(
        width: 100,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withOpacity(0.3), width: 1),
              ),
              child: Center(
                child: Text(
                  emoji,
                  style: const TextStyle(fontSize: 32),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              category['name'],
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsGrid(List<Map<String, dynamic>> products) {
    if (products.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: Text('Aucun produit disponible')),
      );
    }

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
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        return _buildProductCard(product);
      },
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    // Gérer les différents formats d'images (image_urls ou images)
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    
    // Debug
    if (rawImages != null && images.isEmpty) {
      debugPrint('⚠️ Product ${product['name']}: rawImages=$rawImages but parsed images is empty');
    }

    return GestureDetector(
      onTap: () => context.push('/product/${product['id']}'),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: imageUrl != null
                    ? ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        child: CachedNetworkImage(
                          imageUrl: imageUrl,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          errorWidget: (context, url, error) => const Icon(
                            Icons.broken_image,
                            size: 50,
                            color: Colors.grey,
                          ),
                          fadeInDuration: const Duration(milliseconds: 200),
                        ),
                      )
                    : const Icon(
                        Icons.image,
                        size: 50,
                        color: Colors.grey,
                      ),
              ),
            ),
            // Détails
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${product['price']} FCFA',
                          style: TextStyle(
                            color: Theme.of(context).primaryColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      // Icône de chat pour contacter le vendeur
                      if (product['shop'] != null || product['vendor_id'] != null)
                        GestureDetector(
                          onTap: () {
                            final shop = product['shop'];
                            final vendorId = shop?['vendor_id'] ?? product['vendor_id'];
                            final vendorName = shop?['name'] ?? 'Vendeur';
                            if (vendorId != null) {
                              _contactVendor(vendorId, vendorName);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(
                              Icons.chat_bubble_outline,
                              size: 18,
                              color: AppTheme.primaryColor,
                            ),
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

  // ========== GAMIFICATION SECTION ==========
  Widget _buildGamificationSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _buildQuickAccessCard(
              icon: Icons.flash_on,
              label: 'Ventes Flash',
              color: AppTheme.primaryColor, // Orange AlDi
              onTap: () => context.push('/flash-sales'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildQuickAccessCard(
              icon: Icons.live_tv,
              label: 'Live Shopping',
              color: Colors.red, // Rouge pour le live
              onTap: () => context.push('/lives'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildQuickAccessCard(
              icon: Icons.group,
              label: 'Achat Groupé',
              color: AppTheme.secondaryDark, // Jaune doré
              onTap: () => context.push('/group-purchases'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildQuickAccessCard(
              icon: Icons.calendar_today,
              label: 'Check-in',
              color: AppTheme.earthTone, // Marron terre
              onTap: () => context.push('/checkin'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickAccessCard({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.2), width: 1.5),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: color.withOpacity(0.9),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
