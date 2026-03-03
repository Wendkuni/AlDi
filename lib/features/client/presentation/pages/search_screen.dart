import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:io';
import '../../../../core/widgets/ad_banner_widget.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _supabase = Supabase.instance.client;
  final _searchController = TextEditingController();
  
  bool _isLoading = false;
  List<Map<String, dynamic>> _products = [];
  List<String> _searchHistory = [];
  List<Map<String, dynamic>> _categories = [];
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadSearchHistory();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
  
  Future<void> _loadCategories() async {
    try {
      final response = await _supabase
          .from('categories')
          .select('id, name')
          .order('name');
      
      if (mounted) {
        setState(() {
          _categories = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (e) {
      debugPrint('Erreur chargement catégories: $e');
    }
  }

  Future<void> _loadSearchHistory() async {
    // TODO: Charger l'historique depuis le local storage
    setState(() {
      _searchHistory = ['Téléphone', 'Ordinateur', 'Vêtements'];
    });
  }

  Future<void> _saveToHistory(String query) async {
    if (query.isEmpty) return;
    
    setState(() {
      if (!_searchHistory.contains(query)) {
        _searchHistory.insert(0, query);
        if (_searchHistory.length > 10) {
          _searchHistory = _searchHistory.sublist(0, 10);
        }
      }
    });
    // TODO: Sauvegarder dans le local storage
  }

  Future<void> _search(String query) async {
    if (query.isEmpty) {
      setState(() {
        _products = [];
        _searchQuery = '';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _searchQuery = query;
    });

    try {
      final response = await _supabase
          .from('products')
          .select('*')
          .eq('is_available', true)
          .or('name.ilike.%$query%,description.ilike.%$query%')
          .order('created_at', ascending: false);

      setState(() {
        _products = List<Map<String, dynamic>>.from(response);
        _isLoading = false;
      });

      _saveToHistory(query);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  void _clearHistory() {
    setState(() => _searchHistory.clear());
    // TODO: Effacer du local storage
  }

  /// Ouvre la recherche visuelle - prend une photo et recherche des produits similaires
  Future<void> _openVisualSearch() async {
    final ImagePicker picker = ImagePicker();
    
    // Afficher les options de capture
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              '📷 Recherche Visuelle',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Prenez une photo d\'un produit pour trouver des articles similaires',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 24),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.camera_alt, color: Colors.blue),
              ),
              title: const Text('Prendre une photo'),
              subtitle: const Text('Utilisez votre caméra'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.photo_library, color: Colors.green),
              ),
              title: const Text('Choisir une image'),
              subtitle: const Text('Depuis votre galerie'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );

    if (source == null) return;

    try {
      final XFile? image = await picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );

      if (image == null) return;

      // Afficher un indicateur de chargement
      if (mounted) {
        setState(() => _isLoading = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
                SizedBox(width: 16),
                Text('Analyse de l\'image en cours...'),
              ],
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }

      // Analyser l'image avec ML Kit
      final labels = await _analyzeImage(File(image.path));
      
      if (labels.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Impossible d\'identifier le produit. Essayez avec une autre photo.'),
            ),
          );
          setState(() => _isLoading = false);
        }
        return;
      }

      // Rechercher des produits correspondants
      await _searchByLabels(labels);
      
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur: $e')),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  /// Analyse une image avec ML Kit pour extraire les labels
  Future<List<String>> _analyzeImage(File imageFile) async {
    final inputImage = InputImage.fromFile(imageFile);
    
    // Utiliser le labeler par défaut (on-device)
    final imageLabeler = ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.5));
    
    try {
      final List<ImageLabel> labels = await imageLabeler.processImage(inputImage);
      
      // Convertir les labels en mots de recherche
      final searchTerms = labels
          .where((label) => label.confidence > 0.5)
          .map((label) => _translateLabel(label.label))
          .where((term) => term.isNotEmpty)
          .toList();
      
      return searchTerms;
    } finally {
      imageLabeler.close();
    }
  }

  /// Traduit les labels anglais en termes de recherche français
  String _translateLabel(String englishLabel) {
    final translations = {
      // Vêtements
      'shirt': 'chemise',
      't-shirt': 't-shirt',
      'dress': 'robe',
      'pants': 'pantalon',
      'jeans': 'jean',
      'skirt': 'jupe',
      'jacket': 'veste',
      'coat': 'manteau',
      'sweater': 'pull',
      'hoodie': 'sweat',
      'shorts': 'short',
      'suit': 'costume',
      'blazer': 'blazer',
      'clothing': 'vêtement',
      'footwear': 'chaussure',
      'shoe': 'chaussure',
      'sneakers': 'baskets',
      'boots': 'bottes',
      'sandals': 'sandales',
      'hat': 'chapeau',
      'cap': 'casquette',
      'bag': 'sac',
      'handbag': 'sac à main',
      'backpack': 'sac à dos',
      'watch': 'montre',
      'jewelry': 'bijou',
      'necklace': 'collier',
      'ring': 'bague',
      'bracelet': 'bracelet',
      'glasses': 'lunettes',
      'sunglasses': 'lunettes de soleil',
      // Électronique
      'phone': 'téléphone',
      'smartphone': 'smartphone',
      'laptop': 'ordinateur portable',
      'computer': 'ordinateur',
      'tablet': 'tablette',
      'headphones': 'écouteurs',
      'camera': 'appareil photo',
      'television': 'télévision',
      'tv': 'télé',
      // Maison
      'furniture': 'meuble',
      'chair': 'chaise',
      'table': 'table',
      'sofa': 'canapé',
      'bed': 'lit',
      'lamp': 'lampe',
      // Alimentation
      'food': 'nourriture',
      'fruit': 'fruit',
      'vegetable': 'légume',
      'drink': 'boisson',
      // Beauté
      'cosmetics': 'cosmétique',
      'perfume': 'parfum',
      'makeup': 'maquillage',
    };
    
    final lowerLabel = englishLabel.toLowerCase();
    return translations[lowerLabel] ?? englishLabel;
  }

  /// Recherche des produits par labels détectés
  Future<void> _searchByLabels(List<String> labels) async {
    if (labels.isEmpty) return;

    try {
      // Construire une requête OR avec tous les labels
      final searchTerms = labels.take(5).toList(); // Limiter à 5 termes
      String orQuery = searchTerms
          .map((term) => 'name.ilike.%$term%,description.ilike.%$term%,category.ilike.%$term%')
          .join(',');

      final response = await _supabase
          .from('products')
          .select('*')
          .eq('is_available', true)
          .or(orQuery)
          .order('view_count', ascending: false)
          .limit(20);

      final products = List<Map<String, dynamic>>.from(response);

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        
        setState(() {
          _products = products;
          _searchQuery = 'Recherche visuelle: ${labels.take(3).join(", ")}';
          _searchController.text = labels.isNotEmpty ? labels.first : '';
          _isLoading = false;
        });

        if (products.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Aucun produit trouvé pour: ${labels.join(", ")}'),
              action: SnackBarAction(
                label: 'Réessayer',
                onPressed: _openVisualSearch,
              ),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${products.length} produit(s) trouvé(s)'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de recherche: $e')),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _searchController,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Rechercher des produits...',
            border: InputBorder.none,
            hintStyle: TextStyle(color: Colors.grey),
          ),
          onChanged: (value) {
            // Debounce
            Future.delayed(const Duration(milliseconds: 500), () {
              if (_searchController.text == value && value.isNotEmpty) {
                _search(value);
              }
            });
          },
          onSubmitted: _search,
        ),
        actions: [
          // Bouton de recherche visuelle (scanner un produit)
          IconButton(
            icon: const Icon(Icons.camera_alt),
            tooltip: 'Recherche visuelle',
            onPressed: _openVisualSearch,
          ),
          if (_searchController.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear),
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _products = [];
                  _searchQuery = '';
                });
              },
            ),
        ],
      ),
      body: _searchQuery.isEmpty
          ? _buildSearchSuggestions()
          : _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _buildSearchResults(),
    );
  }

  Widget _buildSearchSuggestions() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Historique
          if (_searchHistory.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Recherches récentes',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextButton(
                  onPressed: _clearHistory,
                  child: const Text('Effacer'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...List.generate(_searchHistory.length, (index) {
              final query = _searchHistory[index];
              return ListTile(
                leading: const Icon(Icons.history),
                title: Text(query),
                trailing: IconButton(
                  icon: const Icon(Icons.arrow_outward, size: 20),
                  onPressed: () {
                    _searchController.text = query;
                    _search(query);
                  },
                ),
                onTap: () {
                  _searchController.text = query;
                  _search(query);
                },
              );
            }),
            const SizedBox(height: 24),
          ],

          // Catégories depuis la base de données
          const Text(
            'Catégories',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (_categories.isEmpty)
            const Center(child: CircularProgressIndicator())
          else
            SizedBox(
              height: 90,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                itemBuilder: (context, index) {
                  final category = _categories[index];
                  return Padding(
                    padding: const EdgeInsets.only(right: 12),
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
      onTap: () {
        _searchController.text = category['name'] ?? '';
        _search(category['name'] ?? '');
      },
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

  /// Données visuelles pour chaque catégorie (même mapping que home_screen)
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
      'Decoration': {'emoji': '🖼️', 'color': Colors.teal},
      'Bijoux': {'emoji': '💍', 'color': Colors.amber},
      'Santé': {'emoji': '💊', 'color': Colors.red},
      'Sante': {'emoji': '💊', 'color': Colors.red},
      'Artisanat': {'emoji': '🎨', 'color': Colors.amber},
      'Agriculture': {'emoji': '🌾', 'color': Colors.lightGreen},
      'Services': {'emoji': '🛠️', 'color': Colors.blue},
      'Accessoires': {'emoji': '👜', 'color': Colors.deepOrange},
      'Montres': {'emoji': '⌚', 'color': Colors.grey},
      'Livres': {'emoji': '📚', 'color': Colors.brown},
      'Jouets': {'emoji': '🧸', 'color': Colors.amber},
      'Jardin': {'emoji': '🌱', 'color': Colors.lightGreen},
      'Animalerie': {'emoji': '🐾', 'color': Colors.brown},
      'Téléphones': {'emoji': '📞', 'color': Colors.cyan},
      'Autres': {'emoji': '🛍️', 'color': Colors.grey},
    };

    // Recherche exacte
    if (categoryData.containsKey(categoryName)) {
      return categoryData[categoryName]!;
    }
    
    // Recherche partielle (pour gérer les accents et variations)
    for (final key in categoryData.keys) {
      if (categoryName.toLowerCase().contains(key.toLowerCase()) ||
          key.toLowerCase().contains(categoryName.toLowerCase())) {
        return categoryData[key]!;
      }
    }
    
    return {'emoji': '🛍️', 'color': Colors.grey};
  }

  Widget _buildCategoryChip(String label, IconData icon) {
    return ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      onPressed: () {
        _searchController.text = label;
        _search(label);
      },
    );
  }

  Widget _buildSearchResults() {
    if (_products.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.search_off,
              size: 64,
              color: Colors.grey,
            ),
            const SizedBox(height: 16),
            const Text(
              'Aucun résultat trouvé',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'pour "$_searchQuery"',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            '${_products.length} résultat(s) pour "$_searchQuery"',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        // Bannière publicitaire dans les résultats de recherche
        const AdBannerWidget(
          placement: 'search_results',
          height: 80,
          margin: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              childAspectRatio: 0.62,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: _products.length,
            itemBuilder: (context, index) {
              final product = _products[index];
              return _buildProductCard(product);
            },
          ),
        ),
      ],
    );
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

  Widget _buildProductCard(Map<String, dynamic> product) {
    // Gérer les différents formats d'images (image_urls ou images)
    final rawImages = product['image_urls'] ?? product['images'];
    final images = _parseImageUrls(rawImages);
    final imageUrl = images.isNotEmpty ? images.first : null;
    final shop = product['shop'] ?? product['vendor'];
    final category = product['category'];
    final shopName = shop?['name'];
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
                    const Spacer(),
                    // Prix
                    Text(
                      '${product['price']} CFA',
                      style: TextStyle(
                        color: Theme.of(context).primaryColor,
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
