import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:io';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/utils/navigation_helper.dart';

class VendorProductsScreen extends StatefulWidget {
  const VendorProductsScreen({super.key});

  @override
  State<VendorProductsScreen> createState() => _VendorProductsScreenState();
}

class _VendorProductsScreenState extends State<VendorProductsScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      var query = _supabase
          .from('products')
          .select('*')
          .eq('vendor_id', userId);

      if (_searchQuery.isNotEmpty) {
        query = query.or(
          'name.ilike.%$_searchQuery%,description.ilike.%$_searchQuery%',
        );
      }

      final data = await query.order('created_at', ascending: false);

      setState(() {
        _products = List<Map<String, dynamic>>.from(data);
      });
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _deleteProduct(String productId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmer la suppression'),
        content: const Text('Voulez-vous vraiment supprimer ce produit ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.statusError),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase.from('products').delete().eq('id', productId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Produit supprimé avec succès')),
        );
        _loadProducts();
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  void _showProductDialog({Map<String, dynamic>? product}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          ProductFormDialog(product: product, onSaved: _loadProducts),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes Produits'),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => NavigationHelper.goBack(context, vendorFallback: '/vendor/dashboard'),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Rechercher un produit...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) {
                setState(() => _searchQuery = value);
                _loadProducts();
              },
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _products.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 100,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Aucun produit',
                    style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () => _showProductDialog(),
                    icon: const Icon(Icons.add),
                    label: const Text('Ajouter un produit'),
                  ),
                ],
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadProducts,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _products.length,
                itemBuilder: (context, index) {
                  final product = _products[index];

                  // Gérer les différents formats d'images
                  String? imageUrl;
                  final rawImages = product['image_urls'] ?? product['images'];
                  if (rawImages != null) {
                    if (rawImages is List && rawImages.isNotEmpty) {
                      imageUrl = rawImages[0]?.toString();
                    } else if (rawImages is String && rawImages.isNotEmpty) {
                      // Si c'est une chaîne JSON ou une URL simple
                      if (rawImages.startsWith('[')) {
                        try {
                          final parsed = List<String>.from(
                            (rawImages as String)
                                .replaceAll('[', '')
                                .replaceAll(']', '')
                                .replaceAll('"', '')
                                .split(','),
                          );
                          if (parsed.isNotEmpty) imageUrl = parsed[0].trim();
                        } catch (_) {
                          imageUrl = rawImages;
                        }
                      } else {
                        imageUrl = rawImages;
                      }
                    }
                  }

                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(12),
                      leading: imageUrl != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                imageUrl,
                                width: 60,
                                height: 60,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  width: 60,
                                  height: 60,
                                  color: Colors.grey.shade200,
                                  child: const Icon(Icons.image),
                                ),
                              ),
                            )
                          : Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.image),
                            ),
                      title: Text(
                        product['name'] ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            '${product['price']} FCFA',
                            style: const TextStyle(
                              color: Color(0xFF6A11CB),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Builder(
                                builder: (context) {
                                  final stock =
                                      product['stock_quantity'] ??
                                      product['stock'] ??
                                      0;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stock > 0
                                          ? Colors.green.shade50
                                          : Colors.red.shade50,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Stock: $stock',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: stock > 0
                                            ? Colors.green.shade700
                                            : Colors.red.shade700,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 8),
                              Builder(
                                builder: (context) {
                                  // Support both: joined category object OR text field
                                  final categoryName =
                                      product['categories']?['name'] ??
                                      product['category'] ??
                                      '';
                                  if (categoryName.isEmpty)
                                    return const SizedBox();
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryColor.withOpacity(
                                        0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      categoryName,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.primaryColor,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: PopupMenuButton(
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit, size: 20),
                                SizedBox(width: 8),
                                Text('Modifier'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete, size: 20, color: Colors.red),
                                SizedBox(width: 8),
                                Text(
                                  'Supprimer',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ],
                            ),
                          ),
                        ],
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showProductDialog(product: product);
                          } else if (value == 'delete') {
                            _deleteProduct(product['id']);
                          }
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
      // FAB pour ajouter un produit (toujours visible)
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showProductDialog(),
        backgroundColor: AppTheme.primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Nouveau produit',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

class ProductFormDialog extends StatefulWidget {
  final Map<String, dynamic>? product;
  final VoidCallback onSaved;

  const ProductFormDialog({super.key, this.product, required this.onSaved});

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();
  final _stockController = TextEditingController();
  final _colorController = TextEditingController();
  final _sizeController = TextEditingController();
  final _shoesSizeController = TextEditingController();

  String? _selectedCategory;
  String? _selectedSubcategory;
  String? _selectedShopId;
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _subcategories = [];
  List<Map<String, dynamic>> _shops = [];
  List<File> _images = [];
  List<String> _existingImageUrls = [];
  List<String> _colors = []; // Liste des couleurs
  List<String> _sizes = []; // Liste des tailles
  List<String> _shoesSizes = []; // Liste des pointures
  bool _isLoading = false;

  // Options d'achat groupé
  bool _groupPurchaseEnabled = false;
  int? _groupDiscount2;
  int? _groupDiscount5;
  int? _groupDiscount10;
  bool _groupAutoAccept = true;
  int _groupDurationHours = 24; // Durée en heures (1-168h)

  /// Liste des noms de catégories vestimentaires (nécessitant tailles/pointures)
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
    'vestimentaire',
  ];

  /// Liste des catégories de chaussures (nécessitant pointures)
  static const List<String> _shoesCategoryNames = [
    'chaussures',
    'shoes',
    'sneakers',
    'baskets',
    'sandales',
    'bottes',
    'mocassins',
    'escarpins',
  ];

  /// Liste des catégories qui n'ont PAS besoin de variantes couleur
  static const List<String> _noColorCategoryNames = [
    'alimentation',
    'épicerie',
    'epicerie',
    'boissons',
    'produits locaux',
    'food',
    'grocery',
    'services',
  ];

  /// Vérifie si la catégorie sélectionnée est vestimentaire
  bool get _isClothingCategory {
    if (_selectedCategory == null) return false;
    final category = _categories.firstWhere(
      (c) => c['id'] == _selectedCategory,
      orElse: () => {},
    );
    if (category.isEmpty) return false;
    final categoryName = (category['name'] ?? '').toString().toLowerCase();
    return _clothingCategoryNames.any((name) => categoryName.contains(name));
  }

  /// Vérifie si la catégorie nécessite des pointures
  bool get _needsShoesSizes {
    if (_selectedCategory == null) return false;
    final category = _categories.firstWhere(
      (c) => c['id'] == _selectedCategory,
      orElse: () => {},
    );
    if (category.isEmpty) return false;
    final categoryName = (category['name'] ?? '').toString().toLowerCase();
    return _shoesCategoryNames.any((name) => categoryName.contains(name));
  }

  /// Vérifie si la catégorie peut avoir des couleurs
  bool get _canHaveColors {
    if (_selectedCategory == null) return true;
    final category = _categories.firstWhere(
      (c) => c['id'] == _selectedCategory,
      orElse: () => {},
    );
    if (category.isEmpty) return true;
    final categoryName = (category['name'] ?? '').toString().toLowerCase();
    return !_noColorCategoryNames.any((name) => categoryName.contains(name));
  }

  /// Retourne les informations de variantes pour la catégorie sélectionnée
  Map<String, dynamic> get _categoryVariantInfo {
    if (_selectedCategory == null) {
      return {
        'showColors': true,
        'showSizes': false,
        'showShoesSizes': false,
        'hint': 'Sélectionnez une catégorie pour voir les options disponibles',
      };
    }

    final category = _categories.firstWhere(
      (c) => c['id'] == _selectedCategory,
      orElse: () => {},
    );
    if (category.isEmpty) {
      return {
        'showColors': true,
        'showSizes': false,
        'showShoesSizes': false,
        'hint': '',
      };
    }

    final categoryName = (category['name'] ?? '').toString().toLowerCase();
    
    // Vérifier aussi la sous-catégorie
    String subcategoryName = '';
    if (_selectedSubcategory != null && _subcategories.isNotEmpty) {
      final subcategory = _subcategories.firstWhere(
        (s) => s['id'] == _selectedSubcategory,
        orElse: () => {},
      );
      if (subcategory.isNotEmpty) {
        subcategoryName = (subcategory['name'] ?? '').toString().toLowerCase();
      }
    }

    // Chaussures - vérifier catégorie ET sous-catégorie
    final isShoes = _shoesCategoryNames.any((name) => 
        categoryName.contains(name) || subcategoryName.contains(name));
    if (isShoes) {
      return {
        'showColors': true,
        'showSizes': false,
        'showShoesSizes': true,
        'hint': 'Ajoutez les couleurs et pointures disponibles',
      };
    }

    // Vêtements (hors chaussures) - vérifier catégorie ET sous-catégorie
    final isClothing = _clothingCategoryNames.any((name) => 
        categoryName.contains(name) || subcategoryName.contains(name));
    if (isClothing) {
      return {
        'showColors': true,
        'showSizes': true,
        'showShoesSizes': false,
        'hint': 'Ajoutez les couleurs et tailles disponibles',
      };
    }

    // Alimentation - pas de variantes
    if (_noColorCategoryNames.any((name) => categoryName.contains(name))) {
      return {
        'showColors': false,
        'showSizes': false,
        'showShoesSizes': false,
        'hint': 'Cette catégorie n\'a pas de variantes',
      };
    }

    // Autres catégories - couleurs seulement
    return {
      'showColors': true,
      'showSizes': false,
      'showShoesSizes': false,
      'hint': 'Ajoutez les couleurs disponibles si applicable',
    };
  }

  final _supabase = Supabase.instance.client;
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadShops();

    if (widget.product != null) {
      _nameController.text = widget.product!['name'] ?? '';
      _descriptionController.text = widget.product!['description'] ?? '';
      _priceController.text = widget.product!['price']?.toString() ?? '';
      _stockController.text =
          widget.product!['stock_quantity']?.toString() ??
          widget.product!['stock']?.toString() ??
          '0';

      // Support both category_id (UUID) and categories object
      _selectedCategory =
          widget.product!['category_id'] ??
          widget.product!['categories']?['id'];
      _selectedSubcategory =
          widget.product!['subcategory_id'] ??
          widget.product!['subcategories']?['id'];
      _selectedShopId = widget.product!['shop_id'];

      final images =
          widget.product!['image_urls'] as List? ??
          widget.product!['images'] as List?;
      if (images != null) {
        _existingImageUrls = List<String>.from(images);
      }

      // Charger les couleurs existantes
      final colors = widget.product!['colors'];
      if (colors != null) {
        if (colors is List) {
          _colors = List<String>.from(colors);
        } else if (colors is String && colors.isNotEmpty) {
          // Format PostgreSQL array
          if (colors.startsWith('{') && colors.endsWith('}')) {
            _colors = colors
                .substring(1, colors.length - 1)
                .split(',')
                .map((e) => e.trim().replaceAll('"', ''))
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }
      }

      // Charger les tailles existantes
      final sizes = widget.product!['sizes'];
      if (sizes != null) {
        if (sizes is List) {
          _sizes = List<String>.from(sizes);
        } else if (sizes is String && sizes.isNotEmpty) {
          if (sizes.startsWith('{') && sizes.endsWith('}')) {
            _sizes = sizes
                .substring(1, sizes.length - 1)
                .split(',')
                .map((e) => e.trim().replaceAll('"', ''))
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }
      }

      // Charger les pointures existantes
      final shoesSizes = widget.product!['shoes_sizes'];
      if (shoesSizes != null) {
        if (shoesSizes is List) {
          _shoesSizes = List<String>.from(shoesSizes);
        } else if (shoesSizes is String && shoesSizes.isNotEmpty) {
          if (shoesSizes.startsWith('{') && shoesSizes.endsWith('}')) {
            _shoesSizes = shoesSizes
                .substring(1, shoesSizes.length - 1)
                .split(',')
                .map((e) => e.trim().replaceAll('"', ''))
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }
      }

      // Charger les options d'achat groupé
      _groupPurchaseEnabled = widget.product!['group_purchase_enabled'] == true;
      _groupDiscount2 = widget.product!['group_discount_2'] as int?;
      _groupDiscount5 = widget.product!['group_discount_5'] as int?;
      _groupDiscount10 = widget.product!['group_discount_10'] as int?;
      _groupAutoAccept = widget.product!['group_auto_accept'] ?? true;
      _groupDurationHours = widget.product!['group_duration_hours'] as int? ?? 24;
    }
  }

  Future<void> _loadCategories() async {
    try {
      final data = await _supabase
          .from('categories')
          .select('id, name')
          .order('name');

      setState(() {
        _categories = List<Map<String, dynamic>>.from(data);
      });

      // Si une catégorie est déjà sélectionnée, charger ses sous-catégories
      if (_selectedCategory != null) {
        await _loadSubcategories(_selectedCategory!);
      }
    } catch (e) {
      debugPrint('Error loading categories: $e');
    }
  }

  Future<void> _loadSubcategories(String categoryId) async {
    try {
      final data = await _supabase
          .from('subcategories')
          .select('id, name, category_id')
          .eq('category_id', categoryId)
          .order('name');

      setState(() {
        _subcategories = List<Map<String, dynamic>>.from(data);
        // Réinitialiser la sous-catégorie si elle n'appartient pas à cette catégorie
        if (_selectedSubcategory != null) {
          final exists = _subcategories.any(
            (s) => s['id'] == _selectedSubcategory,
          );
          if (!exists) {
            _selectedSubcategory = null;
          }
        }
      });
    } catch (e) {
      debugPrint('Error loading subcategories: $e');
      setState(() {
        _subcategories = [];
      });
    }
  }

  Future<void> _loadShops() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;

      debugPrint('🏪 Loading shops for vendor: $userId');

      // Ne charger que les boutiques activées (is_verified = true)
      final data = await _supabase
          .from('shops')
          .select('id, name, is_verified, is_certified')
          .eq('vendor_id', userId)
          .eq('is_verified', true)
          .order('name');

      debugPrint('🏪 Active shops loaded: ${data.length}');
      for (var shop in data) {
        debugPrint(
          '  - ${shop['name']} (verified: ${shop['is_verified']}, certified: ${shop['is_certified']})',
        );
      }

      setState(() {
        _shops = List<Map<String, dynamic>>.from(data);
        // Sélectionner automatiquement la première boutique s'il n'y en a qu'une
        if (_shops.length == 1 && _selectedShopId == null) {
          _selectedShopId = _shops[0]['id'];
        }
      });

      if (_shops.isEmpty) {
        debugPrint('⚠️ No active shops found for this vendor');
      }
    } catch (e) {
      debugPrint('❌ Error loading shops: $e');
    }
  }

  Future<void> _pickImages() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(
        maxWidth: 1024, // Compression style WhatsApp
        maxHeight: 1024, // Compression style WhatsApp
        imageQuality: 50, // Réduction qualité comme WhatsApp
      );

      if (images.isNotEmpty) {
        setState(() {
          _images.addAll(images.map((xfile) => File(xfile.path)));
        });
      }
    } catch (e) {
      if (mounted) {
        ErrorHandler.showError(context, e);
      }
    }
  }

  Future<List<String>> _uploadImages() async {
    final List<String> urls = [];

    if (_images.isEmpty) {
      debugPrint('🖼️ No images to upload');
      return urls;
    }

    debugPrint('🖼️ Starting upload of ${_images.length} images');

    // Vérifier l'authentification
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) {
      debugPrint('❌ User not authenticated for upload');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Erreur: Vous devez être connecté pour uploader des images',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return urls;
    }
    debugPrint('🖼️ User ID for upload: $userId');

    for (int i = 0; i < _images.length; i++) {
      final image = _images[i];
      try {
        debugPrint(
          '🖼️ Processing image ${i + 1}/${_images.length}: ${image.path}',
        );

        // Vérifier si le fichier existe
        if (!await image.exists()) {
          debugPrint('❌ Image file does not exist: ${image.path}');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Erreur: Le fichier image ${i + 1} n\'existe pas',
                ),
                backgroundColor: Colors.red,
              ),
            );
          }
          continue;
        }

        final bytes = await image.readAsBytes();
        debugPrint('🖼️ Image bytes read: ${bytes.length} bytes');

        if (bytes.isEmpty) {
          debugPrint('❌ Image bytes are empty');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Erreur: L\'image ${i + 1} est vide'),
                backgroundColor: Colors.red,
              ),
            );
          }
          continue;
        }

        // Générer un nom unique
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final fileName = '${userId}_${timestamp}_$i.jpg';

        debugPrint('🖼️ Uploading to bucket "products": $fileName');

        // Upload vers le bucket products
        try {
          final response = await _supabase.storage
              .from('products')
              .uploadBinary(
                fileName,
                bytes,
                fileOptions: const FileOptions(
                  upsert: true,
                  contentType: 'image/jpeg',
                ),
              );

          debugPrint('🖼️ Upload response: $response');

          // Vérifier si l'upload a réussi (response contient le path)
          if (response.isNotEmpty) {
            // Récupérer l'URL publique
            final url = _supabase.storage
                .from('products')
                .getPublicUrl(fileName);
            debugPrint('✅ SUCCESS! URL: $url');
            urls.add(url);
          } else {
            debugPrint('❌ Upload returned empty response');
            throw Exception('Upload returned empty response');
          }
        } on StorageException catch (storageError) {
          debugPrint('❌ StorageException: ${storageError.message}');
          debugPrint('   Status: ${storageError.statusCode}');

          String errorMsg = 'Erreur Storage: ${storageError.message}';
          if (storageError.statusCode == '403' ||
              storageError.message.contains('not authorized')) {
            errorMsg = 'Accès refusé au bucket. Vérifiez les policies RLS.';
          } else if (storageError.statusCode == '404') {
            errorMsg = 'Bucket "products" non trouvé.';
          }

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(errorMsg), backgroundColor: Colors.red),
            );
          }
        }
      } catch (e, stackTrace) {
        debugPrint('❌ General error for image $i: $e');
        debugPrint('   Stack: $stackTrace');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Erreur image ${i + 1}: ${e.toString().length > 50 ? e.toString().substring(0, 50) : e.toString()}',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }

    debugPrint(
      '📊 Upload complete: ${urls.length}/${_images.length} images uploaded',
    );

    // Afficher le résultat
    if (mounted && urls.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${urls.length} image(s) uploadée(s) avec succès'),
          backgroundColor: Colors.green,
        ),
      );
    }
    ;
    return urls;
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    // Vérifier qu'une boutique est sélectionnée (OBLIGATOIRE)
    if (_selectedShopId == null) {
      if (_shops.isEmpty) {
        // Pas de boutique disponible - proposer d'en créer une
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Vous devez créer une boutique avant d\'ajouter des produits',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Veuillez sélectionner une boutique')),
        );
      }
      return;
    }

    if (_selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Veuillez sélectionner une catégorie')),
      );
      return;
    }

    // Vérifier qu'il y a au moins une image (nouvelle ou existante)
    if (_images.isEmpty && _existingImageUrls.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez ajouter au moins une photo du produit'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('Non authentifié');

      // Afficher un message pendant l'upload
      if (_images.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload de ${_images.length} image(s) en cours...'),
            duration: const Duration(seconds: 2),
          ),
        );
      }

      // Upload new images
      debugPrint('📤 Starting image upload... Images count: ${_images.length}');
      final newImageUrls = await _uploadImages();
      debugPrint('📤 Upload complete. URLs received: ${newImageUrls.length}');
      debugPrint('📤 URLs: $newImageUrls');

      final allImageUrls = [..._existingImageUrls, ...newImageUrls];
      debugPrint('📤 All image URLs: $allImageUrls');

      // Vérifier si l'upload a réussi - BLOQUANT car images obligatoires
      if (_images.isNotEmpty && newImageUrls.isEmpty) {
        debugPrint('❌ Upload failed - no URLs returned');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '❌ Échec upload images. Réessayez ou vérifiez votre connexion.',
              ),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 4),
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      // Vérification finale: au moins une image requise
      if (allImageUrls.isEmpty) {
        debugPrint('❌ No images available after upload');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('❌ Au moins une image est requise'),
              backgroundColor: Colors.red,
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      // Get category name for TEXT field (backward compatibility)
      final categoryName =
          _categories.firstWhere(
            (c) => c['id'] == _selectedCategory,
            orElse: () => {'name': 'Autre'},
          )['name'] ??
          'Autre';

      // Récupérer le nom de la sous-catégorie si sélectionnée
      String? subcategoryName;
      if (_selectedSubcategory != null && _subcategories.isNotEmpty) {
        final subcat = _subcategories.firstWhere(
          (s) => s['id'] == _selectedSubcategory,
          orElse: () => {},
        );
        if (subcat.isNotEmpty) {
          subcategoryName = subcat['name'] as String?;
        }
      }

      debugPrint('📦 Category name: $categoryName');
      debugPrint('📦 Subcategory name: $subcategoryName');

      final productData = {
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'price': double.parse(_priceController.text),
        'stock_quantity': int.parse(_stockController.text),
        'category_id': _selectedCategory,
        'category': categoryName, // TEXT field for backward compatibility
        'subcategory_id': _selectedSubcategory,
        'sub_category':
            subcategoryName, // TEXT field for backward compatibility
        'vendor_id': userId,
        'shop_id': _selectedShopId, // Lien vers la boutique
        'image_urls': allImageUrls,
        'is_available': true,
        'colors': _colors.isNotEmpty ? _colors : null,
        'sizes': _sizes.isNotEmpty ? _sizes : null,
        'shoes_sizes': _shoesSizes.isNotEmpty ? _shoesSizes : null,
        // Options d'achat groupé
        'group_purchase_enabled': _groupPurchaseEnabled,
        'group_discount_2': _groupPurchaseEnabled ? _groupDiscount2 : null,
        'group_discount_5': _groupPurchaseEnabled ? _groupDiscount5 : null,
        'group_discount_10': _groupPurchaseEnabled ? _groupDiscount10 : null,
        'group_auto_accept': _groupAutoAccept,
        'group_duration_hours': _groupPurchaseEnabled ? _groupDurationHours : null,
      };

      debugPrint('📦 Product data to insert:');
      debugPrint('  - name: ${productData['name']}');
      debugPrint('  - description: ${productData['description']}');
      debugPrint('  - price: ${productData['price']}');
      debugPrint('  - category: ${productData['category']}');
      debugPrint('  - category_id: ${productData['category_id']}');
      debugPrint('  - shop_id: ${productData['shop_id']}');
      debugPrint('  - vendor_id: ${productData['vendor_id']}');
      debugPrint('  - image_urls (${allImageUrls.length}): $allImageUrls');

      if (widget.product == null) {
        // Create new product
        debugPrint('📦 Inserting new product into Supabase...');
        try {
          final response = await _supabase
              .from('products')
              .insert(productData)
              .select();
          debugPrint('✅ Product inserted successfully: $response');
        } catch (insertError) {
          debugPrint('❌ Insert error: $insertError');
          rethrow;
        }
      } else {
        // Update existing product
        await _supabase
            .from('products')
            .update(productData)
            .eq('id', widget.product!['id']);
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.product == null
                  ? 'Produit créé avec succès'
                  : 'Produit modifié avec succès',
            ),
          ),
        );
        widget.onSaved();
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error in _saveProduct: $e');
      debugPrint('❌ Stack trace: $stackTrace');
      if (mounted) {
        String errorMessage = e.toString();
        // Simplifier les messages d'erreur courants
        if (errorMessage.contains('violates not-null constraint')) {
          errorMessage = 'Un champ obligatoire est manquant';
        } else if (errorMessage.contains('violates foreign key')) {
          errorMessage = 'Catégorie ou boutique invalide';
        } else if (errorMessage.contains('permission denied') ||
            errorMessage.contains('policy')) {
          errorMessage = 'Permission refusée. Reconnectez-vous.';
        } else if (errorMessage.length > 100) {
          errorMessage = errorMessage.substring(0, 100) + '...';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $errorMessage'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _colorController.dispose();
    _sizeController.dispose();
    _shoesSizeController.dispose();
    super.dispose();
  }

  /// Widget pour ajouter des variantes (couleurs, tailles, pointures)
  Widget _buildVariantSection({
    required String label,
    required IconData icon,
    required List<String> items,
    required TextEditingController controller,
    required VoidCallback onAdd,
    required Function(String) onRemove,
    required List<String> suggestions,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey.shade700),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.grey.shade700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Chips des items sélectionnés
        if (items.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items
                .map(
                  (item) => Chip(
                    label: Text(item, style: const TextStyle(fontSize: 12)),
                    deleteIcon: const Icon(Icons.close, size: 16),
                    onDeleted: () => onRemove(item),
                    backgroundColor: AppTheme.primaryColor.withOpacity(0.1),
                    deleteIconColor: AppTheme.primaryColor,
                  ),
                )
                .toList(),
          ),
        if (items.isNotEmpty) const SizedBox(height: 8),

        // Champ de saisie avec bouton ajouter
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                decoration: InputDecoration(
                  hintText: 'Ajouter $label',
                  hintStyle: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade400,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                ),
                onSubmitted: (_) => onAdd(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: onAdd,
              icon: const Icon(Icons.add_circle),
              color: AppTheme.primaryColor,
              iconSize: 28,
            ),
          ],
        ),

        // Suggestions rapides
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: suggestions
                .where((s) => !items.contains(s))
                .take(5)
                .map(
                  (suggestion) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      label: Text(
                        suggestion,
                        style: const TextStyle(fontSize: 11),
                      ),
                      onPressed: () {
                        setState(() {
                          if (!items.contains(suggestion)) {
                            items.add(suggestion);
                          }
                        });
                      },
                      backgroundColor: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  /// Section Achat Groupé avec paliers de réduction
  Widget _buildGroupPurchaseSection() {
    final price = double.tryParse(_priceController.text) ?? 0;
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _groupPurchaseEnabled 
            ? Colors.green.shade50 
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _groupPurchaseEnabled 
              ? Colors.green.shade200 
              : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // En-tête avec switch
          Row(
            children: [
              Icon(
                Icons.group,
                color: _groupPurchaseEnabled ? Colors.green : Colors.grey.shade600,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Achat Groupé',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Permettre aux clients de se regrouper pour obtenir des réductions',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _groupPurchaseEnabled,
                onChanged: (value) {
                  setState(() {
                    _groupPurchaseEnabled = value;
                    if (value && _groupDiscount2 == null) {
                      // Valeurs par défaut
                      _groupDiscount2 = 5;
                      _groupDiscount5 = 10;
                      _groupDiscount10 = 15;
                    }
                  });
                },
                activeColor: Colors.green,
              ),
            ],
          ),
          
          if (_groupPurchaseEnabled) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),
            
            // Info
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 18, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Les clients verront ces paliers et pourront créer des groupes avec ces réductions.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            // Paliers de réduction
            const Text(
              'Paliers de réduction',
              style: TextStyle(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 12),
            
            // 2 personnes
            _buildDiscountTierRow(
              label: '2 acheteurs',
              icon: Icons.people_outline,
              color: Colors.green,
              discount: _groupDiscount2,
              onChanged: (value) => setState(() => _groupDiscount2 = value),
              price: price,
            ),
            const SizedBox(height: 8),
            
            // 5 personnes
            _buildDiscountTierRow(
              label: '5 acheteurs',
              icon: Icons.groups_outlined,
              color: Colors.blue,
              discount: _groupDiscount5,
              onChanged: (value) => setState(() => _groupDiscount5 = value),
              price: price,
            ),
            const SizedBox(height: 8),
            
            // 10 personnes
            _buildDiscountTierRow(
              label: '10 acheteurs',
              icon: Icons.groups,
              color: Colors.purple,
              discount: _groupDiscount10,
              onChanged: (value) => setState(() => _groupDiscount10 = value),
              price: price,
            ),
            
            const SizedBox(height: 16),
            
            // Option d'acceptation automatique
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Acceptation automatique',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                        Text(
                          'Accepter automatiquement quand le minimum d\'acheteurs est atteint',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _groupAutoAccept,
                    onChanged: (value) => setState(() => _groupAutoAccept = value),
                    activeColor: Colors.green,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Durée du groupe
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.timer, color: Colors.blue.shade700, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Durée du groupe',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Les clients ont ce délai pour rejoindre le groupe',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildDurationChip(6, '6h'),
                      _buildDurationChip(12, '12h'),
                      _buildDurationChip(24, '24h'),
                      _buildDurationChip(48, '2j'),
                      _buildDurationChip(72, '3j'),
                      _buildDurationChip(168, '7j'),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Chip pour sélectionner la durée du groupe
  Widget _buildDurationChip(int hours, String label) {
    final isSelected = _groupDurationHours == hours;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() => _groupDurationHours = hours);
        }
      },
      selectedColor: Colors.blue.shade200,
      backgroundColor: Colors.grey.shade100,
      labelStyle: TextStyle(
        color: isSelected ? Colors.blue.shade900 : Colors.grey.shade700,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  /// Ligne pour un palier de réduction
  Widget _buildDiscountTierRow({
    required String label,
    required IconData icon,
    required Color color,
    required int? discount,
    required Function(int?) onChanged,
    required double price,
  }) {
    final discountedPrice = discount != null ? price * (1 - discount / 100) : price;
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
          const Spacer(),
          // Dropdown pour le pourcentage
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: DropdownButton<int?>(
              value: discount,
              underline: const SizedBox(),
              isDense: true,
              hint: const Text('-'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Désactivé')),
                ...[5, 10, 15, 20, 25, 30, 35, 40, 45, 50].map(
                  (v) => DropdownMenuItem<int>(value: v, child: Text('-$v%')),
                ),
              ],
              onChanged: onChanged,
            ),
          ),
          if (discount != null && price > 0) ...[
            const SizedBox(width: 8),
            Text(
              '= ${discountedPrice.toInt()} F',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 13,
              ),
            ),
          ],
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    widget.product == null
                        ? 'Nouveau Produit'
                        : 'Modifier Produit',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isLoading)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
          ),

          // Form
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'Nom du produit *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Veuillez entrer le nom';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'Description *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Veuillez entrer une description';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  DropdownButtonFormField<String>(
                    value: _selectedCategory,
                    decoration: InputDecoration(
                      labelText: 'Catégorie *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    items: _categories.map<DropdownMenuItem<String>>((
                      category,
                    ) {
                      return DropdownMenuItem<String>(
                        value: category['id'] as String?,
                        child: Text(category['name'] as String? ?? ''),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedCategory = value;
                        _selectedSubcategory = null;
                        _subcategories = [];
                      });
                      if (value != null) {
                        _loadSubcategories(value);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // Sous-catégorie (si disponible)
                  if (_subcategories.isNotEmpty) ...[
                    DropdownButtonFormField<String>(
                      value: _selectedSubcategory,
                      decoration: InputDecoration(
                        labelText: 'Sous-catégorie',
                        hintText: 'Sélectionnez une sous-catégorie',
                        prefixIcon: const Icon(Icons.subdirectory_arrow_right),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _subcategories.map<DropdownMenuItem<String>>((
                        subcategory,
                      ) {
                        return DropdownMenuItem<String>(
                          value: subcategory['id'] as String?,
                          child: Text(subcategory['name'] as String? ?? ''),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() => _selectedSubcategory = value);
                      },
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Sélection de la boutique (OBLIGATOIRE)
                  if (_shops.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade200),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.hourglass_empty,
                            color: Colors.orange.shade700,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Aucune boutique active',
                            style: TextStyle(
                              color: Colors.orange.shade700,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Votre boutique doit être activée par un administrateur avant de pouvoir ajouter des produits.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.orange.shade600,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.pop(context);
                              context.push('/vendor/shops');
                            },
                            icon: const Icon(Icons.store),
                            label: const Text('Voir mes boutiques'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.orange.shade700,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      value: _selectedShopId,
                      decoration: InputDecoration(
                        labelText: 'Boutique *',
                        prefixIcon: const Icon(Icons.store),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _shops.map<DropdownMenuItem<String>>((shop) {
                        return DropdownMenuItem<String>(
                          value: shop['id'] as String?,
                          child: Text(shop['name'] as String? ?? ''),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() => _selectedShopId = value);
                      },
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Veuillez sélectionner une boutique';
                        }
                        return null;
                      },
                    ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _priceController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Prix (FCFA) *',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Requis';
                            }
                            if (double.tryParse(value) == null) {
                              return 'Invalide';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _stockController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Stock *',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Requis';
                            }
                            if (int.tryParse(value) == null) {
                              return 'Invalide';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Section Variantes (optionnel - selon la catégorie)
                  Builder(
                    builder: (context) {
                      final variantInfo = _categoryVariantInfo;
                      final showColors = variantInfo['showColors'] as bool;
                      final showSizes = variantInfo['showSizes'] as bool;
                      final showShoesSizes =
                          variantInfo['showShoesSizes'] as bool;
                      final hint = variantInfo['hint'] as String;

                      // Si aucune variante n'est disponible
                      if (!showColors && !showSizes && !showShoesSizes) {
                        if (_selectedCategory == null) {
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.blue.shade200),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: Colors.blue.shade700,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    hint,
                                    style: TextStyle(
                                      color: Colors.blue.shade700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        // Catégorie sans variantes (ex: alimentation)
                        return const SizedBox.shrink();
                      }

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.tune,
                                  color: Colors.grey.shade600,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Variantes (optionnel)',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              hint,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Couleurs
                            if (showColors)
                              _buildVariantSection(
                                label: 'Couleurs',
                                icon: Icons.color_lens,
                                items: _colors,
                                controller: _colorController,
                                onAdd: () {
                                  if (_colorController.text.trim().isNotEmpty) {
                                    setState(() {
                                      _colors.add(_colorController.text.trim());
                                      _colorController.clear();
                                    });
                                  }
                                },
                                onRemove: (item) {
                                  setState(() => _colors.remove(item));
                                },
                                suggestions: [
                                  'Rouge',
                                  'Bleu',
                                  'Vert',
                                  'Noir',
                                  'Blanc',
                                  'Jaune',
                                  'Rose',
                                  'Orange',
                                  'Violet',
                                  'Gris',
                                  'Marron',
                                  'Beige',
                                ],
                              ),

                            // Tailles (vêtements)
                            if (showSizes) ...[
                              const SizedBox(height: 16),
                              _buildVariantSection(
                                label: 'Tailles',
                                icon: Icons.straighten,
                                items: _sizes,
                                controller: _sizeController,
                                onAdd: () {
                                  if (_sizeController.text.trim().isNotEmpty) {
                                    setState(() {
                                      _sizes.add(_sizeController.text.trim());
                                      _sizeController.clear();
                                    });
                                  }
                                },
                                onRemove: (item) {
                                  setState(() => _sizes.remove(item));
                                },
                                suggestions: [
                                  'XS',
                                  'S',
                                  'M',
                                  'L',
                                  'XL',
                                  'XXL',
                                  'XXXL',
                                ],
                              ),
                            ],

                            // Pointures (chaussures)
                            if (showShoesSizes) ...[
                              const SizedBox(height: 16),
                              _buildVariantSection(
                                label: 'Pointures',
                                icon: Icons.directions_walk,
                                items: _shoesSizes,
                                controller: _shoesSizeController,
                                onAdd: () {
                                  if (_shoesSizeController.text
                                      .trim()
                                      .isNotEmpty) {
                                    setState(() {
                                      _shoesSizes.add(
                                        _shoesSizeController.text.trim(),
                                      );
                                      _shoesSizeController.clear();
                                    });
                                  }
                                },
                                onRemove: (item) {
                                  setState(() => _shoesSizes.remove(item));
                                },
                                suggestions: [
                                  '36',
                                  '37',
                                  '38',
                                  '39',
                                  '40',
                                  '41',
                                  '42',
                                  '43',
                                  '44',
                                  '45',
                                  '46',
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // Section Achat Groupé
                  _buildGroupPurchaseSection(),
                  const SizedBox(height: 24),

                  // Images
                  const Text(
                    'Images',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),

                  if (_existingImageUrls.isNotEmpty || _images.isNotEmpty)
                    SizedBox(
                      height: 100,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ..._existingImageUrls.map(
                            (url) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      url,
                                      width: 100,
                                      height: 100,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 20),
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.red,
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(24, 24),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _existingImageUrls.remove(url);
                                        });
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ..._images.map(
                            (file) => Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.file(
                                      file,
                                      width: 100,
                                      height: 100,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: IconButton(
                                      icon: const Icon(Icons.close, size: 20),
                                      style: IconButton.styleFrom(
                                        backgroundColor: Colors.red,
                                        foregroundColor: Colors.white,
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(24, 24),
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          _images.remove(file);
                                        });
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),

                  OutlinedButton.icon(
                    onPressed: _pickImages,
                    icon: const Icon(Icons.add_photo_alternate),
                    label: const Text('Ajouter des images'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _saveProduct,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF6A11CB),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        widget.product == null ? 'Créer' : 'Enregistrer',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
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
}
