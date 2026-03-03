import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

/// Service de localisation utilisant OpenStreetMap (Nominatim)
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  /// URL de l'API Nominatim (OpenStreetMap)
  static const String _nominatimBaseUrl = 'https://nominatim.openstreetmap.org';

  /// Position actuelle mise en cache
  Position? _currentPosition;
  String? _currentAddress;

  /// Getters
  Position? get currentPosition => _currentPosition;
  String? get currentAddress => _currentAddress;

  /// Vérifier et demander les permissions de localisation
  Future<bool> checkAndRequestPermission() async {
    try {
      // Vérifier si les services de localisation sont activés
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      debugPrint('📍 Services de localisation activés: $serviceEnabled');
      
      if (!serviceEnabled) {
        debugPrint('❌ Services de localisation désactivés - demande d\'activation...');
        // Sur mobile, demander à l'utilisateur d'activer le GPS
        if (!kIsWeb) {
          // Ouvrir les paramètres de localisation
          await Geolocator.openLocationSettings();
          // Revérifier après
          serviceEnabled = await Geolocator.isLocationServiceEnabled();
          if (!serviceEnabled) {
            debugPrint('❌ L\'utilisateur n\'a pas activé les services de localisation');
            return false;
          }
        }
      }

      // Vérifier les permissions
      LocationPermission permission = await Geolocator.checkPermission();
      debugPrint('🔐 Permission actuelle: $permission');
      
      if (permission == LocationPermission.denied) {
        debugPrint('🔐 Demande de permission...');
        permission = await Geolocator.requestPermission();
        debugPrint('🔐 Nouvelle permission: $permission');
        
        if (permission == LocationPermission.denied) {
          debugPrint('❌ Permission de localisation refusée');
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        debugPrint('❌ Permission refusée définitivement - ouverture des paramètres...');
        // Ouvrir les paramètres de l'app pour que l'utilisateur autorise manuellement
        await Geolocator.openAppSettings();
        return false;
      }

      debugPrint('✅ Permission accordée: $permission');
      return true;
    } catch (e) {
      debugPrint('❌ Erreur vérification permission: $e');
      // Sur le web, on peut quand même tenter la géolocalisation
      if (kIsWeb) {
        debugPrint('🌐 Web: tentative malgré l\'erreur de permission...');
        return true;
      }
      return false;
    }
  }

  /// Obtenir la position actuelle
  Future<Position?> getCurrentPosition() async {
    try {
      final hasPermission = await checkAndRequestPermission();
      if (!hasPermission) {
        debugPrint('❌ Permission de localisation non accordée');
        return null;
      }

      debugPrint('🔍 Tentative de géolocalisation (${kIsWeb ? "WEB" : "MOBILE"})...');
      
      if (kIsWeb) {
        // Sur le web, utiliser des paramètres simples
        debugPrint('🌐 Web: appel Geolocator.getCurrentPosition()...');
        _currentPosition = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 30),
          ),
        );
      } else {
        // Sur mobile, essayer d'abord avec haute précision
        debugPrint('📱 Mobile: tentative haute précision...');
        try {
          _currentPosition = await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 0,
              forceLocationManager: false,
              intervalDuration: const Duration(seconds: 1),
              timeLimit: const Duration(seconds: 15),
            ),
          );
        } catch (e) {
          debugPrint('⚠️ Haute précision échouée, essai basse précision: $e');
          // Fallback: essayer avec précision basse
          _currentPosition = await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.low,
              distanceFilter: 0,
              forceLocationManager: true, // Forcer le LocationManager classique
              timeLimit: const Duration(seconds: 20),
            ),
          );
        }
      }

      if (_currentPosition != null) {
        debugPrint('📍 Position obtenue: ${_currentPosition!.latitude}, ${_currentPosition!.longitude}');
      } else {
        debugPrint('❌ Position nulle retournée');
      }
      return _currentPosition;
    } on LocationServiceDisabledException catch (e) {
      debugPrint('❌ Services de localisation désactivés: $e');
      return null;
    } on PermissionDeniedException catch (e) {
      debugPrint('❌ Permission refusée: $e');
      return null;
    } catch (e, stackTrace) {
      debugPrint('❌ Erreur localisation: $e');
      debugPrint('📚 Stack: $stackTrace');
      return null;
    }
  }

  /// Obtenir l'adresse à partir des coordonnées (Reverse Geocoding)
  Future<String?> getAddressFromCoordinates(double latitude, double longitude) async {
    try {
      final url = Uri.parse(
        '$_nominatimBaseUrl/reverse?format=json&lat=$latitude&lon=$longitude&addressdetails=1&accept-language=fr',
      );

      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'YiiKA-App/1.0 (contact@yiika.com)',
          'Accept': 'application/json',
          'Referer': 'https://yiika.com',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final address = data['address'] as Map<String, dynamic>?;
        
        if (address != null) {
          // Construire une adresse lisible
          final parts = <String>[];
          
          // Numéro et rue
          if (address['house_number'] != null) {
            parts.add(address['house_number']);
          }
          if (address['road'] != null) {
            parts.add(address['road']);
          }
          
          // Quartier
          if (address['neighbourhood'] != null) {
            parts.add(address['neighbourhood']);
          } else if (address['suburb'] != null) {
            parts.add(address['suburb']);
          }
          
          // Ville
          if (address['city'] != null) {
            parts.add(address['city']);
          } else if (address['town'] != null) {
            parts.add(address['town']);
          } else if (address['village'] != null) {
            parts.add(address['village']);
          }

          _currentAddress = parts.isNotEmpty ? parts.join(', ') : data['display_name'];
          return _currentAddress;
        }
        
        _currentAddress = data['display_name'];
        return _currentAddress;
      }
      
      // Si échec, retourner une adresse générique avec coordonnées
      debugPrint('⚠️ Nominatim status: ${response.statusCode}');
      return _generateFallbackAddress(latitude, longitude);
    } catch (e) {
      debugPrint('❌ Erreur reverse geocoding: $e');
      // Fallback: générer une adresse approximative
      return _generateFallbackAddress(latitude, longitude);
    }
  }
  
  /// Génère une adresse approximative basée sur les coordonnées (fallback)
  String _generateFallbackAddress(double latitude, double longitude) {
    // Déterminer la zone approximative de Ouagadougou
    String zone = 'Ouagadougou';
    
    // Zones approximatives basées sur les coordonnées
    if (latitude > 12.40) {
      zone = 'Ouagadougou Nord';
    } else if (latitude < 12.32) {
      zone = 'Ouagadougou Sud';
    } else if (longitude < -1.55) {
      zone = 'Ouagadougou Ouest';
    } else if (longitude > -1.45) {
      zone = 'Ouagadougou Est';
    } else {
      zone = 'Ouagadougou Centre';
    }
    
    _currentAddress = '$zone (${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)})';
    return _currentAddress!;
  }

  /// Obtenir les coordonnées à partir d'une adresse (Geocoding)
  Future<Map<String, double>?> getCoordinatesFromAddress(String address) async {
    try {
      final encodedAddress = Uri.encodeComponent(address);
      final url = Uri.parse(
        '$_nominatimBaseUrl/search?format=json&q=$encodedAddress&countrycodes=bf&limit=1&accept-language=fr',
      );

      final response = await http.get(
        url,
        headers: {
          'User-Agent': 'YiiKA-App/1.0 (contact@yiika.com)',
          'Accept': 'application/json',
          'Referer': 'https://yiika.com',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        
        if (data.isNotEmpty) {
          final result = data.first;
          return {
            'latitude': double.parse(result['lat']),
            'longitude': double.parse(result['lon']),
          };
        }
      }
      
      return null;
    } catch (e) {
      debugPrint('❌ Erreur geocoding: $e');
      return null;
    }
  }

  /// Rechercher des adresses (autocomplétion)
  Future<List<Map<String, dynamic>>> searchAddresses(String query) async {
    if (query.length < 3) return [];

    try {
      final encodedQuery = Uri.encodeComponent(query);
      final url = Uri.parse(
        '$_nominatimBaseUrl/search?format=json&q=$encodedQuery&countrycodes=bf&limit=5&addressdetails=1&accept-language=fr',
      );

      final response = await http.get(
        url,
        headers: {'User-Agent': 'AlDi-App/1.0'},
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        
        return data.map((item) => {
          'display_name': item['display_name'],
          'latitude': double.parse(item['lat']),
          'longitude': double.parse(item['lon']),
          'address': item['address'],
        }).toList();
      }
      
      return [];
    } catch (e) {
      debugPrint('❌ Erreur recherche adresse: $e');
      return [];
    }
  }

  /// Obtenir la position et l'adresse actuelles en une seule opération
  Future<LocationData?> getCurrentLocationWithAddress() async {
    final position = await getCurrentPosition();
    if (position == null) return null;

    final address = await getAddressFromCoordinates(
      position.latitude,
      position.longitude,
    );

    return LocationData(
      latitude: position.latitude,
      longitude: position.longitude,
      address: address ?? 'Adresse inconnue',
    );
  }

  /// Calculer la distance entre deux points (en km)
  double calculateDistance(
    double lat1, double lon1,
    double lat2, double lon2,
  ) {
    return Geolocator.distanceBetween(lat1, lon1, lat2, lon2) / 1000;
  }
}

/// Modèle pour les données de localisation
class LocationData {
  final double latitude;
  final double longitude;
  final String? address;

  LocationData({
    required this.latitude,
    required this.longitude,
    this.address,
  });

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
  };

  factory LocationData.fromJson(Map<String, dynamic> json) => LocationData(
    latitude: json['latitude'] as double,
    longitude: json['longitude'] as double,
    address: json['address'] as String?,
  );
}
