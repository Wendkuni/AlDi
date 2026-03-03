import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/services/delivery_tracking_service.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../widgets/delivery_person_reviews_widget.dart';
import 'rate_delivery_screen.dart';

/// Écran de suivi GPS de livraison
/// Utilisable par le client, le vendeur et le livreur
class DeliveryTrackingScreen extends StatefulWidget {
  final String orderId;
  final String viewerRole; // 'customer', 'vendor', 'delivery'

  const DeliveryTrackingScreen({
    super.key,
    required this.orderId,
    required this.viewerRole,
  });

  @override
  State<DeliveryTrackingScreen> createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen> {
  final _trackingService = DeliveryTrackingService();
  final _mapController = MapController();
  
  Map<String, dynamic>? _assignment;
  StreamSubscription? _trackingSubscription;
  
  LatLng? _deliveryPersonLocation;
  LatLng? _pickupLocation;
  LatLng? _deliveryLocation;
  
  String _status = 'pending';
  bool _isLoading = true;
  bool _deliveryPersonArrived = false;
  
  // Infos contacts
  String? _customerName;
  String? _customerPhone;
  String? _vendorName;
  String? _vendorPhone;
  String? _deliveryPersonId;
  String? _deliveryPersonName;
  String? _deliveryPersonPhone;
  String? _deliveryPersonPhoto;

  @override
  void initState() {
    super.initState();
    _loadAssignment();
    _startTracking();
  }

  @override
  void dispose() {
    _trackingSubscription?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadAssignment() async {
    final assignment = await _trackingService.getDeliveryAssignment(widget.orderId);
    if (mounted && assignment != null) {
      setState(() {
        _assignment = assignment;
        _status = assignment['status'] ?? 'pending';
        
        // Positions
        if (assignment['pickup_latitude'] != null) {
          _pickupLocation = LatLng(
            assignment['pickup_latitude'],
            assignment['pickup_longitude'],
          );
        }
        if (assignment['delivery_latitude'] != null) {
          _deliveryLocation = LatLng(
            assignment['delivery_latitude'],
            assignment['delivery_longitude'],
          );
        }
        if (assignment['current_latitude'] != null) {
          _deliveryPersonLocation = LatLng(
            assignment['current_latitude'],
            assignment['current_longitude'],
          );
        }
        
        // Contacts
        final deliveryPerson = assignment['delivery_person'];
        if (deliveryPerson != null) {
          _deliveryPersonId = deliveryPerson['id']?.toString();
          final user = deliveryPerson['user'];
          _deliveryPersonName = user?['full_name'] ?? deliveryPerson['full_name'];
          _deliveryPersonPhone = deliveryPerson['phone'] ?? user?['phone'];
          _deliveryPersonPhoto = user?['photo_url'];
        }
        
        _isLoading = false;
      });
      
      // Attendre que FlutterMap soit rendu avant de manipuler le contrôleur
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitMapBounds();
      });
    }
  }

  void _startTracking() {
    _trackingSubscription = _trackingService.trackDelivery(widget.orderId).listen((data) {
      if (mounted && data != null) {
        setState(() {
          _assignment = data;
          _status = data['status'] ?? 'pending';
          
          if (data['current_latitude'] != null) {
            _deliveryPersonLocation = LatLng(
              data['current_latitude'],
              data['current_longitude'],
            );
            
            // Vérifier si le livreur est arrivé
            _checkArrival();
          }
        });
      }
    });
  }

  void _checkArrival() {
    if (_deliveryPersonLocation == null) return;
    
    LatLng? targetLocation;
    if (_status == 'going_to_pickup' || _status == 'assigned') {
      targetLocation = _pickupLocation;
    } else if (_status == 'in_transit' || _status == 'picked_up') {
      targetLocation = _deliveryLocation;
    }
    
    if (targetLocation != null) {
      final isArrived = _trackingService.isAtLocation(
        _deliveryPersonLocation!.latitude,
        _deliveryPersonLocation!.longitude,
        targetLocation.latitude,
        targetLocation.longitude,
      );
      
      if (isArrived && !_deliveryPersonArrived) {
        setState(() => _deliveryPersonArrived = true);
        _showArrivalNotification();
      } else if (!isArrived) {
        setState(() => _deliveryPersonArrived = false);
      }
    }
  }

  void _showArrivalNotification() {
    String message;
    if (_status == 'going_to_pickup' || _status == 'at_pickup') {
      message = 'Le livreur est arrivé à la boutique !';
    } else {
      message = 'Le livreur est arrivé !';
    }
    
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.location_on, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  void _fitMapBounds() {
    if (!mounted) return;
    
    final points = <LatLng>[];
    if (_pickupLocation != null) points.add(_pickupLocation!);
    if (_deliveryLocation != null) points.add(_deliveryLocation!);
    if (_deliveryPersonLocation != null) points.add(_deliveryPersonLocation!);
    
    if (points.isEmpty) return;
    
    try {
      if (points.length == 1) {
        _mapController.move(points.first, 15);
      } else {
        final bounds = LatLngBounds.fromPoints(points);
        _mapController.fitCamera(
          CameraFit.bounds(
            bounds: bounds,
            padding: const EdgeInsets.all(50),
          ),
        );
      }
    } catch (e) {
      debugPrint('⚠️ MapController pas encore prêt: $e');
    }
  }

  Future<void> _callPhone(String phone) async {
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  String _getStatusText() {
    switch (_status) {
      case 'pending':
        return 'En attente d\'un livreur';
      case 'assigned':
        return 'Livreur assigné';
      case 'going_to_pickup':
        return 'Le livreur se dirige vers la boutique';
      case 'at_pickup':
        return 'Le livreur est à la boutique';
      case 'picked_up':
        return 'Colis récupéré';
      case 'in_transit':
        return 'En cours de livraison';
      case 'at_delivery':
        return 'Le livreur est arrivé !';
      case 'delivered':
        return 'Livré ✓';
      default:
        return _status;
    }
  }

  Color _getStatusColor() {
    switch (_status) {
      case 'pending':
        return Colors.grey;
      case 'assigned':
      case 'going_to_pickup':
        return Colors.blue;
      case 'at_pickup':
      case 'picked_up':
        return Colors.orange;
      case 'in_transit':
        return AppTheme.primaryColor;
      case 'at_delivery':
        return Colors.green;
      case 'delivered':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Suivi de livraison'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadAssignment,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Carte OpenStreetMap
                Expanded(
                  flex: 3,
                  child: _buildMap(),
                ),
                
                // Infos de livraison
                Expanded(
                  flex: 2,
                  child: _buildDeliveryInfo(),
                ),
              ],
            ),
    );
  }

  Widget _buildMap() {
    final defaultCenter = _deliveryPersonLocation ?? 
                          _pickupLocation ?? 
                          _deliveryLocation ?? 
                          const LatLng(12.3714, -1.5197); // Ouagadougou par défaut
    
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: defaultCenter,
        initialZoom: 14,
      ),
      children: [
        // Fond de carte OpenStreetMap
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.yiika.app',
        ),
        
        // Ligne de trajet
        if (_pickupLocation != null && _deliveryLocation != null)
          PolylineLayer(
            polylines: [
              Polyline(
                points: [_pickupLocation!, _deliveryLocation!],
                color: AppTheme.primaryColor.withOpacity(0.5),
                strokeWidth: 3,
              ),
            ],
          ),
        
        // Marqueurs
        MarkerLayer(
          markers: [
            // Boutique (pickup)
            if (_pickupLocation != null)
              Marker(
                point: _pickupLocation!,
                width: 50,
                height: 50,
                child: _buildMarker(
                  icon: Icons.store,
                  color: Colors.blue,
                  label: 'Boutique',
                ),
              ),
            
            // Client (delivery)
            if (_deliveryLocation != null)
              Marker(
                point: _deliveryLocation!,
                width: 50,
                height: 50,
                child: _buildMarker(
                  icon: Icons.home,
                  color: Colors.green,
                  label: 'Livraison',
                ),
              ),
            
            // Livreur (position actuelle)
            if (_deliveryPersonLocation != null)
              Marker(
                point: _deliveryPersonLocation!,
                width: 60,
                height: 60,
                child: _buildDeliveryPersonMarker(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildMarker({
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: color.withOpacity(0.4),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ],
    );
  }

  Widget _buildDeliveryPersonMarker() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.primaryColor, width: 3),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryColor.withOpacity(0.4),
                blurRadius: 12,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primaryColor,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.delivery_dining, color: Colors.white, size: 20),
          ),
        ),
        if (_deliveryPersonArrived)
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.green,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Arrivé',
              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
            ),
          ),
      ],
    );
  }

  Widget _buildDeliveryInfo() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Statut
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: _getStatusColor().withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _getStatusColor().withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _getStatusColor(),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getStatusText(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: _getStatusColor(),
                          ),
                        ),
                        if (_deliveryPersonArrived)
                          const Text(
                            '📍 Le livreur vous attend !',
                            style: TextStyle(fontSize: 12, color: Colors.green),
                          ),
                      ],
                    ),
                  ),
                  if (_status == 'in_transit' && _deliveryPersonLocation != null && _deliveryLocation != null)
                    _buildETA(),
                ],
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Carte du livreur avec options supplémentaires
            if (_deliveryPersonName != null || _deliveryPersonPhone != null)
              _buildDeliveryPersonCard(),
            
            // Bouton noter le livreur (visible après livraison pour le client)
            if (widget.viewerRole == 'customer' && 
                _status == 'delivered' && 
                _deliveryPersonId != null)
              _buildRateDeliveryButton(),
            
            if (widget.viewerRole == 'delivery') ...[
              if (_vendorPhone != null)
                _buildContactCard(
                  title: 'Vendeur',
                  name: _vendorName ?? 'Vendeur',
                  phone: _vendorPhone,
                  icon: Icons.store,
                  color: Colors.blue,
                ),
              if (_customerPhone != null)
                _buildContactCard(
                  title: 'Client',
                  name: _customerName ?? 'Client',
                  phone: _customerPhone,
                  icon: Icons.person,
                  color: Colors.green,
                ),
            ],
            
            // Bouton centrer la carte
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _fitMapBounds,
                icon: const Icon(Icons.center_focus_strong),
                label: const Text('Centrer la carte'),
              ),
            ),
            
            // Boutons de navigation GPS selon le rôle
            const SizedBox(height: 12),
            _buildNavigationButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildETA() {
    final distance = _trackingService.calculateDistance(
      _deliveryPersonLocation!.latitude,
      _deliveryPersonLocation!.longitude,
      _deliveryLocation!.latitude,
      _deliveryLocation!.longitude,
    );
    final eta = _trackingService.estimateArrivalTime(distance);
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '~$eta min',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildContactCard({
    required String title,
    required String name,
    String? phone,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                ),
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          if (phone != null)
            IconButton(
              onPressed: () => _callPhone(phone),
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.call, color: Colors.green, size: 20),
              ),
            ),
        ],
      ),
    );
  }
  
  /// Boutons de navigation GPS selon le rôle de l'utilisateur
  Widget _buildNavigationButtons() {
    final List<Widget> buttons = [];
    
    // === LIVREUR ===
    if (widget.viewerRole == 'delivery') {
      // Navigation vers la boutique (si pas encore récupéré)
      if (_pickupLocation != null && 
          (_status == 'assigned' || _status == 'going_to_pickup')) {
        buttons.add(
          _buildNavigationButton(
            label: 'Aller à la boutique',
            icon: Icons.store,
            color: Colors.blue,
            onPressed: () => NavigationService.navigateToShop(
              shopLat: _pickupLocation!.latitude,
              shopLng: _pickupLocation!.longitude,
              shopName: _vendorName,
              context: context,
            ),
          ),
        );
      }
      
      // Navigation vers le client (si colis récupéré)
      if (_deliveryLocation != null && 
          (_status == 'picked_up' || _status == 'in_transit')) {
        buttons.add(
          _buildNavigationButton(
            label: 'Aller chez le client',
            icon: Icons.home,
            color: Colors.green,
            onPressed: () => NavigationService.navigateToClient(
              clientLat: _deliveryLocation!.latitude,
              clientLng: _deliveryLocation!.longitude,
              clientName: _customerName,
              context: context,
            ),
          ),
        );
      }
    }
    
    // === CLIENT ===
    if (widget.viewerRole == 'customer') {
      // Suivre le livreur sur la carte externe
      if (_deliveryPersonLocation != null && _status != 'delivered') {
        buttons.add(
          _buildNavigationButton(
            label: 'Position du livreur',
            icon: Icons.delivery_dining,
            color: AppTheme.primaryColor,
            onPressed: () => NavigationService.openOnMap(
              lat: _deliveryPersonLocation!.latitude,
              lng: _deliveryPersonLocation!.longitude,
              label: 'Position du livreur',
              context: context,
            ),
          ),
        );
      }
    }
    
    // === VENDEUR ===
    if (widget.viewerRole == 'vendor') {
      // Voir la position du livreur
      if (_deliveryPersonLocation != null) {
        buttons.add(
          _buildNavigationButton(
            label: 'Position du livreur',
            icon: Icons.delivery_dining,
            color: AppTheme.primaryColor,
            onPressed: () => NavigationService.openOnMap(
              lat: _deliveryPersonLocation!.latitude,
              lng: _deliveryPersonLocation!.longitude,
              label: 'Position du livreur',
              context: context,
            ),
          ),
        );
      }
      
      // Voir où livrer (position client)
      if (_deliveryLocation != null) {
        buttons.add(
          _buildNavigationButton(
            label: 'Destination client',
            icon: Icons.location_on,
            color: Colors.green,
            onPressed: () => NavigationService.openOnMap(
              lat: _deliveryLocation!.latitude,
              lng: _deliveryLocation!.longitude,
              label: 'Adresse de livraison',
              context: context,
            ),
          ),
        );
      }
    }
    
    if (buttons.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '🗺️ Navigation GPS',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
      ],
    );
  }

  /// Carte de contact du livreur avec boutons d'action
  Widget _buildDeliveryPersonCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Avatar du livreur
              GestureDetector(
                onTap: _deliveryPersonId != null ? _showDeliveryPersonReviews : null,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.primaryColor, width: 2),
                  ),
                  child: _deliveryPersonPhoto != null
                      ? ClipOval(
                          child: Image.network(
                            _deliveryPersonPhoto!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.delivery_dining,
                              color: AppTheme.primaryColor,
                              size: 24,
                            ),
                          ),
                        )
                      : Icon(
                          Icons.delivery_dining,
                          color: AppTheme.primaryColor,
                          size: 24,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              
              // Infos du livreur
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Livreur',
                      style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                    ),
                    Text(
                      _deliveryPersonName ?? 'Livreur',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    // Badge avec note si disponible
                    if (_assignment?['delivery_person']?['rating'] != null)
                      Row(
                        children: [
                          const Icon(Icons.star, color: Colors.amber, size: 14),
                          const SizedBox(width: 2),
                          Text(
                            '${(_assignment!['delivery_person']['rating'] as num).toStringAsFixed(1)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              
              // Boutons d'action
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Bouton voir avis
                  if (_deliveryPersonId != null && widget.viewerRole == 'customer')
                    IconButton(
                      onPressed: _showDeliveryPersonReviews,
                      tooltip: 'Voir les avis',
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.reviews, color: Colors.blue, size: 18),
                      ),
                    ),
                  
                  // Bouton appeler
                  if (_deliveryPersonPhone != null)
                    IconButton(
                      onPressed: () => _callPhone(_deliveryPersonPhone!),
                      tooltip: 'Appeler',
                      icon: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.call, color: Colors.green, size: 18),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Afficher les avis du livreur
  void _showDeliveryPersonReviews() {
    if (_deliveryPersonId == null) return;
    
    showDeliveryPersonReviewsSheet(
      context,
      deliveryPersonId: _deliveryPersonId!,
      deliveryPersonName: _deliveryPersonName,
      deliveryPersonPhoto: _deliveryPersonPhoto,
    );
  }

  /// Bouton pour noter le livreur après livraison
  Widget _buildRateDeliveryButton() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: ElevatedButton.icon(
        onPressed: _openRatingScreen,
        icon: const Icon(Icons.star_rounded),
        label: const Text('Noter la livraison'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.amber,
          foregroundColor: Colors.black87,
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  /// Ouvrir l'écran de notation
  Future<void> _openRatingScreen() async {
    if (_deliveryPersonId == null) return;
    
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => RateDeliveryScreen(
          orderId: widget.orderId,
          deliveryPersonId: _deliveryPersonId!,
          deliveryPersonName: _deliveryPersonName,
          deliveryPersonPhoto: _deliveryPersonPhoto,
        ),
      ),
    );
  }
  
  Widget _buildNavigationButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }
}
