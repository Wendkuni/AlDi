import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';

/// Service de navigation GPS unifié pour tous les acteurs YiiKA
/// Permet la navigation vers n'importe quelle destination (boutique, client, livreur)
class NavigationService {
  /// Lance la navigation vers une destination avec Google Maps ou OpenStreetMap
  static Future<bool> navigateTo({
    required double destinationLat,
    required double destinationLng,
    String? destinationName,
    double? startLat,
    double? startLng,
    BuildContext? context,
  }) async {
    // Si pas de position de départ fournie, utiliser la position actuelle
    double originLat = startLat ?? 0;
    double originLng = startLng ?? 0;
    
    if (startLat == null || startLng == null) {
      try {
        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
        );
        originLat = position.latitude;
        originLng = position.longitude;
      } catch (e) {
        debugPrint('Erreur position: $e');
        // Continuer sans position de départ
      }
    }
    
    // Essayer Google Maps d'abord
    final googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/dir/?api=1'
      '&origin=$originLat,$originLng'
      '&destination=$destinationLat,$destinationLng'
      '&travelmode=driving'
    );
    
    // Essayer d'ouvrir directement sans vérifier canLaunchUrl
    // car sur Android 11+ canLaunchUrl peut retourner false même si l'URL peut être ouverte
    try {
      final launched = await launchUrl(
        googleMapsUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur Google Maps: $e');
    }
    
    // Fallback sur OpenStreetMap
    final osmUrl = Uri.parse(
      'https://www.openstreetmap.org/directions?'
      'from=$originLat,$originLng'
      '&to=$destinationLat,$destinationLng'
      '&engine=fossgis_osrm_car'
    );
    
    try {
      final launched = await launchUrl(
        osmUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur OpenStreetMap: $e');
    }
    
    // Dernier recours: ouvrir dans le navigateur interne
    try {
      final launched = await launchUrl(
        googleMapsUrl,
        mode: LaunchMode.inAppWebView,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur navigateur interne: $e');
    }
    
    // Afficher un message d'erreur si aucune option n'a fonctionné
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Impossible d\'ouvrir l\'application de navigation'),
          backgroundColor: Colors.orange,
        ),
      );
    }
    
    return false;
  }
  
  /// Navigation du livreur vers la boutique pour récupérer la commande
  static Future<bool> navigateToShop({
    required double shopLat,
    required double shopLng,
    String? shopName,
    BuildContext? context,
  }) async {
    return navigateTo(
      destinationLat: shopLat,
      destinationLng: shopLng,
      destinationName: shopName ?? 'Boutique',
      context: context,
    );
  }
  
  /// Navigation du livreur vers le client pour livrer la commande
  static Future<bool> navigateToClient({
    required double clientLat,
    required double clientLng,
    String? clientName,
    BuildContext? context,
  }) async {
    return navigateTo(
      destinationLat: clientLat,
      destinationLng: clientLng,
      destinationName: clientName ?? 'Client',
      context: context,
    );
  }
  
  /// Navigation du client vers la boutique pour récupérer sa commande (pickup)
  static Future<bool> navigateFromClientToShop({
    required double shopLat,
    required double shopLng,
    String? shopName,
    BuildContext? context,
  }) async {
    return navigateTo(
      destinationLat: shopLat,
      destinationLng: shopLng,
      destinationName: shopName ?? 'Boutique',
      context: context,
    );
  }
  
  /// Ouvrir directement la position sur la carte (sans navigation)
  static Future<bool> openOnMap({
    required double lat,
    required double lng,
    String? label,
    BuildContext? context,
  }) async {
    // Essayer Google Maps
    final googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng'
    );
    
    // Essayer d'ouvrir directement
    try {
      final launched = await launchUrl(
        googleMapsUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur Google Maps openOnMap: $e');
    }
    
    // Fallback sur OpenStreetMap
    final osmUrl = Uri.parse(
      'https://www.openstreetmap.org/?mlat=$lat&mlon=$lng&zoom=17&layers=M'
    );
    
    try {
      final launched = await launchUrl(
        osmUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur OpenStreetMap openOnMap: $e');
    }
    
    // Dernier recours: navigateur interne
    try {
      final launched = await launchUrl(
        googleMapsUrl,
        mode: LaunchMode.inAppWebView,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur navigateur interne openOnMap: $e');
    }

    return false;
  }
  
  /// Calculer la distance entre deux points (en km)
  static double calculateDistance(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    return Geolocator.distanceBetween(lat1, lng1, lat2, lng2) / 1000;
  }
  
  /// Estimer le temps de trajet en minutes (basé sur une vitesse moyenne)
  static int estimateTime({
    required double distanceKm,
    String vehicleType = 'moto',
  }) {
    // Vitesses moyennes en km/h selon le véhicule
    const speeds = {
      'velo': 15.0,
      'moto': 30.0,
      'voiture': 25.0,
      'pied': 5.0,
    };
    
    final speed = speeds[vehicleType] ?? 25.0;
    final timeHours = distanceKm / speed;
    return (timeHours * 60).ceil();
  }
  
  /// Formater la distance pour l'affichage
  static String formatDistance(double distanceKm) {
    if (distanceKm < 1) {
      return '${(distanceKm * 1000).round()} m';
    }
    return '${distanceKm.toStringAsFixed(1)} km';
  }
  
  /// Formater le temps pour l'affichage
  static String formatTime(int minutes) {
    if (minutes < 60) {
      return '$minutes min';
    }
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    return mins > 0 ? '${hours}h${mins}min' : '${hours}h';
  }
  
  /// Navigation vers une position GPS (alias pour navigateTo)
  static Future<bool> navigateToLocation(
    double lat,
    double lng, {
    String? destinationName,
    BuildContext? context,
  }) async {
    return navigateTo(
      destinationLat: lat,
      destinationLng: lng,
      destinationName: destinationName,
      context: context,
    );
  }
  
  /// Navigation vers une adresse texte (ouvre Google Maps avec l'adresse)
  static Future<bool> navigateToAddress(String address, {BuildContext? context}) async {
    final encodedAddress = Uri.encodeComponent(address);
    
    // Essayer Google Maps avec l'adresse
    final googleMapsUrl = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$encodedAddress'
    );
    
    try {
      final launched = await launchUrl(
        googleMapsUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur Google Maps navigateToAddress: $e');
    }
    
    // Fallback sur OpenStreetMap
    final osmUrl = Uri.parse(
      'https://www.openstreetmap.org/search?query=$encodedAddress'
    );
    
    try {
      final launched = await launchUrl(
        osmUrl, 
        mode: LaunchMode.externalApplication,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur OpenStreetMap navigateToAddress: $e');
    }
    
    // Dernier recours: navigateur interne
    try {
      final launched = await launchUrl(
        googleMapsUrl,
        mode: LaunchMode.inAppWebView,
      );
      if (launched) return true;
    } catch (e) {
      debugPrint('Erreur navigateur interne navigateToAddress: $e');
    }

    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d\'ouvrir la navigation')),
      );
    }
    
    return false;
  }
  
  /// Vérifier si les services de localisation sont disponibles
  static Future<bool> checkLocationServices() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return false;
    }
    
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return false;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return false;
    }
    
    return true;
  }
  
  /// Obtenir la position actuelle
  static Future<Position?> getCurrentPosition() async {
    try {
      final hasPermission = await checkLocationServices();
      if (!hasPermission) {
        return null;
      }
      
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
    } catch (e) {
      debugPrint('Erreur getCurrentPosition: $e');
      return null;
    }
  }
}
