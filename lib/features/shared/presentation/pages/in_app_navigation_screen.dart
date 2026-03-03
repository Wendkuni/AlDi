import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/services/delivery_verification_service.dart';
import '../../../../core/services/enhanced_routing_service.dart';

/// Écran de navigation intégré dans l'application
/// Affiche une carte avec le trajet vers la destination
class InAppNavigationScreen extends StatefulWidget {
  final double destinationLat;
  final double destinationLng;
  final String destinationName;
  final String? destinationAddress;
  final String? orderId; // ID de la commande pour le retrait
  final String? shopName; // Nom de la boutique
  final String? assignmentId; // ID de l'assignment pour le livreur
  final String
  userRole; // 'customer', 'vendor', 'delivery' - rôle de l'utilisateur
  final String?
  targetType; // 'vendor' ou 'customer' - vers qui le livreur se dirige

  const InAppNavigationScreen({
    super.key,
    required this.destinationLat,
    required this.destinationLng,
    required this.destinationName,
    this.destinationAddress,
    this.orderId,
    this.shopName,
    this.assignmentId,
    this.userRole = 'customer', // Par défaut client
    this.targetType,
  });

  @override
  State<InAppNavigationScreen> createState() => _InAppNavigationScreenState();
}

class _InAppNavigationScreenState extends State<InAppNavigationScreen> {
  final MapController _mapController = MapController();
  final _supabase = Supabase.instance.client;

  LatLng? _currentLocation;
  LatLng? _destinationLocation;
  List<LatLng> _routePoints = [];

  bool _isLoading = true;
  bool _isTracking = true;
  bool _hasArrived = false;
  bool _isMarkingArrived = false;
  bool _hasMarkedArrived =
      false; // Pour savoir si le statut a déjà été mis à jour

  double _distanceKm = 0;
  int _estimatedMinutes = 0;
  String _currentInstruction = 'Démarrage de la navigation...';
  String? _estimatedArrivalTime;
  String? _routeWarning;
  bool _isRecalculating = false;
  String _selectedProfile = 'moto'; // 'driving', 'moto', 'cycling', 'walking'

  // Données du service de routage amélioré
  ParsedRoute? _currentRoute;
  List<ParsedRoute> _alternativeRoutes = [];
  int _currentStepIndex = 0;
  int _nearestPointIndex = 0;
  DateTime? _lastRouteCalculation;
  static const Duration _minRecalculationInterval = Duration(seconds: 30);

  StreamSubscription<Position>? _positionSubscription;
  Timer? _centerTimer;
  Timer? _routeCheckTimer;

  @override
  void initState() {
    super.initState();
    _destinationLocation = LatLng(widget.destinationLat, widget.destinationLng);
    _initializeNavigation();
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _centerTimer?.cancel();
    _routeCheckTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initializeNavigation() async {
    // Vérifier les permissions de localisation
    final hasPermission = await NavigationService.checkLocationServices();
    if (!hasPermission) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Permission de localisation requise pour la navigation',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      setState(() => _isLoading = false);
      return;
    }

    // Obtenir la position actuelle
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _currentLocation = LatLng(position.latitude, position.longitude);
        _isLoading = false;
      });

      _calculateRoute();
      _startLocationTracking();

      // Centrer la carte
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitMapToRoute();
      });
    } catch (e) {
      debugPrint('Erreur position initiale: $e');
      setState(() => _isLoading = false);
    }
  }

  void _startLocationTracking() {
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10, // Mise à jour tous les 10 mètres
    );

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          (Position position) {
            if (mounted) {
              final newLocation = LatLng(position.latitude, position.longitude);

              setState(() {
                _currentLocation = newLocation;
              });

              // Vérifier si on doit recalculer l'itinéraire (écart de route)
              _checkRouteDeviation();

              // Mettre à jour la distance, le temps et l'instruction
              _updateNavigationInfo();
              _checkArrival();

              // Recentrer sur la position si le suivi est actif
              if (_isTracking) {
                _centerOnCurrentLocation(animate: true);
              }
            }
          },
        );

    // Vérifier périodiquement si recalcul nécessaire
    _routeCheckTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_currentLocation != null && _routePoints.isNotEmpty) {
        _checkRouteDeviation();
      }
    });
  }

  /// Vérifie si on s'est écarté de l'itinéraire
  void _checkRouteDeviation() {
    if (_currentLocation == null || _routePoints.isEmpty || _isRecalculating)
      return;

    // Vérifier si on doit recalculer
    final shouldRecalculate = EnhancedRoutingService.shouldRecalculateRoute(
      _currentLocation!,
      _routePoints,
      thresholdMeters: 75, // Recalculer si écart > 75m
    );

    if (shouldRecalculate) {
      // Éviter les recalculs trop fréquents
      if (_lastRouteCalculation != null) {
        final elapsed = DateTime.now().difference(_lastRouteCalculation!);
        if (elapsed < _minRecalculationInterval) return;
      }

      debugPrint('📍 Écart détecté, recalcul de l\'itinéraire...');
      _recalculateRoute();
    }
  }

  /// Recalcule l'itinéraire (quand on s'écarte de la route)
  Future<void> _recalculateRoute() async {
    if (_isRecalculating) return;

    setState(() => _isRecalculating = true);

    await _calculateRouteWithEnhancedService();

    setState(() => _isRecalculating = false);
  }

  /// Calcule l'itinéraire avec le service amélioré
  Future<void> _calculateRouteWithEnhancedService() async {
    if (_currentLocation == null || _destinationLocation == null) return;

    _lastRouteCalculation = DateTime.now();

    try {
      final result = await EnhancedRoutingService.getRoute(
        origin: _currentLocation!,
        destination: _destinationLocation!,
        profile: _selectedProfile,
        includeAlternatives: true,
      );

      if (result.isSuccess && result.mainRoute != null) {
        final route = result.mainRoute!;

        setState(() {
          _currentRoute = route;
          _routePoints = route.points;
          _distanceKm = route.distanceKm;
          _estimatedMinutes = route.durationMinutes;
          _alternativeRoutes = result.alternativeRoutes;
          _routeWarning = result.warning;
          _currentStepIndex = 0;
          _nearestPointIndex = 0;

          // Mettre à jour l'instruction
          if (route.steps.isNotEmpty) {
            _currentInstruction = route.steps.first.instruction;
          }

          // Calculer l'heure d'arrivée estimée
          _estimatedArrivalTime =
              EnhancedRoutingService.getEstimatedArrivalTime(
                route.durationSeconds,
              );
        });

        debugPrint(
          '✅ Itinéraire calculé: ${_distanceKm.toStringAsFixed(1)} km, $_estimatedMinutes min',
        );

        if (result.warning != null) {
          debugPrint('⚠️ ${result.warning}');
        }
      }
    } catch (e) {
      debugPrint('❌ Erreur calcul itinéraire: $e');
      // Utiliser le fallback
      _calculateRouteFallback();
    }
  }

  /// Met à jour les informations de navigation (distance, temps, instruction)
  void _updateNavigationInfo() {
    if (_currentLocation == null || _destinationLocation == null) return;
    if (_routePoints.isEmpty || _currentRoute == null) {
      _updateDistanceAndTime();
      return;
    }

    // Trouver le point le plus proche sur l'itinéraire
    _nearestPointIndex = EnhancedRoutingService.findNearestPointIndex(
      _currentLocation!,
      _routePoints,
    );

    // Calculer la distance et le temps restants
    final remaining = EnhancedRoutingService.calculateRemaining(
      _currentLocation!,
      _destinationLocation!,
      _routePoints,
      _nearestPointIndex,
      _currentRoute!.durationSeconds,
      _currentRoute!.distanceMeters,
    );

    // Trouver l'étape de navigation actuelle
    if (_currentRoute!.steps.isNotEmpty) {
      final stepInfo = EnhancedRoutingService.findCurrentStep(
        _currentLocation!,
        _currentRoute!.steps,
        _currentStepIndex,
      );

      if (stepInfo.currentStep != null) {
        _currentStepIndex = stepInfo.stepIndex;

        // Formater l'instruction avec la distance
        final distanceToStep = EnhancedRoutingService.formatDistance(
          stepInfo.distanceToStep,
        );
        _currentInstruction =
            '${stepInfo.currentStep!.instruction} dans $distanceToStep';
      }
    }

    setState(() {
      _distanceKm = remaining.distanceMeters / 1000;
      _estimatedMinutes = (remaining.durationSeconds / 60).ceil();
      _estimatedArrivalTime = remaining.estimatedArrival;
    });
  }

  /// Ancienne méthode - conservée pour compatibilité, utilise maintenant le service amélioré
  Future<void> _fetchRealRoute() async {
    await _calculateRouteWithEnhancedService();
  }

  // Note: Ces anciennes structures sont conservées pour rétro-compatibilité
  List<Map<String, dynamic>> _navigationSteps = [];

  void _parseNavigationInstructions(List<dynamic> steps) {
    _navigationSteps = steps.map<Map<String, dynamic>>((step) {
      final maneuver = step['maneuver'];
      return {
        'instruction': _getInstructionText(
          maneuver['type'],
          maneuver['modifier'],
        ),
        'distance': step['distance'],
        'duration': step['duration'],
        'location': LatLng(
          maneuver['location'][1].toDouble(),
          maneuver['location'][0].toDouble(),
        ),
      };
    }).toList();

    _updateCurrentInstruction();
  }

  String _getInstructionText(String type, String? modifier) {
    switch (type) {
      case 'depart':
        return '🚗 Démarrez';
      case 'arrive':
        return '🎯 Vous êtes arrivé !';
      case 'turn':
        if (modifier == 'left') return '↰ Tournez à gauche';
        if (modifier == 'right') return '↱ Tournez à droite';
        if (modifier == 'slight left') return '↖ Légèrement à gauche';
        if (modifier == 'slight right') return '↗ Légèrement à droite';
        if (modifier == 'sharp left') return '⬅ Tournez fortement à gauche';
        if (modifier == 'sharp right') return '➡ Tournez fortement à droite';
        return '↕ Tournez';
      case 'continue':
        return '⬆ Continuez tout droit';
      case 'merge':
        return '🔀 Rejoignez la voie';
      case 'roundabout':
        return '🔄 Prenez le rond-point';
      case 'fork':
        if (modifier == 'left') return '↙ Prenez la fourche à gauche';
        if (modifier == 'right') return '↘ Prenez la fourche à droite';
        return '🔱 Prenez la fourche';
      default:
        return '➡ Continuez';
    }
  }

  void _updateCurrentInstruction() {
    if (_navigationSteps.isEmpty) {
      _currentInstruction = '🧭 Navigation vers ${widget.destinationName}';
      return;
    }

    // Trouver l'instruction la plus proche
    if (_currentLocation != null) {
      double minDistance = double.infinity;
      int closestIndex = 0;

      for (int i = _currentStepIndex; i < _navigationSteps.length; i++) {
        final stepLocation = _navigationSteps[i]['location'] as LatLng;
        final distance = const Distance().as(
          LengthUnit.Meter,
          _currentLocation!,
          stepLocation,
        );

        if (distance < minDistance) {
          minDistance = distance;
          closestIndex = i;
        }
      }

      _currentStepIndex = closestIndex;

      if (closestIndex < _navigationSteps.length) {
        final step = _navigationSteps[closestIndex];
        final distanceM = (step['distance'] as num).toDouble();
        final distanceText = distanceM < 1000
            ? '${distanceM.round()} m'
            : '${(distanceM / 1000).toStringAsFixed(1)} km';

        _currentInstruction = '${step['instruction']} dans $distanceText';
      }
    }
  }

  void _updateDistanceAndTime() {
    if (_currentLocation == null || _destinationLocation == null) return;

    // Calculer la distance restante
    _distanceKm = NavigationService.calculateDistance(
      _currentLocation!.latitude,
      _currentLocation!.longitude,
      _destinationLocation!.latitude,
      _destinationLocation!.longitude,
    );

    // Estimer le temps restant
    _estimatedMinutes = NavigationService.estimateTime(
      distanceKm: _distanceKm,
      vehicleType: 'moto',
    );

    _updateCurrentInstruction();

    if (mounted) setState(() {});
  }

  void _calculateRoute() {
    if (_currentLocation == null || _destinationLocation == null) return;

    // Lancer la récupération du vrai itinéraire
    _fetchRealRoute();
  }

  void _calculateRouteFallback() {
    if (_currentLocation == null || _destinationLocation == null) return;

    // Calculer la distance
    _distanceKm = NavigationService.calculateDistance(
      _currentLocation!.latitude,
      _currentLocation!.longitude,
      _destinationLocation!.latitude,
      _destinationLocation!.longitude,
    );

    // Estimer le temps (en voiture/moto)
    _estimatedMinutes = NavigationService.estimateTime(
      distanceKm: _distanceKm,
      vehicleType: 'moto',
    );

    // Créer une ligne droite simplifiée
    _routePoints = _generateSimpleRoute(
      _currentLocation!,
      _destinationLocation!,
    );

    // Mettre à jour l'instruction
    _updateInstruction();

    if (mounted) setState(() {});
  }

  List<LatLng> _generateSimpleRoute(LatLng start, LatLng end) {
    // Générer des points intermédiaires pour une ligne lisse
    final points = <LatLng>[start];

    // Ajouter quelques points intermédiaires pour une courbe plus naturelle
    const segments = 20;
    for (int i = 1; i < segments; i++) {
      final t = i / segments;
      final lat = start.latitude + (end.latitude - start.latitude) * t;
      final lng = start.longitude + (end.longitude - start.longitude) * t;
      points.add(LatLng(lat, lng));
    }

    points.add(end);
    return points;
  }

  void _updateInstruction() {
    if (_distanceKm < 0.05) {
      _currentInstruction = '🎯 Vous êtes arrivé à destination !';
    } else if (_distanceKm < 0.1) {
      _currentInstruction =
          '📍 Votre destination est à ${(_distanceKm * 1000).round()} m';
    } else if (_distanceKm < 0.5) {
      _currentInstruction =
          '➡️ Continuez tout droit vers ${widget.destinationName}';
    } else {
      _currentInstruction = '🧭 Dirigez-vous vers ${widget.destinationName}';
    }
  }

  void _checkArrival() {
    if (_currentLocation == null || _destinationLocation == null) return;

    // Considérer arrivé si à moins de 50m de la destination
    if (_distanceKm < 0.05 && !_hasArrived) {
      setState(() => _hasArrived = true);

      // Si c'est un livreur, envoyer automatiquement la notification
      if (widget.userRole == 'delivery' && !_hasMarkedArrived) {
        _markDelivererAsArrived();
      }
    }
  }

  /// Marquer l'arrivée du LIVREUR (chez le vendeur ou le client)
  Future<void> _markDelivererAsArrived() async {
    if (_isMarkingArrived || _hasMarkedArrived) return;
    if (widget.orderId == null && widget.assignmentId == null) return;

    setState(() => _isMarkingArrived = true);

    try {
      final now = DateTime.now();

      if (widget.targetType == 'vendor') {
        // Le livreur est arrivé chez le VENDEUR pour récupérer le colis
        // Mettre à jour le statut de l'assignment
        if (widget.assignmentId != null) {
          await _supabase
              .from('delivery_assignments')
              .update({
                'status': 'at_pickup',
                'arrived_at_pickup': now.toIso8601String(),
              })
              .eq('id', widget.assignmentId!);
        }

        // Notifier le VENDEUR que le livreur est arrivé
        if (widget.orderId != null) {
          final orderData = await _supabase
              .from('orders')
              .select('vendor_id')
              .eq('id', widget.orderId!)
              .maybeSingle();

          if (orderData != null) {
            await _supabase.from('notifications').insert({
              'user_id': orderData['vendor_id'],
              'title': '🚚 Livreur arrivé !',
              'body':
                  'Le livreur est arrivé pour récupérer le colis. Préparez la commande avec le QR code !',
              'type': 'deliverer_at_pickup',
              'data':
                  '{"orderId": "${widget.orderId}", "assignmentId": "${widget.assignmentId}"}',
              'created_at': now.toIso8601String(),
            });
          }
        }

        setState(() {
          _hasMarkedArrived = true;
          _isMarkingArrived = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '✅ Arrivée confirmée ! Scannez le QR de la commande.',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else if (widget.targetType == 'customer') {
        // Le livreur est arrivé chez le CLIENT pour livrer
        // Mettre à jour le statut de l'assignment
        if (widget.assignmentId != null) {
          await _supabase
              .from('delivery_assignments')
              .update({
                'status': 'at_delivery',
                'arrived_at_delivery': now.toIso8601String(),
              })
              .eq('id', widget.assignmentId!);
        }

        // Mettre à jour le statut de la commande
        if (widget.orderId != null) {
          await _supabase
              .from('orders')
              .update({
                'status':
                    'shipped', // Garde le statut shipped, le client voit que le livreur est là
                'deliverer_arrived_at': now.toIso8601String(),
                'updated_at': now.toIso8601String(),
              })
              .eq('id', widget.orderId!);

          // Notifier le CLIENT que le livreur est arrivé
          final orderData = await _supabase
              .from('orders')
              .select('user_id')
              .eq('id', widget.orderId!)
              .maybeSingle();

          if (orderData != null) {
            await _supabase.from('notifications').insert({
              'user_id': orderData['user_id'],
              'title': '🎉 Livreur arrivé !',
              'body':
                  'Votre livreur est arrivé avec votre commande ! Scannez son QR code pour confirmer la réception.',
              'type': 'deliverer_arrived',
              'data':
                  '{"orderId": "${widget.orderId}", "action": "scan_delivery_qr"}',
              'created_at': now.toIso8601String(),
            });
          }
        }

        setState(() {
          _hasMarkedArrived = true;
          _isMarkingArrived = false;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                '✅ Arrivée confirmée ! Montrez votre QR au client.',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Erreur marquage arrivée livreur: $e');
      setState(() => _isMarkingArrived = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Ouvrir le scanner QR pour scanner le code du vendeur
  Future<void> _openVendorQRScanner() async {
    if (widget.assignmentId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erreur: Assignment non trouvé'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // D'abord marquer l'arrivée
    await _markDelivererAsArrived();

    // Ouvrir le scanner QR
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _VendorQRScannerSheet(
        assignmentId: widget.assignmentId!,
        orderId: widget.orderId,
        onSuccess: () {
          // Fermer l'écran de navigation et retourner au dashboard
          Navigator.of(context).pop(); // Fermer le bottom sheet
          Navigator.of(context).pop(); // Fermer l'écran de navigation
        },
      ),
    );
  }

  /// Afficher le QR code du livreur pour que le client le scanne
  Future<void> _showDeliveryQRCode() async {
    if (widget.orderId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Erreur: Commande non trouvée'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // D'abord marquer l'arrivée
    await _markDelivererAsArrived();

    // Générer et afficher le QR code
    try {
      final qrResult = await DeliveryVerificationService.generateDeliveryQRCode(
        orderId: widget.orderId!,
        delivererId: _supabase.auth.currentUser!.id,
      );

      if (!mounted) return;

      if (qrResult['success'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Erreur: ${qrResult['error'] ?? 'Impossible de générer le QR'}',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final qrData = qrResult['qrData'] as String;
      final verificationCode = qrResult['code'] as String;

      // Afficher le QR code
      await showDialog(
        context: context,
        builder: (context) => Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.qr_code,
                      color: Colors.green,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Mon QR de livraison',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Le client doit scanner ce QR code\npour confirmer la réception',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  // QR Code
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.green, width: 3),
                    ),
                    child: QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 200,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Colors.green,
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Colors.black,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Code de secours
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey[100],
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.vpn_key,
                          color: Colors.orange,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          verificationCode,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Code de secours si le scan échoue',
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Fermer',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Marquer l'arrivée du client à la boutique
  Future<void> _markAsArrived() async {
    if (widget.orderId == null || _isMarkingArrived || _hasMarkedArrived)
      return;

    setState(() => _isMarkingArrived = true);

    try {
      final now = DateTime.now();

      // Récupérer la commande pour avoir le vendor_id
      final orderData = await _supabase
          .from('orders')
          .select('vendor_id, status')
          .eq('id', widget.orderId!)
          .single();

      final vendorId = orderData['vendor_id'] as String?;
      final currentStatus = orderData['status'] as String?;

      // Vérifier que le statut est bien 'ready_pickup'
      if (currentStatus != 'ready_pickup') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'La commande n\'est pas encore prête (statut: $currentStatus)',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      // Mettre à jour le statut de la commande
      await _supabase
          .from('orders')
          .update({
            'status': 'arrived',
            'arrived_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          })
          .eq('id', widget.orderId!);

      // Envoyer une notification au vendeur
      if (vendorId != null) {
        await _supabase.from('notifications').insert({
          'user_id': vendorId,
          'title': '🏃 Client arrivé !',
          'body':
              'Votre client est arrivé à la boutique pour récupérer sa commande.',
          'type': 'client_arrived',
          'data': '{"orderId": "${widget.orderId}"}',
          'created_at': now.toIso8601String(),
        });
      }

      setState(() => _hasMarkedArrived = true);

      if (mounted) {
        // Afficher confirmation
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_circle,
                    color: Colors.green,
                    size: 64,
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Arrivée confirmée !',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  'Le vendeur a été notifié de votre arrivée.\nIl va vous remettre votre commande.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey[600]),
                ),
              ],
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pop(); // Fermer le dialogue
                    Navigator.of(context).pop(); // Retour à la commande
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Super !'),
                ),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      debugPrint('Erreur marquage arrivée: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isMarkingArrived = false);
      }
    }
  }

  void _showArrivalDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.location_on, color: Colors.green, size: 32),
            const SizedBox(width: 12),
            const Expanded(child: Text('Vous êtes arrivé !')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Vous êtes arrivé à ${widget.shopName ?? widget.destinationName}',
              style: const TextStyle(fontSize: 16),
            ),
            if (widget.destinationAddress != null) ...[
              const SizedBox(height: 8),
              Text(
                widget.destinationAddress!,
                style: TextStyle(color: Colors.grey[600], fontSize: 14),
              ),
            ],
            if (widget.orderId != null && !_hasMarkedArrived) ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.blue),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Confirmez votre arrivée pour que le vendeur soit notifié',
                        style: TextStyle(fontSize: 13, color: Colors.blue),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (widget.orderId != null && !_hasMarkedArrived) ...[
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Plus tard'),
            ),
            ElevatedButton.icon(
              onPressed: _isMarkingArrived
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      _markAsArrived();
                    },
              icon: _isMarkingArrived
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(_isMarkingArrived ? 'Envoi...' : 'Je suis arrivé'),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            ),
          ] else ...[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              },
              child: const Text('Terminer'),
            ),
          ],
        ],
      ),
    );
  }

  void _fitMapToRoute() {
    if (_currentLocation == null || _destinationLocation == null) return;

    try {
      final bounds = LatLngBounds(_currentLocation!, _destinationLocation!);

      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(80)),
      );
    } catch (e) {
      debugPrint('Erreur fitMapToRoute: $e');
    }
  }

  void _centerOnCurrentLocation({bool animate = true}) {
    if (_currentLocation == null) return;

    try {
      if (animate) {
        _mapController.move(_currentLocation!, 16);
      } else {
        _mapController.move(_currentLocation!, _mapController.camera.zoom);
      }
    } catch (e) {
      debugPrint('Erreur centerOnCurrentLocation: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Carte
          _buildMap(),

          // Barre de navigation en haut
          _buildTopBar(),

          // Panneau d'instructions en bas
          _buildBottomPanel(),

          // === BOUTON LIVREUR ARRIVÉ ===
          // S'affiche quand le livreur arrive à destination
          if (widget.userRole == 'delivery' &&
              _hasArrived &&
              !_hasMarkedArrived)
            Positioned(
              bottom: 220,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Message d'indication
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.orange.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.location_on,
                          color: Colors.orange.shade700,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            widget.targetType == 'vendor'
                                ? '🏪 Arrivé ! Scannez le QR de la commande'
                                : '📍 Arrivé ! Montrez votre QR au client',
                            style: TextStyle(
                              color: Colors.orange.shade800,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Bouton principal - Lance directement l'action appropriée
                  ElevatedButton.icon(
                    onPressed: _isMarkingArrived
                        ? null
                        : () {
                            if (widget.targetType == 'vendor') {
                              // Ouvrir directement le scanner QR du vendeur
                              _openVendorQRScanner();
                            } else {
                              // Afficher le QR code du livreur pour le client
                              _showDeliveryQRCode();
                            }
                          },
                    icon: _isMarkingArrived
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            widget.targetType == 'vendor'
                                ? Icons.qr_code_scanner
                                : Icons.qr_code,
                            size: 24,
                          ),
                    label: Text(
                      _isMarkingArrived
                          ? 'Envoi en cours...'
                          : widget.targetType == 'vendor'
                          ? '📷 Scanner le QR de la commande'
                          : '📱 Afficher mon QR au client',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.orange,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 24,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 6,
                      minimumSize: const Size(double.infinity, 56),
                    ),
                  ),
                  // Bouton retour au dashboard
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, size: 20),
                    label: const Text('Retour au tableau de bord'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white),
                      padding: const EdgeInsets.symmetric(
                        vertical: 12,
                        horizontal: 20,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // === BOUTON CLIENT ARRIVÉ (pickup) ===
          // S'affiche quand la localisation indique que le client est arrivé
          // Exclure les livreurs car ils ont leur propre bouton
          if (widget.userRole != 'delivery' &&
              widget.orderId != null &&
              !_hasMarkedArrived &&
              _hasArrived)
            Positioned(
              bottom: 220,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Message d'indication
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.location_on,
                          color: Colors.green.shade700,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Vous êtes arrivé ! Confirmez votre présence',
                          style: TextStyle(
                            color: Colors.green.shade800,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Bouton principal
                  ElevatedButton.icon(
                    onPressed: _isMarkingArrived ? null : _markAsArrived,
                    icon: _isMarkingArrived
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.person_pin_circle, size: 24),
                    label: Text(
                      _isMarkingArrived
                          ? 'Envoi en cours...'
                          : 'Arrivé à ${widget.shopName ?? "la boutique"}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 24,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 6,
                      minimumSize: const Size(double.infinity, 56),
                    ),
                  ),
                ],
              ),
            ),

          // Indicateur de chargement
          if (_isLoading)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter:
            _currentLocation ??
            _destinationLocation ??
            const LatLng(12.3714, -1.5197), // Ouagadougou par défaut
        initialZoom: 15,
        onPositionChanged: (position, hasGesture) {
          // Si l'utilisateur déplace la carte manuellement, désactiver le suivi
          if (hasGesture) {
            setState(() => _isTracking = false);
          }
        },
      ),
      children: [
        // Fond de carte OpenStreetMap
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.yiika.app',
          maxZoom: 19,
        ),

        // Ligne de trajet
        if (_routePoints.isNotEmpty)
          PolylineLayer(
            polylines: [
              Polyline(
                points: _routePoints,
                color: AppTheme.primaryColor,
                strokeWidth: 5,
                borderColor: Colors.white,
                borderStrokeWidth: 2,
              ),
            ],
          ),

        // Marqueurs
        MarkerLayer(
          markers: [
            // Position actuelle
            if (_currentLocation != null)
              Marker(
                point: _currentLocation!,
                width: 50,
                height: 50,
                child: _buildCurrentLocationMarker(),
              ),

            // Destination
            if (_destinationLocation != null)
              Marker(
                point: _destinationLocation!,
                width: 60,
                height: 70,
                child: _buildDestinationMarker(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCurrentLocationMarker() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.blue,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.3),
            blurRadius: 10,
            spreadRadius: 5,
          ),
        ],
      ),
      child: const Icon(Icons.navigation, color: Colors.white, size: 24),
    );
  }

  Widget _buildDestinationMarker() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.green,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(Icons.store, color: Colors.white, size: 24),
        ),
        CustomPaint(
          size: const Size(20, 10),
          painter: _TrianglePainter(color: Colors.green),
        ),
      ],
    );
  }

  Widget _buildTopBar() {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                // Bouton retour
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 12),

                // Destination
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.destinationName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (widget.destinationAddress != null)
                        Text(
                          widget.destinationAddress!,
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),

                // Indicateur de recalcul
                if (_isRecalculating)
                  Container(
                    padding: const EdgeInsets.all(8),
                    child: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),

                // Bouton recentrer
                IconButton(
                  onPressed: () {
                    setState(() => _isTracking = true);
                    _centerOnCurrentLocation();
                  },
                  icon: Icon(
                    _isTracking ? Icons.gps_fixed : Icons.gps_not_fixed,
                    color: _isTracking ? AppTheme.primaryColor : Colors.grey,
                  ),
                ),
              ],
            ),

            // Sélecteur de mode de transport
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildTransportChip(
                    'driving',
                    Icons.directions_car,
                    'Voiture',
                  ),
                  const SizedBox(width: 8),
                  _buildTransportChip('moto', Icons.two_wheeler, 'Moto'),
                  const SizedBox(width: 8),
                  _buildTransportChip('cycling', Icons.directions_bike, 'Vélo'),
                  const SizedBox(width: 8),
                  _buildTransportChip(
                    'walking',
                    Icons.directions_walk,
                    'À pied',
                  ),
                ],
              ),
            ),

            // Warning si route approximative
            if (_routeWarning != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.warning_amber,
                      color: Colors.orange.shade700,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _routeWarning!,
                        style: TextStyle(
                          color: Colors.orange.shade800,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Construire un chip pour le mode de transport
  Widget _buildTransportChip(String profile, IconData icon, String label) {
    final isSelected = _selectedProfile == profile;
    return GestureDetector(
      onTap: () {
        if (_selectedProfile != profile) {
          setState(() => _selectedProfile = profile);
          _recalculateRoute();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryColor : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? AppTheme.primaryColor : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? Colors.white : Colors.grey.shade700,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomPanel() {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Barre de poignée
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // Instruction actuelle
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _hasArrived
                        ? Colors.green.withValues(alpha: 0.1)
                        : AppTheme.primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _hasArrived ? Icons.check_circle : Icons.navigation,
                        color: _hasArrived
                            ? Colors.green
                            : AppTheme.primaryColor,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _currentInstruction,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: _hasArrived ? Colors.green : Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Distance, temps estimé et heure d'arrivée
                Row(
                  children: [
                    Expanded(
                      child: _buildInfoCard(
                        icon: Icons.straighten,
                        label: 'Distance',
                        value: NavigationService.formatDistance(_distanceKm),
                        color: Colors.blue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildInfoCard(
                        icon: Icons.timer,
                        label: 'Durée',
                        value: NavigationService.formatTime(_estimatedMinutes),
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildInfoCard(
                        icon: Icons.schedule,
                        label: 'Arrivée',
                        value: _estimatedArrivalTime ?? '--:--',
                        color: Colors.green,
                      ),
                    ),
                  ],
                ),

                // Routes alternatives (si disponibles)
                if (_alternativeRoutes.isNotEmpty && !_hasArrived) ...[
                  const SizedBox(height: 12),
                  _buildAlternativeRoutes(),
                ],

                const SizedBox(height: 16),

                // Bouton voir sur la carte
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _fitMapToRoute,
                        icon: const Icon(Icons.zoom_out_map),
                        label: const Text('Voir tout le trajet'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Bouton recalculer
                    OutlinedButton.icon(
                      onPressed: _isRecalculating ? null : _recalculateRoute,
                      icon: _isRecalculating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: 20),
                      label: const Text('Recalculer'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: color,
            ),
          ),
          Text(label, style: TextStyle(color: Colors.grey[600], fontSize: 11)),
        ],
      ),
    );
  }

  /// Construire la section des routes alternatives
  Widget _buildAlternativeRoutes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Itinéraires alternatifs',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 50,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _alternativeRoutes.length,
            itemBuilder: (context, index) {
              final route = _alternativeRoutes[index];
              final diff = route.durationMinutes - _estimatedMinutes;
              final diffText = diff > 0 ? '+$diff min' : '$diff min';
              final diffColor = diff > 0 ? Colors.orange : Colors.green;

              return GestureDetector(
                onTap: () => _switchToAlternativeRoute(index),
                child: Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.alt_route,
                        size: 18,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${route.distanceKm.toStringAsFixed(1)} km',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            diffText,
                            style: TextStyle(
                              fontSize: 11,
                              color: diffColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Basculer vers une route alternative
  void _switchToAlternativeRoute(int index) {
    if (index >= _alternativeRoutes.length) return;

    final alternativeRoute = _alternativeRoutes[index];

    // Ajouter la route actuelle aux alternatives
    if (_currentRoute != null) {
      final oldAlternatives = List<ParsedRoute>.from(_alternativeRoutes);
      oldAlternatives[index] = _currentRoute!;

      setState(() {
        _currentRoute = alternativeRoute;
        _routePoints = alternativeRoute.points;
        _distanceKm = alternativeRoute.distanceKm;
        _estimatedMinutes = alternativeRoute.durationMinutes;
        _alternativeRoutes = oldAlternatives;
        _currentStepIndex = 0;
        _nearestPointIndex = 0;

        if (alternativeRoute.steps.isNotEmpty) {
          _currentInstruction = alternativeRoute.steps.first.instruction;
        }

        _estimatedArrivalTime = EnhancedRoutingService.getEstimatedArrivalTime(
          alternativeRoute.durationSeconds,
        );
      });
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Itinéraire changé: ${alternativeRoute.distanceKm.toStringAsFixed(1)} km',
        ),
        duration: const Duration(seconds: 2),
        backgroundColor: AppTheme.primaryColor,
      ),
    );
  }
}

/// Painter pour dessiner un triangle (flèche du marqueur)
class _TrianglePainter extends CustomPainter {
  final Color color;

  _TrianglePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final path = ui.Path()
      ..moveTo(size.width / 2, size.height)
      ..lineTo(0, 0)
      ..lineTo(size.width, 0)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Widget pour scanner le QR code du vendeur (utilisé par le livreur)
class _VendorQRScannerSheet extends StatefulWidget {
  final String assignmentId;
  final String? orderId;
  final VoidCallback onSuccess;

  const _VendorQRScannerSheet({
    required this.assignmentId,
    required this.orderId,
    required this.onSuccess,
  });

  @override
  State<_VendorQRScannerSheet> createState() => _VendorQRScannerSheetState();
}

class _VendorQRScannerSheetState extends State<_VendorQRScannerSheet> {
  final MobileScannerController _scannerController = MobileScannerController();
  final TextEditingController _manualCodeController = TextEditingController();
  bool _isProcessing = false;
  bool _hasScanned = false;
  bool _showManualInput = false;

  @override
  void dispose() {
    _scannerController.dispose();
    _manualCodeController.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_isProcessing || _hasScanned) return;

    final List<Barcode> barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String? code = barcodes.first.rawValue;
    if (code == null || code.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _hasScanned = true;
    });

    await _verifyCode(code);
  }

  Future<void> _verifyCode(String code) async {
    try {
      // Utiliser la nouvelle méthode qui accepte le QR code de la commande
      final result =
          await DeliveryVerificationService.verifyOrderQRCodeByDeliverer(
            qrData: code,
            delivererId: Supabase.instance.client.auth.currentUser!.id,
            assignmentId: widget.assignmentId,
          );

      if (!mounted) return;

      if (result['success'] == true) {
        // Succès !
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message'] ?? '✅ Colis récupéré ! Direction le client 🚗',
            ),
            backgroundColor: Colors.green,
          ),
        );
        widget.onSuccess();
      } else {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] ?? 'Code invalide'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _hasScanned = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _verifyManualCode() async {
    final code = _manualCodeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez entrer un code'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    try {
      // Utiliser la nouvelle méthode qui accepte le code de la commande
      final result =
          await DeliveryVerificationService.verifyOrderCodeByDelivererManually(
            manualCode: code,
            delivererId: Supabase.instance.client.auth.currentUser!.id,
            assignmentId: widget.assignmentId,
          );

      if (!mounted) return;

      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message'] ?? '✅ Colis récupéré ! Direction le client 🚗',
            ),
            backgroundColor: Colors.green,
          ),
        );
        widget.onSuccess();
      } else {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['error'] ?? 'Code invalide'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.qr_code_scanner,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scanner le QR de la commande',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Scannez le QR code imprimé sur le colis',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Contenu
          Expanded(
            child: _showManualInput ? _buildManualInput() : _buildScanner(),
          ),

          // Actions
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (!_showManualInput) ...[
                  // Boutons flashlight et switch camera
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        onPressed: () => _scannerController.toggleTorch(),
                        icon: const Icon(Icons.flashlight_on),
                        tooltip: 'Lampe torche',
                      ),
                      const SizedBox(width: 32),
                      IconButton(
                        onPressed: () => _scannerController.switchCamera(),
                        icon: const Icon(Icons.cameraswitch),
                        tooltip: 'Changer caméra',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                // Bouton saisie manuelle / scanner
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _showManualInput = !_showManualInput),
                  icon: Icon(
                    _showManualInput ? Icons.qr_code_scanner : Icons.keyboard,
                  ),
                  label: Text(
                    _showManualInput
                        ? 'Scanner le QR code'
                        : 'Entrer le code manuellement',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanner() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.orange, width: 3),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: MobileScanner(
                  controller: _scannerController,
                  onDetect: _onDetect,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_isProcessing)
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('Vérification en cours...'),
              ],
            )
          else
            Text(
              'Pointez la caméra vers le QR code de la commande',
              style: TextStyle(color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }

  Widget _buildManualInput() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.vpn_key, size: 64, color: Colors.orange),
          const SizedBox(height: 20),
          const Text(
            'Entrez le code imprimé\nsur le colis',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _manualCodeController,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              letterSpacing: 2,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              hintText: 'Ex: YK-123456-78901',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.orange, width: 2),
              ),
            ),
            textCapitalization: TextCapitalization.characters,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isProcessing ? null : _verifyManualCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isProcessing
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Vérifier le code',
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
