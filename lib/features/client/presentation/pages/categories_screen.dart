import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Écran affichant toutes les catégories et sous-catégories
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _categories = [];
  Map<String, List<Map<String, dynamic>>> _subcategoriesMap = {};
  String? _expandedCategoryId;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() => _isLoading = true);
    
    try {
      // Charger les catégories avec le nombre de produits
      final categoriesResponse = await _supabase
          .from('categories')
          .select('*, products:products(count)')
          .order('display_order', ascending: true);
      
      // Charger toutes les sous-catégories
      final subcategoriesResponse = await _supabase
          .from('subcategories')
          .select('*')
          .order('display_order', ascending: true);
      
      // Organiser les sous-catégories par category_id
      final Map<String, List<Map<String, dynamic>>> subcatMap = {};
      for (final subcat in subcategoriesResponse) {
        final categoryId = subcat['category_id'] as String?;
        if (categoryId != null) {
          subcatMap.putIfAbsent(categoryId, () => []);
          subcatMap[categoryId]!.add(Map<String, dynamic>.from(subcat));
        }
      }
      
      setState(() {
        _categories = List<Map<String, dynamic>>.from(categoriesResponse);
        _subcategoriesMap = subcatMap;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur de chargement: $e')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  void _toggleCategory(String categoryId) {
    setState(() {
      if (_expandedCategoryId == categoryId) {
        _expandedCategoryId = null;
      } else {
        _expandedCategoryId = categoryId;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Afficher le bouton retour seulement si on peut revenir en arrière
    final canGoBack = Navigator.of(context).canPop();
    
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: canGoBack,
        title: const Text('Toutes les catégories'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadCategories,
              child: _categories.isEmpty
                  ? _buildEmptyState()
                  : _buildCategoriesList(),
            ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.category_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            'Aucune catégorie disponible',
            style: TextStyle(color: Colors.grey[600], fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoriesList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final category = _categories[index];
        return _buildCategoryTile(category);
      },
    );
  }

  Widget _buildCategoryTile(Map<String, dynamic> category) {
    final categoryId = category['id'] as String;
    final categoryData = _getCategoryData(category['name'] as String? ?? '');
    final emoji = categoryData['emoji'] as String;
    final color = categoryData['color'] as Color;
    final subcategories = _subcategoriesMap[categoryId] ?? [];
    final isExpanded = _expandedCategoryId == categoryId;
    
    // Compter les produits
    int productCount = 0;
    if (category['products'] != null && category['products'] is List) {
      final products = category['products'] as List;
      if (products.isNotEmpty && products[0] is Map) {
        productCount = products[0]['count'] as int? ?? 0;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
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
          // Carte de la catégorie principale
          InkWell(
            onTap: () {
              if (subcategories.isNotEmpty) {
                _toggleCategory(categoryId);
              } else {
                context.push('/products?category=$categoryId');
              }
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isExpanded ? color : color.withOpacity(0.2),
                  width: isExpanded ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  // Emoji
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(emoji, style: const TextStyle(fontSize: 28)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  // Infos
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category['name'] ?? 'Catégorie',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '$productCount produit${productCount > 1 ? 's' : ''}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey[600],
                              ),
                            ),
                            if (subcategories.isNotEmpty) ...[
                              Text(
                                ' • ',
                                style: TextStyle(color: Colors.grey[400]),
                              ),
                              Text(
                                '${subcategories.length} sous-cat.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: color,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  // Flèche ou bouton voir tout
                  if (subcategories.isNotEmpty)
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.keyboard_arrow_down,
                        color: color,
                        size: 28,
                      ),
                    )
                  else
                    Icon(
                      Icons.arrow_forward_ios,
                      color: Colors.grey[400],
                      size: 16,
                    ),
                ],
              ),
            ),
          ),
          
          // Sous-catégories (expandable)
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: _buildSubcategoriesGrid(categoryId, subcategories, color),
            crossFadeState: isExpanded 
                ? CrossFadeState.showSecond 
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }

  Widget _buildSubcategoriesGrid(
    String categoryId,
    List<Map<String, dynamic>> subcategories,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        children: [
          // Bouton "Voir tout"
          InkWell(
            onTap: () => context.push('/products?category=$categoryId'),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.grid_view, size: 18, color: color),
                  const SizedBox(width: 8),
                  Text(
                    'Voir tous les produits',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Grille de sous-catégories
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: subcategories.map((subcat) {
              return InkWell(
                onTap: () => context.push('/products?category=$categoryId&subcategory=${subcat['id']}'),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Text(
                    subcat['name'] ?? '',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[700],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic> _getCategoryData(String categoryName) {
    final categoryData = {
      // Électronique & Tech
      'Électronique': {'emoji': '📱', 'color': Colors.blue},
      'Electronique': {'emoji': '📱', 'color': Colors.blue},
      'Informatique': {'emoji': '💻', 'color': Colors.blueGrey},
      'Téléphones': {'emoji': '📲', 'color': Colors.deepPurple},
      'Telephones': {'emoji': '📲', 'color': Colors.deepPurple},
      'High-Tech': {'emoji': '🖥️', 'color': Colors.blue},
      
      // Mode & Vêtements
      'Mode': {'emoji': '👗', 'color': Colors.pink},
      'Vêtements': {'emoji': '👕', 'color': Colors.indigo},
      'Vetements': {'emoji': '👕', 'color': Colors.indigo},
      'Vestimentaire': {'emoji': '👔', 'color': Colors.indigo},
      'Chaussures': {'emoji': '👟', 'color': Colors.amber},
      'Accessoires': {'emoji': '👜', 'color': Colors.cyan},
      'Bijoux': {'emoji': '💍', 'color': Colors.amber},
      
      // Maison & Déco
      'Maison': {'emoji': '🏠', 'color': Colors.brown},
      'Meubles': {'emoji': '🛋️', 'color': Colors.brown},
      'Décoration': {'emoji': '🖼️', 'color': Colors.teal},
      'Cuisine': {'emoji': '🍳', 'color': Colors.deepOrange},
      'Électroménager': {'emoji': '🧊', 'color': Colors.lightBlue},
      
      // Beauté & Santé
      'Beauté': {'emoji': '💄', 'color': Colors.purple},
      'Beaute': {'emoji': '💄', 'color': Colors.purple},
      'Santé': {'emoji': '💊', 'color': Colors.red},
      'Cosmétique': {'emoji': '💋', 'color': Colors.pink},
      
      // Alimentation
      'Alimentation': {'emoji': '🍎', 'color': Colors.teal},
      'Épicerie': {'emoji': '🛒', 'color': Colors.orange},
      'Boissons': {'emoji': '🥤', 'color': Colors.blue},
      'Produits locaux': {'emoji': '🌍', 'color': Colors.green},
      
      // Sports & Loisirs
      'Sports': {'emoji': '⚽', 'color': Colors.green},
      'Sport': {'emoji': '⚽', 'color': Colors.green},
      'Sport et Loisirs': {'emoji': '⚽', 'color': Colors.green},
      'Sports et Loisirs': {'emoji': '⚽', 'color': Colors.green},
      'Fitness': {'emoji': '💪', 'color': Colors.orange},
      'Loisirs': {'emoji': '🎯', 'color': Colors.purple},
      
      // Véhicules
      'Auto-Moto': {'emoji': '🏍️', 'color': Colors.grey},
      'Véhicules': {'emoji': '🚗', 'color': Colors.red},
      
      // Bébé & Enfants
      'Bébé': {'emoji': '👶', 'color': Colors.lightBlue},
      'Jouets': {'emoji': '🧸', 'color': Colors.red},
      'Enfants': {'emoji': '👧', 'color': Colors.orange},
      
      // Culture & Education
      'Livres': {'emoji': '📚', 'color': Colors.orange},
      'Musique': {'emoji': '🎵', 'color': Colors.purple},
      'Éducation': {'emoji': '🎓', 'color': Colors.blue},
      
      // Artisanat & Agriculture
      'Artisanat': {'emoji': '🎨', 'color': Colors.amber},
      'Agriculture': {'emoji': '🌾', 'color': Colors.lightGreen},
      
      // Autres
      'Services': {'emoji': '🛠️', 'color': Colors.blue},
      'Autres': {'emoji': '🛍️', 'color': Colors.grey},
    };

    // Chercher correspondance exacte
    if (categoryData.containsKey(categoryName)) {
      return categoryData[categoryName]!;
    }
    
    // Chercher correspondance partielle
    for (final key in categoryData.keys) {
      if (categoryName.toLowerCase().contains(key.toLowerCase()) ||
          key.toLowerCase().contains(categoryName.toLowerCase())) {
        return categoryData[key]!;
      }
    }
    
    // Fallback
    return {'emoji': '🛍️', 'color': Colors.grey};
  }
}
