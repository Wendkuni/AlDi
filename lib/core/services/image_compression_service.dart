import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'connectivity_service.dart';

/// Service de compression d'images style WhatsApp
/// Compression agressive tout en maintenant une qualité visuelle acceptable
class ImageCompressionService {
  static final ImageCompressionService _instance = ImageCompressionService._();
  factory ImageCompressionService() => _instance;
  ImageCompressionService._();

  final _supabase = Supabase.instance.client;
  final _connectivity = ConnectivityService();

  // ============================================
  // CONFIGURATION STYLE WHATSAPP
  // ============================================
  
  /// Taille maximale en pixels (WhatsApp utilise ~1600px)
  static const int maxDimension = 1600;
  
  /// Taille cible en Ko selon la connexion
  static const int targetSizeGoodConnection = 200; // Ko
  static const int targetSizePoorConnection = 80;  // Ko
  
  /// Qualités de compression
  static const int qualityHigh = 80;
  static const int qualityMedium = 60;
  static const int qualityLow = 40;
  static const int qualityVeryLow = 25;
  
  /// Taille minimale acceptable (en dessous = pas de compression)
  static const int minSizeToCompress = 50 * 1024; // 50 Ko

  // ============================================
  // MÉTHODES PRINCIPALES
  // ============================================

  /// Compresse une image depuis un fichier
  /// Retourne les bytes compressés ou null en cas d'erreur
  Future<Uint8List?> compressFile(File file, {
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      return await compressBytes(
        bytes,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        quality: quality,
        targetSizeKB: targetSizeKB,
      );
    } catch (e) {
      debugPrint('❌ Erreur compression fichier: $e');
      return null;
    }
  }

  /// Compresse une image depuis XFile (ImagePicker)
  Future<Uint8List?> compressXFile(XFile xFile, {
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    try {
      final bytes = await xFile.readAsBytes();
      return await compressBytes(
        bytes,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        quality: quality,
        targetSizeKB: targetSizeKB,
      );
    } catch (e) {
      debugPrint('❌ Erreur compression XFile: $e');
      return null;
    }
  }

  /// Compresse des bytes d'image (méthode principale)
  /// Utilise une compression progressive pour atteindre la taille cible
  Future<Uint8List?> compressBytes(
    Uint8List bytes, {
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    try {
      final originalSize = bytes.length;
      
      // Si l'image est déjà petite, ne pas compresser
      if (originalSize < minSizeToCompress) {
        debugPrint('📷 Image déjà petite (${_formatSize(originalSize)}), pas de compression');
        return bytes;
      }

      // Déterminer les paramètres selon la connexion
      final connectionQuality = _connectivity.currentQuality;
      final adaptiveTargetKB = targetSizeKB ?? _getTargetSize(connectionQuality);
      final adaptiveQuality = quality ?? _getInitialQuality(connectionQuality);
      
      final effectiveMaxWidth = maxWidth ?? maxDimension;
      final effectiveMaxHeight = maxHeight ?? maxDimension;

      debugPrint('📷 Compression WhatsApp:');
      debugPrint('   Original: ${_formatSize(originalSize)}');
      debugPrint('   Cible: ${adaptiveTargetKB}Ko, Qualité initiale: $adaptiveQuality%');

      // Compression progressive jusqu'à atteindre la taille cible
      Uint8List? result = await _compressProgressive(
        bytes,
        maxWidth: effectiveMaxWidth,
        maxHeight: effectiveMaxHeight,
        initialQuality: adaptiveQuality,
        targetSizeKB: adaptiveTargetKB,
      );

      if (result != null) {
        final compressionRatio = (1 - result.length / originalSize) * 100;
        debugPrint('   Final: ${_formatSize(result.length)} (-${compressionRatio.toStringAsFixed(1)}%)');
      }

      return result;
    } catch (e) {
      debugPrint('❌ Erreur compression bytes: $e');
      return null;
    }
  }

  /// Compression progressive style WhatsApp
  /// Réduit la qualité par paliers jusqu'à atteindre la taille cible
  Future<Uint8List?> _compressProgressive(
    Uint8List bytes, {
    required int maxWidth,
    required int maxHeight,
    required int initialQuality,
    required int targetSizeKB,
  }) async {
    final targetSizeBytes = targetSizeKB * 1024;
    Uint8List? result;
    
    // Essayer plusieurs niveaux de qualité
    final qualityLevels = [
      initialQuality,
      (initialQuality * 0.75).toInt(),
      (initialQuality * 0.5).toInt(),
      qualityLow,
      qualityVeryLow,
    ].where((q) => q >= qualityVeryLow).toSet().toList()..sort((a, b) => b.compareTo(a));

    for (final quality in qualityLevels) {
      result = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: maxWidth,
        minHeight: maxHeight,
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false, // Supprimer les métadonnées (comme WhatsApp)
      );

      if (result.length <= targetSizeBytes) {
        debugPrint('   ✓ Qualité $quality% = ${_formatSize(result.length)}');
        return result;
      }
      
      debugPrint('   → Qualité $quality% = ${_formatSize(result.length)} (trop grand)');
    }

    // Si toujours trop grand, réduire les dimensions
    if (result != null && result.length > targetSizeBytes) {
      debugPrint('   → Réduction dimensions supplémentaire...');
      
      final reducedWidth = (maxWidth * 0.7).toInt();
      final reducedHeight = (maxHeight * 0.7).toInt();
      
      result = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: reducedWidth,
        minHeight: reducedHeight,
        quality: qualityVeryLow,
        format: CompressFormat.jpeg,
        keepExif: false,
      );
      
      debugPrint('   ✓ Dimensions réduites: ${_formatSize(result.length)}');
    }

    return result;
  }

  // ============================================
  // UPLOAD VERS SUPABASE AVEC COMPRESSION
  // ============================================

  /// Sélectionne, compresse et upload une image
  Future<String?> pickCompressAndUpload({
    required String bucket,
    required String path,
    ImageSource source = ImageSource.gallery,
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: source,
        maxWidth: 2000, // Pré-limite de ImagePicker
        maxHeight: 2000,
      );

      if (picked == null) return null;

      // Compresser
      final compressed = await compressXFile(
        picked,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        quality: quality,
        targetSizeKB: targetSizeKB,
      );

      if (compressed == null) {
        debugPrint('❌ Échec compression');
        return null;
      }

      // Upload
      return await uploadBytes(
        bytes: compressed,
        bucket: bucket,
        path: path,
      );
    } catch (e) {
      debugPrint('❌ Erreur pick/compress/upload: $e');
      return null;
    }
  }

  /// Upload des bytes vers Supabase Storage
  Future<String?> uploadBytes({
    required Uint8List bytes,
    required String bucket,
    required String path,
    String contentType = 'image/jpeg',
  }) async {
    try {
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.jpg';
      final fullPath = '$path/$fileName';

      await _supabase.storage.from(bucket).uploadBinary(
        fullPath,
        bytes,
        fileOptions: FileOptions(
          contentType: contentType,
          upsert: true,
        ),
      );

      final url = _supabase.storage.from(bucket).getPublicUrl(fullPath);
      debugPrint('✅ Upload réussi: $url');
      return url;
    } catch (e) {
      debugPrint('❌ Erreur upload: $e');
      return null;
    }
  }

  /// Sélectionne et compresse plusieurs images
  Future<List<Uint8List>> pickAndCompressMultiple({
    int maxImages = 5,
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    final results = <Uint8List>[];
    
    try {
      final picker = ImagePicker();
      final List<XFile> picked = await picker.pickMultiImage(
        maxWidth: 2000,
        maxHeight: 2000,
        limit: maxImages,
      );

      for (final xFile in picked) {
        final compressed = await compressXFile(
          xFile,
          maxWidth: maxWidth,
          maxHeight: maxHeight,
          quality: quality,
          targetSizeKB: targetSizeKB,
        );
        
        if (compressed != null) {
          results.add(compressed);
        }
      }
    } catch (e) {
      debugPrint('❌ Erreur sélection multiple: $e');
    }

    return results;
  }

  /// Upload multiple images compressées
  Future<List<String>> uploadMultipleImages({
    required List<Uint8List> images,
    required String bucket,
    required String path,
  }) async {
    final urls = <String>[];
    
    for (int i = 0; i < images.length; i++) {
      final url = await uploadBytes(
        bytes: images[i],
        bucket: bucket,
        path: '$path/img_$i',
      );
      if (url != null) {
        urls.add(url);
      }
    }

    return urls;
  }

  // ============================================
  // COMPRESSION POUR MESSAGES (CHAT)
  // ============================================

  /// Compression optimisée pour les messages de chat (très agressive)
  Future<Uint8List?> compressForChat(Uint8List bytes) async {
    return compressBytes(
      bytes,
      maxWidth: 1200, // Plus petit pour le chat
      maxHeight: 1200,
      quality: qualityMedium,
      targetSizeKB: 100, // Max 100Ko pour les messages
    );
  }

  /// Compression pour les photos de profil (miniature)
  Future<Uint8List?> compressForProfile(Uint8List bytes) async {
    return compressBytes(
      bytes,
      maxWidth: 500,
      maxHeight: 500,
      quality: qualityMedium,
      targetSizeKB: 50, // Max 50Ko pour les profils
    );
  }

  /// Compression pour les produits (meilleure qualité)
  Future<Uint8List?> compressForProduct(Uint8List bytes) async {
    return compressBytes(
      bytes,
      maxWidth: maxDimension,
      maxHeight: maxDimension,
      quality: qualityHigh,
      targetSizeKB: targetSizeGoodConnection, // 200Ko
    );
  }

  // ============================================
  // UTILITAIRES
  // ============================================

  /// Obtenir la taille cible selon la connexion
  int _getTargetSize(ConnectionQuality quality) {
    switch (quality) {
      case ConnectionQuality.none:
      case ConnectionQuality.poor:
        return targetSizePoorConnection; // 80Ko
      case ConnectionQuality.moderate:
        return 120; // 120Ko
      case ConnectionQuality.good:
        return targetSizeGoodConnection; // 200Ko
    }
  }

  /// Obtenir la qualité initiale selon la connexion
  int _getInitialQuality(ConnectionQuality quality) {
    switch (quality) {
      case ConnectionQuality.none:
      case ConnectionQuality.poor:
        return qualityLow; // 40%
      case ConnectionQuality.moderate:
        return qualityMedium; // 60%
      case ConnectionQuality.good:
        return qualityHigh; // 80%
    }
  }

  /// Formater la taille en Ko/Mo
  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} Mo';
  }

  /// Obtenir les infos de compression d'une image
  Future<Map<String, dynamic>> getImageInfo(Uint8List bytes) async {
    return {
      'size_bytes': bytes.length,
      'size_formatted': _formatSize(bytes.length),
      'needs_compression': bytes.length > minSizeToCompress,
      'target_size_kb': _getTargetSize(_connectivity.currentQuality),
    };
  }

  /// Estimer le temps d'upload selon la taille et la connexion
  Duration estimateUploadTime(int sizeBytes) {
    final quality = _connectivity.currentQuality;
    
    // Vitesses estimées en Ko/s
    final speedKBps = switch (quality) {
      ConnectionQuality.none => 0,
      ConnectionQuality.poor => 20,    // ~20 Ko/s
      ConnectionQuality.moderate => 100, // ~100 Ko/s
      ConnectionQuality.good => 500,    // ~500 Ko/s
    };
    
    if (speedKBps == 0) return Duration.zero;
    
    final sizeKB = sizeBytes / 1024;
    final seconds = sizeKB / speedKBps;
    
    return Duration(seconds: seconds.ceil());
  }
}

// ============================================
// EXTENSION POUR FACILITER L'UTILISATION
// ============================================

extension XFileCompression on XFile {
  /// Compresse cette image avec les paramètres par défaut
  Future<Uint8List?> compress({
    int? maxWidth,
    int? maxHeight,
    int? quality,
    int? targetSizeKB,
  }) async {
    return ImageCompressionService().compressXFile(
      this,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      quality: quality,
      targetSizeKB: targetSizeKB,
    );
  }

  /// Compresse pour le chat
  Future<Uint8List?> compressForChat() async {
    final bytes = await readAsBytes();
    return ImageCompressionService().compressForChat(bytes);
  }

  /// Compresse pour le profil
  Future<Uint8List?> compressForProfile() async {
    final bytes = await readAsBytes();
    return ImageCompressionService().compressForProfile(bytes);
  }

  /// Compresse pour un produit
  Future<Uint8List?> compressForProduct() async {
    final bytes = await readAsBytes();
    return ImageCompressionService().compressForProduct(bytes);
  }
}
