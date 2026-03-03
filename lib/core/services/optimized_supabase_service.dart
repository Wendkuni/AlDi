import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'connectivity_service.dart';
import 'cache_service.dart';

/// Service pour les requêtes Supabase optimisées
/// Gère les timeouts adaptatifs, la mise en cache et les retries
class OptimizedSupabaseService {
  static final OptimizedSupabaseService _instance = OptimizedSupabaseService._();
  factory OptimizedSupabaseService() => _instance;
  OptimizedSupabaseService._();
  
  final _supabase = Supabase.instance.client;
  final _cacheService = CacheService();
  final _connectivityService = ConnectivityService();
  
  /// Exécute une requête avec timeout adaptatif et retry automatique
  Future<T> executeWithRetry<T>({
    required Future<T> Function() request,
    String? cacheKey,
    Duration? cacheDuration,
    int maxRetries = 2,
    T? fallbackValue,
  }) async {
    final quality = _connectivityService.currentQuality;
    final timeout = quality.timeout;
    
    // Si hors ligne et qu'on a un fallback, le retourner
    if (quality == ConnectionQuality.none) {
      if (fallbackValue != null) return fallbackValue;
      throw Exception('Pas de connexion internet');
    }
    
    // Essayer avec retry
    int attempt = 0;
    Exception? lastError;
    
    while (attempt < maxRetries) {
      try {
        final result = await request().timeout(
          timeout,
          onTimeout: () {
            throw TimeoutException('Requête trop lente', timeout);
          },
        );
        
        // Mettre en cache si clé fournie
        if (cacheKey != null && result != null) {
          _cacheService.put(
            cacheKey,
            result,
            expiry: cacheDuration ?? const Duration(minutes: 10),
          );
        }
        
        return result;
      } on TimeoutException catch (e) {
        lastError = e;
        attempt++;
        debugPrint('⏱️ Timeout tentative $attempt/$maxRetries');
        
        // Attendre un peu avant de réessayer
        await Future.delayed(Duration(milliseconds: 500 * attempt));
      } catch (e) {
        lastError = e as Exception;
        attempt++;
        debugPrint('❌ Erreur tentative $attempt/$maxRetries: $e');
        
        await Future.delayed(Duration(milliseconds: 300 * attempt));
      }
    }
    
    // Retourner la valeur de fallback si disponible
    if (fallbackValue != null) return fallbackValue;
    throw lastError ?? Exception('Échec de la requête');
  }
  
  /// Récupère des données avec cache-first strategy
  /// Retourne le cache immédiatement, puis met à jour en arrière-plan
  Future<List<Map<String, dynamic>>> fetchWithCacheFirst({
    required String table,
    required String cacheKey,
    String? select,
    Map<String, dynamic>? filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
    Duration cacheDuration = const Duration(minutes: 10),
  }) async {
    // 1. Vérifier le cache d'abord
    final cached = _cacheService.get<List<dynamic>>(cacheKey, maxAge: cacheDuration);
    final cachedMaps = cached?.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    
    // Si hors ligne, retourner le cache ou liste vide
    if (!_connectivityService.isConnected) {
      debugPrint('📦 Offline - retourne cache: ${cachedMaps?.length ?? 0} items');
      return cachedMaps ?? [];
    }
    
    // 2. Si cache valide, lancer le refresh en background et retourner le cache
    if (cachedMaps != null) {
      _refreshInBackground(
        table: table,
        cacheKey: cacheKey,
        select: select,
        filters: filters,
        orderBy: orderBy,
        ascending: ascending,
        limit: limit,
        cacheDuration: cacheDuration,
      );
      debugPrint('📦 Cache-first: retourne ${cachedMaps.length} items');
      return cachedMaps;
    }
    
    // 3. Pas de cache, faire la requête
    return await _fetchFromNetwork(
      table: table,
      cacheKey: cacheKey,
      select: select,
      filters: filters,
      orderBy: orderBy,
      ascending: ascending,
      limit: limit,
      cacheDuration: cacheDuration,
    );
  }
  
  /// Refresh les données en arrière-plan (stale-while-revalidate)
  Future<void> _refreshInBackground({
    required String table,
    required String cacheKey,
    String? select,
    Map<String, dynamic>? filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
    Duration cacheDuration = const Duration(minutes: 10),
  }) async {
    try {
      await _fetchFromNetwork(
        table: table,
        cacheKey: cacheKey,
        select: select,
        filters: filters,
        orderBy: orderBy,
        ascending: ascending,
        limit: limit,
        cacheDuration: cacheDuration,
      );
      debugPrint('🔄 Background refresh terminé pour $cacheKey');
    } catch (e) {
      debugPrint('⚠️ Background refresh échoué: $e');
    }
  }
  
  /// Fetch depuis le réseau avec timeout adaptatif
  Future<List<Map<String, dynamic>>> _fetchFromNetwork({
    required String table,
    required String cacheKey,
    String? select,
    Map<String, dynamic>? filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
    Duration cacheDuration = const Duration(minutes: 10),
  }) async {
    final quality = _connectivityService.currentQuality;
    final timeout = quality.timeout;
    
    // Adapter la limite selon la connexion
    final adaptedLimit = limit != null
        ? (quality == ConnectionQuality.poor ? (limit ~/ 2).clamp(5, limit) : limit)
        : quality.pageSize;
    
    try {
      // Construire la requête
      var query = _supabase.from(table).select(select ?? '*');
      
      // Appliquer les filtres
      if (filters != null) {
        filters.forEach((key, value) {
          if (value is List) {
            query = query.inFilter(key, value);
          } else {
            query = query.eq(key, value);
          }
        });
      }
      
      // Tri et limite - utiliser directement sur la query
      PostgrestTransformBuilder finalQuery;
      if (orderBy != null) {
        finalQuery = query.order(orderBy, ascending: ascending).limit(adaptedLimit);
      } else {
        finalQuery = query.limit(adaptedLimit);
      }
      
      // Exécuter avec timeout
      final result = await finalQuery.timeout(
        timeout,
        onTimeout: () {
          throw TimeoutException('Requête lente');
        },
      );
      
      final data = List<Map<String, dynamic>>.from(result);
      
      // Mettre en cache
      _cacheService.put(cacheKey, data, expiry: cacheDuration);
      debugPrint('🌐 Fetch $table: ${data.length} items (limite: $adaptedLimit)');
      
      return data;
    } catch (e) {
      debugPrint('❌ Erreur fetch $table: $e');
      
      // Retourner le cache si disponible
      final cached = _cacheService.get<List<dynamic>>(cacheKey);
      if (cached != null) {
        final cachedMaps = cached.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        debugPrint('📦 Fallback cache: ${cachedMaps.length} items');
        return cachedMaps;
      }
      
      rethrow;
    }
  }
  
  /// Récupère un seul élément avec cache
  Future<Map<String, dynamic>?> fetchOne({
    required String table,
    required String id,
    String idColumn = 'id',
    String? select,
    Duration cacheDuration = const Duration(minutes: 15),
  }) async {
    final cacheKey = '${table}_$id';
    
    // Vérifier le cache
    final cached = _cacheService.get<Map<String, dynamic>>(cacheKey, maxAge: cacheDuration);
    if (cached != null && !_connectivityService.isConnected) {
      return cached;
    }
    
    try {
      final result = await _supabase
          .from(table)
          .select(select ?? '*')
          .eq(idColumn, id)
          .maybeSingle()
          .timeout(_connectivityService.currentQuality.timeout);
      
      if (result != null) {
        _cacheService.put(cacheKey, result, expiry: cacheDuration);
      }
      
      return result;
    } catch (e) {
      // Fallback au cache
      if (cached != null) return cached;
      rethrow;
    }
  }
  
  /// Précharge des données en arrière-plan
  Future<void> preload({
    required String table,
    required String cacheKey,
    String? select,
    Map<String, dynamic>? filters,
    String? orderBy,
    bool ascending = true,
    int? limit,
    Duration cacheDuration = const Duration(minutes: 30),
  }) async {
    // Ne précharger que si bonne connexion
    if (_connectivityService.currentQuality == ConnectionQuality.good) {
      try {
        await _fetchFromNetwork(
          table: table,
          cacheKey: cacheKey,
          select: select,
          filters: filters,
          orderBy: orderBy,
          ascending: ascending,
          limit: limit,
          cacheDuration: cacheDuration,
        );
        debugPrint('📥 Preload terminé: $cacheKey');
      } catch (e) {
        debugPrint('⚠️ Preload échoué: $e');
      }
    }
  }
  
  /// Invalide un cache spécifique
  void invalidateCache(String cacheKey) {
    _cacheService.remove(cacheKey);
  }
  
  /// Nettoie tous les caches expirés
  Future<void> cleanExpiredCaches() async {
    await _cacheService.clearExpired();
  }
}
