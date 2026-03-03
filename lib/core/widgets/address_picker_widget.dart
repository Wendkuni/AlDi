import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';

/// Widget de sélection d'adresse avec carte OpenStreetMap
class AddressPickerWidget extends StatefulWidget {
  final String? initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;
  final Function(LocationData) onAddressSelected;
  final bool autoDetect;

  const AddressPickerWidget({
    super.key,
    this.initialAddress,
    this.initialLatitude,
    this.initialLongitude,
    required this.onAddressSelected,
    this.autoDetect = true,
  });

  @override
  State<AddressPickerWidget> createState() => _AddressPickerWidgetState();
}

class _AddressPickerWidgetState extends State<AddressPickerWidget> {
  final _locationService = LocationService();
  final _searchController = TextEditingController();
  final _mapController = MapController();
  
  bool _isLoading = false;
  bool _isSearching = false;
  String? _currentAddress;
  LatLng? _selectedPosition;
  List<Map<String, dynamic>> _searchResults = [];
  Timer? _debounceTimer;

  // Position par défaut: Ouagadougou, Burkina Faso
  static const LatLng _defaultPosition = LatLng(12.3714, -1.5197);

  @override
  void initState() {
    super.initState();
    _initLocation();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _initLocation() async {
    // Si des coordonnées initiales sont fournies
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      setState(() {
        _selectedPosition = LatLng(widget.initialLatitude!, widget.initialLongitude!);
        _currentAddress = widget.initialAddress;
        _searchController.text = widget.initialAddress ?? '';
      });
      return;
    }

    // Auto-détection de la position
    if (widget.autoDetect) {
      await _detectCurrentLocation();
    } else {
      setState(() {
        _selectedPosition = _defaultPosition;
      });
    }
  }

  Future<void> _detectCurrentLocation() async {
    setState(() => _isLoading = true);

    try {
      final locationData = await _locationService.getCurrentLocationWithAddress();
      
      if (locationData != null && mounted) {
        setState(() {
          _selectedPosition = LatLng(locationData.latitude, locationData.longitude);
          _currentAddress = locationData.address;
          _searchController.text = locationData.address ?? '';
        });

        // Notifier le parent
        widget.onAddressSelected(locationData);

        // Centrer la carte après le rendu
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            try {
              _mapController.move(_selectedPosition!, 15);
            } catch (e) {
              debugPrint('⚠️ MapController pas encore prêt: $e');
            }
          }
        });
      } else {
        setState(() {
          _selectedPosition = _defaultPosition;
        });
      }
    } catch (e) {
      debugPrint('Erreur détection position: $e');
      setState(() {
        _selectedPosition = _defaultPosition;
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    
    if (query.length < 3) {
      setState(() => _searchResults = []);
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 500), () async {
      setState(() => _isSearching = true);
      
      final results = await _locationService.searchAddresses(query);
      
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  void _selectSearchResult(Map<String, dynamic> result) {
    final lat = result['latitude'] as double;
    final lng = result['longitude'] as double;
    final address = result['display_name'] as String;

    setState(() {
      _selectedPosition = LatLng(lat, lng);
      _currentAddress = address;
      _searchController.text = address;
      _searchResults = [];
    });

    // Centrer la carte après le rendu
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          _mapController.move(_selectedPosition!, 15);
        } catch (e) {
          debugPrint('⚠️ MapController pas encore prêt: $e');
        }
      }
    });

    // Notifier le parent
    widget.onAddressSelected(LocationData(
      latitude: lat,
      longitude: lng,
      address: address,
    ));
  }

  Future<void> _onMapTap(LatLng position) async {
    setState(() {
      _selectedPosition = position;
      _isLoading = true;
    });

    // Obtenir l'adresse pour cette position
    final address = await _locationService.getAddressFromCoordinates(
      position.latitude,
      position.longitude,
    );

    if (mounted) {
      setState(() {
        _currentAddress = address ?? 'Position sélectionnée';
        _searchController.text = _currentAddress!;
        _isLoading = false;
      });

      widget.onAddressSelected(LocationData(
        latitude: position.latitude,
        longitude: position.longitude,
        address: _currentAddress!,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Champ de recherche
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Rechercher une adresse...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isSearching)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.my_location),
                  onPressed: _isLoading ? null : _detectCurrentLocation,
                  tooltip: 'Ma position',
                ),
              ],
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onChanged: _onSearchChanged,
        ),

        // Résultats de recherche
        if (_searchResults.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 200),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _searchResults.length,
              itemBuilder: (context, index) {
                final result = _searchResults[index];
                return ListTile(
                  leading: const Icon(Icons.location_on, color: AppTheme.primaryColor),
                  title: Text(
                    result['display_name'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13),
                  ),
                  onTap: () => _selectSearchResult(result),
                );
              },
            ),
          ),

        const SizedBox(height: 12),

        // Carte OpenStreetMap
        Container(
          height: 200,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _selectedPosition ?? _defaultPosition,
                  initialZoom: 13,
                  onTap: (tapPosition, latLng) => _onMapTap(latLng),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.yiika.app',
                  ),
                  if (_selectedPosition != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: _selectedPosition!,
                          width: 40,
                          height: 40,
                          child: const Icon(
                            Icons.location_pin,
                            color: AppTheme.primaryColor,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              
              // Indicateur de chargement
              if (_isLoading)
                Container(
                  color: Colors.black26,
                  child: const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Adresse sélectionnée
        if (_currentAddress != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: AppTheme.primaryColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _currentAddress!,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
