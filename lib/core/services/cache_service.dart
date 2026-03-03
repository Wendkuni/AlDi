import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Service de cache local pour améliorer les performances
/// Stocke les données fréquemment utilisées pour un accès rapide
class CacheService {
  static final CacheService _instance = CacheService._internal();
  factory CacheService() => _instance;
  CacheService._internal();

  static const String _cacheBoxName = 'app_cache';
  static const String _timestampBoxName = 'cache_timestamps';
  
  // Durées de cache par type de données
  static const Duration categoriesCacheDuration = Duration(hours: 24);
  static const Duration productsCacheDuration = Duration(minutes: 30);
  static const Duration shopsCacheDuration = Duration(hours: 1);
  static const Duration userDataCacheDuration = Duration(minutes: 15);
  
  Box? _cacheBox;
  Box? _timestampBox;

  /// Initialiser le service de cache
  Future<void> init() async {
    try {
      await Hive.initFlutter();
      _cacheBox = await Hive.openBox(_cacheBoxName);
      _timestampBox = await Hive.openBox(_timestampBoxName);
      debugPrint('✅ CacheService initialisé');
    } catch (e) {
      debugPrint('❌ Erreur initialisation cache: $e');
    }
  }

  /// Sauvegarder des données dans le cache
  Future<void> put(String key, dynamic data, {Duration? expiry}) async {
    try {
      if (_cacheBox == null) return;
      
      final jsonData = jsonEncode(data);
      await _cacheBox!.put(key, jsonData);
      
      // Enregistrer le timestamp
      if (_timestampBox != null) {
        await _timestampBox!.put(key, DateTime.now().millisecondsSinceEpoch);
        if (expiry != null) {
          await _timestampBox!.put('${key}_expiry', expiry.inMilliseconds);
        }
      }
    } catch (e) {
      debugPrint('Erreur sauvegarde cache: $e');
    }
  }

  /// Récupérer des données du cache
  T? get<T>(String key, {Duration? maxAge}) {
    try {
      if (_cacheBox == null) return null;
      
      final jsonData = _cacheBox!.get(key);
      if (jsonData == null) return null;
      
      // Vérifier l'expiration
      if (maxAge != null && _timestampBox != null) {
        final timestamp = _timestampBox!.get(key) as int?;
        if (timestamp != null) {
          final cachedAt = DateTime.fromMillisecondsSinceEpoch(timestamp);
          if (DateTime.now().difference(cachedAt) > maxAge) {
            // Cache expiré
            return null;
          }
        }
      }
      
      return jsonDecode(jsonData) as T;
    } catch (e) {
      debugPrint('Erreur lecture cache: $e');
      return null;
    }
  }

  /// Vérifier si une clé existe et n'est pas expirée
  bool isValid(String key, {Duration? maxAge}) {
    try {
      if (_cacheBox == null || !_cacheBox!.containsKey(key)) return false;
      
      if (maxAge != null && _timestampBox != null) {
        final timestamp = _timestampBox!.get(key) as int?;
        if (timestamp != null) {
          final cachedAt = DateTime.fromMillisecondsSinceEpoch(timestamp);
          return DateTime.now().difference(cachedAt) <= maxAge;
        }
      }
      
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Supprimer une entrée du cache
  Future<void> remove(String key) async {
    try {
      await _cacheBox?.delete(key);
      await _timestampBox?.delete(key);
      await _timestampBox?.delete('${key}_expiry');
    } catch (e) {
      debugPrint('Erreur suppression cache: $e');
    }
  }

  /// Vider tout le cache
  Future<void> clear() async {
    try {
      await _cacheBox?.clear();
      await _timestampBox?.clear();
      debugPrint('Cache vidé');
    } catch (e) {
      debugPrint('Erreur vidage cache: $e');
    }
  }

  /// Vider le cache expiré
  Future<void> clearExpired() async {
    try {
      if (_cacheBox == null || _timestampBox == null) return;
      
      final keysToDelete = <String>[];
      
      for (var key in _cacheBox!.keys) {
        final timestamp = _timestampBox!.get(key) as int?;
        final expiryMs = _timestampBox!.get('${key}_expiry') as int?;
        
        if (timestamp != null && expiryMs != null) {
          final cachedAt = DateTime.fromMillisecondsSinceEpoch(timestamp);
          final expiry = Duration(milliseconds: expiryMs);
          
          if (DateTime.now().difference(cachedAt) > expiry) {
            keysToDelete.add(key as String);
          }
        }
      }
      
      for (var key in keysToDelete) {
        await remove(key);
      }
      
      if (keysToDelete.isNotEmpty) {
        debugPrint('${keysToDelete.length} entrées de cache expirées supprimées');
      }
    } catch (e) {
      debugPrint('Erreur nettoyage cache: $e');
    }
  }

  // ========== MÉTHODES SPÉCIFIQUES ==========

  /// Cache des catégories
  Future<void> cacheCategories(List<Map<String, dynamic>> categories) async {
    await put('categories', categories, expiry: categoriesCacheDuration);
  }

  List<Map<String, dynamic>>? getCachedCategories() {
    final data = get<List>('categories', maxAge: categoriesCacheDuration);
    return data?.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Alias pour getCachedCategories
  List<Map<String, dynamic>>? getCategories() => getCachedCategories();

  /// Cache des produits vedettes
  Future<void> cacheFeaturedProducts(List<Map<String, dynamic>> products) async {
    await put('featured_products', products, expiry: productsCacheDuration);
  }

  List<Map<String, dynamic>>? getCachedFeaturedProducts() {
    final data = get<List>('featured_products', maxAge: productsCacheDuration);
    return data?.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Alias pour getCachedFeaturedProducts
  List<Map<String, dynamic>>? getFeaturedProducts() => getCachedFeaturedProducts();

  /// Cache des nouveaux produits
  Future<void> cacheNewProducts(List<Map<String, dynamic>> products) async {
    await put('new_products', products, expiry: productsCacheDuration);
  }

  List<Map<String, dynamic>>? getCachedNewProducts() {
    final data = get<List>('new_products', maxAge: productsCacheDuration);
    return data?.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Alias pour getCachedNewProducts
  List<Map<String, dynamic>>? getNewProducts() => getCachedNewProducts();

  /// Cache d'un produit spécifique
  Future<void> cacheProduct(String productId, Map<String, dynamic> product) async {
    await put('product_$productId', product, expiry: productsCacheDuration);
  }

  Map<String, dynamic>? getCachedProduct(String productId) {
    final data = get<Map>('product_$productId', maxAge: productsCacheDuration);
    return data != null ? Map<String, dynamic>.from(data) : null;
  }

  /// Alias pour getCachedProduct
  Map<String, dynamic>? getProduct(String productId) => getCachedProduct(productId);

  /// Cache des boutiques
  Future<void> cacheShops(List<Map<String, dynamic>> shops) async {
    await put('shops', shops, expiry: shopsCacheDuration);
  }

  List<Map<String, dynamic>>? getCachedShops() {
    final data = get<List>('shops', maxAge: shopsCacheDuration);
    return data?.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Cache d'une boutique spécifique
  Future<void> cacheShop(String shopId, Map<String, dynamic> shop) async {
    await put('shop_$shopId', shop, expiry: shopsCacheDuration);
  }

  Map<String, dynamic>? getCachedShop(String shopId) {
    final data = get<Map>('shop_$shopId', maxAge: shopsCacheDuration);
    return data != null ? Map<String, dynamic>.from(data) : null;
  }

  /// Cache des données utilisateur
  Future<void> cacheUserData(String userId, Map<String, dynamic> userData) async {
    await put('user_$userId', userData, expiry: userDataCacheDuration);
  }

  Map<String, dynamic>? getCachedUserData(String userId) {
    final data = get<Map>('user_$userId', maxAge: userDataCacheDuration);
    return data != null ? Map<String, dynamic>.from(data) : null;
  }
}
