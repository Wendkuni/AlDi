import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service de routage amélioré avec :
/// - Cache intelligent des itinéraires
/// - Retry automatique avec fallback
/// - Routes alternatives
/// - Recalcul intelligent quand on s'écarte
/// - Support multi-profils (voiture, vélo, pied)
/// - Instructions en français
class EnhancedRoutingService {
  // Constantes de configuration
  static const int _maxRetries = 3;
  static const Duration _cacheExpiration = Duration(hours: 1);
  static const double _routeDeviationThresholdMeters = 50.0;
  static const Duration _requestTimeout = Duration(seconds: 15);

  // Cache en mémoire
  static final Map<String, _CachedRoute> _routeCache = {};

  /// Profile de transport
  static const Map<String, String> transportProfiles = {
    'driving': 'driving',
    'car': 'driving',
    'moto': 'driving',
    'cycling': 'cycling',
    'bike': 'cycling',
    'walking': 'foot',
    'foot': 'foot',
  };

  /// Traductions des instructions en français
  static const Map<String, Map<String, String>> _instructionTranslations = {
    'depart': {
      'default': '🚗 Démarrez',
      'walking': '🚶 Commencez à marcher',
      'cycling': '🚴 Démarrez',
    },
    'arrive': {'default': '🎯 Vous êtes arrivé !'},
    'turn': {
      'left': '↰ Tournez à gauche',
      'right': '↱ Tournez à droite',
      'slight left': '↖ Légèrement à gauche',
      'slight right': '↗ Légèrement à droite',
      'sharp left': '⬅ Virage serré à gauche',
      'sharp right': '➡ Virage serré à droite',
      'uturn': '↩ Faites demi-tour',
      'default': '↕ Tournez',
    },
    'continue': {'default': '⬆ Continuez tout droit'},
    'merge': {'default': '🔀 Rejoignez la voie'},
    'on ramp': {'default': '↗ Prenez la bretelle'},
    'off ramp': {'default': '↘ Sortez'},
    'roundabout': {
      'default': '🔄 Prenez le rond-point',
      '1': '🔄 1ère sortie au rond-point',
      '2': '🔄 2ème sortie au rond-point',
      '3': '🔄 3ème sortie au rond-point',
      '4': '🔄 4ème sortie au rond-point',
    },
    'rotary': {'default': '🔄 Prenez le rond-point'},
    'fork': {
      'left': '↙ Prenez à gauche à la fourche',
      'right': '↘ Prenez à droite à la fourche',
      'default': '🔱 À la fourche',
    },
    'new name': {'default': '➡ Continuez sur'},
    'notification': {'default': '📍 Point d\'intérêt'},
    'end of road': {
      'left': '↰ Au bout de la route, tournez à gauche',
      'right': '↱ Au bout de la route, tournez à droite',
      'default': '🛑 Fin de la route',
    },
  };

  /// Récupère un itinéraire avec toutes les améliorations
  static Future<RouteResult> getRoute({
    required LatLng origin,
    required LatLng destination,
    String profile = 'driving',
    bool includeAlternatives = true,
    bool useCache = true,
  }) async {
    final cacheKey = _generateCacheKey(origin, destination, profile);

    // Vérifier le cache
    if (useCache && _routeCache.containsKey(cacheKey)) {
      final cached = _routeCache[cacheKey]!;
      if (!cached.isExpired) {
        debugPrint('📍 Route trouvée dans le cache');
        return cached.result;
      } else {
        _routeCache.remove(cacheKey);
      }
    }

    // Essayer de récupérer l'itinéraire avec retry
    RouteResult? result;
    Exception? lastError;

    for (int attempt = 0; attempt < _maxRetries; attempt++) {
      try {
        result = await _fetchRouteFromOSRM(
          origin: origin,
          destination: destination,
          profile: transportProfiles[profile] ?? 'driving',
          includeAlternatives: includeAlternatives,
        );

        if (result.isSuccess) {
          // Mettre en cache
          _routeCache[cacheKey] = _CachedRoute(result);
          return result;
        }
      } catch (e) {
        lastError = e is Exception ? e : Exception(e.toString());
        debugPrint('⚠️ Tentative ${attempt + 1}/$_maxRetries échouée: $e');

        // Attendre avant de réessayer (backoff exponentiel)
        if (attempt < _maxRetries - 1) {
          await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
        }
      }
    }

    // Si tous les essais ont échoué, utiliser le fallback
    debugPrint('⚠️ OSRM indisponible, utilisation du fallback');
    return _calculateFallbackRoute(origin, destination, profile, lastError);
  }

  /// Récupère l'itinéraire depuis OSRM
  static Future<RouteResult> _fetchRouteFromOSRM({
    required LatLng origin,
    required LatLng destination,
    required String profile,
    required bool includeAlternatives,
  }) async {
    final alternativesParam = includeAlternatives ? '&alternatives=true' : '';
    final url =
        'https://router.project-osrm.org/route/v1/$profile/'
        '${origin.longitude},${origin.latitude};'
        '${destination.longitude},${destination.latitude}'
        '?overview=full&geometries=geojson&steps=true&annotations=distance,duration$alternativesParam';

    final response = await http.get(Uri.parse(url)).timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw Exception('OSRM error: ${response.statusCode}');
    }

    final data = json.decode(response.body);

    if (data['code'] != 'Ok' ||
        data['routes'] == null ||
        data['routes'].isEmpty) {
      throw Exception('No route found: ${data['code']}');
    }

    // Parser la route principale
    final mainRoute = _parseRoute(data['routes'][0], profile);

    // Parser les routes alternatives
    final alternatives = <ParsedRoute>[];
    if (includeAlternatives && data['routes'].length > 1) {
      for (int i = 1; i < data['routes'].length && i < 3; i++) {
        alternatives.add(_parseRoute(data['routes'][i], profile));
      }
    }

    return RouteResult(
      isSuccess: true,
      mainRoute: mainRoute,
      alternativeRoutes: alternatives,
    );
  }

  /// Parse une route depuis les données OSRM
  static ParsedRoute _parseRoute(
    Map<String, dynamic> routeData,
    String profile,
  ) {
    final geometry = routeData['geometry'];
    final coordinates = geometry['coordinates'] as List;

    // Convertir les coordonnées
    final points = coordinates.map<LatLng>((coord) {
      return LatLng(coord[1].toDouble(), coord[0].toDouble());
    }).toList();

    // Distance et durée
    final distanceMeters = (routeData['distance'] as num).toDouble();
    final durationSeconds = (routeData['duration'] as num).toDouble();

    // Parser les étapes de navigation
    final steps = <NavigationStep>[];
    if (routeData['legs'] != null && routeData['legs'].isNotEmpty) {
      final rawSteps = routeData['legs'][0]['steps'] as List;
      for (final step in rawSteps) {
        steps.add(_parseStep(step, profile));
      }
    }

    return ParsedRoute(
      points: points,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
      steps: steps,
    );
  }

  /// Parse une étape de navigation
  static NavigationStep _parseStep(
    Map<String, dynamic> stepData,
    String profile,
  ) {
    final maneuver = stepData['maneuver'] as Map<String, dynamic>;
    final type = maneuver['type'] as String? ?? '';
    final modifier = maneuver['modifier'] as String?;
    final exit = maneuver['exit'] as int?;
    final location = maneuver['location'] as List;
    final streetName = stepData['name'] as String? ?? '';
    final distance = (stepData['distance'] as num?)?.toDouble() ?? 0;
    final duration = (stepData['duration'] as num?)?.toDouble() ?? 0;

    // Générer l'instruction en français
    String instruction = _getInstructionText(
      type,
      modifier,
      exit,
      streetName,
      profile,
    );

    return NavigationStep(
      instruction: instruction,
      type: type,
      modifier: modifier,
      streetName: streetName,
      distanceMeters: distance,
      durationSeconds: duration,
      location: LatLng(location[1].toDouble(), location[0].toDouble()),
    );
  }

  /// Génère le texte d'instruction en français
  static String _getInstructionText(
    String type,
    String? modifier,
    int? exit,
    String streetName,
    String profile,
  ) {
    final translations = _instructionTranslations[type.toLowerCase()];
    if (translations == null) {
      return '➡ Continuez';
    }

    String instruction;

    // Cas spécial pour les ronds-points avec sortie
    if ((type == 'roundabout' || type == 'rotary') && exit != null) {
      instruction =
          translations[exit.toString()] ??
          '🔄 Prenez la ${exit}ème sortie au rond-point';
    }
    // Cas avec modifier
    else if (modifier != null && translations.containsKey(modifier)) {
      instruction = translations[modifier]!;
    }
    // Cas par profil
    else if (translations.containsKey(profile)) {
      instruction = translations[profile]!;
    }
    // Cas par défaut
    else {
      instruction = translations['default'] ?? '➡ Continuez';
    }

    // Ajouter le nom de la rue si disponible
    if (streetName.isNotEmpty && type != 'depart' && type != 'arrive') {
      if (type == 'new name' || type == 'continue') {
        instruction = '$instruction $streetName';
      } else if (!instruction.contains(streetName)) {
        instruction = '$instruction sur $streetName';
      }
    }

    return instruction;
  }

  /// Calcule une route de secours (ligne droite avec estimation)
  static RouteResult _calculateFallbackRoute(
    LatLng origin,
    LatLng destination,
    String profile,
    Exception? error,
  ) {
    // Calculer la distance à vol d'oiseau
    final distance = const Distance();
    final distanceMeters = distance.as(LengthUnit.Meter, origin, destination);

    // Estimer la durée selon le profil
    double speedKmh;
    switch (profile) {
      case 'walking':
      case 'foot':
        speedKmh = 5.0;
        break;
      case 'cycling':
      case 'bike':
        speedKmh = 15.0;
        break;
      default:
        speedKmh = 30.0; // Vitesse moyenne en ville
    }

    // Ajouter un facteur pour les détours (route ~1.4x plus longue que ligne droite)
    final estimatedDistanceMeters = distanceMeters * 1.4;
    final durationSeconds = (estimatedDistanceMeters / 1000) / speedKmh * 3600;

    // Générer des points intermédiaires pour une ligne lisse
    final points = _generateSmoothLine(origin, destination, 30);

    final fallbackRoute = ParsedRoute(
      points: points,
      distanceMeters: estimatedDistanceMeters,
      durationSeconds: durationSeconds,
      steps: [
        NavigationStep(
          instruction: '🧭 Dirigez-vous vers votre destination',
          type: 'depart',
          distanceMeters: estimatedDistanceMeters,
          durationSeconds: durationSeconds,
          location: origin,
        ),
        NavigationStep(
          instruction: '🎯 Vous êtes arrivé !',
          type: 'arrive',
          distanceMeters: 0,
          durationSeconds: 0,
          location: destination,
        ),
      ],
      isFallback: true,
    );

    return RouteResult(
      isSuccess: true,
      mainRoute: fallbackRoute,
      alternativeRoutes: [],
      warning:
          'Itinéraire approximatif - service de routage temporairement indisponible',
    );
  }

  /// Génère une ligne lisse entre deux points
  static List<LatLng> _generateSmoothLine(
    LatLng start,
    LatLng end,
    int segments,
  ) {
    final points = <LatLng>[start];

    for (int i = 1; i < segments; i++) {
      final t = i / segments;
      final lat = start.latitude + (end.latitude - start.latitude) * t;
      final lng = start.longitude + (end.longitude - start.longitude) * t;
      points.add(LatLng(lat, lng));
    }

    points.add(end);
    return points;
  }

  /// Vérifie si on doit recalculer l'itinéraire (écart de la route)
  static bool shouldRecalculateRoute(
    LatLng currentPosition,
    List<LatLng> routePoints, {
    double thresholdMeters = _routeDeviationThresholdMeters,
  }) {
    if (routePoints.isEmpty) return true;

    // Trouver le point le plus proche sur l'itinéraire
    final distance = const Distance();
    double minDistance = double.infinity;

    for (final point in routePoints) {
      final d = distance.as(LengthUnit.Meter, currentPosition, point);
      if (d < minDistance) minDistance = d;
    }

    return minDistance > thresholdMeters;
  }

  /// Trouve l'étape de navigation actuelle
  static NavigationStepInfo findCurrentStep(
    LatLng currentPosition,
    List<NavigationStep> steps,
    int lastStepIndex,
  ) {
    if (steps.isEmpty) {
      return NavigationStepInfo(
        currentStep: null,
        stepIndex: 0,
        distanceToStep: 0,
        isOnTrack: true,
      );
    }

    final distance = const Distance();
    double minDistance = double.infinity;
    int closestIndex = lastStepIndex;

    // Chercher à partir de la dernière étape connue (pas de retour en arrière)
    for (int i = lastStepIndex; i < steps.length; i++) {
      final d = distance.as(
        LengthUnit.Meter,
        currentPosition,
        steps[i].location,
      );
      if (d < minDistance) {
        minDistance = d;
        closestIndex = i;
      }

      // Si on s'éloigne trop, arrêter la recherche
      if (i > lastStepIndex + 3 && d > minDistance * 2) break;
    }

    return NavigationStepInfo(
      currentStep: steps[closestIndex],
      stepIndex: closestIndex,
      distanceToStep: minDistance,
      isOnTrack: minDistance < 100, // Moins de 100m = sur le bon chemin
    );
  }

  /// Calcule la distance et le temps restants
  static RemainingInfo calculateRemaining(
    LatLng currentPosition,
    LatLng destination,
    List<LatLng> routePoints,
    int nearestPointIndex,
    double originalDurationSeconds,
    double originalDistanceMeters,
  ) {
    if (routePoints.isEmpty) {
      final distance = const Distance();
      final remaining = distance.as(
        LengthUnit.Meter,
        currentPosition,
        destination,
      );
      return RemainingInfo(
        distanceMeters: remaining,
        durationSeconds: (remaining / 1000) / 30 * 3600, // ~30 km/h
      );
    }

    // Calculer la distance restante le long de l'itinéraire
    double remainingDistance = 0;
    final distance = const Distance();

    // Distance jusqu'au point le plus proche
    if (nearestPointIndex < routePoints.length) {
      remainingDistance += distance.as(
        LengthUnit.Meter,
        currentPosition,
        routePoints[nearestPointIndex],
      );
    }

    // Distance des segments restants
    for (int i = nearestPointIndex; i < routePoints.length - 1; i++) {
      remainingDistance += distance.as(
        LengthUnit.Meter,
        routePoints[i],
        routePoints[i + 1],
      );
    }

    // Estimer le temps proportionnellement
    final progressRatio =
        1 - (remainingDistance / originalDistanceMeters).clamp(0.0, 1.0);
    final remainingDuration = originalDurationSeconds * (1 - progressRatio);

    return RemainingInfo(
      distanceMeters: remainingDistance,
      durationSeconds: remainingDuration,
    );
  }

  /// Trouve le point le plus proche sur l'itinéraire
  static int findNearestPointIndex(LatLng position, List<LatLng> points) {
    if (points.isEmpty) return 0;

    final distance = const Distance();
    double minDist = double.infinity;
    int minIndex = 0;

    for (int i = 0; i < points.length; i++) {
      final d = distance.as(LengthUnit.Meter, position, points[i]);
      if (d < minDist) {
        minDist = d;
        minIndex = i;
      }
    }

    return minIndex;
  }

  /// Génère la clé de cache
  static String _generateCacheKey(
    LatLng origin,
    LatLng destination,
    String profile,
  ) {
    // Arrondir les coordonnées pour regrouper les requêtes similaires
    final oLat = (origin.latitude * 1000).round();
    final oLng = (origin.longitude * 1000).round();
    final dLat = (destination.latitude * 1000).round();
    final dLng = (destination.longitude * 1000).round();
    return '$profile:$oLat,$oLng->$dLat,$dLng';
  }

  /// Nettoie le cache expiré
  static void clearExpiredCache() {
    _routeCache.removeWhere((key, value) => value.isExpired);
  }

  /// Vide tout le cache
  static void clearAllCache() {
    _routeCache.clear();
  }

  /// Formate la distance pour l'affichage
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    } else {
      return '${(meters / 1000).toStringAsFixed(1)} km';
    }
  }

  /// Formate la durée pour l'affichage
  static String formatDuration(double seconds) {
    final minutes = (seconds / 60).round();
    if (minutes < 60) {
      return '$minutes min';
    } else {
      final hours = minutes ~/ 60;
      final remainingMinutes = minutes % 60;
      if (remainingMinutes == 0) {
        return '$hours h';
      }
      return '$hours h $remainingMinutes min';
    }
  }

  /// Calcule l'heure d'arrivée estimée
  static String getEstimatedArrivalTime(double durationSeconds) {
    final now = DateTime.now();
    final arrival = now.add(Duration(seconds: durationSeconds.round()));
    return '${arrival.hour.toString().padLeft(2, '0')}:${arrival.minute.toString().padLeft(2, '0')}';
  }
}

/// Route mise en cache
class _CachedRoute {
  final RouteResult result;
  final DateTime cachedAt;

  _CachedRoute(this.result) : cachedAt = DateTime.now();

  bool get isExpired =>
      DateTime.now().difference(cachedAt) >
      EnhancedRoutingService._cacheExpiration;
}

/// Résultat d'une requête d'itinéraire
class RouteResult {
  final bool isSuccess;
  final ParsedRoute? mainRoute;
  final List<ParsedRoute> alternativeRoutes;
  final String? error;
  final String? warning;

  RouteResult({
    required this.isSuccess,
    this.mainRoute,
    this.alternativeRoutes = const [],
    this.error,
    this.warning,
  });
}

/// Route parsée
class ParsedRoute {
  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;
  final List<NavigationStep> steps;
  final bool isFallback;

  ParsedRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.steps,
    this.isFallback = false,
  });

  double get distanceKm => distanceMeters / 1000;
  int get durationMinutes => (durationSeconds / 60).ceil();
}

/// Étape de navigation
class NavigationStep {
  final String instruction;
  final String type;
  final String? modifier;
  final String? streetName;
  final double distanceMeters;
  final double durationSeconds;
  final LatLng location;

  NavigationStep({
    required this.instruction,
    required this.type,
    this.modifier,
    this.streetName,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.location,
  });
}

/// Info sur l'étape actuelle
class NavigationStepInfo {
  final NavigationStep? currentStep;
  final int stepIndex;
  final double distanceToStep;
  final bool isOnTrack;

  NavigationStepInfo({
    required this.currentStep,
    required this.stepIndex,
    required this.distanceToStep,
    required this.isOnTrack,
  });
}

/// Info sur le trajet restant
class RemainingInfo {
  final double distanceMeters;
  final double durationSeconds;

  RemainingInfo({required this.distanceMeters, required this.durationSeconds});

  String get formattedDistance =>
      EnhancedRoutingService.formatDistance(distanceMeters);
  String get formattedDuration =>
      EnhancedRoutingService.formatDuration(durationSeconds);
  String get estimatedArrival =>
      EnhancedRoutingService.getEstimatedArrivalTime(durationSeconds);
}
