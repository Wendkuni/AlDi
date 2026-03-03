import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';

/// Widget d'affichage de localisation automatique NON MODIFIABLE
/// Utilisé pour capturer et afficher la position de l'utilisateur sans possibilité de modification
class AutoLocationWidget extends StatefulWidget {
  /// Callback appelé quand la localisation est détectée
  final Function(double latitude, double longitude, String? address) onLocationDetected;
  
  /// Label affiché au-dessus de la carte
  final String label;
  
  /// Message explicatif
  final String? description;
  
  /// Hauteur de la carte (par défaut 150)
  final double mapHeight;
  
  /// Afficher la carte mini ou juste l'adresse
  final bool showMiniMap;
  
  /// Icône personnalisée pour le marqueur
  final IconData markerIcon;
  
  /// Couleur du marqueur
  final Color markerColor;
  
  /// Position initiale (pour édition d'une boutique existante)
  final double? initialLatitude;
  final double? initialLongitude;

  const AutoLocationWidget({
    super.key,
    required this.onLocationDetected,
    this.label = 'Votre position',
    this.description,
    this.mapHeight = 150,
    this.showMiniMap = true,
    this.markerIcon = Icons.location_on,
    this.markerColor = Colors.red,
    this.initialLatitude,
    this.initialLongitude,
  });

  @override
  State<AutoLocationWidget> createState() => _AutoLocationWidgetState();
}

class _AutoLocationWidgetState extends State<AutoLocationWidget> {
  final _locationService = LocationService();
  final _mapController = MapController();
  
  bool _isLoading = true;
  bool _hasError = false;
  String? _errorMessage;
  String? _currentAddress;
  LatLng? _currentPosition;

  @override
  void initState() {
    super.initState();
    // Si des coordonnées initiales sont fournies, les utiliser
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _currentPosition = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      _isLoading = false;
      // Obtenir l'adresse des coordonnées initiales
      _getAddressForInitialPosition();
    } else {
      _detectLocation();
    }
  }
  
  Future<void> _getAddressForInitialPosition() async {
    if (widget.initialLatitude == null || widget.initialLongitude == null) return;
    
    try {
      final address = await _locationService.getAddressFromCoordinates(
        widget.initialLatitude!,
        widget.initialLongitude!,
      );
      if (mounted) {
        setState(() {
          _currentAddress = address;
        });
      }
    } catch (e) {
      debugPrint('Erreur récupération adresse initiale: $e');
    }
  }

  Future<void> _detectLocation() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });

    try {
      debugPrint('🔍 AutoLocationWidget: Début détection...');
      
      // Obtenir la position actuelle
      final position = await _locationService.getCurrentPosition();
      
      if (position != null && mounted) {
        debugPrint('✅ Position obtenue: ${position.latitude}, ${position.longitude}');
        
        // Obtenir l'adresse à partir des coordonnées
        final address = await _locationService.getAddressFromCoordinates(
          position.latitude,
          position.longitude,
        );
        
        debugPrint('✅ Adresse: $address');
        
        setState(() {
          _currentPosition = LatLng(position.latitude, position.longitude);
          _currentAddress = address;
          _isLoading = false;
        });
        
        // Notifier le parent avec les 3 paramètres
        widget.onLocationDetected(position.latitude, position.longitude, address);
        
        // Centrer la carte après le rendu (attendre que FlutterMap soit monté)
        if (widget.showMiniMap && _currentPosition != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              try {
                _mapController.move(_currentPosition!, 16);
              } catch (e) {
                debugPrint('⚠️ MapController pas encore prêt: $e');
              }
            }
          });
        }
      } else {
        debugPrint('❌ Position null - vérifiez les permissions');
        setState(() {
          _hasError = true;
          _errorMessage = 'Impossible de détecter votre position.\n\n'
              '1. Activez le GPS/Localisation sur votre téléphone\n'
              '2. Autorisez l\'application à accéder à votre position\n'
              '3. Cliquez sur "Réessayer"';
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('❌ Exception: $e');
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = 'Erreur: $e\n\nActivez le GPS et réessayez.';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.gps_fixed,
                  color: _hasError ? Colors.red : AppTheme.primaryColor,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      if (widget.description != null)
                        Text(
                          widget.description!,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                    ],
                  ),
                ),
                // Badge "Automatique"
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_fix_high, size: 12, color: AppTheme.primaryColor),
                      const SizedBox(width: 4),
                      Text(
                        'Auto',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          // Contenu
          if (_isLoading)
            _buildLoadingState()
          else if (_hasError)
            _buildErrorState()
          else
            _buildLocationDisplay(),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.primaryColor,
            ),
          ),
          const SizedBox(width: 12),
          const Text(
            'Détection de votre position...',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Container(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Icon(Icons.location_off, color: Colors.red[300], size: 40),
          const SizedBox(height: 8),
          Text(
            _errorMessage ?? 'Erreur de localisation',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.red[700], fontSize: 13),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _openLocationSettings,
                icon: const Icon(Icons.settings, size: 18),
                label: const Text('Paramètres'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.grey[700],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _detectLocation,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Réessayer'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  
  Future<void> _openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (e) {
      debugPrint('Erreur ouverture paramètres: $e');
    }
  }

  Widget _buildLocationDisplay() {
    return Column(
      children: [
        // Mini carte
        if (widget.showMiniMap && _currentPosition != null)
          SizedBox(
            height: widget.mapHeight,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(11)),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentPosition!,
                      initialZoom: 16,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.none, // Désactiver toute interaction
                      ),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.yiika.app',
                      ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _currentPosition!,
                            width: 50,
                            height: 50,
                            child: _buildMarker(),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Overlay pour empêcher les interactions
                  Positioned.fill(
                    child: Container(
                      color: Colors.transparent,
                    ),
                  ),
                  // Badge coordonnées
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${_currentPosition!.latitude.toStringAsFixed(4)}, ${_currentPosition!.longitude.toStringAsFixed(4)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        
        // Adresse textuelle
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.05),
            borderRadius: widget.showMiniMap 
                ? BorderRadius.zero 
                : const BorderRadius.vertical(bottom: Radius.circular(11)),
          ),
          child: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green[700], size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _currentAddress ?? 'Position détectée',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.green[800],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMarker() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: widget.markerColor,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.markerColor.withOpacity(0.4),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(widget.markerIcon, color: Colors.white, size: 16),
        ),
        Container(
          width: 3,
          height: 10,
          decoration: BoxDecoration(
            color: widget.markerColor,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(2)),
          ),
        ),
      ],
    );
  }
}
