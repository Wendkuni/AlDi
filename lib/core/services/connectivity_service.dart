import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

// Import conditionnel pour Socket (non disponible sur web)
import 'connectivity_io.dart' if (dart.library.html) 'connectivity_web.dart' as platform;

/// Types de qualité de connexion
enum ConnectionQuality {
  none,      // Pas de connexion
  poor,      // Connexion très lente (2G/Edge)
  moderate,  // Connexion moyenne (3G)
  good,      // Bonne connexion (4G/WiFi)
}

/// Service pour surveiller la connectivité et adapter le comportement
class ConnectivityService {
  static final ConnectivityService _instance = ConnectivityService._();
  factory ConnectivityService() => _instance;
  ConnectivityService._();
  
  final Connectivity _connectivity = Connectivity();
  final _qualityController = StreamController<ConnectionQuality>.broadcast();
  
  ConnectionQuality _currentQuality = ConnectionQuality.good;
  StreamSubscription? _subscription;
  
  /// Stream pour écouter les changements de qualité
  Stream<ConnectionQuality> get qualityStream => _qualityController.stream;
  
  /// Qualité actuelle
  ConnectionQuality get currentQuality => _currentQuality;
  
  /// Est-ce qu'on est connecté ?
  bool get isConnected => _currentQuality != ConnectionQuality.none;
  
  /// Est-ce qu'on a une bonne connexion ?
  bool get hasGoodConnection => _currentQuality == ConnectionQuality.good;
  
  /// Initialiser le service
  Future<void> init() async {
    await _checkConnectivity();
    
    _subscription = _connectivity.onConnectivityChanged.listen((results) {
      _handleConnectivityChange(results);
    });
    
    debugPrint('✅ ConnectivityService initialisé - Qualité: $_currentQuality');
  }
  
  /// Vérifier la connectivité actuelle
  Future<void> _checkConnectivity() async {
    try {
      final results = await _connectivity.checkConnectivity();
      await _handleConnectivityChange(results);
    } catch (e) {
      debugPrint('Erreur vérification connectivité: $e');
    }
  }
  
  /// Gérer les changements de connectivité
  Future<void> _handleConnectivityChange(List<ConnectivityResult> results) async {
    if (results.isEmpty || results.contains(ConnectivityResult.none)) {
      _updateQuality(ConnectionQuality.none);
      return;
    }
    
    // Mesurer la latence pour déterminer la qualité
    final latency = await _measureLatency();
    
    ConnectionQuality quality;
    if (latency < 0) {
      quality = ConnectionQuality.none;
    } else if (latency < 300) {
      quality = ConnectionQuality.good;
    } else if (latency < 800) {
      quality = ConnectionQuality.moderate;
    } else {
      quality = ConnectionQuality.poor;
    }
    
    _updateQuality(quality);
  }
  
  void _updateQuality(ConnectionQuality quality) {
    if (_currentQuality != quality) {
      _currentQuality = quality;
      _qualityController.add(quality);
      debugPrint('📶 Qualité connexion: $quality');
    }
  }
  
  /// Mesurer la latence vers un serveur
  Future<int> _measureLatency() async {
    return platform.measureLatency();
  }
  
  /// Forcer une vérification
  Future<ConnectionQuality> checkNow() async {
    await _checkConnectivity();
    return _currentQuality;
  }
  
  /// Libérer les ressources
  void dispose() {
    _subscription?.cancel();
    _qualityController.close();
  }
}

/// Extension pour faciliter l'utilisation
extension ConnectionQualityExtension on ConnectionQuality {
  /// Nombre d'éléments à charger par page selon la qualité
  int get pageSize {
    switch (this) {
      case ConnectionQuality.none:
        return 0;
      case ConnectionQuality.poor:
        return 5;
      case ConnectionQuality.moderate:
        return 10;
      case ConnectionQuality.good:
        return 20;
    }
  }
  
  /// Qualité d'image à charger
  int get imageQuality {
    switch (this) {
      case ConnectionQuality.none:
      case ConnectionQuality.poor:
        return 30; // Très compressé
      case ConnectionQuality.moderate:
        return 50;
      case ConnectionQuality.good:
        return 80;
    }
  }
  
  /// Taille max des images à charger
  int get maxImageSize {
    switch (this) {
      case ConnectionQuality.none:
      case ConnectionQuality.poor:
        return 150;
      case ConnectionQuality.moderate:
        return 300;
      case ConnectionQuality.good:
        return 600;
    }
  }
  
  /// Délai de timeout
  Duration get timeout {
    switch (this) {
      case ConnectionQuality.none:
        return Duration.zero;
      case ConnectionQuality.poor:
        return const Duration(seconds: 30);
      case ConnectionQuality.moderate:
        return const Duration(seconds: 15);
      case ConnectionQuality.good:
        return const Duration(seconds: 10);
    }
  }
}
