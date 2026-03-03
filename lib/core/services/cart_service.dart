import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Service global pour gérer le panier
/// Supporte le panier local (invité) et synchronisé (connecté)
class CartService extends ChangeNotifier {
  static final CartService _instance = CartService._();
  factory CartService() => _instance;
  CartService._();

  final _supabase = Supabase.instance.client;
  static const String _localCartKey = 'local_cart_items';
  
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _localItems = []; // Panier local pour invités
  int _itemCount = 0;
  bool _isLoading = false;
  bool _justCleared = false; // Flag pour éviter rechargement après vidage
  
  /// Stream controller pour notifier les changements de compteur
  final _countController = StreamController<int>.broadcast();
  
  /// Liste des articles du panier
  List<Map<String, dynamic>> get items => _isLoggedIn ? _items : _localItems;
  
  /// Nombre total d'articles (somme des quantités)
  int get itemCount => _itemCount;
  
  /// Est-ce que le panier est en chargement
  bool get isLoading => _isLoading;
  
  /// Stream pour écouter les changements de compteur
  Stream<int> get countStream => _countController.stream;
  
  /// Est-ce que l'utilisateur est connecté
  bool get _isLoggedIn => _supabase.auth.currentUser != null;
  
  /// Initialiser le service
  Future<void> init() async {
    debugPrint('🛒 CartService.init() - isLoggedIn: $_isLoggedIn');
    await _loadLocalCart();
    if (_isLoggedIn) {
      await loadCart();
    } else {
      _calculateCount();
      _notifyChanges();
    }
    debugPrint('🛒 CartService.init() terminé - itemCount: $_itemCount');
  }
  
  /// Charger le panier local depuis SharedPreferences
  Future<void> _loadLocalCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cartJson = prefs.getString(_localCartKey);
      debugPrint('🛒 _loadLocalCart: cartJson = $cartJson');
      if (cartJson != null) {
        final List<dynamic> decoded = jsonDecode(cartJson);
        _localItems = decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        debugPrint('🛒 Panier local chargé: ${_localItems.length} items');
        for (var item in _localItems) {
          debugPrint('🛒   Local item: ${item['product']?['name']} qty=${item['quantity']}');
        }
      } else {
        debugPrint('🛒 Panier local: VIDE (pas de données sauvegardées)');
      }
    } catch (e) {
      debugPrint('❌ Erreur chargement panier local: $e');
      _localItems = [];
    }
  }
  
  /// Sauvegarder le panier local
  Future<void> _saveLocalCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localCartKey, jsonEncode(_localItems));
    } catch (e) {
      debugPrint('❌ Erreur sauvegarde panier local: $e');
    }
  }
  
  /// Charger le panier depuis Supabase (utilisateur connecté)
  Future<void> loadCart() async {
    // Si le panier vient d'être vidé, ne pas recharger
    if (_justCleared) {
      debugPrint('🛒 CartService.loadCart() ignoré - panier juste vidé');
      _justCleared = false;
      return;
    }
    
    final user = _supabase.auth.currentUser;
    if (user == null) {
      // Mode invité - utiliser le panier local
      await _loadLocalCart();
      _calculateCount();
      _notifyChanges();
      return;
    }
    
    _isLoading = true;
    notifyListeners();
    
    try {
      final response = await _supabase
          .from('cart_items')
          .select('*, product:products(id, name, price, image_urls, stock_quantity, vendor_id)')
          .eq('user_id', user.id);
      
      _items = List<Map<String, dynamic>>.from(response);
      _calculateCount();
      
      debugPrint('🛒 CartService.loadCart(): user=${user.id}');
      debugPrint('🛒 CartService.loadCart(): ${_items.length} items chargés depuis Supabase');
      debugPrint('🛒 CartService.loadCart(): total count = $_itemCount');
      
      // Log détaillé des items
      for (var i = 0; i < _items.length; i++) {
        final item = _items[i];
        final product = item['product'];
        debugPrint('🛒   Item $i: ${product?['name']} (qty: ${item['quantity']})');
      }
    } catch (e) {
      debugPrint('❌ CartService loadCart error: $e');
    } finally {
      _isLoading = false;
      _notifyChanges();
    }
  }
  
  /// Calculer le nombre total d'articles
  void _calculateCount() {
    final currentItems = _isLoggedIn ? _items : _localItems;
    _itemCount = currentItems.fold<int>(
      0,
      (sum, item) => sum + ((item['quantity'] as int?) ?? 0),
    );
  }
  
  /// Notifier tous les listeners
  void _notifyChanges() {
    _countController.add(_itemCount);
    notifyListeners();
  }
  
  /// Ajouter un produit au panier
  Future<bool> addToCart({
    required String productId,
    required Map<String, dynamic> product, // Infos produit pour panier local
    int quantity = 1,
    String? selectedColor,
    String? selectedSize,
    String? selectedShoesSize,
  }) async {
    _justCleared = false; // Reset le flag car on ajoute quelque chose
    
    if (_isLoggedIn) {
      return _addToCartOnline(
        productId: productId,
        quantity: quantity,
        selectedColor: selectedColor,
        selectedSize: selectedSize,
        selectedShoesSize: selectedShoesSize,
      );
    } else {
      return _addToCartLocal(
        productId: productId,
        product: product,
        quantity: quantity,
        selectedColor: selectedColor,
        selectedSize: selectedSize,
        selectedShoesSize: selectedShoesSize,
      );
    }
  }
  
  /// Ajouter au panier local (invité)
  Future<bool> _addToCartLocal({
    required String productId,
    required Map<String, dynamic> product,
    int quantity = 1,
    String? selectedColor,
    String? selectedSize,
    String? selectedShoesSize,
  }) async {
    try {
      // Construire la clé unique pour les variantes
      final variantKey = [
        selectedColor ?? '',
        selectedSize ?? '',
        selectedShoesSize ?? '',
      ].where((v) => v.isNotEmpty).join('-');
      
      // Chercher si le produit existe déjà
      int existingIndex = -1;
      for (int i = 0; i < _localItems.length; i++) {
        final item = _localItems[i];
        if (item['product_id'] == productId) {
          final itemVariantKey = [
            item['selected_color'] ?? '',
            item['selected_size'] ?? '',
            item['selected_shoes_size'] ?? '',
          ].where((v) => v.isNotEmpty).join('-');
          if (itemVariantKey == variantKey) {
            existingIndex = i;
            break;
          }
        }
      }
      
      if (existingIndex >= 0) {
        // Mettre à jour la quantité
        _localItems[existingIndex]['quantity'] = 
            (_localItems[existingIndex]['quantity'] as int) + quantity;
      } else {
        // Ajouter nouveau produit
        _localItems.add({
          'id': 'local_${DateTime.now().millisecondsSinceEpoch}',
          'product_id': productId,
          'quantity': quantity,
          'selected_color': selectedColor,
          'selected_size': selectedSize,
          'selected_shoes_size': selectedShoesSize,
          'product': {
            'id': productId,
            'name': product['name'],
            'price': product['price'],
            'image_urls': product['image_urls'],
            'stock_quantity': product['stock_quantity'] ?? product['stock'],
            'vendor_id': product['vendor_id'],
          },
        });
      }
      
      await _saveLocalCart();
      _calculateCount();
      _notifyChanges();
      
      debugPrint('✅ Panier local: Produit ajouté, count: $_itemCount');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur ajout panier local: $e');
      return false;
    }
  }
  
  /// Ajouter au panier Supabase (connecté)
  Future<bool> _addToCartOnline({
    required String productId,
    int quantity = 1,
    String? selectedColor,
    String? selectedSize,
    String? selectedShoesSize,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return false;
    
    try {
      // Construire la clé unique pour les variantes
      final variantKey = [
        selectedColor ?? '',
        selectedSize ?? '',
        selectedShoesSize ?? '',
      ].where((v) => v.isNotEmpty).join('-');
      
      // Vérifier si le produit avec les mêmes variantes existe déjà
      Map<String, dynamic>? matchingItem;
      for (final item in _items) {
        if (item['product_id'] == productId) {
          final itemVariantKey = [
            item['selected_color'] ?? '',
            item['selected_size'] ?? '',
            item['selected_shoes_size'] ?? '',
          ].where((v) => v.isNotEmpty).join('-');
          if (itemVariantKey == variantKey) {
            matchingItem = item;
            break;
          }
        }
      }
      
      if (matchingItem != null) {
        await _supabase
            .from('cart_items')
            .update({
              'quantity': matchingItem['quantity'] + quantity,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', matchingItem['id']);
      } else {
        await _supabase.from('cart_items').insert({
          'user_id': user.id,
          'product_id': productId,
          'quantity': quantity,
          'selected_color': selectedColor,
          'selected_size': selectedSize,
          'selected_shoes_size': selectedShoesSize,
        });
      }
      
      await loadCart();
      debugPrint('✅ CartService: Produit ajouté, count: $_itemCount');
      return true;
    } catch (e) {
      debugPrint('❌ CartService addToCart error: $e');
      return false;
    }
  }
  
  /// Mettre à jour la quantité d'un article
  Future<bool> updateQuantity(String itemId, int newQuantity) async {
    if (newQuantity < 1) return false;
    
    if (_isLoggedIn) {
      try {
        await _supabase
            .from('cart_items')
            .update({
              'quantity': newQuantity,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('id', itemId);
        await loadCart();
        return true;
      } catch (e) {
        debugPrint('❌ CartService updateQuantity error: $e');
        return false;
      }
    } else {
      // Panier local
      final index = _localItems.indexWhere((item) => item['id'] == itemId);
      if (index >= 0) {
        _localItems[index]['quantity'] = newQuantity;
        await _saveLocalCart();
        _calculateCount();
        _notifyChanges();
        return true;
      }
      return false;
    }
  }
  
  /// Supprimer un article du panier
  Future<bool> removeItem(String itemId) async {
    if (_isLoggedIn) {
      try {
        await _supabase.from('cart_items').delete().eq('id', itemId);
        await loadCart();
        return true;
      } catch (e) {
        debugPrint('❌ CartService removeItem error: $e');
        return false;
      }
    } else {
      // Panier local
      _localItems.removeWhere((item) => item['id'] == itemId);
      await _saveLocalCart();
      _calculateCount();
      _notifyChanges();
      return true;
    }
  }
  
  /// Vider tout le panier
  Future<bool> clearCart() async {
    debugPrint('🗑️ CartService.clearCart() appelé - isLoggedIn: $_isLoggedIn');
    
    if (_isLoggedIn) {
      final user = _supabase.auth.currentUser;
      if (user == null) {
        debugPrint('🗑️ clearCart: Pas d\'utilisateur connecté!');
        return false;
      }
      
      try {
        debugPrint('🗑️ clearCart: Suppression pour user_id=${user.id}');
        
        // D'abord compter combien il y en a
        final countBefore = await _supabase
            .from('cart_items')
            .select('id')
            .eq('user_id', user.id);
        debugPrint('🗑️ clearCart: ${countBefore.length} items AVANT suppression');
        
        // Supprimer
        await _supabase
            .from('cart_items')
            .delete()
            .eq('user_id', user.id);
        
        // Vérifier qu'ils sont bien supprimés
        final countAfter = await _supabase
            .from('cart_items')
            .select('id')
            .eq('user_id', user.id);
        debugPrint('🗑️ clearCart: ${countAfter.length} items APRÈS suppression');
        
        if (countAfter.isNotEmpty) {
          debugPrint('❌ clearCart: ERREUR - Les items n\'ont pas été supprimés!');
        }
        
        _items = [];
      } catch (e) {
        debugPrint('❌ CartService clearCart error: $e');
        return false;
      }
    }
    
    // Vider aussi le panier local
    _localItems = [];
    await _saveLocalCart();
    _itemCount = 0;
    _justCleared = true; // Marquer que le panier vient d'être vidé
    _notifyChanges();
    debugPrint('✅ Panier vidé - itemCount: $_itemCount');
    return true;
  }
  
  /// Transférer le panier local vers le compte connecté
  Future<void> transferLocalCartToAccount() async {
    final user = _supabase.auth.currentUser;
    if (user == null || _localItems.isEmpty) return;
    
    debugPrint('🔄 Transfert panier local vers compte...');
    
    try {
      for (final item in _localItems) {
        await _supabase.from('cart_items').insert({
          'user_id': user.id,
          'product_id': item['product_id'],
          'quantity': item['quantity'],
          'selected_color': item['selected_color'],
          'selected_size': item['selected_size'],
          'selected_shoes_size': item['selected_shoes_size'],
        });
      }
      
      // Vider le panier local après transfert
      _localItems = [];
      await _saveLocalCart();
      
      // Recharger le panier depuis Supabase
      await loadCart();
      
      debugPrint('✅ Panier local transféré avec succès');
    } catch (e) {
      debugPrint('❌ Erreur transfert panier: $e');
    }
  }
  
  /// Calculer le sous-total
  double get subtotal {
    final currentItems = _isLoggedIn ? _items : _localItems;
    return currentItems.fold<double>(
      0,
      (sum, item) {
        final product = item['product'];
        if (product == null) return sum;
        final price = (product['price'] as num?)?.toDouble() ?? 0;
        final quantity = (item['quantity'] as int?) ?? 0;
        return sum + (price * quantity);
      },
    );
  }
  
  /// Réinitialiser après déconnexion
  void reset() {
    _items = [];
    _itemCount = 0;
    _notifyChanges();
  }
  
  /// Vider le panier local uniquement
  Future<void> clearLocalCart() async {
    debugPrint('🗑️ clearLocalCart() appelé');
    _localItems = [];
    
    // Supprimer complètement la clé des SharedPreferences
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_localCartKey);
      debugPrint('🗑️ Clé $_localCartKey supprimée des SharedPreferences');
    } catch (e) {
      debugPrint('❌ Erreur suppression panier local: $e');
    }
    
    if (!_isLoggedIn) {
      _itemCount = 0;
      _notifyChanges();
    }
    debugPrint('✅ Panier local vidé');
  }
  
  /// Libérer les ressources
  @override
  void dispose() {
    _countController.close();
    super.dispose();
  }
}
