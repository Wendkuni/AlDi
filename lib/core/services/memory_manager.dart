import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Service de gestion de la mémoire et du cache
/// Optimise la consommation mémoire de l'application
class MemoryManager {
  static final MemoryManager _instance = MemoryManager._internal();
  factory MemoryManager() => _instance;
  MemoryManager._internal();

  /// Cache manager personnalisé avec des limites raisonnables
  static final CacheManager imageCacheManager = CacheManager(
    Config(
      'yiika_image_cache',
      stalePeriod: const Duration(days: 7), // Images valides 7 jours
      maxNrOfCacheObjects: 200, // Max 200 images en cache disque
      repo: JsonCacheInfoRepository(databaseName: 'yiika_image_cache'),
      fileService: HttpFileService(),
    ),
  );

  /// Nettoyer le cache d'images en mémoire
  Future<void> clearImageMemoryCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    debugPrint('🧹 Cache mémoire images nettoyé');
  }

  /// Nettoyer le cache disque des images
  Future<void> clearImageDiskCache() async {
    await imageCacheManager.emptyCache();
    await DefaultCacheManager().emptyCache();
    debugPrint('🧹 Cache disque images nettoyé');
  }

  /// Nettoyer tout le cache
  Future<void> clearAllCache() async {
    await clearImageMemoryCache();
    await clearImageDiskCache();
    debugPrint('🧹 Tout le cache nettoyé');
  }

  /// Obtenir la taille du cache (approximative)
  Future<int> getCacheSize() async {
    try {
      // Approximation: nombre d'objets en cache * taille moyenne estimée
      final cacheInfo = await imageCacheManager.store.getAll();
      int totalSize = 0;
      for (final info in cacheInfo) {
        totalSize += (info.length ?? 0).toInt();
      }
      return totalSize;
    } catch (e) {
      debugPrint('Erreur calcul taille cache: $e');
      return 0;
    }
  }

  /// Formater la taille en string lisible
  String formatCacheSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// Configurer les limites de cache d'images Flutter
  void configureImageCache({int maxImages = 100, int maxSizeBytes = 50 * 1024 * 1024}) {
    PaintingBinding.instance.imageCache.maximumSize = maxImages;
    PaintingBinding.instance.imageCache.maximumSizeBytes = maxSizeBytes;
    debugPrint('📦 Cache images configuré: max $maxImages images, ${formatCacheSize(maxSizeBytes)}');
  }

  /// Précharger des images en arrière-plan
  Future<void> precacheImages(BuildContext context, List<String> imageUrls) async {
    for (final url in imageUrls.take(10)) { // Limiter à 10 images
      try {
        await precacheImage(
          CachedNetworkImageProvider(
            url,
            cacheManager: imageCacheManager,
          ),
          context,
        );
      } catch (e) {
        // Ignorer les erreurs de préchargement
      }
    }
  }

  /// Nettoyer automatiquement si la mémoire est basse
  void setupMemoryPressureHandler() {
    // Flutter appelle cette méthode quand la mémoire est basse
    WidgetsBinding.instance.addObserver(_MemoryObserver(this));
  }
}

class _MemoryObserver extends WidgetsBindingObserver {
  final MemoryManager _manager;

  _MemoryObserver(this._manager);

  @override
  void didHaveMemoryPressure() {
    debugPrint('⚠️ Pression mémoire détectée - Nettoyage du cache');
    _manager.clearImageMemoryCache();
  }
}

/// Extension pour faciliter le nettoyage du cache depuis n'importe où
extension MemoryManagerExtension on BuildContext {
  /// Nettoyer le cache d'images
  Future<void> clearImageCache() async {
    await MemoryManager().clearImageMemoryCache();
  }
}
