import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LiveTrackingScreen extends StatefulWidget {
  final String orderId;
  
  const LiveTrackingScreen({
    super.key,
    required this.orderId,
  });

  @override
  State<LiveTrackingScreen> createState() => _LiveTrackingScreenState();
}

class _LiveTrackingScreenState extends State<LiveTrackingScreen> {
  final _supabase = Supabase.instance.client;
  final _mapController = MapController();
  
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _delivery;
  Map<String, dynamic>? _deliveryPerson;
  LatLng? _deliveryPersonLocation;
  LatLng? _destinationLocation;
  bool _isLoading = true;
  String _estimatedTime = '';

  @override
  void initState() {
    super.initState();
    _loadData();
    _setupRealtimeTracking();
  }

  Future<void> _loadData() async {
    try {
      // Charger la commande
      final order = await _supabase
          .from('orders')
          .select('''
            *,
            shops!inner (name, address, latitude, longitude)
          ''')
          .eq('id', widget.orderId)
          .single();
      
      _order = order;
      
      // Extraire la destination
      final deliveryAddress = order['delivery_address'];
      if (deliveryAddress != null && 
          deliveryAddress['latitude'] != null && 
          deliveryAddress['longitude'] != null) {
        _destinationLocation = LatLng(
          deliveryAddress['latitude'],
          deliveryAddress['longitude'],
        );
      }

      // Charger l'assignation de livraison
      final delivery = await _supabase
          .from('delivery_assignments')
          .select('''
            *,
            delivery_persons!inner (
              id,
              vehicle_type,
              users!inner (full_name, phone)
            )
          ''')
          .eq('order_id', widget.orderId)
          .maybeSingle();
      
      if (delivery != null) {
        _delivery = delivery;
        _deliveryPerson = delivery['delivery_persons'];
        
        // Charger la dernière position
        await _loadDeliveryPersonLocation();
      }

      _calculateETA();
      
    } catch (e) {
      debugPrint('Error loading data: $e');
    }
    
    setState(() => _isLoading = false);
  }

  Future<void> _loadDeliveryPersonLocation() async {
    if (_deliveryPerson == null) return;
    
    try {
      final tracking = await _supabase
          .from('delivery_tracking')
          .select()
          .eq('delivery_assignment_id', _delivery!['id'])
          .order('timestamp', ascending: false)
          .limit(1)
          .maybeSingle();
      
      if (tracking != null) {
        setState(() {
          _deliveryPersonLocation = LatLng(
            tracking['latitude'],
            tracking['longitude'],
          );
        });
      }
    } catch (e) {
      debugPrint('Error loading tracking: $e');
    }
  }

  void _setupRealtimeTracking() {
    _supabase
        .channel('live_tracking_${widget.orderId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'delivery_tracking',
          callback: (payload) {
            final newRecord = payload.newRecord;
            if (newRecord['delivery_assignment_id'] == _delivery?['id']) {
              setState(() {
                _deliveryPersonLocation = LatLng(
                  newRecord['latitude'],
                  newRecord['longitude'],
                );
              });
              
              _calculateETA();
              
              // Centrer la carte sur la nouvelle position (avec protection)
              if (_deliveryPersonLocation != null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    try {
                      _mapController.move(_deliveryPersonLocation!, 15);
                    } catch (e) {
                      debugPrint('⚠️ MapController pas encore prêt: $e');
                    }
                  }
                });
              }
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'delivery_assignments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'order_id',
            value: widget.orderId,
          ),
          callback: (payload) {
            setState(() {
              _delivery = payload.newRecord;
            });
          },
        )
        .subscribe();
  }

  void _calculateETA() {
    if (_deliveryPersonLocation == null || _destinationLocation == null) {
      _estimatedTime = '--';
      return;
    }

    // Calculer la distance
    final distance = const Distance();
    final meters = distance.as(
      LengthUnit.Meter,
      _deliveryPersonLocation!,
      _destinationLocation!,
    );

    // Estimation: 20 km/h pour moto, 10 km/h pour vélo
    final vehicleType = _deliveryPerson?['vehicle_type'] ?? 'moto';
    final speedKmh = vehicleType == 'velo' ? 10.0 : 20.0;
    
    final minutes = (meters / 1000 / speedKmh * 60).round();
    
    if (minutes < 1) {
      _estimatedTime = 'Arrivée imminente';
    } else if (minutes < 60) {
      _estimatedTime = '$minutes min';
    } else {
      final hours = minutes ~/ 60;
      final remainingMinutes = minutes % 60;
      _estimatedTime = '$hours h $remainingMinutes min';
    }
    
    setState(() {});
  }

  String _getStatusText() {
    if (_delivery == null) {
      return 'Recherche d\'un livreur...';
    }
    
    switch (_delivery!['status']) {
      case 'pending':
        return 'En attente d\'un livreur';
      case 'assigned':
        return 'Le livreur se dirige vers la boutique';
      case 'picked_up':
        return 'Colis récupéré, en route vers vous';
      case 'delivered':
        return 'Livré';
      default:
        return 'Statut inconnu';
    }
  }

  IconData _getVehicleIcon() {
    final vehicleType = _deliveryPerson?['vehicle_type'] ?? 'moto';
    switch (vehicleType) {
      case 'velo':
        return Icons.pedal_bike;
      case 'voiture':
        return Icons.directions_car;
      case 'pied':
        return Icons.directions_walk;
      default:
        return Icons.two_wheeler;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          // Carte
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _deliveryPersonLocation ?? 
                  _destinationLocation ?? 
                  const LatLng(12.3714, -1.5197), // Ouagadougou par défaut
              initialZoom: 14,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.yiika.app',
              ),
              MarkerLayer(
                markers: [
                  // Position du livreur
                  if (_deliveryPersonLocation != null)
                    Marker(
                      point: _deliveryPersonLocation!,
                      width: 50,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          _getVehicleIcon(),
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  
                  // Destination
                  if (_destinationLocation != null)
                    Marker(
                      point: _destinationLocation!,
                      width: 50,
                      height: 50,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 40,
                      ),
                    ),
                  
                  // Boutique
                  if (_order != null && 
                      _order!['shops']['latitude'] != null &&
                      _order!['shops']['longitude'] != null)
                    Marker(
                      point: LatLng(
                        _order!['shops']['latitude'],
                        _order!['shops']['longitude'],
                      ),
                      width: 50,
                      height: 50,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.store,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          
          // Bouton retour
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            child: CircleAvatar(
              backgroundColor: Colors.white,
              child: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
          
          // Panneau d'information en bas
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 20,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Indicateur de drag
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey[300],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      
                      // Statut
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _delivery?['status'] == 'picked_up'
                                  ? Colors.green.withValues(alpha: 0.1)
                                  : Colors.orange.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              _getStatusText(),
                              style: TextStyle(
                                color: _delivery?['status'] == 'picked_up'
                                    ? Colors.green
                                    : Colors.orange,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (_delivery?['status'] == 'picked_up')
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.blue.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.timer,
                                    size: 16,
                                    color: Colors.blue,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _estimatedTime,
                                    style: const TextStyle(
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      
                      const SizedBox(height: 20),
                      
                      // Info livreur
                      if (_deliveryPerson != null)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.grey[50],
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 28,
                                backgroundColor: Colors.blue.withValues(alpha: 0.1),
                                child: Icon(
                                  _getVehicleIcon(),
                                  color: Colors.blue,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _deliveryPerson!['users']['full_name'] ?? 'Livreur',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.star,
                                          size: 16,
                                          color: Colors.amber[600],
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '4.8', // TODO: calculer la note réelle
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          _getVehicleText(),
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              // Bouton appel
                              IconButton(
                                onPressed: () {
                                  // TODO: Lancer l'appel
                                },
                                icon: const Icon(Icons.phone),
                                style: IconButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      
                      // Message si pas de livreur
                      if (_deliveryPerson == null)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            children: [
                              const CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Recherche d\'un livreur',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      'Nous cherchons un livreur disponible près de la boutique',
                                      style: TextStyle(
                                        color: Colors.grey[600],
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getVehicleText() {
    final vehicleType = _deliveryPerson?['vehicle_type'] ?? 'moto';
    switch (vehicleType) {
      case 'velo':
        return 'Vélo';
      case 'voiture':
        return 'Voiture';
      case 'pied':
        return 'À pied';
      default:
        return 'Moto';
    }
  }
}
